import Foundation

extension ChessGame {
    private static let sevenTagRosterOrder = ["Event", "Site", "Date", "Round", "White", "Black", "Result"]

    /// Exports this game to standard PGN format (Seven Tag Roster, SetUp/FEN when non-standard start,
    /// custom tags, wrapped movetext at <= 80 characters, and result terminator).
    public func pgn() -> String {
        var lines: [String] = []

        let resultString = outcome?.result.rawValue ?? tags["Result"] ?? GameResult.ongoing.rawValue
        let strDefaults: [String: String] = [
            "Event": "?",
            "Site": "?",
            "Date": "????.??.??",
            "Round": "?",
            "White": "?",
            "Black": "?",
            "Result": resultString
        ]

        // 1. Seven Tag Roster
        for key in Self.sevenTagRosterOrder {
            let value: String
            if key == "Result" {
                value = resultString
            } else {
                value = tags[key] ?? strDefaults[key] ?? "?"
            }
            lines.append("[\(key) \"\(Self.escapePGNTagValue(value))\"]")
        }

        // 2. Non-standard start position tags
        let isCustomStart = (startPosition != .start)
        if isCustomStart {
            lines.append("[SetUp \"1\"]")
            lines.append("[FEN \"\(Self.escapePGNTagValue(startPosition.fen))\"]")
        }

        // 3. Additional custom tags (sorted for determinism)
        let reserved = Set(Self.sevenTagRosterOrder).union(isCustomStart ? ["SetUp", "FEN"] : [])
        for key in tags.keys.sorted() where !reserved.contains(key) {
            if let value = tags[key] {
                lines.append("[\(key) \"\(Self.escapePGNTagValue(value))\"]")
            }
        }

        // Blank separator line
        lines.append("")

        // 4. Movetext tokens
        var tokens: [String] = []
        for (idx, played) in moves.enumerated() {
            let posBefore = positions[idx]
            if posBefore.sideToMove == .white {
                tokens.append("\(posBefore.fullmoveNumber).")
                tokens.append(played.san)
            } else {
                if idx == 0 {
                    tokens.append("\(posBefore.fullmoveNumber)...")
                }
                tokens.append(played.san)
            }
        }
        tokens.append(resultString)

        // Wrap movetext at <= 80 characters
        var currentLine = ""
        for token in tokens {
            if currentLine.isEmpty {
                currentLine = token
            } else if currentLine.count + 1 + token.count <= 80 {
                currentLine.append(" ")
                currentLine.append(token)
            } else {
                lines.append(currentLine)
                currentLine = token
            }
        }
        if !currentLine.isEmpty {
            lines.append(currentLine)
        }

        return lines.joined(separator: "\n")
    }

