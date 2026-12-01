//
//  GameController.swift
//  Van Chess
//

import Foundation
import Combine
import ChessCore
import VanChessOnline

@MainActor
final class GameController: ObservableObject {
    let board: BoardViewModel
    let config: GameLaunchConfig

    @Published private(set) var game: ChessGame
    @Published private(set) var clock: ChessClock
    @Published var boardMode: BoardViewMode

    @Published private(set) var whiteTimeRemaining: TimeInterval
    @Published private(set) var blackTimeRemaining: TimeInterval
    @Published var pendingPromotion: PendingPromotion?
    @Published private(set) var isAIThinking: Bool = false
    @Published private(set) var isHintLoading: Bool = false
    @Published private(set) var evaluation: EngineScore?
    @Published private(set) var currentOpening: OpeningInfo?
    @Published private(set) var viewingPly: Int = 0
    @Published private(set) var outcome: GameOutcome?
    @Published var statusBanner: String?
    @Published private(set) var lastSavedMatch: SavedMatch?

    // Local pass-and-play mutual undo confirmation
    @Published var pendingUndoConfirmation: Bool = false

    // Online state
    @Published private(set) var onlineGame: OnlineGame?
    @Published private(set) var onlineConnected: Bool = true
    @Published private(set) var opponentPresent: Bool = true
    @Published private(set) var incomingDrawOffer: Bool = false
    @Published private(set) var outgoingDrawOffer: Bool = false
    @Published private(set) var incomingRematchOffer: Bool = false
    @Published private(set) var outgoingRematchOffer: Bool = false
    @Published var onlineError: String?
    @Published var rematchLaunchedGame: OnlineGame?
    @Published private(set) var isSubmittingOnlineAction: Bool = false

    // Settings / environment
    private let env: AppEnvironment
    private var aiTask: Task<Void, Never>?
    private var evalTask: Task<Void, Never>?
    private var hintTask: Task<Void, Never>?
    private var clockTask: Task<Void, Never>?
    private var onlineSubscription: OnlineSubscription?
    private var cancellables: Set<AnyCancellable> = []

    private var gameStartTimestamp: Date = Date()
    private var priorElapsedSeconds: TimeInterval = 0
    private var warnedLowTimeWhite = false
    private var warnedLowTimeBlack = false
    private var hasRecordedFinalMatch = false
    private let ongoingID: UUID

    var isOnlineMode: Bool { config.mode == .online }
    var isReplayMode: Bool { config.mode == .replay }
    var isLiveView: Bool { viewingPly == game.moves.count }
    var hintsAllowed: Bool { !isOnlineMode && !isReplayMode }
    var evaluationAllowed: Bool { !isOnlineMode }

    var whitePlayerName: String {
        if let online = onlineGame {
            return online.whiteName ?? "White"
        }
        return config.whitePlayerName
    }

    var blackPlayerName: String {
        if let online = onlineGame {
            return online.blackName ?? "Black"
        }
        return config.blackPlayerName
    }

    var whiteRatingText: String? {
        guard let r = onlineGame?.whiteRating else { return nil }
        return "\(r)"
    }

    var blackRatingText: String? {
        guard let r = onlineGame?.blackRating else { return nil }
        return "\(r)"
    }

    var localUserColor: PieceColor {
        if let online = onlineGame, let uid = env.online.currentUserID {
            if online.color(of: uid) == "black" { return .black }
            return .white
        }
        return config.playerColor
    }

    var canUndo: Bool {
        guard !isOnlineMode, !isReplayMode, outcome == nil else { return false }
        return !game.moves.isEmpty
    }

    var canRedo: Bool {
        guard !isOnlineMode, !isReplayMode, outcome == nil else { return false }
        return !game.redoStack.isEmpty
    }

    var canClaimOfflineDraw: Bool {
        guard !isOnlineMode, !isReplayMode, outcome == nil else { return false }
        return game.canClaimThreefoldRepetition || game.canClaimFiftyMoveRule
    }

    var canClaimOnlineTimeout: Bool {
        guard isOnlineMode, let online = onlineGame, online.status == .active, outcome == nil else { return false }
        let oppColor = localUserColor.opposite
        let oppRemaining = oppColor == .white ? whiteTimeRemaining : blackTimeRemaining
        return oppRemaining <= 0 && game.position.sideToMove == oppColor
    }

    var displayedPosition: Position {
        let clamped = max(0, min(viewingPly, game.positions.count - 1))
        return game.positions[clamped]
    }

    var displayedLastMove: Move? {
        guard viewingPly > 0, viewingPly <= game.moves.count else { return nil }
        return game.moves[viewingPly - 1].move
    }

