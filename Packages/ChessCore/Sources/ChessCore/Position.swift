import Foundation

/// A complete chess position (board state, side to move, castling rights, en passant target, clocks).
public struct Position: Hashable, Codable, Sendable {
    public static let startFEN: String = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

    public static var start: Position {
        // Guaranteed valid constant FEN.
        try! Position(fen: startFEN)
    }

    /// 64-element board indexed a1 = 0, b1 = 1, ..., h8 = 63.
    public var board: [Piece?]
    public var sideToMove: PieceColor
    public var castling: CastlingRights
    public var enPassant: Square?
    public var halfmoveClock: Int
    public var fullmoveNumber: Int

    public init(
        board: [Piece?] = Array(repeating: nil, count: 64),
        sideToMove: PieceColor = .white,
        castling: CastlingRights = [],
        enPassant: Square? = nil,
        halfmoveClock: Int = 0,
        fullmoveNumber: Int = 1
    ) {
        precondition(board.count == 64, "Position board must have exactly 64 squares")
        self.board = board
        self.sideToMove = sideToMove
        self.castling = castling
        self.enPassant = enPassant
        self.halfmoveClock = halfmoveClock
        self.fullmoveNumber = fullmoveNumber
    }

    public init(fen: String) throws {
        let trimmed = fen.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard parts.count == 6 else {
            throw FENError.invalid("Expected 6 space-separated fields, found \(parts.count)")
        }

        // 1. Piece placement
        let rankStrings = parts[0].split(separator: "/", omittingEmptySubsequences: false)
        guard rankStrings.count == 8 else {
            throw FENError.invalid("Expected 8 ranks separated by '/', found \(rankStrings.count)")
        }

        var board = [Piece?](repeating: nil, count: 64)
        var whiteKingCount = 0
        var blackKingCount = 0

        for (rankIdxFromTop, rankStr) in rankStrings.enumerated() {
            let rank = 7 - rankIdxFromTop
            var file = 0
            for ch in rankStr {
                if let digit = ch.wholeNumberValue, ch.isASCII {
                    guard digit >= 1 && digit <= 8 else {
                        throw FENError.invalid("Invalid empty-square digit '\(ch)' in rank \(rank + 1)")
                    }
                    file += digit
                } else if let piece = Piece(fenChar: ch) {
                    guard file < 8 else {
                        throw FENError.invalid("Too many squares in rank \(rank + 1)")
                    }
                    if piece.kind == .pawn && (rank == 0 || rank == 7) {
                        throw FENError.invalid("Pawn cannot be placed on rank \(rank + 1)")
                    }
                    if piece.kind == .king {
                        if piece.color == .white { whiteKingCount += 1 } else { blackKingCount += 1 }
                    }
                    board[(rank << 3) | file] = piece
                    file += 1
                } else {
                    throw FENError.invalid("Unexpected character '\(ch)' in board placement")
                }
            }
            guard file == 8 else {
                throw FENError.invalid("Rank \(rank + 1) has \(file) squares instead of 8")
            }
        }

        guard whiteKingCount <= 1 && blackKingCount <= 1 else {
            throw FENError.invalid("Each side may have at most one king")
        }

        // 2. Side to move
        let sideToMove: PieceColor
        switch parts[1] {
        case "w": sideToMove = .white
        case "b": sideToMove = .black
        default:
            throw FENError.invalid("Invalid side to move '\(parts[1])' (expected 'w' or 'b')")
        }

        // 3. Castling rights
        var castling: CastlingRights = []
        let castlingStr = parts[2]
        if castlingStr != "-" {
            guard !castlingStr.isEmpty else {
                throw FENError.invalid("Empty castling field")
            }
            var seen = Set<Character>()
            for ch in castlingStr {
                guard !seen.contains(ch) else {
                    throw FENError.invalid("Duplicate castling right '\(ch)'")
                }
                seen.insert(ch)
                switch ch {
                case "K": castling.insert(.whiteKingside)
                case "Q": castling.insert(.whiteQueenside)
                case "k": castling.insert(.blackKingside)
                case "q": castling.insert(.blackQueenside)
                default:
                    throw FENError.invalid("Invalid castling character '\(ch)'")
                }
            }
        }

        // 4. En passant target square
        let enPassant: Square?
        let epStr = String(parts[3])
        if epStr == "-" {
            enPassant = nil
        } else {
            guard let sq = Square(epStr) else {
                throw FENError.invalid("Invalid en passant square '\(epStr)'")
            }
            if sideToMove == .white {
                guard sq.rank == 5 else {
                    throw FENError.invalid("En passant square '\(epStr)' must be on rank 6 when White is to move")
                }
            } else {
                guard sq.rank == 2 else {
                    throw FENError.invalid("En passant square '\(epStr)' must be on rank 3 when Black is to move")
                }
            }
            enPassant = sq
        }

        // 5. Halfmove clock
        guard let halfmove = Int(parts[4]), halfmove >= 0 else {
            throw FENError.invalid("Invalid halfmove clock '\(parts[4])'")
        }

        // 6. Fullmove number
        guard let fullmove = Int(parts[5]), fullmove >= 1 else {
            throw FENError.invalid("Invalid fullmove number '\(parts[5])'")
        }

        self.board = board
        self.sideToMove = sideToMove
        self.castling = castling
        self.enPassant = enPassant
        self.halfmoveClock = halfmove
        self.fullmoveNumber = fullmove
    }

