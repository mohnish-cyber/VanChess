import Foundation

/// PGN game result string.
public enum GameResult: String, Codable, Hashable, Sendable {
    case whiteWins = "1-0"
    case blackWins = "0-1"
    case draw = "1/2-1/2"
    case ongoing = "*"
}

/// Reason a chess game ended.
public enum GameEndReason: String, Codable, Hashable, Sendable {
    case checkmate
    case stalemate
    case insufficientMaterial
    case threefoldRepetition
    case fivefoldRepetition
    case fiftyMoveRule
    case seventyFiveMoveRule
    case agreement
    case resignation
    case timeout
    case timeoutVsInsufficientMaterial
    case abandoned

    public var displayText: String {
        switch self {
        case .checkmate: return "Checkmate"
        case .stalemate: return "Stalemate"
        case .insufficientMaterial: return "Insufficient material"
        case .threefoldRepetition: return "Threefold repetition"
        case .fivefoldRepetition: return "Fivefold repetition"
        case .fiftyMoveRule: return "Fifty-move rule"
        case .seventyFiveMoveRule: return "Seventy-five-move rule"
        case .agreement: return "Draw by agreement"
        case .resignation: return "Resignation"
        case .timeout: return "Time forfeit"
        case .timeoutVsInsufficientMaterial: return "Draw — timeout vs insufficient material"
        case .abandoned: return "Game abandoned"
        }
    }
}

/// Final outcome of a completed game.
public struct GameOutcome: Codable, Hashable, Sendable {
    public let result: GameResult
    public let reason: GameEndReason

    public init(result: GameResult, reason: GameEndReason) {
        self.result = result
        self.reason = reason
    }

    public var winner: PieceColor? {
        switch result {
        case .whiteWins: return .white
        case .blackWins: return .black
        case .draw, .ongoing: return nil
        }
    }
}

/// Record of a move played in a `ChessGame`.
public struct PlayedMove: Codable, Hashable, Sendable {
    public let move: Move
    public let san: String
    public let details: MoveDetails
    public let fenBefore: String
    public let fenAfter: String
    public var timestamp: Date

    public init(
        move: Move,
        san: String,
        details: MoveDetails,
        fenBefore: String,
        fenAfter: String,
        timestamp: Date = Date()
    ) {
        self.move = move
        self.san = san
        self.details = details
        self.fenBefore = fenBefore
        self.fenAfter = fenAfter
        self.timestamp = timestamp
    }
}

/// Errors thrown by `ChessGame` operations.
public enum ChessGameError: Error, Equatable, LocalizedError, Sendable {
    case illegalMove
    case gameOver
    case invalidSAN(String)
    case invalidPGN(String)

    public var errorDescription: String? {
        switch self {
        case .illegalMove: return "Illegal move"
        case .gameOver: return "Game is already over"
        case .invalidSAN(let san): return "Invalid SAN move: \(san)"
        case .invalidPGN(let msg): return "Invalid PGN: \(msg)"
        }
    }
}

/// Complete stateful chess game with move history, undo/redo, automatic and claimable draw rules,
/// resignations, time forfeits, captured pieces, and PGN import/export.
public struct ChessGame: Codable, Hashable, Sendable {
    public var startPosition: Position
    public private(set) var moves: [PlayedMove]
    public private(set) var redoStack: [PlayedMove]
    public var positions: [Position]
    public var outcome: GameOutcome?
    public var tags: [String: String]

    /// Current board position.
    public var position: Position {
        positions.last ?? startPosition
    }

    public init(startPosition: Position = .start) {
        self.startPosition = startPosition
        self.moves = []
        self.redoStack = []
        self.positions = [startPosition]
        self.outcome = nil
        self.tags = [:]
        self.evaluateAutomaticOutcome()
    }

    public init(fen: String) throws {
        let pos = try Position(fen: fen)
        self.init(startPosition: pos)
    }

    /// Plays a legal move, updates history/positions, clears redoStack, and applies automatic game endings.
    @discardableResult
    public mutating func make(_ move: Move) throws -> PlayedMove {
        guard outcome == nil else {
            throw ChessGameError.gameOver
        }

        let current = position
        guard let details = current.details(for: move) else {
            throw ChessGameError.illegalMove
        }

        let sanStr = current.san(for: move)
        let fenBefore = current.fen
        let next = current.applying(move)
        let fenAfter = next.fen

        let played = PlayedMove(
            move: move,
            san: sanStr,
            details: details,
            fenBefore: fenBefore,
            fenAfter: fenAfter,
            timestamp: Date()
        )

        moves.append(played)
        positions.append(next)
        redoStack.removeAll()
        evaluateAutomaticOutcome()
        return played
    }