    init(config: GameLaunchConfig, env: AppEnvironment) {
        self.config = config
        self.env = env
        self.boardMode = config.initialBoardMode
        self.ongoingID = config.savedOngoing?.id ?? UUID()

        let resolvedTimeControl: TimeControl
        if let online = config.onlineGame {
            resolvedTimeControl = Self.makeTimeControl(
                initialSeconds: online.initialSeconds,
                incrementSeconds: online.incrementSeconds
            )
        } else if let saved = config.savedOngoing {
            resolvedTimeControl = saved.timeControl
        } else {
            resolvedTimeControl = config.timeControl
        }

        var initialGame = ChessGame()
        if let saved = config.savedOngoing {
            if let restored = try? ChessGame(fen: saved.startFEN) {
                initialGame = restored
            }
            for uci in saved.uciMoves {
                if let move = Move(uci: uci) {
                    _ = try? initialGame.make(move)
                }
            }
            self.priorElapsedSeconds = saved.elapsedSeconds
        } else if let replay = config.replayMatch {
            if let restored = try? ChessGame(fen: replay.startFEN) {
                initialGame = restored
            }
            for uci in replay.uciMoves {
                if let move = Move(uci: uci) {
                    _ = try? initialGame.make(move)
                }
            }
        } else if let online = config.onlineGame {
            for uci in online.moves {
                if let move = Move(uci: uci) {
                    _ = try? initialGame.make(move)
                }
            }
        }

        initialGame.tags["White"] = config.whitePlayerName
        initialGame.tags["Black"] = config.blackPlayerName
        initialGame.tags["Event"] = "Van Chess \(config.mode.displayName)"

        var initialClock = ChessClock(timeControl: resolvedTimeControl)
        if let saved = config.savedOngoing, !resolvedTimeControl.isUnlimited {
            initialClock.setRemaining(
                white: saved.whiteRemainingSeconds,
                black: saved.blackRemainingSeconds
            )
        }

        let startPos = (config.mode == .replay) ? initialGame.startPosition : initialGame.position
        self.game = initialGame
        self.clock = initialClock
        self.board = BoardViewModel(position: startPos)
        self.whiteTimeRemaining = initialClock.remaining(.white, now: Self.monotonicNow())
        self.blackTimeRemaining = initialClock.remaining(.black, now: Self.monotonicNow())
        self.viewingPly = (config.mode == .replay) ? 0 : initialGame.moves.count
        self.outcome = initialGame.outcome
        self.onlineGame = config.onlineGame

        applySettingsToBoard()
        configureInitialOrientation()
        wireBoardCallbacks()
        observeSettings()
        updateOpeningName()
        syncBoardState(emitReset: true)
    }

    deinit {
        aiTask?.cancel()
        evalTask?.cancel()
        hintTask?.cancel()
        clockTask?.cancel()
        onlineSubscription?.cancel()
    }

    // MARK: - Lifecycle

    func start() {
        gameStartTimestamp = Date()
        env.audio.preloadIfNeeded()
        env.haptics.prepare()

        if !isReplayMode {
            env.audio.play(.gameStart)
        }

        if isOnlineMode, let online = onlineGame {
            reconcile(onlineGame: online, isInitial: true)
            startOnlineSubscription(gameID: online.id)
            startClockLoop()
            return
        }

        if isReplayMode {
            board.interactionEnabled = false
            return
        }

        if !clock.timeControl.isUnlimited && outcome == nil {
            clock.start(game.position.sideToMove, now: Self.monotonicNow())
            startClockLoop()
        }

        if config.mode == .vsComputer {
            if outcome == nil && game.position.sideToMove != config.playerColor {
                scheduleAIMove()
            } else if outcome == nil {
                scheduleShallowEvaluation()
            }
        } else if config.mode == .localPassAndPlay && outcome == nil {
            scheduleShallowEvaluation()
        }
    }

    func cleanup() {
        aiTask?.cancel()
        evalTask?.cancel()
        hintTask?.cancel()
        clockTask?.cancel()
        onlineSubscription?.cancel()
        onlineSubscription = nil
        Task {
            await StockfishEngine.shared.stop()
        }
        autosaveIfNeeded()
    }

    func pauseForBackground() {
        guard !isOnlineMode, !isReplayMode, outcome == nil else { return }
        if !clock.timeControl.isUnlimited && !clock.isPaused {
            clock.pause(now: Self.monotonicNow())
        }
        autosaveIfNeeded()
    }

    func resumeFromBackground() {
        guard !isReplayMode, outcome == nil else { return }
        if isOnlineMode, let id = onlineGame?.id {
            Task {
                if let refreshed = try? await env.online.fetchGame(id: id) {
                    reconcile(onlineGame: refreshed, isInitial: false)
                }
            }
        } else if !clock.timeControl.isUnlimited && clock.isPaused {
            clock.resume(now: Self.monotonicNow())
        }
    }