    /// Serializes this position into a standard 6-field FEN string.
    public var fen: String {
        var result = boardFEN
        result.append(" ")
        result.append(sideToMove == .white ? "w" : "b")
        result.append(" ")
        result.append(castling.fenString)
        result.append(" ")
        result.append(enPassant?.name ?? "-")
        result.append(" ")
        result.append(String(halfmoveClock))
        result.append(" ")
        result.append(String(fullmoveNumber))
        return result
    }

    internal var boardFEN: String {
        var result = ""
        result.reserveCapacity(64)
        for rank in stride(from: 7, through: 0, by: -1) {
            var emptyCount = 0
            for file in 0..<8 {
                if let piece = board[(rank << 3) | file] {
                    if emptyCount > 0 {
                        result.append(String(emptyCount))
                        emptyCount = 0
                    }
                    result.append(piece.fenChar)
                } else {
                    emptyCount += 1
                }
            }
            if emptyCount > 0 {
                result.append(String(emptyCount))
            }
            if rank > 0 {
                result.append("/")
            }
        }
        return result
    }

    public subscript(_ sq: Square) -> Piece? {
        get { board[sq.index] }
        set { board[sq.index] = newValue }
    }

    /// All legal moves in this position.
    public func legalMoves() -> [Move] {
        BitboardPosition(from: self).legalMoves()
    }

    /// All legal moves originating from `from`.
    public func legalMoves(from: Square) -> [Move] {
        guard let piece = board[from.index], piece.color == sideToMove else {
            return []
        }
        return legalMoves().filter { $0.from == from }
    }

    /// Returns true if `move` is legal in this position.
    public func isLegal(_ move: Move) -> Bool {
        guard let piece = board[move.from.index], piece.color == sideToMove else {
            return false
        }
        return legalMoves().contains(move)
    }

