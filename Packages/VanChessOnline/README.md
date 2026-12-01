# VanChessOnline

Zero-dependency Swift client package for the Van Chess Supabase backend. Targets **iOS 16+ / macOS 13+** (Swift 5 language mode, `swift-tools-version: 5.9`) and compiles + tests cleanly on Linux via `FoundationNetworking`.

## Configuration

The iPadOS app loads Supabase configuration from `SupabaseConfig.plist` in the app bundle using `OnlineConfig.load(from: .main)`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>SUPABASE_URL</key>
    <string>https://your-project-ref.supabase.co</string>
    <key>SUPABASE_ANON_KEY</key>
    <string>your-public-anon-key</string>
</dict>
</plist>
```

- If `SupabaseConfig.plist` is missing, empty, or contains unresolved placeholders, `OnlineConfig.load(from:)` returns `nil` so the app can render an explicit **"Online service not configured"** state.
- **Never** put `SUPABASE_SERVICE_ROLE_KEY` in `SupabaseConfig.plist` or anywhere in client code.

## Public API Overview

- **Configuration & Storage**: `OnlineConfig`, `TokenStore`, `UserDefaultsTokenStore`, `KeychainTokenStore` (Apple platforms).
- **Models**: `OnlineProfile`, `OnlineGameStatus`, `OnlineGame` (with `color(of:)` and server-offset-calibrated `liveMsLeft(white:clientNow:serverOffset:)`), `OnlineError`.
- **Transport**: `HTTPTransport` protocol + `URLSessionHTTPTransport` (injectable for deterministic unit tests).
- **Session (`OnlineSession`)**:
  - **GoTrue Auth**: `restoreSession()`, `signInAsGuest()` (`POST /auth/v1/signup` `{}`), `register(email:password:)` (`PUT /auth/v1/user` guest upgrade), `signIn(email:password:)`, `signOut()`, plus automatic proactive and 401-triggered token refresh.
  - **PostgREST**: `myProfile()`, `setUsername(_:)`, `profile(id:)`, `leaderboard(limit:)`, `matchHistory(limit:)`, `activeGames()`, `heartbeat()`.
  - **Edge Function (`/functions/v1/game-action`)**: `createPrivateRoom`, `joinRoom`, `findMatch`, `cancelMatchmaking`, `fetchGame`, `submitMove`, `resign`, `offerDraw`, `respondDraw`, `claimTimeout`, `claimDraw`, `abort`, `requestRematch`, `respondRematch`.
  - **Realtime (`subscribe(gameID:onUpdate:onPresence:onConnectionChange:) -> OnlineSubscription`)**: Phoenix v1.0.0 WebSocket (`URLSessionWebSocketTask` on Apple) with presence tracking, exponential backoff reconnect (1s–30s), and automatic polling fallback whenever the WebSocket is disconnected (and on Linux).

## Threading Note for App Layer

Callbacks passed to `subscribe(...)` (`onUpdate`, `onPresence`, `onConnectionChange`) may be invoked on background threads/executors. Hop to `MainActor` before mutating SwiftUI `@Published` state.

## Building & Testing

```bash
cd Packages/VanChessOnline
swift build
swift test
```