    // MARK: - Board Interaction

    private func wireBoardCallbacks() {
        board.onSquareTapped = { [weak self] square in
            Task { @MainActor in
                self?.handleSquareTap(square)
            }
        }
        board.onMoveAttempt = { [weak self] from, to in
            Task { @MainActor in
                self?.handleMoveAttempt(from: from, to: to)
            }
        }
    }

    private func isLocalTurnInteractive() -> Bool {
        guard outcome == nil, isLiveView, pendingPromotion == nil else { return false }
        switch config.mode {
        case .vsComputer:
            return !isAIThinking && game.position.sideToMove == config.playerColor
        case .localPassAndPlay:
            return true
        case .online:
            guard let online = onlineGame, online.status == .active, !isSubmittingOnlineAction else { return false }
            return game.position.sideToMove == localUserColor
        case .replay:
            return false
        default:
            return true
        }
    }

    func handleSquareTap(_ square: Square) {
        guard isLocalTurnInteractive() else { return }

        if let selected = board.selectedSquare {
            if selected == square {
                clearSelection()
                return
            }
            if board.legalTargets.contains(square) {
                attemptMove(from: selected, to: square)
                return
            }
            if let tappedPiece = game.position[square], tappedPiece.color == game.position.sideToMove {
                selectSquare(square)
                return
            }
            clearSelection()
            return
        }

        if let tappedPiece = game.position[square], tappedPiece.color == game.position.sideToMove {
            selectSquare(square)
        }
    }

    func handleMoveAttempt(from: Square, to: Square) {
        guard isLocalTurnInteractive() else { return }
        if from == to {
            handleSquareTap(from)
            return
        }
        attemptMove(from: from, to: to)
    }

    private func selectSquare(_ square: Square) {
        let legal = game.position.legalMoves(from: square)
        if legal.isEmpty {
            board.events.send(.illegalAttempt(square))
            env.audio.play(.illegal)
            env.haptics.illegalMove()
            clearSelection()
            return
        }

        board.selectedSquare = square
        var targets: Set<Square> = []
        var captures: Set<Square> = []
        for move in legal {
            targets.insert(move.to)
            if let details = game.position.details(for: move),
               details.captured != nil || details.isEnPassant {
                captures.insert(move.to)
            }
        }
        board.legalTargets = targets
        board.captureTargets = captures
        env.haptics.selection()
    }

    private func clearSelection() {
        board.selectedSquare = nil
        board.legalTargets = []
        board.captureTargets = []
    }

    private func attemptMove(from: Square, to: Square) {
        let matching = game.position.legalMoves(from: from).filter { $0.to == to }
        guard !matching.isEmpty else {
            board.events.send(.illegalAttempt(from))
            env.audio.play(.illegal)
            env.haptics.illegalMove()
            clearSelection()
            return
        }

        if matching.contains(where: { $0.promotion != nil }) {
            pendingPromotion = PendingPromotion(from: from, to: to, color: game.position.sideToMove)
            clearSelection()
            return
        }

        if let move = matching.first {
            executePlayerMove(move)
        }
    }

    func selectPromotion(_ kind: PieceKind) {
        guard let pending = pendingPromotion else { return }
        pendingPromotion = nil
        let move = Move(from: pending.from, to: pending.to, promotion: kind)
        executePlayerMove(move)
    }

    func cancelPromotion() {
        pendingPromotion = nil
    }

    private func executePlayerMove(_ move: Move) {
        if isOnlineMode {
            submitOnlineMove(move)
            return
        }

        do {
            let played = try game.make(move)
            viewingPly = game.moves.count
            applyMovePresentation(played)

            if !clock.timeControl.isUnlimited {
                let now = Self.monotonicNow()
                if clock.activeColor == nil {
                    clock.start(game.position.sideToMove, now: now)
                } else {
                    clock.press(now: now)
                }
                refreshClockDisplays(now: now)
            }

            updateOpeningName()

            if let finished = game.outcome {
                handleGameFinished(finished)
            } else {
                if config.mode == .localPassAndPlay && env.settings.autoRotate {
                    board.orientation = game.position.sideToMove
                }
                autosaveIfNeeded()
                syncInteractionFlag()

                if config.mode == .vsComputer && game.position.sideToMove != config.playerColor {
                    scheduleAIMove()
                } else {
                    scheduleShallowEvaluation()
                }
            }
        } catch {
            board.events.send(.illegalAttempt(move.from))
            env.audio.play(.illegal)
            env.haptics.illegalMove()
        }
    }

