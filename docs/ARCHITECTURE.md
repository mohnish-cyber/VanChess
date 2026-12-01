# Van Chess — Architecture Contract

This document is the **binding interface contract** between modules. Every module owner
must implement exactly the public API described here (additions are fine, renames are not).

## Global constraints (ALL Swift code)

* Native iPadOS app, **deployment target iOS 16.0**, arm64 device, Swift **5 language mode**
  (`SWIFT_VERSION = 5.0`; SPM `swift-tools-version:5.9`). Built with Xcode 16 on GitHub Actions `macos-15`.
* **Do not use iOS 17+ APIs**: no `@Observable`/Observation, no `onChange(of:) { old, new in }`
  two-parameter form (use the single-parameter `onChange(of:perform:)`), no `.containerRelativeFrame`,
  no `#Preview` macro (use `PreviewProvider` or omit previews), no SwiftData, no `TipKit`,
  no `.scrollTargetBehavior`, no `ContentUnavailableView`, no `sensoryFeedback`, no `symbolEffect`.
  If you must use newer API, guard with `if #available(iOS 17, *)`.
* Use `ObservableObject` + `@Published`, `@StateObject`, `@EnvironmentObject`, `NavigationStack`
  (iOS 16 OK), `async/await` (OK).
* No third‑party Swift packages except the local packages in `Packages/`.
* No TODO placeholders for required functionality. No fake/mock features presented as real.
* Linux toolchain for compile‑checking pure Swift packages:
  `export PATH=$HOME/tools/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH` then `swift build` / `swift test`.
  (SwiftUI/SceneKit/UIKit code cannot be compiled on Linux; it is compiled on macOS CI — write it very carefully
  with exact, real Apple API names.)

## Repository layout (root: `/home/antigravity/VanChess`)

| Path | Owner | Notes |
|---|---|---|
| `Packages/ChessCore/` | ChessCore worker | Pure Swift rules engine, FEN/SAN/PGN, perft, clocks, openings book, analysis classification. Linux-testable. |
| `Packages/VanChessOnline/` | Backend worker | Pure Swift Supabase client (Auth REST, PostgREST, Edge Functions, Realtime websocket). Linux-compilable (`FoundationNetworking`). |
| `backend/supabase/` | Backend worker | `config.toml`, `migrations/*.sql`, `functions/game-action/` (TS, server-side validation), tests, deploy scripts. |
| `ThirdParty/Stockfish/` | Stockfish worker | Vendored official Stockfish source (pinned tag) + `Copying.txt`. |
| `VanChess/Engine/` | Stockfish worker | C++ bridge (`StockfishBridge.h/.cpp`), `VanChess-Bridging-Header.h`, `StockfishEngine.swift`, `EngineDifficulty.swift`. |
| `scripts/build_stockfish_ios.sh` | Stockfish worker | Builds `build/stockfish/libstockfish.a` for iphoneos arm64 (and optionally iphonesimulator arm64/x86_64 to `build/stockfish-sim/`). |
| `VanChess/Rendering3D/`, `VanChess/Themes/` | 3D worker | SceneKit board, procedural Staunton pieces, PBR materials, camera, 10 themes. |
| `VanChess/Resources/` | Content worker | `Data/*.json|tsv`, `Textures/*`, `Sounds/*`, `Assets.xcassets` (AppIcon, splash, colors). |
| `VanChess/App`, `Views`, `Game`, `Services`, `Rendering2D`, `Shared` (except `Shared/BoardContract.swift`), `project.yml`, `VanChessTests`, `VanChessUITests`, `.github/workflows/`, `scripts/package_ipa.sh`, `scripts/validate_ipa.sh` | App worker | SwiftUI app, game state management, persistence, audio, haptics, settings, navigation, 2D board, CI. |
| `VanChess/Shared/BoardContract.swift` | Orchestrator | Shared board view-model contract between UI, 2D and 3D renderers. Do not modify without coordination. |

Project generation: **XcodeGen** (`project.yml`) on CI (`brew install xcodegen`). App target `VanChess`
(bundle id `com.vanchess.game`, version `1.0.0`, build `1`, `TARGETED_DEVICE_FAMILY = 2`, iPad only,
all four orientations, `UIRequiresFullScreen = NO`), depends on local packages `ChessCore` and `VanChessOnline`,
links `build/stockfish/libstockfish.a` + `libc++`, bridging header `VanChess/Engine/VanChess-Bridging-Header.h`.

