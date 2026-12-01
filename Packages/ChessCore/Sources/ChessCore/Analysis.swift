import Foundation

/// Classification of move quality based on centipawn loss against the engine's best move.
public enum MoveQuality: String, Codable, CaseIterable, Hashable, Sendable {
    case best
    case excellent
    case good
    case inaccuracy
    case mistake
    case blunder

    /// Classifies centipawn loss:
    /// <= 10 best, <= 30 excellent, <= 60 good, <= 120 inaccuracy, <= 250 mistake, else blunder.
    public static func classify(centipawnLoss: Int) -> MoveQuality {
        let loss = max(0, centipawnLoss)
        if loss <= 10 { return .best }
        if loss <= 30 { return .excellent }
        if loss <= 60 { return .good }
        if loss <= 120 { return .inaccuracy }
        if loss <= 250 { return .mistake }
        return .blunder
    }

    /// Annotation symbol for move lists ("", "!", "", "?!", "?", "??").
    public var symbol: String {
        switch self {
        case .best: return ""
        case .excellent: return "!"
        case .good: return ""
        case .inaccuracy: return "?!"
        case .mistake: return "?"
        case .blunder: return "??"
        }
    }
}

/// Engine evaluation score from White's perspective.
public struct EngineScore: Codable, Hashable, Sendable {
    public var centipawns: Int?
    public var mateIn: Int?

    public init(centipawns: Int? = nil, mateIn: Int? = nil) {
        self.centipawns = centipawns
        self.mateIn = mateIn
    }

    /// Score normalized to centipawns, clamping forced mates near ±10000 while preserving mate distance ordering.
    public var normalizedCentipawns: Int {
        if let mate = mateIn {
            if mate > 0 {
                return max(9000, 10000 - mate)
            } else if mate < 0 {
                return min(-9000, -10000 - mate)
            } else {
                return 0
            }
        }
        let cp = centipawns ?? 0
        return max(-10000, min(10000, cp))
    }

    /// Estimated White win probability in [0, 1] via the logistic curve `1 / (1 + 10^(-cp / 400))`.
    public var whiteWinProbability: Double {
        let cp = Double(normalizedCentipawns)
        return 1.0 / (1.0 + pow(10.0, -cp / 400.0))
    }
}

/// ECO opening classification entry.
public struct OpeningInfo: Codable, Hashable, Sendable {
    public let eco: String
    public let name: String
    public let moves: [String]

    public init(eco: String, name: String, moves: [String]) {
        self.eco = eco
        self.name = name
        self.moves = moves
    }
}

/// Prefix-tree opening book parsed from Lichess chess-openings TSV (`eco\tname\tpgn`).
public final class OpeningBook {
    private final class TrieNode {
        var children: [String: TrieNode] = [:]
        var opening: OpeningInfo?
    }

    private let root = TrieNode()
    public private(set) var count: Int = 0

    /// Initializes the opening book from Lichess TSV content (`eco\tname\tpgn` header line optional).
    public init(tsv: String) {
        let lines = tsv.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
        for (idx, rawLine) in lines.enumerated() {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }

            let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard cols.count >= 3 else { continue }

            let eco = String(cols[0]).trimmingCharacters(in: .whitespaces)
            let name = String(cols[1]).trimmingCharacters(in: .whitespaces)
            let pgn = String(cols[2]).trimmingCharacters(in: .whitespaces)

            // Skip header row
            if idx == 0 && eco.lowercased() == "eco" && pgn.lowercased() == "pgn" {
                continue
            }

            let moves = Self.parsePGNMoves(pgn)
            guard !moves.isEmpty else { continue }

            let info = OpeningInfo(eco: eco, name: name, moves: moves)
            insert(info)
            count += 1
        }
    }

    /// Identifies the opening matching the longest prefix of `sanMoves`.
    public func identify(sanMoves: [String]) -> OpeningInfo? {
        var node = root
        var bestMatch: OpeningInfo? = nil
        for san in sanMoves {
            let key = Self.normalizeSAN(san)
            guard let next = node.children[key] else { break }
            node = next
            if let info = node.opening {
                bestMatch = info
            }
        }
        return bestMatch
    }

    private func insert(_ info: OpeningInfo) {
        var node = root
        for san in info.moves {
            let key = Self.normalizeSAN(san)
            if let existing = node.children[key] {
                node = existing
            } else {
                let child = TrieNode()
                node.children[key] = child
                node = child
            }
        }
        node.opening = info
    }

    private static func parsePGNMoves(_ pgn: String) -> [String] {
        var moves: [String] = []
        for rawToken in pgn.split(whereSeparator: { $0 == " " || $0 == "\t" }) {
            let token = String(rawToken)
            // Skip pure move numbers like "1.", "2...", etc.
            var idx = token.startIndex
            var sawDigits = false
            while idx < token.endIndex, token[idx].isASCII && token[idx].isNumber {
                sawDigits = true
                idx = token.index(after: idx)
            }
            var sawDots = false
            while idx < token.endIndex, token[idx] == "." {
                sawDots = true
                idx = token.index(after: idx)
            }
            let san: String
            if sawDigits && !sawDots {
                san = token
            } else {
                san = String(token[idx...])
            }
            if san.isEmpty || san == "*" || san == "1-0" || san == "0-1" || san == "1/2-1/2" {
                continue
            }
            moves.append(san)
        }
        return moves
    }

    private static func normalizeSAN(_ san: String) -> String {
        var s = san.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = s.last, last == "+" || last == "#" || last == "!" || last == "?" {
            s.removeLast()
        }
        if s == "0-0" || s == "o-o" { return "O-O" }
        if s == "0-0-0" || s == "o-o-o" { return "O-O-O" }
        return s
    }
}
