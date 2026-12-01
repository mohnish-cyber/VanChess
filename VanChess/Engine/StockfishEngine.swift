import Foundation
import ChessCore
#if canImport(CStockfishBridge)
import CStockfishBridge
#endif

/// Errors thrown by `StockfishEngine`.
enum StockfishEngineError: Error, LocalizedError, Equatable, Sendable {
    case notRunning
    case startupTimeout
    case searchTimeout
    case invalidFEN
    case noEvaluation

    var errorDescription: String? {
        switch self {
        case .notRunning:
            return "Stockfish engine is not running."
        case .startupTimeout:
            return "Timed out waiting for Stockfish UCI handshake."
        case .searchTimeout:
            return "Stockfish search timed out."
        case .invalidFEN:
            return "Invalid FEN position supplied to Stockfish."
        case .noEvaluation:
            return "Stockfish completed without returning an evaluation score."
        }
    }
}

/// Thread-safe box holding the AsyncStream continuation bridged to the C callback.
private final class LineStreamBox: @unchecked Sendable {
    let continuation: AsyncStream<String>.Continuation

    init(continuation: AsyncStream<String>.Continuation) {
        self.continuation = continuation
    }
}

/// C-callable trampolined callback forwarded to `vc_stockfish_start`.
private func stockfishLineCallback(_ rawLine: UnsafePointer<CChar>?, _ ctx: UnsafeMutableRawPointer?) {
    guard let rawLine = rawLine, let ctx = ctx else { return }
    let line = String(cString: rawLine)
    let box = Unmanaged<LineStreamBox>.fromOpaque(ctx).takeUnretainedValue()
    box.continuation.yield(line)
}