---

## ChessCore public API (module `ChessCore`)

Board indexing: `Square.index` 0...63, **a1 = 0, b1 = 1, … h1 = 7, a2 = 8, … h8 = 63**. `file` 0...7 (a...h), `rank` 0...7 (1...8).

```swift
public enum PieceColor: String, Codable, CaseIterable, Hashable { case white, black
    public var opposite: PieceColor }
public enum PieceKind: String, Codable, CaseIterable, Hashable { case pawn, knight, bishop, rook, queen, king
    public var value: Int            // 1,3,3,5,9,0
    public var sanLetter: String      // "", "N","B","R","Q","K"
}
public struct Piece: Hashable, Codable { public let kind: PieceKind; public let color: PieceColor
    public init(_ kind: PieceKind, _ color: PieceColor)
    public init?(fenChar: Character); public var fenChar: Character   // "P","n",…
    public var unicodeSymbol: String }                                 // ♔… (for move list / captured row only)
public struct Square: Hashable, Codable, Comparable, CustomStringConvertible {
    public let index: Int
    public init(index: Int); public init(file: Int, rank: Int); public init?(_ name: String)  // "e4"
    public var file: Int; public var rank: Int; public var name: String; public var isLight: Bool
    public static let all: [Square] }
public struct Move: Hashable, Codable, CustomStringConvertible {
    public let from: Square; public let to: Square; public let promotion: PieceKind?
    public init(from: Square, to: Square, promotion: PieceKind? = nil)
    public init?(uci: String); public var uci: String }                // "e7e8q"
public struct CastlingRights: OptionSet, Hashable, Codable { whiteKingside, whiteQueenside, blackKingside, blackQueenside; static all }
public struct MoveDetails: Hashable, Codable {
    public let move: Move; public let piece: Piece
    public let captured: Piece?; public let capturedSquare: Square?    // differs from `to` for en passant
    public let isEnPassant: Bool; public let isCastling: Bool
    public let rookFrom: Square?; public let rookTo: Square?           // set when castling
    public let promotion: PieceKind?; public let givesCheck: Bool; public let isCheckmate: Bool }
public enum FENError: Error { case invalid(String) }
public struct Position: Hashable, Codable {
    public static let startFEN: String; public static var start: Position
    public var board: [Piece?]   // 64
    public var sideToMove: PieceColor; public var castling: CastlingRights
    public var enPassant: Square?; public var halfmoveClock: Int; public var fullmoveNumber: Int
    public init(fen: String) throws; public var fen: String
    public subscript(_ sq: Square) -> Piece? { get set }
    public func legalMoves() -> [Move]
    public func legalMoves(from: Square) -> [Move]
    public func isLegal(_ move: Move) -> Bool
    public func details(for move: Move) -> MoveDetails?               // nil if illegal
    public func applying(_ move: Move) -> Position                    // precondition: legal
    public var isInCheck: Bool; public func kingSquare(of: PieceColor) -> Square?
    public func isSquareAttacked(_ sq: Square, by: PieceColor) -> Bool
    public var isCheckmate: Bool; public var isStalemate: Bool
    public var hasInsufficientMaterial: Bool                          // dead position (K v K, K+minor v K, KB v KB same colour bishops…)
    public func hasInsufficientMaterial(for color: PieceColor) -> Bool // colour cannot possibly mate (for timeout rule)
    public func san(for move: Move) -> String                         // with +/#, O-O, e8=Q
    public func move(fromSAN san: String) -> Move?                     // tolerant (+,#,!,?, 0-0, e8Q)
    public func perft(_ depth: Int) -> Int
    public var repetitionKey: String                                   // board/side/castling/effective-ep
    public func materialBalance() -> Int }                             // white minus black, pawn units
public enum GameResult: String, Codable { case whiteWins = "1-0", blackWins = "0-1", draw = "1/2-1/2", ongoing = "*" }
public enum GameEndReason: String, Codable { case checkmate, stalemate, insufficientMaterial,
    threefoldRepetition, fivefoldRepetition, fiftyMoveRule, seventyFiveMoveRule, agreement,
    resignation, timeout, timeoutVsInsufficientMaterial, abandoned
    public var displayText: String }
public struct GameOutcome: Codable, Hashable { public let result: GameResult; public let reason: GameEndReason
    public var winner: PieceColor? }
public struct PlayedMove: Codable, Hashable { public let move: Move; public let san: String
    public let details: MoveDetails; public let fenBefore: String; public let fenAfter: String
    public var timestamp: Date }
public enum ChessGameError: Error { case illegalMove, gameOver, invalidSAN(String), invalidPGN(String) }
public struct ChessGame: Codable {
    public init(startPosition: Position = .start)
    public init(fen: String) throws
    public var startPosition: Position
    public private(set) var moves: [PlayedMove]
    public private(set) var redoStack: [PlayedMove]
    public var position: Position                       // current
    public var positions: [Position]                    // start + after each move
    public var outcome: GameOutcome?
    public var tags: [String: String]                   // PGN tags
    @discardableResult public mutating func make(_ move: Move) throws -> PlayedMove   // applies automatic endings
    @discardableResult public mutating func makeSAN(_ san: String) throws -> PlayedMove
    @discardableResult public mutating func undo() -> PlayedMove?   // pushes to redoStack, clears outcome if not resign/agree/timeout-only… (clears outcome)
    @discardableResult public mutating func redo() -> PlayedMove?
    public var canClaimThreefoldRepetition: Bool; public var canClaimFiftyMoveRule: Bool
    @discardableResult public mutating func claimDraw() -> Bool
    public mutating func resign(_ color: PieceColor)
    public mutating func agreeDraw()
    public mutating func flagFall(_ color: PieceColor)  // timeout, or draw if opponent has insufficient material
    public var capturedByWhite: [Piece]; public var capturedByBlack: [Piece]
    public func pgn() -> String
    public static func parsePGN(_ text: String) throws -> [ChessGame]   // multi-game, comments/NAGs/variations skipped
}
public struct TimeControl: Codable, Hashable, Identifiable {
    public var initialSeconds: Int     // 0 = unlimited
    public var incrementSeconds: Int
    public var id: String; public var isUnlimited: Bool
    public var displayName: String     // "3+2", "Unlimited"
    public var category: String        // Bullet/Blitz/Rapid/Classical/Unlimited/Custom
    public static let bullet1, bullet2, blitz3, blitz5, rapid10, rapid15, classical30, classical60, unlimited: TimeControl
    public static let presets: [TimeControl] }
public struct ChessClock: Codable {          // monotonic, time injected for testability
    public init(timeControl: TimeControl)
    public var timeControl: TimeControl
    public private(set) var activeColor: PieceColor?; public private(set) var isPaused: Bool
    public func remaining(_ color: PieceColor, now: TimeInterval) -> TimeInterval
    public mutating func start(_ color: PieceColor, now: TimeInterval)
    public mutating func press(now: TimeInterval)   // ends active colour's turn: adds increment, switches
    public mutating func pause(now: TimeInterval); public mutating func resume(now: TimeInterval)
    public mutating func setRemaining(white: TimeInterval, black: TimeInterval) // used by online sync
    public func flagged(now: TimeInterval) -> PieceColor? }
public enum MoveQuality: String, Codable { case best, excellent, good, inaccuracy, mistake, blunder
    public static func classify(centipawnLoss: Int) -> MoveQuality   // ≤10 best, ≤30 excellent, ≤60 good, ≤120 inaccuracy, ≤250 mistake, else blunder
    public var symbol: String }  // "", "!", "", "?!", "?", "??"
public struct EngineScore: Codable, Hashable { public var centipawns: Int?; public var mateIn: Int?  // from WHITE's perspective
    public var normalizedCentipawns: Int; public var whiteWinProbability: Double }
public struct OpeningInfo: Codable, Hashable { public let eco: String; public let name: String; public let moves: [String] }  // SAN
public final class OpeningBook {
    public init(tsv: String)   // lichess chess-openings format: "eco\tname\tpgn" header line, pgn like "1. e4 e5 2. Nf3"
    public func identify(sanMoves: [String]) -> OpeningInfo?      // longest matching prefix
    public var count: Int }
```

