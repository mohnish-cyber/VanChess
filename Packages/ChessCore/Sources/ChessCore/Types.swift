import Foundation

/// Side / player color in chess.
public enum PieceColor: String, Codable, CaseIterable, Hashable, Sendable {
    case white
    case black

    /// The opposing color.
    public var opposite: PieceColor {
        self == .white ? .black : .white
    }
}

/// Kind of chess piece.
public enum PieceKind: String, Codable, CaseIterable, Hashable, Sendable {
    case pawn
    case knight
    case bishop
    case rook
    case queen
    case king

    /// Standard material value in pawn units (1, 3, 3, 5, 9, 0).
    public var value: Int {
        switch self {
        case .pawn: return 1
        case .knight: return 3
        case .bishop: return 3
        case .rook: return 5
        case .queen: return 9
        case .king: return 0
        }
    }

    /// Standard Algebraic Notation piece letter ("", "N", "B", "R", "Q", "K").
    public var sanLetter: String {
        switch self {
        case .pawn: return ""
        case .knight: return "N"
        case .bishop: return "B"
        case .rook: return "R"
        case .queen: return "Q"
        case .king: return "K"
        }
    }

    /// Valid promotion piece kinds.
    public static let promotionKinds: [PieceKind] = [.queen, .rook, .bishop, .knight]
}

/// A chess piece with kind and color.
public struct Piece: Hashable, Codable, Sendable {
    public let kind: PieceKind
    public let color: PieceColor

    public init(_ kind: PieceKind, _ color: PieceColor) {
        self.kind = kind
        self.color = color
    }

    public init?(fenChar: Character) {
        switch fenChar {
        case "P": self.init(.pawn, .white)
        case "N": self.init(.knight, .white)
        case "B": self.init(.bishop, .white)
        case "R": self.init(.rook, .white)
        case "Q": self.init(.queen, .white)
        case "K": self.init(.king, .white)
        case "p": self.init(.pawn, .black)
        case "n": self.init(.knight, .black)
        case "b": self.init(.bishop, .black)
        case "r": self.init(.rook, .black)
        case "q": self.init(.queen, .black)
        case "k": self.init(.king, .black)
        default: return nil
        }
    }

    public var fenChar: Character {
        switch (color, kind) {
        case (.white, .pawn): return "P"
        case (.white, .knight): return "N"
        case (.white, .bishop): return "B"
        case (.white, .rook): return "R"
        case (.white, .queen): return "Q"
        case (.white, .king): return "K"
        case (.black, .pawn): return "p"
        case (.black, .knight): return "n"
        case (.black, .bishop): return "b"
        case (.black, .rook): return "r"
        case (.black, .queen): return "q"
        case (.black, .king): return "k"
        }
    }

    /// Unicode chess symbol (for move lists / captured piece rows).
    public var unicodeSymbol: String {
        switch (color, kind) {
        case (.white, .king): return "♔"
        case (.white, .queen): return "♕"
        case (.white, .rook): return "♖"
        case (.white, .bishop): return "♗"
        case (.white, .knight): return "♘"
        case (.white, .pawn): return "♙"
        case (.black, .king): return "♚"
        case (.black, .queen): return "♛"
        case (.black, .rook): return "♜"
        case (.black, .bishop): return "♝"
        case (.black, .knight): return "♞"
        case (.black, .pawn): return "♟"
        }
    }
}

/// A square on the 8×8 chessboard.
/// Indexed 0...63 where a1 = 0, b1 = 1, ..., h1 = 7, a2 = 8, ..., h8 = 63.
public struct Square: Hashable, Codable, Comparable, CustomStringConvertible, Sendable {
    public let index: Int

    public init(index: Int) {
        precondition(index >= 0 && index < 64, "Square index must be in 0...63, got \(index)")
        self.index = index
    }

    public init(file: Int, rank: Int) {
        precondition(file >= 0 && file < 8 && rank >= 0 && rank < 8, "Square file/rank must be in 0...7")
        self.index = (rank << 3) | file
    }

    public init?(_ name: String) {
        let bytes = Array(name.utf8)
        guard bytes.count == 2 else { return nil }
        let f = Int(bytes[0]) - Int(UInt8(ascii: "a"))
        let r = Int(bytes[1]) - Int(UInt8(ascii: "1"))
        guard f >= 0 && f < 8 && r >= 0 && r < 8 else { return nil }
        self.index = (r << 3) | f
    }

    /// File index 0...7 corresponding to a...h.
    public var file: Int { index & 7 }

    /// Rank index 0...7 corresponding to 1...8.
    public var rank: Int { index >> 3 }

