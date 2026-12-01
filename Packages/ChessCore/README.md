# ChessCore

Pure Swift chess rules engine, notation suite, clock, opening book, and analysis primitives for **Van Chess**.

- **Swift Package**: `swift-tools-version: 5.9`, Swift 5 language mode
- **Platforms**: iOS 16+, macOS 13+, Linux (Foundation only, zero third-party dependencies)
- **Board Indexing**: `Square.index` in `0...63` with `a1 = 0`, `b1 = 1`, …, `h1 = 7`, `a2 = 8`, …, `h8 = 63` (`file` 0–7 = a–h, `rank` 0–7 = 1–8)

## Public API Overview

### Core Types (`Types.swift`)
- `PieceColor` (`.white`, `.black`, `.opposite`)
- `PieceKind` (`.pawn`, `.knight`, `.bishop`, `.rook`, `.queen`, `.king`; `.value`, `.sanLetter`)
- `Piece` (`init(_:_:)`, `init?(fenChar:)`, `fenChar`, `unicodeSymbol`)
- `Square` (`index`, `file`, `rank`, `name`, `isLight`, `all`, `Comparable`)
- `Move` (`from`, `to`, `promotion`, `init?(uci:)`, `uci`)
- `CastlingRights` (`OptionSet`: `.whiteKingside`, `.whiteQueenside`, `.blackKingside`, `.blackQueenside`, `.all`)
- `MoveDetails` (piece, capture/en passant metadata, castling rook coordinates, promotion, check/checkmate flags)
- `FENError` (`.invalid(String)`)

### Position & Rules Engine (`Position.swift`, `BitboardEngine.swift`, `SAN.swift`)
- `Position`:
  - `startFEN`, `start`, `init(fen:) throws`, `fen`, `subscript(_:)`
  - `legalMoves()`, `legalMoves(from:)`, `isLegal(_:)`, `details(for:)`, `applying(_:)`
  - `isInCheck`, `kingSquare(of:)`, `isSquareAttacked(_:by:)`, `isCheckmate`, `isStalemate`
  - `hasInsufficientMaterial` (dead positions: K v K, K+B v K, K+N v K, same-color bishop endgames)
  - `hasInsufficientMaterial(for:)` (per-side insufficient mating material for timeout adjudication)
  - `san(for:)` (full file/rank/square disambiguation, `+`/`#`, `O-O`, `e8=Q`)
  - `move(fromSAN:)` (tolerant SAN parsing: `0-0`, `e8Q`, `+`, `#`, `!`, `?`, `e.p.`)
  - `perft(_:)` (precomputed-table bitboard move generator)
  - `repetitionKey` (effective en passant square included only when a legal en passant capture exists)
  - `materialBalance()` (White minus Black in pawn units)

### Game State & PGN (`ChessGame.swift`, `PGN.swift`)
- `GameResult`, `GameEndReason`, `GameOutcome`, `PlayedMove`, `ChessGameError`
- `ChessGame`:
  - `init(startPosition:)`, `init(fen:) throws`
  - `make(_:)`, `makeSAN(_:)`, `undo()`, `redo()`
  - Automatic FIDE endings: checkmate (takes precedence over 75-move & 5-fold), stalemate, insufficient material, fivefold repetition, seventy-five-move rule
  - Claimable draws: `canClaimThreefoldRepetition`, `canClaimFiftyMoveRule`, `claimDraw()`
  - Manual endings: `resign(_:)`, `agreeDraw()`, `flagFall(_:)`
  - `capturedByWhite`, `capturedByBlack`
  - `pgn()` (Seven Tag Roster, `SetUp`/`FEN` for non-standard start, custom tags, 80-char wrapped movetext)
  - `ChessGame.parsePGN(_:)` (multi-game parser skipping `{...}` / `;` comments, NAGs `$n`, nested `(...)` variations, and handling `SetUp`/`FEN` tags)

### Clocks (`Clock.swift`)
- `TimeControl`: presets (`bullet1`, `bullet2`, `blitz3`, `blitz5`, `rapid10`, `rapid15`, `classical30`, `classical60`, `unlimited`) and custom Fischer increment controls
- `ChessClock`: monotonic clock with injected timestamps (`start`, `press`, `pause`, `resume`, `remaining`, `setRemaining`, `flagged`)

### Analysis & Openings (`Analysis.swift`)
- `MoveQuality`: `.best` (<=10), `.excellent` (<=30), `.good` (<=60), `.inaccuracy` (<=120), `.mistake` (<=250), `.blunder` (>250) with annotation symbols
- `EngineScore`: White-perspective centipawns/mate score with `normalizedCentipawns` and logistic `whiteWinProbability`
- `OpeningInfo` & `OpeningBook`: Trie-backed Lichess ECO TSV (`eco\tname\tpgn`) parser with longest-prefix `identify(sanMoves:)`

## Building & Testing

```bash
cd Packages/ChessCore
swift build
swift test
CHESSCORE_DEEP_PERFT=1 swift test -c release
```