    /// Returns full metadata for `move` if legal, or `nil` if illegal.
    public func details(for move: Move) -> MoveDetails? {
        guard isLegal(move), let piece = board[move.from.index] else {
            return nil
        }

        let isEnPassant = (piece.kind == .pawn && enPassant == move.to && board[move.to.index] == nil)
        let captured: Piece?
        let capturedSquare: Square?
        if isEnPassant {
            let capIdx = piece.color == .white ? (move.to.index - 8) : (move.to.index + 8)
            let capSq = Square(index: capIdx)
            captured = board[capIdx]
            capturedSquare = capSq
        } else if let target = board[move.to.index] {
            captured = target
            capturedSquare = move.to
        } else {
            captured = nil
            capturedSquare = nil
        }

        let isCastling = (piece.kind == .king && abs(move.to.file - move.from.file) == 2)
        let rookFrom: Square?
        let rookTo: Square?
        if isCastling {
            if piece.color == .white {
                if move.to.index == 6 {
                    rookFrom = Square(index: 7) // h1
                    rookTo = Square(index: 5)   // f1
                } else {
                    rookFrom = Square(index: 0) // a1
                    rookTo = Square(index: 3)   // d1
                }
            } else {
                if move.to.index == 62 {
                    rookFrom = Square(index: 63) // h8
                    rookTo = Square(index: 61)   // f8
                } else {
                    rookFrom = Square(index: 56) // a8
                    rookTo = Square(index: 59)   // d8
                }
            }
        } else {
            rookFrom = nil
            rookTo = nil
        }

        let next = applying(move)
        let givesCheck = next.isInCheck
        let isCheckmate = givesCheck && next.legalMoves().isEmpty

        return MoveDetails(
            move: move,
            piece: piece,
            captured: captured,
            capturedSquare: capturedSquare,
            isEnPassant: isEnPassant,
            isCastling: isCastling,
            rookFrom: rookFrom,
            rookTo: rookTo,
            promotion: move.promotion,
            givesCheck: givesCheck,
            isCheckmate: isCheckmate
        )
    }

    /// Returns the position resulting from applying `move`. Precondition: `move` is legal.
    public func applying(_ move: Move) -> Position {
        guard let piece = board[move.from.index] else {
            preconditionFailure("applying(_:) called with empty origin square \(move.from)")
        }

        var nextBoard = board
        let isEnPassant = (piece.kind == .pawn && enPassant == move.to && board[move.to.index] == nil)
        let isCapture = (board[move.to.index] != nil) || isEnPassant

        // Clear origin
        nextBoard[move.from.index] = nil

        // En passant capture removal
        if isEnPassant {
            let capIdx = piece.color == .white ? (move.to.index - 8) : (move.to.index + 8)
            nextBoard[capIdx] = nil
        }

        // Place moved (or promoted) piece
        if let promo = move.promotion {
            nextBoard[move.to.index] = Piece(promo, piece.color)
        } else {
            nextBoard[move.to.index] = piece
        }

        // Castling rook movement
        if piece.kind == .king && abs(move.to.file - move.from.file) == 2 {
            if move.from.index == 4 && move.to.index == 6 {
                nextBoard[5] = nextBoard[7]
                nextBoard[7] = nil
            } else if move.from.index == 4 && move.to.index == 2 {
                nextBoard[3] = nextBoard[0]
                nextBoard[0] = nil
            } else if move.from.index == 60 && move.to.index == 62 {
                nextBoard[61] = nextBoard[63]
                nextBoard[63] = nil
            } else if move.from.index == 60 && move.to.index == 58 {
                nextBoard[59] = nextBoard[56]
                nextBoard[56] = nil
            }
        }

        // Update castling rights
        let nextCastlingRaw = castling.rawValue
            & AttackTables.castlingMask[move.from.index]
            & AttackTables.castlingMask[move.to.index]

        // Update en passant square (set on double pawn push)
        let nextEP: Square?
        if piece.kind == .pawn && abs(move.to.index - move.from.index) == 16 {
            nextEP = Square(index: (move.from.index + move.to.index) / 2)
        } else {
            nextEP = nil
        }

        // Update clocks
        let nextHalfmove = (piece.kind == .pawn || isCapture) ? 0 : (halfmoveClock + 1)
        let nextFullmove = (sideToMove == .black) ? (fullmoveNumber + 1) : fullmoveNumber

        return Position(
            board: nextBoard,
            sideToMove: sideToMove.opposite,
            castling: CastlingRights(rawValue: nextCastlingRaw),
            enPassant: nextEP,
            halfmoveClock: nextHalfmove,
            fullmoveNumber: nextFullmove
        )
    }