## Shared board contract — `VanChess/Shared/BoardContract.swift` (already written)

Read the file. Both `Rendering2D/Board2DView` and `Rendering3D/Board3DView` take a `BoardViewModel`
(ObservableObject) and render `position`, highlights, and react to `events` / `cameraCommands`.
The game layer (App worker) owns the model, feeds it, and receives taps via `onSquareTapped` / `onMoveAttempt`.

## Stockfish API (`VanChess/Engine/StockfishEngine.swift`)

```swift
struct EngineDifficulty: Identifiable, Codable, Hashable { let level: Int; let name: String
    let skillLevel: Int; let limitStrength: Bool; let elo: Int?; let depth: Int?; let moveTimeMs: Int
    static let all: [EngineDifficulty]   // 10 levels: Absolute Beginner … Maximum Engine Strength
    static func level(_ n: Int) -> EngineDifficulty }
struct EngineLine: Hashable { let multipv: Int; let depth: Int; let score: EngineScore; let pv: [Move] }
struct EngineSearchResult { let bestMove: Move?; let ponder: Move?; let score: EngineScore?; let lines: [EngineLine]; let depth: Int }
actor StockfishEngine {
    static let shared: StockfishEngine
    func start() async throws                    // idempotent; uci/isready handshake
    func newGame() async
    func bestMove(fen: String, difficulty: EngineDifficulty, thinkTimeMs: Int?) async throws -> EngineSearchResult
    func analyse(fen: String, depth: Int, multiPV: Int) async throws -> EngineSearchResult   // full strength
    func evaluate(fen: String, depth: Int) async throws -> EngineScore
    func stop() async
    var isRunning: Bool { get }
}
```
Scores returned by `StockfishEngine` are converted to **White's perspective**.

