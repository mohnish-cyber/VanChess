# Van Chess

Van Chess is a native iPadOS chess application built with SwiftUI, SceneKit, an embedded Stockfish engine, and an optional Supabase-backed online multiplayer service.

## Features

- **3D & 2D Chess Boards**: Switch seamlessly between a SceneKit PBR 3D board (with camera controls and 10 luxury themes) and a crisp vector Staunton 2D board.
- **Offline Play**:
  - **Play vs. Computer**: Embedded Stockfish engine with 10 calibrated difficulty levels, adjustable think time, best-move hints, and live evaluation bar.
  - **Local Pass & Play**: Two-player over-the-board play with optional auto-flip and mutual-agreement undo confirmation.
  - **Autosave & Resume**: Unfinished offline matches are automatically saved and can be resumed from the dashboard.
- **Online Multiplayer** (when Supabase backend is configured):
  - Quick matchmaking, private rooms with shareable invite codes, live server-authoritative clocks, presence & reconnection indicators, draw/resign/rematch/timeout claims, player profiles, and leaderboards.
- **Training & Analysis**:
  - **Chess Puzzles**: Categorized tactical puzzles with rating tracking, daily puzzle, hints, and explanations.
  - **Opening Explorer**: 14 classic chess openings with move-by-move explanations, variations, and interactive practice.
  - **Chess Tutorials**: Interactive lessons covering piece movement, rules, opening principles, tactics, and endgames.
  - **Post-Game Analysis**: Stockfish-powered ply-by-ply analysis with evaluation graph, move quality classifications (Best, Excellent, Good, Inaccuracy, Mistake, Blunder), accuracy percentages, and suggested better moves.
- **Match History & Statistics**:
  - Local and online match history with move-by-move replay, PGN import/export, and rich player statistics.
- **iPadOS Native Experience**:
  - Adaptive dark-luxury and light-mode UI, portrait and landscape support, configurable graphics quality, sound/music controls, haptics, high contrast, and reduce-motion support.

## Requirements

- iPadOS 16.0 or later (arm64)
- Xcode 16+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen) to build locally on macOS

## Architecture

- `Packages/ChessCore`: Pure Swift chess rules engine, FEN/SAN/PGN parser, clocks, opening book, and move quality classification.
- `Packages/VanChessOnline`: Pure Swift Supabase client (Auth, PostgREST, Edge Functions, Realtime).
- `ThirdParty/Stockfish` & `VanChess/Engine`: Embedded Stockfish engine static library + C++ bridge + Swift actor wrapper.
- `VanChess/Rendering3D` & `VanChess/Themes`: SceneKit 3D renderer and 10 visual themes.
- `VanChess/Rendering2D`: Original SwiftUI `Path` Staunton piece silhouettes and interactive 2D board.
- `VanChess/Game`, `VanChess/Services`, `VanChess/Views`, `VanChess/App`: Game controllers, persistence, audio/haptics, and SwiftUI screens.

## Building

1. Build the Stockfish static libraries:
   ```bash
   bash scripts/build_stockfish_ios.sh
   ```
2. Generate `VanChess/Resources/SupabaseConfig.plist` (leave env vars empty for offline-only builds):
   ```bash
   SUPABASE_URL="" SUPABASE_ANON_KEY="" bash scripts/generate_supabase_config.sh
   ```
3. Generate the Xcode project:
   ```bash
   xcodegen generate
   ```
4. Build and package an unsigned Release IPA:
   ```bash
   xcodebuild build \
     -project VanChess.xcodeproj \
     -scheme VanChess \
     -configuration Release \
     -sdk iphoneos \
     -destination "generic/platform=iOS" \
     -derivedDataPath build/DerivedData \
     CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
   bash scripts/package_ipa.sh
   bash scripts/validate_ipa.sh
   ```

## License

Van Chess is licensed under the **GNU General Public License v3.0 (GPL-3.0)** in compliance with embedded Stockfish. See [LICENSE](LICENSE) and `VanChess/Resources/Licenses/` for full license texts and third-party attributions (including Lichess CC0-1.0 openings and puzzles).