    /// Parses and plays a move in SAN.
    @discardableResult
    public mutating func makeSAN(_ san: String) throws -> PlayedMove {
        guard outcome == nil else {
            throw ChessGameError.gameOver
        }
        guard let move = position.move(fromSAN: san) else {
            throw ChessGameError.invalidSAN(san)
        }
        return try make(move)
    }

    /// Undoes the last move, pushes it onto `redoStack`, and clears `outcome`.
    @discardableResult
    public mutating func undo() -> PlayedMove? {
        guard let last = moves.popLast() else {
            return nil
        }
        if positions.count > 1 {
            positions.removeLast()
        }
        redoStack.append(last)
        outcome = nil
        return last
    }

    /// Redoes the last undone move from `redoStack` and re-evaluates automatic endings.
    @discardableResult
    public mutating func redo() -> PlayedMove? {
        guard let nextPlayed = redoStack.popLast() else {
            return nil
        }
        let nextPos = position.applying(nextPlayed.move)
        moves.append(nextPlayed)
        positions.append(nextPos)
        evaluateAutomaticOutcome()
        return nextPlayed
    }

    /// True if the current position has occurred at least 3 times and the game is still ongoing.
    public var canClaimThreefoldRepetition: Bool {
        guard outcome == nil else { return false }
        return repetitionCountForCurrentPosition() >= 3
    }

    /// True if 50 full moves (100 half-moves) have elapsed without pawn move or capture and the game is ongoing.
    public var canClaimFiftyMoveRule: Bool {
        guard outcome == nil else { return false }
        return position.halfmoveClock >= 100
    }

    /// Claims a draw under threefold repetition or the fifty-move rule if eligible.
    @discardableResult
    public mutating func claimDraw() -> Bool {
        guard outcome == nil else { return false }
        if canClaimThreefoldRepetition {
            outcome = GameOutcome(result: .draw, reason: .threefoldRepetition)
            return true
        }
        if canClaimFiftyMoveRule {
            outcome = GameOutcome(result: .draw, reason: .fiftyMoveRule)
            return true
        }
        return false
    }

    /// Records resignation by `color` (the opposing side wins).
    public mutating func resign(_ color: PieceColor) {
        guard outcome == nil else { return }
        let res: GameResult = (color == .white) ? .blackWins : .whiteWins
        outcome = GameOutcome(result: res, reason: .resignation)
    }

    /// Ends the game in a draw by mutual agreement.
    public mutating func agreeDraw() {
        guard outcome == nil else { return }
        outcome = GameOutcome(result: .draw, reason: .agreement)
    }

    /// Records a clock flag fall for `color`: awards victory to the opponent unless
    /// the opponent has insufficient mating material, in which case the game is drawn.
    public mutating func flagFall(_ color: PieceColor) {
        guard outcome == nil else { return }
        let opponent = color.opposite
        if position.hasInsufficientMaterial(for: opponent) {
            outcome = GameOutcome(result: .draw, reason: .timeoutVsInsufficientMaterial)
        } else {
            let res: GameResult = (opponent == .white) ? .whiteWins : .blackWins
            outcome = GameOutcome(result: res, reason: .timeout)
        }
    }

    /// Opponent (Black) pieces captured by White in chronological order.
    public var capturedByWhite: [Piece] {
        moves.compactMap { played in
            played.details.piece.color == .white ? played.details.captured : nil
        }
    }

    /// Opponent (White) pieces captured by Black in chronological order.
    public var capturedByBlack: [Piece] {
        moves.compactMap { played in
            played.details.piece.color == .black ? played.details.captured : nil
        }
    }

    // MARK: - Internal helpers

    internal func repetitionCountForCurrentPosition() -> Int {
        let key = position.repetitionKey
        var count = 0
        for pos in positions {
            if pos.repetitionKey == key {
                count += 1
            }
        }
        return count
    }

    /// Checks automatic FIDE endings in exact precedence order:
    /// 1. Checkmate (takes precedence over 75-move & 5-fold)
    /// 2. Stalemate
    /// 3. Insufficient material (dead position)
    /// 4. Fivefold repetition
    /// 5. Seventy-five-move rule
    internal mutating func evaluateAutomaticOutcome() {
        let current = position
        if current.isCheckmate {
            let winner = current.sideToMove.opposite
            outcome = GameOutcome(
                result: winner == .white ? .whiteWins : .blackWins,
                reason: .checkmate
            )
            return
        }
        if current.isStalemate {
            outcome = GameOutcome(result: .draw, reason: .stalemate)
            return
        }
        if current.hasInsufficientMaterial {
            outcome = GameOutcome(result: .draw, reason: .insufficientMaterial)
            return
        }
        if repetitionCountForCurrentPosition() >= 5 {
            outcome = GameOutcome(result: .draw, reason: .fivefoldRepetition)
            return
        }
        if current.halfmoveClock >= 150 {
            outcome = GameOutcome(result: .draw, reason: .seventyFiveMoveRule)
            return
        }
    }
}