    /// Returns the square of the king of `color`, or `nil` if absent.
    public func kingSquare(of color: PieceColor) -> Square? {
        for i in 0..<64 {
            if let piece = board[i], piece.kind == .king && piece.color == color {
                return Square(index: i)
            }
        }
        return nil
    }

    /// Returns true if `sq` is attacked by any piece of color `by`.
    public func isSquareAttacked(_ sq: Square, by attacker: PieceColor) -> Bool {
        BitboardPosition(from: self).isSquareAttacked(sq.index, byWhite: attacker == .white)
    }

    /// True if the side to move is currently in check.
    public var isInCheck: Bool {
        guard let kingSq = kingSquare(of: sideToMove) else { return false }
        return isSquareAttacked(kingSq, by: sideToMove.opposite)
    }

    /// True if the side to move is in checkmate.
    public var isCheckmate: Bool {
        isInCheck && legalMoves().isEmpty
    }

    /// True if the side to move is in stalemate (not in check and no legal moves).
    public var isStalemate: Bool {
        !isInCheck && legalMoves().isEmpty
    }

    /// True for dead positions where neither side can possibly checkmate:
    /// K vs K, K+B vs K, K+N vs K, or K+B(s) vs K+B(s) with all bishops on the same square color.
    public var hasInsufficientMaterial: Bool {
        var knights = 0
        var lightBishops = 0
        var darkBishops = 0

        for i in 0..<64 {
            guard let piece = board[i] else { continue }
            switch piece.kind {
            case .pawn, .rook, .queen:
                return false
            case .king:
                continue
            case .knight:
                knights += 1
            case .bishop:
                if Square(index: i).isLight {
                    lightBishops += 1
                } else {
                    darkBishops += 1
                }
            }
        }

        let totalBishops = lightBishops + darkBishops
        let totalMinors = knights + totalBishops

        // K vs K, K+N vs K, K+B vs K
        if totalMinors <= 1 {
            return true
        }
        // Only kings and bishops remain, and every bishop is on the same square color
        if knights == 0 && (lightBishops == 0 || darkBishops == 0) {
            return true
        }
        return false
    }

    /// Returns true if `color` lacks sufficient material to possibly deliver checkmate (used for timeout rule).
    public func hasInsufficientMaterial(for color: PieceColor) -> Bool {
        var knights = 0
        var lightBishops = 0
        var darkBishops = 0

        for i in 0..<64 {
            guard let piece = board[i], piece.color == color else { continue }
            switch piece.kind {
            case .pawn, .rook, .queen:
                return false
            case .king:
                continue
            case .knight:
                knights += 1
            case .bishop:
                if Square(index: i).isLight {
                    lightBishops += 1
                } else {
                    darkBishops += 1
                }
            }
        }

        // Bare king
        if knights == 0 && lightBishops == 0 && darkBishops == 0 {
            return true
        }
        // Single knight only
        if knights == 1 && lightBishops == 0 && darkBishops == 0 {
            return true
        }
        // Only bishops all of the same square color
        if knights == 0 && (lightBishops == 0 || darkBishops == 0) {
            return true
        }
        return false
    }

    /// Counts legal move-tree leaf nodes to `depth` plies (perft(0) == 1).
    public func perft(_ depth: Int) -> Int {
        BitboardPosition(from: self).perft(depth)
    }

    /// Position key for threefold/fivefold repetition detection:
    /// board layout, side to move, effective castling rights, and effective en passant square
    /// (only included if a legal en passant capture actually exists).
    public var repetitionKey: String {
        let bb = BitboardPosition(from: self)
        let epPart = (enPassant != nil && bb.hasLegalEnPassantCapture()) ? enPassant!.name : "-"
        let sidePart = sideToMove == .white ? "w" : "b"
        return "\(boardFEN) \(sidePart) \(castling.fenString) \(epPart)"
    }

    /// Material balance in pawn units: White material minus Black material.
    public func materialBalance() -> Int {
        var balance = 0
        for piece in board {
            guard let p = piece else { continue }
            if p.color == .white {
                balance += p.kind.value
            } else {
                balance -= p.kind.value
            }
        }
        return balance
    }
}