## Online API (`VanChessOnline`)

See `Packages/VanChessOnline/README.md` (written by backend worker). Configuration read from
`VanChess/Resources/SupabaseConfig.plist` keys `SUPABASE_URL`, `SUPABASE_ANON_KEY` (generated at CI from
repository secrets; empty → online features show a clear "Online service not configured" state, never fake data).

## Resources (`VanChess/Resources/`)

* `Data/eco.tsv` — lichess chess-openings (CC0) concatenated a–e.tsv with header `eco\tname\tpgn`.
* `Data/featured_openings.json` — the 14 explorer openings (see Content worker README).
* `Data/puzzles.json` — validated puzzles.
* `Data/lessons.json` — tutorials/lessons.
* `Textures/*.jpg` — procedural PBR textures (wood, marble, stone, …), `_hi` 1024px and `_lo` 512px variants.
* `Sounds/*.wav|caf` — move, capture, castle, check, promote, gameStart, gameEnd, lowTime, illegal, notify, click; `Music/ambient.m4a|wav`.
* `Assets.xcassets` — `AppIcon` (single 1024 universal), `SplashLogo`, `AccentColor`.


## Themes API — `VanChess/Themes/BoardTheme.swift` (3D worker owns)

```swift
import SwiftUI
struct BoardTheme: Identifiable, Hashable {
    let id: String              // "classic_wood","royal_marble","gold_black","midnight_obsidian","crystal_glass",
                                // "medieval_stone","modern_minimalist","emerald_royal","silver_metallic","tournament"
    let name: String            // "Classic Wooden Chess", "Royal White Marble", …
    let subtitle: String        // one-line atmosphere description
    let lightSquare: Color      // 2D board colours
    let darkSquare: Color
    let whitePiece2D: Color     // 2D piece fill colours
    let blackPiece2D: Color
    let highlight: Color        // last-move highlight tint
    let accent: Color           // UI accent for this theme
    let background: [Color]     // gradient stops used behind the board (2D & UI)
    // plus whatever 3D material/lighting descriptors the 3D worker needs (internal to Rendering3D)
    static let all: [BoardTheme]
    static func theme(id: String) -> BoardTheme   // falls back to classic_wood
}
```

The 2D board draws pieces as **vector Staunton silhouettes** (SwiftUI `Path`s, App worker,
`Rendering2D/PieceShapes.swift`) — not emoji and not unicode glyph text.

`Rendering3D` public surface used by the App worker:

```swift
struct Board3DView: UIViewRepresentable { init(model: BoardViewModel) }      // full interactive board
struct ThemePreview3DView: UIViewRepresentable { init(themeID: String, quality: GraphicsQuality) } // small auto-rotating preview, non-interactive
```


## Stockfish library linking (Stockfish worker produces, App worker links)

* `scripts/build_stockfish_ios.sh` produces **`build/stockfish/iphoneos/libstockfish.a`** (arm64, `-miphoneos-version-min=16.0`,
  **ARMv8 NEON without dotprod** so that A12/iPad 8th gen is supported) and **`build/stockfish/iphonesimulator/libstockfish.a`**
  (arm64 + x86_64 simulator). The archive contains Stockfish (minus `main.cpp`) **plus the bridge**
  `ThirdParty/StockfishBridge/StockfishBridge.cpp`, with the NNUE networks embedded (INCBIN).
* App target settings: `LIBRARY_SEARCH_PATHS = $(SRCROOT)/build/stockfish/$(PLATFORM_NAME)`, `OTHER_LDFLAGS = -lstockfish -lc++`,
  `SWIFT_OBJC_BRIDGING_HEADER = VanChess/Engine/VanChess-Bridging-Header.h` (which `#include "StockfishBridge.h"`; plain C API).
* The CI workflow must run `scripts/build_stockfish_ios.sh` before `xcodebuild`.

## Data schemas (Content worker writes, ChessCore tests + App worker read)

`Data/puzzles.json` (Lichess puzzle semantics: `fen` is the position BEFORE the opponent's setup move;
`moves[0]` is the opponent's setup move (auto-played), then the solver's move, reply, … all UCI):
```json
{ "source": "Lichess puzzle database", "license": "CC0-1.0",
  "puzzles": [ { "id": "00sHx", "fen": "…", "moves": ["e8d7","a2e6","d7d8","f7f8"], "rating": 1760,
                 "themes": ["mateIn2","middlegame"], "category": "mateIn2",
                 "explanation": "Human-readable explanation of the idea and solution in SAN." } ] }
```
`category` ∈ `mateIn1, mateIn2, mateIn3, fork, pin, skewer, discoveredAttack, endgame, opening, beginner`.

`Data/featured_openings.json`:
```json
{ "openings": [ { "id": "italian", "name": "Italian Game", "eco": "C50", "family": "Open Game (1.e4 e5)",
    "description": "…", "ideas": ["…"], "moves": ["e4","e5","Nf3","Nc6","Bc4"],
    "explanations": ["one string per move in `moves`"],
    "variations": [ { "name": "Giuoco Piano", "moves": ["e4","e5","Nf3","Nc6","Bc4","Bc5","c3"] } ] } ] }
```
`Data/lessons.json`:
```json
{ "lessons": [ { "id": "pawn", "title": "The Pawn", "category": "Piece Movement|Rules|Opening Principles|Tactics|Endgames",
    "summary": "…", "steps": [ { "text": "…", "fen": "…", "highlights": ["e4","e5"],
        "task": { "prompt": "Move the pawn two squares", "solution": ["e2e4"] } } ] } ] }
```
(`task` may be `null` for explanation-only steps; `solution` is a list of acceptable UCI moves for that single step.)

`docs/test-vectors/perft.json` — shared perft vectors used by BOTH ChessCore (Swift) tests and the backend
TypeScript rules tests, so offline and online validation use the same verified rules.


## VanChessOnline public API (Backend worker implements exactly; App worker consumes)