    private func applyMovePresentation(_ played: PlayedMove) {
        clearSelection()
        board.hintMove = nil
        board.position = game.position
        board.lastMove = played.move
        board.checkSquare = game.position.isInCheck ? game.position.kingSquare(of: game.position.sideToMove) : nil
        board.events.send(.moveApplied(played.details, resulting: game.position))

        if played.details.isCheckmate {
            env.audio.play(.gameEnd)
            env.haptics.victory()
        } else if played.details.givesCheck {
            env.audio.play(.check)
            env.haptics.check()
        } else if played.details.isCastling {
            env.audio.play(.castle)
            env.haptics.pieceMove()
        } else if played.details.promotion != nil {
            env.audio.play(.promote)
            env.haptics.capture()
        } else if played.details.captured != nil || played.details.isEnPassant {
            env.audio.play(.capture)
            env.haptics.capture()
        } else {
            env.audio.play(.move)
            env.haptics.pieceMove()
        }
    }

    // MARK: - AI Engine

    private func scheduleAIMove() {
        aiTask?.cancel()
        evalTask?.cancel()
        isAIThinking = true
        syncInteractionFlag()

        let fen = game.position.fen
        let difficulty = EngineDifficulty.level(config.difficultyLevel)
        let thinkTimeMs = config.aiThinkTimeMs

        aiTask = Task { [weak self] in
            do {
                try await StockfishEngine.shared.start()
                let result = try await StockfishEngine.shared.bestMove(
                    fen: fen,
                    difficulty: difficulty,
                    thinkTimeMs: thinkTimeMs
                )
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self?.completeAIMove(result)
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self?.handleAIFailure(error)
                }
            }
        }
    }

    private func completeAIMove(_ result: EngineSearchResult) {
        isAIThinking = false
        guard outcome == nil, game.position.sideToMove != config.playerColor else {
            syncInteractionFlag()
            return
        }
        if let score = result.score {
            evaluation = score
        }

        let moveToPlay: Move?
        if let best = result.bestMove, game.position.isLegal(best) {
            moveToPlay = best
        } else {
            moveToPlay = game.position.legalMoves().first
        }

        guard let move = moveToPlay else {
            syncInteractionFlag()
            return
        }

        do {
            let played = try game.make(move)
            viewingPly = game.moves.count
            applyMovePresentation(played)

            if !clock.timeControl.isUnlimited {
                let now = Self.monotonicNow()
                if clock.activeColor == nil {
                    clock.start(game.position.sideToMove, now: now)
                } else {
                    clock.press(now: now)
                }
                refreshClockDisplays(now: now)
            }

            updateOpeningName()

            if let finished = game.outcome {
                handleGameFinished(finished)
            } else {
                autosaveIfNeeded()
                syncInteractionFlag()
            }
        } catch {
            syncInteractionFlag()
        }
    }

    private func handleAIFailure(_ error: Error) {
        isAIThinking = false
        statusBanner = "Engine notice: \(error.localizedDescription)"
        syncInteractionFlag()
    }

    private func scheduleShallowEvaluation() {
        guard evaluationAllowed, outcome == nil else { return }
        evalTask?.cancel()
        let fen = game.position.fen
        evalTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
                try await StockfishEngine.shared.start()
                let score = try await StockfishEngine.shared.evaluate(fen: fen, depth: 10)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self?.evaluation = score
                }
            } catch {
                // Non-fatal if engine busy or cancelled.
            }
        }
    }

    func requestHint() {
        guard hintsAllowed, outcome == nil, isLiveView, !isAIThinking else { return }
        hintTask?.cancel()
        isHintLoading = true
        let fen = game.position.fen

        hintTask = Task { [weak self] in
            do {
                try await StockfishEngine.shared.start()
                let result = try await StockfishEngine.shared.bestMove(
                    fen: fen,
                    difficulty: EngineDifficulty.level(10),
                    thinkTimeMs: 700
                )
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self?.isHintLoading = false
                    if let best = result.bestMove {
                        self?.board.hintMove = best
                        self?.env.audio.play(.notify)
                        self?.env.haptics.selection()
                    }
                    if let score = result.score {
                        self?.evaluation = score
                    }
                }
            } catch {
                await MainActor.run {
                    self?.isHintLoading = false
                }
            }
        }
    }

    // MARK: - Undo / Redo / Controls

    func requestUndo() {
        guard canUndo else { return }
        if config.mode == .localPassAndPlay {
            pendingUndoConfirmation = true
            return
        }
        performUndo()
    }

    func confirmLocalUndo() {
        pendingUndoConfirmation = false
        performUndo()
    }

    func cancelLocalUndo() {
        pendingUndoConfirmation = false
    }

    private func performUndo() {
        guard canUndo else { return }
        aiTask?.cancel()
        evalTask?.cancel()
        isAIThinking = false

        if config.mode == .vsComputer {
            if game.position.sideToMove == config.playerColor {
                _ = game.undo()
                _ = game.undo()
            } else {
                _ = game.undo()
            }
        } else {
            _ = game.undo()
            if config.mode == .localPassAndPlay && env.settings.autoRotate {
                board.orientation = game.position.sideToMove
            }
        }

        viewingPly = game.moves.count
        outcome = game.outcome
        updateOpeningName()
        syncBoardState(emitReset: true)
        autosaveIfNeeded()
        env.audio.play(.click)
        scheduleShallowEvaluation()
    }

    func redo() {
        guard canRedo else { return }
        aiTask?.cancel()
        isAIThinking = false

        if config.mode == .vsComputer {
            _ = game.redo()
            if game.position.sideToMove != config.playerColor && !game.redoStack.isEmpty {
                _ = game.redo()
            }
        } else {
            _ = game.redo()
            if config.mode == .localPassAndPlay && env.settings.autoRotate {
                board.orientation = game.position.sideToMove
            }
        }

        viewingPly = game.moves.count
        outcome = game.outcome
        updateOpeningName()
        syncBoardState(emitReset: true)
        autosaveIfNeeded()
        env.audio.play(.click)

        if outcome == nil && config.mode == .vsComputer && game.position.sideToMove != config.playerColor {
            scheduleAIMove()
        }
    }

    func restartGame() {
        guard !isOnlineMode, !isReplayMode else { return }
        aiTask?.cancel()
        evalTask?.cancel()
        hintTask?.cancel()
        isAIThinking = false
        hasRecordedFinalMatch = false
        lastSavedMatch = nil
        priorElapsedSeconds = 0
        gameStartTimestamp = Date()
        warnedLowTimeWhite = false
        warnedLowTimeBlack = false

        var fresh = ChessGame()
        fresh.tags["White"] = config.whitePlayerName
        fresh.tags["Black"] = config.blackPlayerName
        fresh.tags["Event"] = "Van Chess \(config.mode.displayName)"
        game = fresh
        clock = ChessClock(timeControl: config.timeControl)
        whiteTimeRemaining = clock.remaining(.white, now: Self.monotonicNow())
        blackTimeRemaining = clock.remaining(.black, now: Self.monotonicNow())
        viewingPly = 0
        outcome = nil
        evaluation = nil
        currentOpening = nil
        statusBanner = nil
        pendingPromotion = nil

        configureInitialOrientation()
        syncBoardState(emitReset: true)
        env.matchHistory.clearOngoingGame()
        env.audio.play(.gameStart)

        if !clock.timeControl.isUnlimited {
            clock.start(.white, now: Self.monotonicNow())
            startClockLoop()
        }

        Task {
            await StockfishEngine.shared.newGame()
        }

        if config.mode == .vsComputer && config.playerColor == .black {
            scheduleAIMove()
        }
    }

    func resign() {
        guard outcome == nil else { return }
        if isOnlineMode {
            performOnlineAction { [weak self] id in
                try await self?.env.online.resign(gameID: id)
            }
            return
        }
        let resigningColor: PieceColor = (config.mode == .vsComputer) ? config.playerColor : game.position.sideToMove
        game.resign(resigningColor)
        if let finished = game.outcome {
            handleGameFinished(finished)
        }
    }

    func offerOrAgreeDraw() {
        guard outcome == nil else { return }
        if isOnlineMode {
            performOnlineAction { [weak self] id in
                try await self?.env.online.offerDraw(gameID: id)
            }
            return
        }
        if game.canClaimThreefoldRepetition || game.canClaimFiftyMoveRule {
            if game.claimDraw(), let finished = game.outcome {
                handleGameFinished(finished)
                return
            }
        }
        game.agreeDraw()
        if let finished = game.outcome {
            handleGameFinished(finished)
        }
    }

    func toggleBoardMode() {
        boardMode = (boardMode == .mode3D) ? .mode2D : .mode3D
        env.settings.preferredBoardMode = boardMode
        env.audio.play(.click)
    }

    func flipBoard() {
        board.orientation = board.orientation.opposite
        board.cameraCommands.send(.reset)
        env.audio.play(.click)
    }

    func sendCameraCommand(_ command: CameraCommand) {
        board.cameraCommands.send(command)
        env.audio.play(.click)
    }

    // MARK: - Replay / Move History Navigation

    func jumpToPly(_ ply: Int) {
        let clamped = max(0, min(ply, game.moves.count))
        viewingPly = clamped
        clearSelection()
        board.hintMove = nil
        board.position = displayedPosition
        board.lastMove = displayedLastMove
        board.checkSquare = displayedPosition.isInCheck ? displayedPosition.kingSquare(of: displayedPosition.sideToMove) : nil
        board.events.send(.reset(displayedPosition))
        syncInteractionFlag()
    }

    func stepBackward() {
        jumpToPly(viewingPly - 1)
    }

    func stepForward() {
        jumpToPly(viewingPly + 1)
    }

    func jumpToStart() {
        jumpToPly(0)
    }

    func jumpToLatest() {
        jumpToPly(game.moves.count)
    }

    // MARK: - Online Integration & Reconciliation

    private func startOnlineSubscription(gameID: UUID) {
        onlineSubscription?.cancel()
        onlineSubscription = env.online.subscribe(
            gameID: gameID,
            onUpdate: { [weak self] updated in
                self?.reconcile(onlineGame: updated, isInitial: false)
            },
            onPresence: { [weak self] presentUsers in
                guard let self = self, let online = self.onlineGame, let myID = self.env.online.currentUserID else {
                    return
                }
                let opponentID = (online.whiteID == myID) ? online.blackID : online.whiteID
                if let opp = opponentID {
                    self.opponentPresent = presentUsers.contains(opp)
                }
            },
            onConnectionChange: { [weak self] connected in
                self?.onlineConnected = connected
            }
        )
    }

    private func submitOnlineMove(_ move: Move) {
        guard let online = onlineGame else { return }
        let expectedPly = online.ply
        let uci = move.uci
        isSubmittingOnlineAction = true
        onlineError = nil
        syncInteractionFlag()

        // Optimistic local feedback
        if let optimisticPlayed = try? game.make(move) {
            viewingPly = game.moves.count
            applyMovePresentation(optimisticPlayed)
        }

        Task { [weak self] in
            guard let self = self else { return }
            do {
                let serverGame = try await self.env.online.submitMove(
                    gameID: online.id,
                    uci: uci,
                    expectedPly: expectedPly
                )
                self.isSubmittingOnlineAction = false
                self.reconcile(onlineGame: serverGame, isInitial: false)
            } catch {
                self.isSubmittingOnlineAction = false
                self.onlineError = error.localizedDescription
                // Re-fetch authoritative state from server to revert any divergent optimistic move
                if let authoritative = try? await self.env.online.fetchGame(id: online.id) {
                    self.reconcile(onlineGame: authoritative, isInitial: false)
                } else {
                    self.reconcile(onlineGame: online, isInitial: false)
                }
            }
        }
    }

    func respondOnlineDraw(accept: Bool) {
        performOnlineAction { [weak self] id in
            try await self?.env.online.respondDraw(gameID: id, accept: accept)
        }
    }

    func claimOnlineTimeout() {
        performOnlineAction { [weak self] id in
            try await self?.env.online.claimTimeout(gameID: id)
        }
    }

    func abortOnlineGame() {
        performOnlineAction { [weak self] id in
            try await self?.env.online.abort(gameID: id)
        }
    }

    func requestOnlineRematch() {
        performOnlineAction { [weak self] id in
            try await self?.env.online.requestRematch(gameID: id)
        }
    }

    func respondOnlineRematch(accept: Bool) {
        guard let id = onlineGame?.id else { return }
        isSubmittingOnlineAction = true
        onlineError = nil
        Task { [weak self] in
            guard let self = self else { return }
            do {
                let resultGame = try await self.env.online.respondRematch(gameID: id, accept: accept)
                self.isSubmittingOnlineAction = false
                if accept && resultGame.id != id {
                    self.rematchLaunchedGame = resultGame
                } else {
                    self.reconcile(onlineGame: resultGame, isInitial: false)
                }
            } catch {
                self.isSubmittingOnlineAction = false
                self.onlineError = error.localizedDescription
            }
        }
    }

    private func performOnlineAction(_ action: @escaping (UUID) async throws -> OnlineGame?) {
        guard let id = onlineGame?.id else { return }
        isSubmittingOnlineAction = true
        onlineError = nil
        Task { [weak self] in
            guard let self = self else { return }
            do {
                if let updated = try await action(id) {
                    self.reconcile(onlineGame: updated, isInitial: false)
                }
                self.isSubmittingOnlineAction = false
            } catch {
                self.isSubmittingOnlineAction = false
                self.onlineError = error.localizedDescription
            }
        }
    }

    func reconcile(onlineGame updated: OnlineGame, isInitial: Bool) {
        let previousMoveCount = game.moves.count
        let wasLive = isLiveView
        self.onlineGame = updated

        // Rebuild ChessGame authoritatively from server moves
        var rebuilt = ChessGame()
        rebuilt.tags["White"] = updated.whiteName ?? "White"
        rebuilt.tags["Black"] = updated.blackName ?? "Black"
        rebuilt.tags["Event"] = "Van Chess Online"
        for uci in updated.moves {
            if let m = Move(uci: uci) {
                _ = try? rebuilt.make(m)
            }
        }

        let movedForwardByOne = !isInitial && rebuilt.moves.count == previousMoveCount + 1
        let sameMoveList = rebuilt.moves.map(\.move.uci) == game.moves.map(\.move.uci)

        game = rebuilt
        if wasLive || isInitial {
            viewingPly = game.moves.count
        }

        // Update clocks from server
        let now = Date()
        let offset = env.online.serverClockOffset
        whiteTimeRemaining = TimeInterval(max(0, updated.liveMsLeft(white: true, clientNow: now, serverOffset: offset))) / 1000.0
        blackTimeRemaining = TimeInterval(max(0, updated.liveMsLeft(white: false, clientNow: now, serverOffset: offset))) / 1000.0

        // Draw & rematch offer states
        if let myID = env.online.currentUserID {
            incomingDrawOffer = (updated.drawOfferBy != nil && updated.drawOfferBy != myID)
            outgoingDrawOffer = (updated.drawOfferBy == myID)
            incomingRematchOffer = (updated.rematchOfferBy != nil && updated.rematchOfferBy != myID)
            outgoingRematchOffer = (updated.rematchOfferBy == myID)
        }

        if let rematchID = updated.rematchGameID, rematchID != updated.id, rematchLaunchedGame == nil {
            Task { [weak self] in
                if let nextGame = try? await self?.env.online.fetchGame(id: rematchID) {
                    self?.rematchLaunchedGame = nextGame
                }
            }
        }

        if isInitial {
            board.orientation = localUserColor
        }

        updateOpeningName()

        if movedForwardByOne && wasLive, let lastPlayed = game.moves.last {
            applyMovePresentation(lastPlayed)
        } else if !sameMoveList || isInitial {
            syncBoardState(emitReset: true)
        } else {
            syncInteractionFlag()
        }

        if updated.status == .finished || updated.status == .aborted {
            let parsedResult = updated.result.flatMap(GameResult.init(rawValue:)) ?? game.outcome?.result ?? .draw
            let parsedReason = updated.endReason.flatMap(GameEndReason.init(rawValue:))
                ?? game.outcome?.reason
                ?? (updated.status == .aborted ? .abandoned : .resignation)
            let finalOutcome = GameOutcome(result: parsedResult, reason: parsedReason)
            handleGameFinished(finalOutcome)
        } else if updated.status == .waiting {
            statusBanner = updated.roomCode.map { "Waiting for opponent — Room Code: \($0)" } ?? "Waiting for opponent..."
        } else {
            statusBanner = nil
        }
    }

    // MARK: - Clocks

    private func startClockLoop() {
        clockTask?.cancel()
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self?.tickClocks()
                }
            }
        }
    }

    private func tickClocks() {
        guard outcome == nil else { return }

        if isOnlineMode {
            guard let online = onlineGame, online.status == .active else { return }
            let now = Date()
            let offset = env.online.serverClockOffset
            whiteTimeRemaining = TimeInterval(max(0, online.liveMsLeft(white: true, clientNow: now, serverOffset: offset))) / 1000.0
            blackTimeRemaining = TimeInterval(max(0, online.liveMsLeft(white: false, clientNow: now, serverOffset: offset))) / 1000.0
            checkLowTimeAlerts()
            return
        }

        guard !clock.timeControl.isUnlimited else { return }
        let now = Self.monotonicNow()
        refreshClockDisplays(now: now)
        checkLowTimeAlerts()

        if let flagged = clock.flagged(now: now) {
            game.flagFall(flagged)
            if let finished = game.outcome {
                handleGameFinished(finished)
            }
        }
    }

    private func refreshClockDisplays(now: TimeInterval) {
        whiteTimeRemaining = clock.remaining(.white, now: now)
        blackTimeRemaining = clock.remaining(.black, now: now)
    }

    private func checkLowTimeAlerts() {
        if whiteTimeRemaining > 0 && whiteTimeRemaining <= 10.0 && !warnedLowTimeWhite {
            warnedLowTimeWhite = true
            env.audio.play(.lowTime)
        }
        if blackTimeRemaining > 0 && blackTimeRemaining <= 10.0 && !warnedLowTimeBlack {
            warnedLowTimeBlack = true
            env.audio.play(.lowTime)
        }
    }

    // MARK: - Finishing & Persistence

    private func handleGameFinished(_ finished: GameOutcome) {
        guard outcome == nil || !hasRecordedFinalMatch else { return }
        outcome = finished
        isAIThinking = false
        aiTask?.cancel()
        evalTask?.cancel()
        hintTask?.cancel()
        clockTask?.cancel()
        clearSelection()
        board.interactionEnabled = false

        if finished.reason == .checkmate, let winner = finished.winner {
            if let matedKing = game.position.kingSquare(of: winner.opposite) {
                board.events.send(.checkmate(kingSquare: matedKing, winner: winner))
                if env.settings.cinematicCheckmate && !env.settings.reduceMotionOverride {
                    board.cameraCommands.send(.cinematic(matedKing))
                }
            }
        }
        env.audio.play(.gameEnd)
        env.haptics.heavyTap()

        guard !hasRecordedFinalMatch else { return }
        hasRecordedFinalMatch = true

        if !isOnlineMode {
            env.matchHistory.clearOngoingGame()
        }

        let elapsed = priorElapsedSeconds + Date().timeIntervalSince(gameStartTimestamp)
        let saved = SavedMatch(
            date: Date(),
            mode: config.mode,
            whiteName: whitePlayerName,
            blackName: blackPlayerName,
            whiteRating: onlineGame?.whiteRating,
            blackRating: onlineGame?.blackRating,
            result: finished.result,
            endReason: finished.reason,
            openingName: currentOpening?.name,
            openingECO: currentOpening?.eco,
            timeControl: clock.timeControl,
            pgn: game.pgn(),
            uciMoves: game.moves.map { $0.move.uci },
            startFEN: game.startPosition.fen,
            moveCount: game.moves.count,
            durationSeconds: elapsed,
            difficultyLevel: config.mode == .vsComputer ? config.difficultyLevel : nil,
            playerColor: (config.mode == .vsComputer || config.mode == .online) ? localUserColor : nil,
            isOnline: isOnlineMode,
            onlineGameID: onlineGame?.id
        )
        lastSavedMatch = saved
        env.matchHistory.recordMatch(saved)
        env.statistics.recordCompletedMatch(saved)
    }

    func autosaveIfNeeded() {
        guard (config.mode == .vsComputer || config.mode == .localPassAndPlay),
              outcome == nil,
              !game.moves.isEmpty else {
            return
        }
        let now = Self.monotonicNow()
        let saved = SavedOngoingGame(
            id: ongoingID,
            updatedAt: Date(),
            mode: config.mode,
            playerColor: config.playerColor,
            difficultyLevel: config.difficultyLevel,
            aiThinkTimeMs: config.aiThinkTimeMs,
            timeControl: clock.timeControl,
            whiteName: config.whitePlayerName,
            blackName: config.blackPlayerName,
            startFEN: game.startPosition.fen,
            uciMoves: game.moves.map { $0.move.uci },
            whiteRemainingSeconds: clock.remaining(.white, now: now),
            blackRemainingSeconds: clock.remaining(.black, now: now),
            elapsedSeconds: priorElapsedSeconds + Date().timeIntervalSince(gameStartTimestamp),
            openingName: currentOpening?.name,
            boardMode: boardMode
        )
        env.matchHistory.saveOngoingGame(saved)
    }

    // MARK: - Helpers

    private func configureInitialOrientation() {
        switch config.mode {
        case .vsComputer:
            board.orientation = config.playerColor
        case .localPassAndPlay:
            board.orientation = env.settings.autoRotate ? game.position.sideToMove : .white
        case .online:
            board.orientation = localUserColor
        case .replay:
            board.orientation = .white
        default:
            board.orientation = config.playerColor
        }
    }

    private func syncBoardState(emitReset: Bool) {
        clearSelection()
        board.hintMove = nil
        board.position = displayedPosition
        board.lastMove = displayedLastMove
        board.checkSquare = displayedPosition.isInCheck ? displayedPosition.kingSquare(of: displayedPosition.sideToMove) : nil
        if emitReset {
            board.events.send(.reset(displayedPosition))
        }
        syncInteractionFlag()
    }

    private func syncInteractionFlag() {
        board.interactionEnabled = isLocalTurnInteractive()
    }

    private func applySettingsToBoard() {
        let s = env.settings
        board.themeID = s.themeID
        board.graphicsQuality = s.graphicsQuality
        board.showLegalMoves = s.showLegalMoves
        board.showCoordinates = s.showCoordinates
        board.animationSpeed = s.effectiveAnimationSpeed
        board.cameraSensitivity = s.cameraSensitivity
        board.autoCamera = s.autoRotate
    }

    private func observeSettings() {
        env.settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.applySettingsToBoard()
                }
            }
            .store(in: &cancellables)
    }

    private func updateOpeningName() {
        let sans = game.moves.map { $0.san }
        currentOpening = env.content.openingBook.identify(sanMoves: sans)
    }

    static func monotonicNow() -> TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }

    static func makeTimeControl(initialSeconds: Int, incrementSeconds: Int) -> TimeControl {
        if let preset = TimeControl.presets.first(where: {
            $0.initialSeconds == initialSeconds && $0.incrementSeconds == incrementSeconds
        }) {
            return preset
        }
        if initialSeconds <= 0 {
            return .unlimited
        }
        var custom = TimeControl.rapid10
        custom.initialSeconds = initialSeconds
        custom.incrementSeconds = incrementSeconds
        return custom
    }
}
