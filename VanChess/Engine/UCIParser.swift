import Foundation
import ChessCore

/// A single principal-variation line produced by Stockfish during search or analysis.
struct EngineLine: Hashable, Sendable {
    let multipv: Int
    let depth: Int
    let score: EngineScore
    let pv: [Move]
}

/// Aggregated result of a Stockfish search (`bestMove`, `analyse`, or `evaluate`).
struct EngineSearchResult: Hashable, Sendable {
    let bestMove: Move?
    let ponder: Move?
    let score: EngineScore?
    let lines: [EngineLine]
    let depth: Int
}

/// Pure, stateless parser for Stockfish UCI output lines and FEN perspective conversion.
enum UCIParser {
    /// Parsed representation of a single UCI `info` line containing a score.
    struct ParsedInfoLine: Hashable, Sendable {
        let multipv: Int
        let depth: Int
        let score: EngineScore
        let isBound: Bool
        let pv: [Move]

        var engineLine: EngineLine {
            EngineLine(multipv: multipv, depth: depth, score: score, pv: pv)
        }
    }

    /// Parsed representation of a UCI `bestmove` line.
    struct ParsedBestMove: Hashable, Sendable {
        let bestMove: Move?
        let ponder: Move?
    }

    /// Extracts the side-to-move color from a FEN string. Defaults to `.white` if malformed.
    static func sideToMove(fromFEN fen: String) -> PieceColor {
        let parts = fen.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard parts.count >= 2 else { return .white }
        return parts[1] == "b" ? .black : .white
    }

    /// Converts a UCI score reported from `sideToMove`'s perspective into White's perspective.
    static func whitePerspectiveScore(centipawns: Int?, mateIn: Int?, sideToMove: PieceColor) -> EngineScore {
        let sign = sideToMove == .white ? 1 : -1
        if let mate = mateIn {
            return EngineScore(centipawns: nil, mateIn: mate * sign)
        }
        if let cp = centipawns {
            return EngineScore(centipawns: cp * sign, mateIn: nil)
        }
        return EngineScore(centipawns: 0, mateIn: nil)
    }

    /// Parses a UCI `info` line into a `ParsedInfoLine` with score converted to White's perspective.
    /// Returns `nil` for non-info lines, `info string ...`, or `currmove`-only iteration updates.
    static func parseInfoLine(_ line: String, sideToMove: PieceColor) -> ParsedInfoLine? {
        let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard tokens.count >= 4, tokens[0] == "info" else { return nil }
        if tokens[1] == "string" { return nil }

        var depth: Int?
        var multipv = 1
        var cpScore: Int?
        var mateScore: Int?
        var isBound = false
        var pvMoves: [Move] = []

        var i = 1
        while i < tokens.count {
            let token = tokens[i]
            switch token {
            case "depth":
                if i + 1 < tokens.count, let val = Int(tokens[i + 1]) {
                    depth = val
                    i += 2
                } else {
                    i += 1
                }
            case "multipv":
                if i + 1 < tokens.count, let val = Int(tokens[i + 1]), val >= 1 {
                    multipv = val
                    i += 2
                } else {
                    i += 1
                }
            case "score":
                if i + 2 < tokens.count {
                    let kind = tokens[i + 1]
                    if kind == "cp", let val = Int(tokens[i + 2]) {
                        cpScore = val
                        mateScore = nil
                        i += 3
                    } else if kind == "mate", let val = Int(tokens[i + 2]) {
                        mateScore = val
                        cpScore = nil
                        i += 3
                    } else {
                        i += 1
                    }
                    if i < tokens.count && (tokens[i] == "upperbound" || tokens[i] == "lowerbound") {
                        isBound = true
                        i += 1
                    }
                } else {
                    i += 1
                }
            case "pv":
                var j = i + 1
                while j < tokens.count {
                    if let move = Move(uci: String(tokens[j])) {
                        pvMoves.append(move)
                        j += 1
                    } else {
                        break
                    }
                }
                i = j
            default:
                i += 1
            }
        }

        guard let parsedDepth = depth else { return nil }
        guard cpScore != nil || mateScore != nil else { return nil }

        let score = whitePerspectiveScore(
            centipawns: cpScore,
            mateIn: mateScore,
            sideToMove: sideToMove
        )
        return ParsedInfoLine(
            multipv: multipv,
            depth: parsedDepth,
            score: score,
            isBound: isBound,
            pv: pvMoves
        )
    }

    /// Parses a UCI `bestmove <move> [ponder <move>]` line.
    /// Returns `nil` if `line` is not a `bestmove` line.
    /// For terminal positions (`bestmove (none)` or `bestmove 0000`), returns a `ParsedBestMove` with `bestMove == nil`.
    static func parseBestMoveLine(_ line: String) -> ParsedBestMove? {
        let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard tokens.count >= 2, tokens[0] == "bestmove" else { return nil }

        let rawBest = String(tokens[1])
        let bestMove: Move? = (rawBest == "(none)" || rawBest == "0000") ? nil : Move(uci: rawBest)

        var ponderMove: Move?
        if tokens.count >= 4, tokens[2] == "ponder" {
            let rawPonder = String(tokens[3])
            if rawPonder != "(none)" && rawPonder != "0000" {
                ponderMove = Move(uci: rawPonder)
            }
        }

        return ParsedBestMove(bestMove: bestMove, ponder: ponderMove)
    }

    /// Accumulates `info` lines across a single search and produces the best multi-PV summary.
    struct SearchAccumulator: Sendable {
        let sideToMove: PieceColor
        private var bestByMultiPV: [Int: ParsedInfoLine] = [:]
        private(set) var maxDepth: Int = 0

        init(sideToMove: PieceColor) {
            self.sideToMove = sideToMove
        }

        mutating func ingest(line: String) {
            guard let info = UCIParser.parseInfoLine(line, sideToMove: sideToMove) else { return }
            if info.depth > maxDepth {
                maxDepth = info.depth
            }

            if let existing = bestByMultiPV[info.multipv] {
                if info.depth > existing.depth {
                    // Higher depth replaces older depth unless the new line is an empty-PV bound
                    // when we already have an exact line with a PV at a close depth.
                    if !info.isBound || existing.isBound || !info.pv.isEmpty {
                        bestByMultiPV[info.multipv] = info
                    }
                } else if info.depth == existing.depth {
                    // At the same depth, exact scores always replace bound scores;
                    // otherwise prefer the newer update.
                    if !info.isBound || existing.isBound {
                        bestByMultiPV[info.multipv] = info
                    }
                }
            } else {
                bestByMultiPV[info.multipv] = info
            }
        }

        func buildResult(bestMove: ParsedBestMove) -> EngineSearchResult {
            let sortedLines = bestByMultiPV.keys.sorted().compactMap { bestByMultiPV[$0]?.engineLine }
            let primaryScore = sortedLines.first?.score
            let depth = sortedLines.map(\.depth).max() ?? maxDepth
            return EngineSearchResult(
                bestMove: bestMove.bestMove,
                ponder: bestMove.ponder,
                score: primaryScore,
                lines: sortedLines,
                depth: depth
            )
        }
    }
}