```swift
import VanChessOnline
public struct OnlineConfig: Hashable { public let url: URL; public let anonKey: String
    public init(url: URL, anonKey: String)
    public static func load(from bundle: Bundle) -> OnlineConfig? }   // reads SupabaseConfig.plist; nil if missing/empty
public struct OnlineProfile: Codable, Identifiable, Hashable {
    public let id: UUID; public var username: String; public var rating: Int
    public var gamesPlayed: Int; public var wins: Int; public var losses: Int; public var draws: Int
    public var isGuest: Bool; public var lastSeen: Date?; public var isOnline: Bool }   // isOnline: lastSeen within 60 s
public enum OnlineGameStatus: String, Codable { case waiting, active, finished, aborted }
public struct OnlineGame: Codable, Identifiable, Hashable {
    public let id: UUID; public var roomCode: String?; public var isPrivate: Bool; public var status: OnlineGameStatus
    public var whiteID: UUID?; public var blackID: UUID?
    public var whiteName: String?; public var blackName: String?; public var whiteRating: Int?; public var blackRating: Int?
    public var initialSeconds: Int; public var incrementSeconds: Int
    public var fen: String; public var moves: [String]          // UCI, full game
    public var ply: Int
    public var whiteMsLeft: Int; public var blackMsLeft: Int     // as of turnStartedAt (server-authoritative)
    public var turnStartedAt: Date?; public var serverNow: Date?
    public var result: String?; public var endReason: String?    // GameResult raw / GameEndReason raw
    public var drawOfferBy: UUID?; public var rematchOfferBy: UUID?; public var rematchGameID: UUID?
    public var whiteRatingDelta: Int?; public var blackRatingDelta: Int?
    public var createdAt: Date?; public var updatedAt: Date?
    public func color(of user: UUID) -> String?                   // "white"/"black"
    public func liveMsLeft(white: Bool, clientNow: Date, serverOffset: TimeInterval) -> Int }  // display only
public enum OnlineError: Error, LocalizedError { case notConfigured, notAuthenticated, network(String),
    server(code: String, message: String), decoding(String) }
public protocol TokenStore: AnyObject { func load() -> Data?; func save(_ data: Data); func clear() }
public final class UserDefaultsTokenStore: TokenStore { public init(key: String = "vc.online.session") }
#if canImport(Security)
public final class KeychainTokenStore: TokenStore { public init(service: String = "com.vanchess.game.session") }
#endif
public final class OnlineSession: @unchecked Sendable {
    public init(config: OnlineConfig, tokenStore: TokenStore)
    public var currentUserID: UUID? { get }; public var isSignedIn: Bool { get }
    public var isGuest: Bool { get }; public var serverClockOffset: TimeInterval { get }
    public func restoreSession() async -> Bool
    public func signInAsGuest() async throws
    public func register(email: String, password: String) async throws      // upgrades current guest account
    public func signIn(email: String, password: String) async throws
    public func signOut() async
    public func myProfile() async throws -> OnlineProfile
    public func setUsername(_ name: String) async throws -> OnlineProfile
    public func profile(id: UUID) async throws -> OnlineProfile
    public func leaderboard(limit: Int) async throws -> [OnlineProfile]
    public func matchHistory(limit: Int) async throws -> [OnlineGame]
    public func activeGames() async throws -> [OnlineGame]                   // for resumption
    public func createPrivateRoom(initialSeconds: Int, incrementSeconds: Int, colorPreference: String) async throws -> OnlineGame  // "white"|"black"|"random"
    public func joinRoom(code: String) async throws -> OnlineGame
    public func findMatch(initialSeconds: Int, incrementSeconds: Int) async throws -> OnlineGame  // waiting or active
    public func cancelMatchmaking() async throws
    public func fetchGame(id: UUID) async throws -> OnlineGame
    public func submitMove(gameID: UUID, uci: String, expectedPly: Int) async throws -> OnlineGame
    public func resign(gameID: UUID) async throws -> OnlineGame
    public func offerDraw(gameID: UUID) async throws -> OnlineGame
    public func respondDraw(gameID: UUID, accept: Bool) async throws -> OnlineGame
    public func claimTimeout(gameID: UUID) async throws -> OnlineGame
    public func abort(gameID: UUID) async throws -> OnlineGame
    public func requestRematch(gameID: UUID) async throws -> OnlineGame
    public func respondRematch(gameID: UUID, accept: Bool) async throws -> OnlineGame   // accept → returns the NEW game
    public func heartbeat() async
    public func subscribe(gameID: UUID,
                          onUpdate: @escaping (OnlineGame) -> Void,
                          onPresence: @escaping (Set<UUID>) -> Void,
                          onConnectionChange: @escaping (Bool) -> Void) -> OnlineSubscription  // realtime + polling fallback + auto-reconnect
}
public final class OnlineSubscription { public func cancel() }
```
Callbacks may arrive on any thread — the App layer hops to the main actor.
