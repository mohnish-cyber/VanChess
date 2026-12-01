import Foundation

extension Position {
    /// Generates Standard Algebraic Notation (SAN) for a legal move in this position,
    /// including minimal disambiguation, promotion (`=Q`), castling (`O-O`, `O-O-O`),
    /// and check/checkmate suffixes (`+`, `#`).
    public func san(for move: Move) -> String {
        guard let piece = board[move.from.index] else {
            return move.uci
        }

        var result = ""

        if piece.kind == .king && abs(move.to.file - move.from.file) == 2 {
            result = move.to.file == 6 ? "O-O" : "O-O-O"
        } else if piece.kind == .pawn {
            let isCapture = (move.from.file != move.to.file)
            if isCapture {
                let fileChar = UnicodeScalar(Int(UInt8(ascii: "a")) + move.from.file)!
                result.append(Character(fileChar))
                result.append("x")
            }
            result.append(move.to.name)
            if let promo = move.promotion {
                result.append("=")
                result.append(promo.sanLetter)
            }
        } else {
            result.append(piece.kind.sanLetter)

            // Disambiguation among other legal moves of the same piece kind to the same destination
            let ambiguous = legalMoves().filter { other in
                other.from != move.from
                    && other.to == move.to
                    && board[other.from.index]?.kind == piece.kind
            }
            if !ambiguous.isEmpty {
                let sameFile = ambiguous.contains { $0.from.file == move.from.file }
                let sameRank = ambiguous.contains { $0.from.rank == move.from.rank }
                if !sameFile {
                    let f = UnicodeScalar(Int(UInt8(ascii: "a")) + move.from.file)!
                    result.append(Character(f))
                } else if !sameRank {
                    let r = UnicodeScalar(Int(UInt8(ascii: "1")) + move.from.rank)!
                    result.append(Character(r))
                } else {
                    result.append(move.from.name)
                }
            }

            if board[move.to.index] != nil {
                result.append("x")
            }
            result.append(move.to.name)
        }

        let next = applying(move)
        if next.isInCheck {
            result.append(next.legalMoves().isEmpty ? "#" : "+")
        }

        return result
    }

    /// Tolerant SAN parser supporting standard SAN as well as annotations (`+`, `#`, `!`, `?`),
    /// digit castling (`0-0`, `0-0-0`), optional `=` on promotions (`e8Q`, `e8=q`), and `e.p.`.
    public func move(fromSAN san: String) -> Move? {
        var s = san.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        // Strip trailing annotations, check/mate markers, and optional "e.p."
        while true {
            let trimmed = s.trimmingCharacters(in: .whitespaces)
            if trimmed != s {
                s = trimmed
                continue
            }
            if let last = s.last, last == "+" || last == "#" || last == "!" || last == "?" {
                s.removeLast()
                continue
            }
            if s.lowercased().hasSuffix("e.p.") {
                s.removeLast(4)
                continue
            }
            break
        }

        guard !s.isEmpty else { return nil }

        let legal = legalMoves()

        // Castling (O-O, O-O-O, 0-0, 0-0-0, case-insensitive)
        let upper = s.uppercased()
        if upper == "O-O" || upper == "0-0" {
            return legal.first { m in
                board[m.from.index]?.kind == .king && m.to.file - m.from.file == 2
            }
        }
        if upper == "O-O-O" || upper == "0-0-0" {
            return legal.first { m in
                board[m.from.index]?.kind == .king && m.from.file - m.to.file == 2
            }
        }

        // Parse optional promotion at the end (e.g. "=Q", "=q", "Q", "q" after rank digit)
        var promotion: PieceKind? = nil
        func parsePromoChar(_ ch: Character) -> PieceKind? {
            switch ch.uppercased() {
            case "Q": return .queen
            case "R": return .rook
            case "B": return .bishop
            case "N": return .knight
            default: return nil
            }
        }

        var chars = Array(s)
        if chars.count >= 2, let p = parsePromoChar(chars[chars.count - 1]) {
            if chars[chars.count - 2] == "=" {
                promotion = p
                chars.removeLast(2)
            } else if chars[chars.count - 2] == "1" || chars[chars.count - 2] == "8" {
                promotion = p
                chars.removeLast(1)
            }
        }

        guard chars.count >= 2 else { return nil }

        // Parse leading piece letter (uppercase K, Q, R, B, N, or optional P)
        let pieceKind: PieceKind
        switch chars[0] {
        case "K": pieceKind = .king; chars.removeFirst()
        case "Q": pieceKind = .queen; chars.removeFirst()
        case "R": pieceKind = .rook; chars.removeFirst()
        case "B": pieceKind = .bishop; chars.removeFirst()
        case "N": pieceKind = .knight; chars.removeFirst()
        case "P": pieceKind = .pawn; chars.removeFirst()
        default: pieceKind = .pawn
        }

        guard chars.count >= 2 else { return nil }

        // Destination square is the last 2 characters
        let toStr = String(chars[(chars.count - 2)...(chars.count - 1)])
        guard let toSquare = Square(toStr) else { return nil }
        chars.removeLast(2)

        // Middle characters: optional disambiguation and/or capture/dash markers
        var explicitCapture = false
        var disambig: [Character] = []
        for ch in chars {
            if ch == "x" || ch == "X" || ch == ":" {
                explicitCapture = true
            } else if ch == "-" {
                continue
            } else {
                disambig.append(ch)
            }
        }

        var fromFile: Int? = nil
        var fromRank: Int? = nil
        if disambig.count == 1 {
            let ch = disambig[0]
            if let ascii = ch.asciiValue, ascii >= UInt8(ascii: "a"), ascii <= UInt8(ascii: "h") {
                fromFile = Int(ascii - UInt8(ascii: "a"))
            } else if let ascii = ch.asciiValue, ascii >= UInt8(ascii: "1"), ascii <= UInt8(ascii: "8") {
                fromRank = Int(ascii - UInt8(ascii: "1"))
            } else {
                return nil
            }
        } else if disambig.count == 2 {
            guard let sq = Square(String(disambig)) else { return nil }
            fromFile = sq.file
            fromRank = sq.rank
        } else if disambig.count > 2 {
            return nil
        }

        let matches = legal.filter { m in
            guard m.to == toSquare,
                  m.promotion == promotion,
                  let moving = board[m.from.index],
                  moving.kind == pieceKind else {
                return false
            }
            // Do not let non-castling king SAN match castling moves
            if pieceKind == .king && abs(m.to.file - m.from.file) == 2 {
                return false
            }
            if let ff = fromFile, m.from.file != ff { return false }
            if let fr = fromRank, m.from.rank != fr { return false }

            let isCapture = (board[m.to.index] != nil)
                || (pieceKind == .pawn && enPassant == m.to && m.from.file != m.to.file)

            if explicitCapture && !isCapture { return false }
            if pieceKind == .pawn && fromFile == nil && !explicitCapture && m.from.file != m.to.file {
                return false
            }
            return true
        }

        return matches.count == 1 ? matches[0] : nil
    }
}