    /// Algebraic square name such as "e4".
    public var name: String {
        let f = UnicodeScalar(Int(UInt8(ascii: "a")) + file)!
        let r = UnicodeScalar(Int(UInt8(ascii: "1")) + rank)!
        return "\(f)\(r)"
    }

    public var description: String { name }

    /// True for light squares (b1, h1, a8, etc.), false for dark squares (a1, h8, etc.).
    public var isLight: Bool {
        ((file + rank) & 1) == 1
    }

    /// All 64 squares ordered a1...h8.
    public static let all: [Square] = (0..<64).map { Square(index: $0) }

    public static func < (lhs: Square, rhs: Square) -> Bool {
        lhs.index < rhs.index
    }
}

/// A chess move represented by origin square, destination square, and optional promotion piece kind.
public struct Move: Hashable, Codable, CustomStringConvertible, Sendable {
    public let from: Square
    public let to: Square
    public let promotion: PieceKind?

    public init(from: Square, to: Square, promotion: PieceKind? = nil) {
        self.from = from
        self.to = to
        self.promotion = promotion
    }

    public init?(uci: String) {
        let chars = Array(uci)
        guard chars.count == 4 || chars.count == 5 else { return nil }
        guard let fromSq = Square(String(chars[0...1])),
              let toSq = Square(String(chars[2...3])) else {
            return nil
        }
        let promo: PieceKind?
        if chars.count == 5 {
            switch chars[4].lowercased() {
            case "q": promo = .queen
            case "r": promo = .rook
            case "b": promo = .bishop
            case "n": promo = .knight
            default: return nil
            }
        } else {
            promo = nil
        }
        self.init(from: fromSq, to: toSq, promotion: promo)
    }

    /// UCI coordinate notation, e.g. "e2e4" or "e7e8q".
    public var uci: String {
        var result = from.name + to.name
        if let promo = promotion {
            switch promo {
            case .queen: result.append("q")
            case .rook: result.append("r")
            case .bishop: result.append("b")
            case .knight: result.append("n")
            case .pawn, .king: break
            }
        }
        return result
    }

    public var description: String { uci }
}

/// Castling availability bitmask.
public struct CastlingRights: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue & 0x0F
    }

    public static let whiteKingside  = CastlingRights(rawValue: 1 << 0)
    public static let whiteQueenside = CastlingRights(rawValue: 1 << 1)
    public static let blackKingside  = CastlingRights(rawValue: 1 << 2)
    public static let blackQueenside = CastlingRights(rawValue: 1 << 3)
    public static let all: CastlingRights = [.whiteKingside, .whiteQueenside, .blackKingside, .blackQueenside]

    /// FEN representation ("KQkq", "Kq", "-", etc.).
    public var fenString: String {
        var s = ""
        if contains(.whiteKingside) { s.append("K") }
        if contains(.whiteQueenside) { s.append("Q") }
        if contains(.blackKingside) { s.append("k") }
        if contains(.blackQueenside) { s.append("q") }
        return s.isEmpty ? "-" : s
    }
}

/// Rich metadata for a legal chess move, used for UI animations, sound effects, and SAN/PGN.
public struct MoveDetails: Hashable, Codable, Sendable {
    public let move: Move
    public let piece: Piece
    public let captured: Piece?
    public let capturedSquare: Square?
    public let isEnPassant: Bool
    public let isCastling: Bool
    public let rookFrom: Square?
    public let rookTo: Square?
    public let promotion: PieceKind?
    public let givesCheck: Bool
    public let isCheckmate: Bool

    public init(
        move: Move,
        piece: Piece,
        captured: Piece?,
        capturedSquare: Square?,
        isEnPassant: Bool,
        isCastling: Bool,
        rookFrom: Square?,
        rookTo: Square?,
        promotion: PieceKind?,
        givesCheck: Bool,
        isCheckmate: Bool
    ) {
        self.move = move
        self.piece = piece
        self.captured = captured
        self.capturedSquare = capturedSquare
        self.isEnPassant = isEnPassant
        self.isCastling = isCastling
        self.rookFrom = rookFrom
        self.rookTo = rookTo
        self.promotion = promotion
        self.givesCheck = givesCheck
        self.isCheckmate = isCheckmate
    }
}

/// Error thrown when parsing an invalid FEN string.
public enum FENError: Error, Equatable, LocalizedError, Sendable {
    case invalid(String)

    public var errorDescription: String? {
        switch self {
        case .invalid(let message):
            return "Invalid FEN: \(message)"
        }
    }
}