    private static func escapePGNTagValue(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    // MARK: - Multi-game PGN Import

    private enum PGNToken {
        case tag(String, String)
        case move(String)
        case result(GameResult)
    }

    /// Parses one or more games from PGN text.
    /// Skips `{...}` comments, `;` end-of-line comments, `%` escape lines, NAGs (`$n`),
    /// nested variations `(...)`, move numbers, and handles `SetUp`/`FEN` tags.
    public static func parsePGN(_ text: String) throws -> [ChessGame] {
        let tokens = try tokenizePGN(text)
        guard !tokens.isEmpty else { return [] }

        var games: [ChessGame] = []
        var currentTags: [String: String] = [:]
        var currentMoves: [String] = []
        var currentResult: GameResult? = nil
        var hasContent = false

        func flushGame() throws {
            guard hasContent else { return }
            let game = try buildGame(tags: currentTags, moveTokens: currentMoves, explicitResult: currentResult)
            games.append(game)
            currentTags = [:]
            currentMoves = []
            currentResult = nil
            hasContent = false
        }

        for token in tokens {
            switch token {
            case .tag(let key, let value):
                if !currentMoves.isEmpty || currentResult != nil {
                    try flushGame()
                }
                currentTags[key] = value
                hasContent = true
            case .move(let san):
                if currentResult != nil {
                    try flushGame()
                }
                currentMoves.append(san)
                hasContent = true
            case .result(let res):
                currentResult = res
                hasContent = true
                try flushGame()
            }
        }

        try flushGame()
        return games
    }

    private static func buildGame(
        tags: [String: String],
        moveTokens: [String],
        explicitResult: GameResult?
    ) throws -> ChessGame {
        let startPos: Position
        if let fenStr = tags["FEN"] {
            do {
                startPos = try Position(fen: fenStr)
            } catch {
                throw ChessGameError.invalidPGN("Invalid FEN tag '\(fenStr)': \(error)")
            }
        } else {
            startPos = .start
        }

        var game = ChessGame(startPosition: startPos)
        game.tags = tags

        for (index, san) in moveTokens.enumerated() {
            do {
                try game.makeSAN(san)
            } catch {
                throw ChessGameError.invalidPGN("Failed to play move #\(index + 1) '\(san)': \(error)")
            }
        }

        if game.outcome == nil {
            let finalResult = explicitResult ?? tags["Result"].flatMap { GameResult(rawValue: $0) }
            if let res = finalResult, res != .ongoing {
                let termination = tags["Termination"]?.lowercased() ?? ""
                let reason: GameEndReason
                if res == .draw {
                    if termination.contains("insufficient") {
                        reason = .insufficientMaterial
                    } else if termination.contains("repetition") {
                        reason = .threefoldRepetition
                    } else if termination.contains("fifty") || termination.contains("50") {
                        reason = .fiftyMoveRule
                    } else if termination.contains("stalemate") {
                        reason = .stalemate
                    } else {
                        reason = .agreement
                    }
                } else {
                    if termination.contains("time") {
                        reason = .timeout
                    } else if termination.contains("abandon") {
                        reason = .abandoned
                    } else {
                        reason = .resignation
                    }
                }
                game.outcome = GameOutcome(result: res, reason: reason)
            }
        }

        return game
    }

    private static func tokenizePGN(_ raw: String) throws -> [PGNToken] {
        var text = raw
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }

        let chars = Array(text)
        let n = chars.count
        var i = 0
        var atLineStart = true
        var variationDepth = 0
        var tokens: [PGNToken] = []

        while i < n {
            let ch = chars[i]

            // Whitespace
            if ch == " " || ch == "\t" || ch == "\r" || ch == "\n" {
                if ch == "\n" { atLineStart = true }
                i += 1
                continue
            }

            // Escape line (% at column 0)
            if ch == "%" && atLineStart && variationDepth == 0 {
                while i < n && chars[i] != "\n" { i += 1 }
                atLineStart = true
                continue
            }

            atLineStart = false

            // Brace comment { ... }
            if ch == "{" {
                i += 1
                while i < n && chars[i] != "}" {
                    if chars[i] == "\n" { atLineStart = true }
                    i += 1
                }
                if i < n { i += 1 } // consume '}'
                continue
            }

            // Semicolon comment ; ... to EOL
            if ch == ";" {
                while i < n && chars[i] != "\n" { i += 1 }
                continue
            }

            // Variation start / end
            if ch == "(" {
                variationDepth += 1
                i += 1
                continue
            }
            if ch == ")" {
                guard variationDepth > 0 else {
                    throw ChessGameError.invalidPGN("Unexpected closing parenthesis ')'")
                }
                variationDepth -= 1
                i += 1
                continue
            }

            // Inside a variation, skip everything else (respecting string quotes if any)
            if variationDepth > 0 {
                if ch == "\"" {
                    i += 1
                    while i < n && chars[i] != "\"" {
                        if chars[i] == "\\" && i + 1 < n { i += 2 } else { i += 1 }
                    }
                    if i < n { i += 1 }
                } else {
                    i += 1
                }
                continue
            }

            // Tag pair [Key "Value"]
            if ch == "[" {
                i += 1
                while i < n && (chars[i] == " " || chars[i] == "\t") { i += 1 }
                let keyStart = i
                while i < n && chars[i] != " " && chars[i] != "\t" && chars[i] != "\"" && chars[i] != "]" && chars[i] != "\n" {
                    i += 1
                }
                let key = String(chars[keyStart..<i])
                guard !key.isEmpty else {
                    throw ChessGameError.invalidPGN("Empty tag key in PGN header")
                }

                while i < n && (chars[i] == " " || chars[i] == "\t") { i += 1 }
                guard i < n && chars[i] == "\"" else {
                    throw ChessGameError.invalidPGN("Expected '\"' for value of tag '\(key)'")
                }
                i += 1 // consume opening quote

                var value = ""
                while i < n && chars[i] != "\"" {
                    if chars[i] == "\\" && i + 1 < n {
                        value.append(chars[i + 1])
                        i += 2
                    } else {
                        value.append(chars[i])
                        i += 1
                    }
                }
                guard i < n && chars[i] == "\"" else {
                    throw ChessGameError.invalidPGN("Unterminated string value for tag '\(key)'")
                }
                i += 1 // consume closing quote

                while i < n && (chars[i] == " " || chars[i] == "\t") { i += 1 }
                guard i < n && chars[i] == "]" else {
                    throw ChessGameError.invalidPGN("Expected ']' closing tag '\(key)'")
                }
                i += 1 // consume ']'

                tokens.append(.tag(key, value))
                continue
            }

            // Numeric Annotation Glyph ($1, $10, ...)
            if ch == "$" {
                i += 1
                while i < n && chars[i].isASCII && chars[i].isNumber { i += 1 }
                continue
            }

            // General movetext token (move number, SAN, or game termination marker)
            let start = i
            while i < n {
                let c = chars[i]
                if c == " " || c == "\t" || c == "\r" || c == "\n"
                    || c == "(" || c == ")" || c == "{" || c == "}"
                    || c == ";" || c == "[" || c == "]" || c == "$" {
                    break
                }
                i += 1
            }
            let rawToken = String(chars[start..<i])
            if rawToken.isEmpty {
                i += 1
                continue
            }

            // Check result terminators
            if let result = GameResult(rawValue: rawToken) {
                tokens.append(.result(result))
                continue
            }

            // Strip move number prefix (e.g. "1.", "1...", "12.Nf3", "1...e5", "...")
            if let san = extractSANFromMovetextToken(rawToken) {
                if let result = GameResult(rawValue: san) {
                    tokens.append(.result(result))
                } else {
                    tokens.append(.move(san))
                }
            }
        }

        if variationDepth != 0 {
            throw ChessGameError.invalidPGN("Unterminated variation '(' in PGN")
        }

        return tokens
    }

    /// Strips leading move numbers and dots from a PGN movetext token.
    /// Returns `nil` if the token is purely a move number / ellipsis (e.g. `"1."`, `"12..."`, `"..."`).
    private static func extractSANFromMovetextToken(_ token: String) -> String? {
        var idx = token.startIndex

        // Leading digits (e.g. "1", "12")
        var sawDigits = false
        while idx < token.endIndex, token[idx].isASCII && token[idx].isNumber {
            sawDigits = true
            idx = token.index(after: idx)
        }

        // Followed by one or more dots (e.g. ".", "...")
        var sawDots = false
        while idx < token.endIndex, token[idx] == "." {
            sawDots = true
            idx = token.index(after: idx)
        }

        if sawDigits && !sawDots {
            // Note: tokens like "0-0" or "0-0-0" start with a digit '0' and have no dots!
            // Keep the full token intact.
            return token
        }

        let remainder = String(token[idx...])
        return remainder.isEmpty ? nil : remainder
    }
}