/// Actor managing the embedded in-process Stockfish 17.1 UCI engine.
///
/// Guarantees:
/// - Strict FIFO processing of Stockfish output lines via `AsyncStream`.
/// - Serialized UCI transactions (no interleaved `setoption`/`position`/`go` commands).
/// - Scores converted to **White's perspective** using the FEN side-to-move.
/// - Task cancellation sends `stop` immediately and drains any residual `bestmove` via `isready`/`readyok`
///   before starting the next search.
/// - Hardware-appropriate defaults (`Threads = min(2, activeProcessorCount)`, `Hash = 16–32 MB`).
actor StockfishEngine {
    static let shared = StockfishEngine()

    private var started = false
    private var lineStreamBox: LineStreamBox?
    private var readerTask: Task<Void, Never>?

    // Serializes UCI operations across actor suspension points.
    private var isOperationActive = false
    private var operationWaiters: [CheckedContinuation<Void, Never>] = []

    // Active line waiters (at most one transaction runs at a time).
    private var uciOkWaiter: (id: UInt64, cont: CheckedContinuation<Void, Error>)?
    private var readyOkWaiter: (id: UInt64, cont: CheckedContinuation<Void, Error>)?
    private var drainWaiter: (id: UInt64, cont: CheckedContinuation<Void, Never>)?
    private var activeSearch: ActiveSearchState?
    private var nextWaiterID: UInt64 = 1

    // Exact count of in-flight `go` commands whose `bestmove` has not yet been received
    // from the FIFO output stream. Guarantees stale `bestmove` lines from cancelled or
    // timed-out searches are always drained before the next `setoption`/`position`/`go`.
    private var pendingBestMoves: Int = 0

    // Cached UCI option values to avoid redundant `setoption` commands.
    private var cachedMultiPV: Int = 1
    private var cachedLimitStrength: Bool = false
    private var cachedElo: Int = EngineDifficulty.stockfishMinElo
    private var cachedSkillLevel: Int = 20

    private struct ActiveSearchState {
        let id: UInt64
        var accumulator: UCIParser.SearchAccumulator
        var continuation: CheckedContinuation<EngineSearchResult, Error>
    }
    private var nextSearchID: UInt64 = 1

    /// Whether the underlying Stockfish engine thread is running and has completed handshake.
    var isRunning: Bool {
        started && vc_stockfish_is_running() != 0
    }

    /// Starts Stockfish (idempotently), performs `uci`/`uciok`, configures `Threads` and `Hash`,
    /// and verifies readiness with `isready`/`readyok`.
    func start() async throws {
        await acquireOperationSlot()
        defer { releaseOperationSlot() }

        try await startLocked()
    }

    /// Resets Stockfish's hash tables and internal game state via `ucinewgame` + `isready`.
    func newGame() async {
        await acquireOperationSlot()
        defer { releaseOperationSlot() }

        guard started && vc_stockfish_is_running() != 0 else { return }
        await drainPendingBestMovesLocked()
        vc_stockfish_send("ucinewgame")
        _ = try? await waitForReadyOkLocked(timeoutMs: 5_000)
    }

    /// Computes a move for `fen` at the requested `difficulty` preset and optional `thinkTimeMs` override.
    func bestMove(
        fen: String,
        difficulty: EngineDifficulty,
        thinkTimeMs: Int?
    ) async throws -> EngineSearchResult {
        await acquireOperationSlot()
        defer { releaseOperationSlot() }

        try await startLocked()
        try Task.checkCancellation()

        let trimmedFEN = fen.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedFEN.isEmpty else {
            throw StockfishEngineError.invalidFEN
        }

        await drainPendingBestMovesLocked()

        try await configureOptionsLocked(
            multiPV: 1,
            limitStrength: difficulty.limitStrength && difficulty.clampedUCIElo != nil,
            elo: difficulty.clampedUCIElo,
            skillLevel: difficulty.skillLevel
        )

        let effectiveMs = max(50, thinkTimeMs ?? difficulty.moveTimeMs)
        let goCommand: String
        if let depth = difficulty.depth {
            goCommand = "go depth \(max(1, depth)) movetime \(effectiveMs)"
        } else {
            goCommand = "go movetime \(effectiveMs)"
        }

        let timeoutMs = max(10_000, effectiveMs + 8_000)
        return try await runSearchLocked(fen: trimmedFEN, goCommand: goCommand, timeoutMs: timeoutMs)
    }

    /// Performs full-strength MultiPV analysis of `fen` to `depth`.
    func analyse(fen: String, depth: Int, multiPV: Int) async throws -> EngineSearchResult {
        await acquireOperationSlot()
        defer { releaseOperationSlot() }

        try await startLocked()
        try Task.checkCancellation()

        let trimmedFEN = fen.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedFEN.isEmpty else {
            throw StockfishEngineError.invalidFEN
        }

        await drainPendingBestMovesLocked()

        let clampedMultiPV = max(1, min(10, multiPV))
        let clampedDepth = max(1, min(40, depth))

        try await configureOptionsLocked(
            multiPV: clampedMultiPV,
            limitStrength: false,
            elo: nil,
            skillLevel: 20
        )

        let goCommand = "go depth \(clampedDepth)"
        return try await runSearchLocked(fen: trimmedFEN, goCommand: goCommand, timeoutMs: 30_000)
    }

    /// Evaluates `fen` at full strength to `depth` and returns the score from White's perspective.
    func evaluate(fen: String, depth: Int) async throws -> EngineScore {
        let result = try await analyse(fen: fen, depth: depth, multiPV: 1)
        if let score = result.score {
            return score
        }
        throw StockfishEngineError.noEvaluation
    }

    /// Immediately requests Stockfish to stop any in-progress search.
    func stop() async {
        guard vc_stockfish_is_running() != 0 else { return }
        vc_stockfish_send("stop")
    }

    // MARK: - Operation Serialization

    private func acquireOperationSlot() async {
        if !isOperationActive {
            isOperationActive = true
            return
        }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            operationWaiters.append(cont)
        }
    }

    private func releaseOperationSlot() {
        if operationWaiters.isEmpty {
            isOperationActive = false
        } else {
            let next = operationWaiters.removeFirst()
            next.resume()
        }
    }

    // MARK: - Lifecycle & Handshake (caller must hold operation slot)

    private func startLocked() async throws {
        if started && vc_stockfish_is_running() != 0 {
            return
        }

        // Set up FIFO AsyncStream for lines arriving from Stockfish's C callback.
        readerTask?.cancel()
        lineStreamBox?.continuation.finish()
        var streamCont: AsyncStream<String>.Continuation!
        let stream = AsyncStream<String> { continuation in
            streamCont = continuation
        }
        let box = LineStreamBox(continuation: streamCont)
        self.lineStreamBox = box

        readerTask = Task { [weak self] in
            for await line in stream {
                guard let self = self else { break }
                await self.handleIncomingLine(line)
            }
        }

        let ctxPtr = Unmanaged.passUnretained(box).toOpaque()
        vc_stockfish_start(stockfishLineCallback, ctxPtr)

        guard vc_stockfish_is_running() != 0 else {
            throw StockfishEngineError.notRunning
        }

        // UCI handshake
        vc_stockfish_send("uci")
        try await waitForUciOkLocked(timeoutMs: 10_000)

        // Configure hardware-appropriate Threads and Hash:
        // - Threads = min(2, activeProcessorCount) to leave CPU headroom for 60fps UI/3D.
        // - Hash = 16 MB on 3 GB devices (e.g. iPad 8th gen A12), 32 MB on 4+ GB devices.
        let threads = max(1, min(2, ProcessInfo.processInfo.activeProcessorCount))
        let physicalMemoryGB = ProcessInfo.processInfo.physicalMemory / (1024 * 1024 * 1024)
        let hashMB = physicalMemoryGB >= 4 ? 32 : 16

        vc_stockfish_send("setoption name Threads value \(threads)")
        vc_stockfish_send("setoption name Hash value \(hashMB)")

        cachedMultiPV = 1
        cachedLimitStrength = false
        cachedElo = EngineDifficulty.stockfishMinElo
        cachedSkillLevel = 20

        try await waitForReadyOkLocked(timeoutMs: 10_000)
        started = true
        pendingBestMoves = 0
    }

    private func configureOptionsLocked(
        multiPV: Int,
        limitStrength: Bool,
        elo: Int?,
        skillLevel: Int
    ) async throws {
        var changed = false

        if multiPV != cachedMultiPV {
            vc_stockfish_send("setoption name MultiPV value \(multiPV)")
            cachedMultiPV = multiPV
            changed = true
        }

        if limitStrength {
            let clampedElo = max(
                EngineDifficulty.stockfishMinElo,
                min(EngineDifficulty.stockfishMaxElo, elo ?? EngineDifficulty.stockfishMinElo)
            )
            if !cachedLimitStrength {
                vc_stockfish_send("setoption name UCI_LimitStrength value true")
                cachedLimitStrength = true
                changed = true
            }
            if clampedElo != cachedElo {
                vc_stockfish_send("setoption name UCI_Elo value \(clampedElo)")
                cachedElo = clampedElo
                changed = true
            }
        } else {
            let clampedSkill = max(0, min(20, skillLevel))
            if cachedLimitStrength {
                vc_stockfish_send("setoption name UCI_LimitStrength value false")
                cachedLimitStrength = false
                changed = true
            }
            if clampedSkill != cachedSkillLevel {
                vc_stockfish_send("setoption name Skill Level value \(clampedSkill)")
                cachedSkillLevel = clampedSkill
                changed = true
            }
        }

        if changed {
            try await waitForReadyOkLocked(timeoutMs: 5_000)
        }
    }

    /// Waits for any in-flight cancelled/timed-out `go` command to emit its `bestmove`
    /// so subsequent `setoption`/`position`/`go` commands never receive a stale `bestmove`.
    private func drainPendingBestMovesLocked(timeoutMs: Int = 5_000) async {
        guard pendingBestMoves > 0 else { return }
        guard vc_stockfish_is_running() != 0 else {
            pendingBestMoves = 0
            return
        }

        vc_stockfish_send("stop")

        let waiterID = nextWaiterID
        nextWaiterID &+= 1

        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(timeoutMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            await self?.timeoutDrain(id: waiterID)
        }
        defer { timeoutTask.cancel() }

        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            if pendingBestMoves == 0 {
                cont.resume()
            } else {
                drainWaiter = (id: waiterID, cont: cont)
            }
        }
    }

    private func timeoutDrain(id: UInt64) {
        if let waiter = drainWaiter, waiter.id == id {
            drainWaiter = nil
            pendingBestMoves = 0
            waiter.cont.resume()
        }
    }

    // MARK: - Waiters & Search Execution (caller must hold operation slot)

    private func waitForUciOkLocked(timeoutMs: Int) async throws {
        let waiterID = nextWaiterID
        nextWaiterID &+= 1

        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(timeoutMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            await self?.timeoutUciOk(id: waiterID)
        }
        defer { timeoutTask.cancel() }

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            uciOkWaiter = (id: waiterID, cont: cont)
        }
    }

    private func timeoutUciOk(id: UInt64) {
        if let waiter = uciOkWaiter, waiter.id == id {
            uciOkWaiter = nil
            waiter.cont.resume(throwing: StockfishEngineError.startupTimeout)
        }
    }

    private func waitForReadyOkLocked(timeoutMs: Int) async throws {
        let waiterID = nextWaiterID
        nextWaiterID &+= 1

        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(timeoutMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            await self?.timeoutReadyOk(id: waiterID)
        }
        defer { timeoutTask.cancel() }

        vc_stockfish_send("isready")
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            readyOkWaiter = (id: waiterID, cont: cont)
        }
    }

    private func timeoutReadyOk(id: UInt64) {
        if let waiter = readyOkWaiter, waiter.id == id {
            readyOkWaiter = nil
            waiter.cont.resume(throwing: StockfishEngineError.startupTimeout)
        }
    }

    private func runSearchLocked(
        fen: String,
        goCommand: String,
        timeoutMs: Int
    ) async throws -> EngineSearchResult {
        let sideToMove = UCIParser.sideToMove(fromFEN: fen)
        let searchID = nextSearchID
        nextSearchID &+= 1

        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(timeoutMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            await self?.timeoutSearch(id: searchID)
        }
        defer { timeoutTask.cancel() }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<EngineSearchResult, Error>) in
                if Task.isCancelled {
                    cont.resume(throwing: CancellationError())
                    return
                }
                activeSearch = ActiveSearchState(
                    id: searchID,
                    accumulator: UCIParser.SearchAccumulator(sideToMove: sideToMove),
                    continuation: cont
                )
                pendingBestMoves += 1
                vc_stockfish_send("position fen \(fen)")
                vc_stockfish_send(goCommand)
            }
        } onCancel: {
            // C bridge send is thread-safe and non-blocking; immediately interrupt Stockfish.
            vc_stockfish_send("stop")
            Task { [weak self] in
                await self?.cancelSearch(id: searchID)
            }
        }
    }

    private func cancelSearch(id: UInt64) {
        guard let search = activeSearch, search.id == id else { return }
        activeSearch = nil
        vc_stockfish_send("stop")
        search.continuation.resume(throwing: CancellationError())
    }

    private func timeoutSearch(id: UInt64) {
        guard let search = activeSearch, search.id == id else { return }
        activeSearch = nil
        vc_stockfish_send("stop")
        search.continuation.resume(throwing: StockfishEngineError.searchTimeout)
    }

    // MARK: - Incoming UCI Line Dispatch

    private func handleIncomingLine(_ line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if trimmed == "uciok" {
            if let waiter = uciOkWaiter {
                uciOkWaiter = nil
                waiter.cont.resume()
            }
            return
        }

        if trimmed == "readyok" {
            if let waiter = readyOkWaiter {
                readyOkWaiter = nil
                waiter.cont.resume()
            }
            return
        }

        if trimmed.hasPrefix("info ") {
            if var search = activeSearch {
                search.accumulator.ingest(line: trimmed)
                activeSearch = search
            }
            return
        }

        if let parsedBestMove = UCIParser.parseBestMoveLine(trimmed) {
            if pendingBestMoves > 0 {
                pendingBestMoves -= 1
            }
            if let search = activeSearch {
                activeSearch = nil
                let result = search.accumulator.buildResult(bestMove: parsedBestMove)
                search.continuation.resume(returning: result)
            } else if pendingBestMoves == 0, let waiter = drainWaiter {
                drainWaiter = nil
                waiter.cont.resume()
            }
            return
        }
    }
}
