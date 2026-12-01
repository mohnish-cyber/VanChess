import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import VanChessOnline

// MARK: - Test Doubles

private final class InMemoryTokenStore: TokenStore {
    private let lock = NSLock()
    private var storage: Data?

    func load() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func save(_ data: Data) {
        lock.lock()
        storage = data
        lock.unlock()
    }

    func clear() {
        lock.lock()
        storage = nil
        lock.unlock()
    }
}

private final class MockHTTPTransport: HTTPTransport, @unchecked Sendable {
    struct CapturedRequest {
        let method: String
        let url: URL
        let headers: [String: String]
        let body: Data?

        func jsonBody() -> [String: Any]? {
            guard let body else { return nil }
            return (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        }

        func header(_ name: String) -> String? {
            let target = name.lowercased()
            return headers.first { $0.key.lowercased() == target }?.value
        }
    }

    private let lock = NSLock()
    private var handler: (URLRequest) throws -> HTTPResponse
    private var _requests: [CapturedRequest] = []

    init(_ handler: @escaping (URLRequest) throws -> HTTPResponse) {
        self.handler = handler
    }

    var requests: [CapturedRequest] {
        lock.lock()
        defer { lock.unlock() }
        return _requests
    }

    func setHandler(_ newHandler: @escaping (URLRequest) throws -> HTTPResponse) {
        lock.lock()
        handler = newHandler
        lock.unlock()
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let captured = CapturedRequest(
            method: request.httpMethod ?? "GET",
            url: request.url!,
            headers: request.allHTTPHeaderFields ?? [:],
            body: request.httpBody
        )
        let currentHandler = lock.withLock { () -> (URLRequest) throws -> HTTPResponse in
            _requests.append(captured)
            return handler
        }
        return try currentHandler(request)
    }
}

private func jsonHTTPResponse(_ object: Any, statusCode: Int = 200, headers: [String: String] = [:]) -> HTTPResponse {
    let data = try! JSONSerialization.data(withJSONObject: object)
    return HTTPResponse(statusCode: statusCode, headers: headers, data: data)
}

// MARK: - Tests

final class VanChessOnlineTests: XCTestCase {
    private let config = OnlineConfig(
        url: URL(string: "https://example.supabase.co")!,
        anonKey: "test-anon-key-123"
    )
    private let aliceID = UUID(uuidString: "11111111-1111-4111-8111-111111111111")!
    private let bobID = UUID(uuidString: "22222222-2222-4222-8222-222222222222")!
    private let gameID = UUID(uuidString: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa")!

    private func sampleGameDict(
        id: UUID? = nil,
        status: String = "active",
        ply: Int = 0,
        fen: String = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
        moves: [String] = [],
        whiteMsLeft: Int = 300_000,
        blackMsLeft: Int = 300_000,
        turnStartedAt: String = "2026-01-01T12:00:00.000Z",
        serverNow: String = "2026-01-01T12:00:05.000Z",
        result: String? = "*",
        endReason: String? = nil,
        drawOfferBy: UUID? = nil,
        rematchOfferBy: UUID? = nil,
        rematchGameID: UUID? = nil
    ) -> [String: Any] {
        var dict: [String: Any] = [
            "id": (id ?? gameID).uuidString.lowercased(),
            "room_code": "ABC234",
            "is_private": true,
            "status": status,
            "white_id": aliceID.uuidString.lowercased(),
            "black_id": bobID.uuidString.lowercased(),
            "white_name": "Alice",
            "black_name": "Bob",
            "white_rating": 1250,
            "black_rating": 1210,
            "initial_seconds": 300,
            "increment_seconds": 2,
            "fen": fen,
            "moves": moves,
            "ply": ply,
            "white_ms_left": whiteMsLeft,
            "black_ms_left": blackMsLeft,
            "turn_started_at": turnStartedAt,
            "server_now": serverNow,
            "created_at": "2026-01-01T11:59:00.000Z",
            "updated_at": serverNow,
        ]
        if let result { dict["result"] = result }
        if let endReason { dict["end_reason"] = endReason }
        if let drawOfferBy { dict["draw_offer_by"] = drawOfferBy.uuidString.lowercased() }
        if let rematchOfferBy { dict["rematch_offer_by"] = rematchOfferBy.uuidString.lowercased() }
        if let rematchGameID { dict["rematch_game_id"] = rematchGameID.uuidString.lowercased() }
        return dict
    }

    // MARK: 1. Config & Models

    func testOnlineConfigLoadReturnsNilWhenMissing() {
        XCTAssertNil(OnlineConfig.load(from: Bundle.main))
    }

    func testOnlineConfigLoadValidAndInvalidPlists() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("vanchess-online-test-\(UUID().uuidString)")
        let validDir = tempRoot.appendingPathComponent("Valid.bundle")
        let emptyDir = tempRoot.appendingPathComponent("Empty.bundle")
        try fm.createDirectory(at: validDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: emptyDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let validPlist: [String: String] = [
            "SUPABASE_URL": "https://abc123.supabase.co",
            "SUPABASE_ANON_KEY": "eyJ-anon-key",
        ]
        let validData = try PropertyListSerialization.data(fromPropertyList: validPlist, format: .xml, options: 0)
        try validData.write(to: validDir.appendingPathComponent("SupabaseConfig.plist"))

        let validBundle = try XCTUnwrap(Bundle(url: validDir))
        let loaded = try XCTUnwrap(OnlineConfig.load(from: validBundle))
        XCTAssertEqual(loaded.url.absoluteString, "https://abc123.supabase.co")
        XCTAssertEqual(loaded.anonKey, "eyJ-anon-key")

        let placeholderPlist: [String: String] = [
            "SUPABASE_URL": "$(SUPABASE_URL)",
            "SUPABASE_ANON_KEY": "",
        ]
        let placeholderData = try PropertyListSerialization.data(fromPropertyList: placeholderPlist, format: .xml, options: 0)
        try placeholderData.write(to: emptyDir.appendingPathComponent("SupabaseConfig.plist"))

        let emptyBundle = try XCTUnwrap(Bundle(url: emptyDir))
        XCTAssertNil(OnlineConfig.load(from: emptyBundle))
    }

    func testUserDefaultsTokenStoreRoundTrip() {
        let key = "vc.online.test.\(UUID().uuidString)"
        let store = UserDefaultsTokenStore(key: key)
        defer { store.clear() }

        XCTAssertNil(store.load())
        let payload = Data("session-token-bytes".utf8)
        store.save(payload)
        XCTAssertEqual(store.load(), payload)
        store.clear()
        XCTAssertNil(store.load())
    }

    func testOnlineProfileDecodingAndIsOnline() throws {
        let recent = DateParsing.formatISO8601(Date().addingTimeInterval(-15))
        let stale = DateParsing.formatISO8601(Date().addingTimeInterval(-120))

        let json1 = """
        {
          "id": "\(aliceID.uuidString.lowercased())",
          "username": "Alice_99",
          "rating": 1340,
          "games_played": 12,
          "wins": 8,
          "losses": 3,
          "draws": 1,
          "is_guest": false,
          "last_seen": "\(recent)"
        }
        """.data(using: .utf8)!

        let p1 = try DateParsing.makeDecoder().decode(OnlineProfile.self, from: json1)
        XCTAssertEqual(p1.id, aliceID)
        XCTAssertEqual(p1.username, "Alice_99")
        XCTAssertEqual(p1.rating, 1340)
        XCTAssertEqual(p1.gamesPlayed, 12)
        XCTAssertFalse(p1.isGuest)
        XCTAssertTrue(p1.isOnline)

        let json2 = """
        {
          "id": "\(bobID.uuidString.lowercased())",
          "username": "Guest_1234",
          "rating": 1200,
          "games_played": 0,
          "wins": 0,
          "losses": 0,
          "draws": 0,
          "is_guest": true,
          "last_seen": "\(stale)"
        }
        """.data(using: .utf8)!
        let p2 = try DateParsing.makeDecoder().decode(OnlineProfile.self, from: json2)
        XCTAssertTrue(p2.isGuest)
        XCTAssertFalse(p2.isOnline)
    }

    func testOnlineGameDecodingEmbeddedProfilesColorAndLiveClock() throws {
        let embeddedJSON = """
        {
          "id": "\(gameID.uuidString.lowercased())",
          "is_private": false,
          "status": "active",
          "white_id": "\(aliceID.uuidString.lowercased())",
          "black_id": "\(bobID.uuidString.lowercased())",
          "white": { "username": "Alice", "rating": 1300 },
          "black": { "username": "Bob", "rating": 1280 },
          "initial_seconds": 300,
          "increment_seconds": 2,
          "fen": "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1",
          "moves": ["e2e4"],
          "ply": 1,
          "white_ms_left": 297000,
          "black_ms_left": 300000,
          "turn_started_at": "2026-01-01T12:00:00.000000+00:00"
        }
        """.data(using: .utf8)!

        let game = try DateParsing.makeDecoder().decode(OnlineGame.self, from: embeddedJSON)
        XCTAssertEqual(game.whiteName, "Alice")
        XCTAssertEqual(game.blackName, "Bob")
        XCTAssertEqual(game.whiteRating, 1300)
        XCTAssertEqual(game.blackRating, 1280)
        XCTAssertEqual(game.color(of: aliceID), "white")
        XCTAssertEqual(game.color(of: bobID), "black")
        XCTAssertNil(game.color(of: UUID()))

        // Black to move: 4 seconds elapsed on server (+1s serverOffset from clientNow = 12:00:03 -> server 12:00:04)
        let clientNow = DateParsing.parseISO8601("2026-01-01T12:00:03.000Z")!
        XCTAssertEqual(game.liveMsLeft(white: true, clientNow: clientNow, serverOffset: 1.0), 297_000)
        XCTAssertEqual(game.liveMsLeft(white: false, clientNow: clientNow, serverOffset: 1.0), 296_000)

        // Unlimited clock always returns 0
        var unlimited = game
        unlimited.initialSeconds = 0
        XCTAssertEqual(unlimited.liveMsLeft(white: false, clientNow: clientNow, serverOffset: 0), 0)
    }

    // MARK: 2. Auth Flows (Guest, Upgrade, SignIn, Restore/Refresh, SignOut)

    func testGuestSignInUpgradeAndRestoreRefresh() async throws {
        let store = InMemoryTokenStore()
        let transport = MockHTTPTransport { req in
            let path = req.url?.path ?? ""
            let query = req.url?.query ?? ""
            if path == "/auth/v1/signup" {
                return jsonHTTPResponse([
                    "access_token": "guest-jwt-1",
                    "refresh_token": "guest-refresh-1",
                    "expires_in": 3600,
                    "user": [
                        "id": self.aliceID.uuidString.lowercased(),
                        "is_anonymous": true,
                    ],
                ])
            }
            if path == "/auth/v1/user" && req.httpMethod == "PUT" {
                return jsonHTTPResponse([
                    "id": self.aliceID.uuidString.lowercased(),
                    "email": "alice@example.com",
                    "is_anonymous": false,
                ])
            }
            if path == "/auth/v1/token" && query.contains("grant_type=refresh_token") {
                return jsonHTTPResponse([
                    "access_token": "refreshed-jwt-2",
                    "refresh_token": "refreshed-refresh-2",
                    "expires_in": 3600,
                    "user": [
                        "id": self.aliceID.uuidString.lowercased(),
                        "email": "alice@example.com",
                        "is_anonymous": false,
                    ],
                ])
            }
            if path == "/auth/v1/logout" {
                return HTTPResponse(statusCode: 204, data: Data())
            }
            return HTTPResponse(statusCode: 404, data: Data())
        }

        let session = OnlineSession(config: config, tokenStore: store, transport: transport, realtimeEnabled: false)
        XCTAssertFalse(session.isSignedIn)

        try await session.signInAsGuest()
        XCTAssertTrue(session.isSignedIn)
        XCTAssertTrue(session.isGuest)
        XCTAssertEqual(session.currentUserID, aliceID)
        XCTAssertNotNil(store.load())

        // Verify anonymous signup body is {} and apikey header was sent
        let signupReq = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(signupReq.method, "POST")
        XCTAssertEqual(signupReq.header("apikey"), "test-anon-key-123")
        XCTAssertEqual(signupReq.jsonBody()?.isEmpty, true)

        // Upgrade guest account to email/password via PUT /auth/v1/user
        try await session.register(email: "alice@example.com", password: "StrongPassword123!")
        XCTAssertFalse(session.isGuest)
        XCTAssertTrue(transport.requests.contains { $0.method == "PUT" && $0.url.path == "/auth/v1/user" })

        // Force near-expiry stored token and verify restoreSession() automatically refreshes
        let expiredSession = PersistedSession(
            accessToken: "expired-jwt",
            refreshToken: "guest-refresh-1",
            expiresAt: Date().addingTimeInterval(-10),
            userID: aliceID,
            isGuest: false,
            email: "alice@example.com"
        )
        store.save(try DateParsing.makeEncoder().encode(expiredSession))

        let restoredSession = OnlineSession(config: config, tokenStore: store, transport: transport, realtimeEnabled: false)
        let ok = await restoredSession.restoreSession()
        XCTAssertTrue(ok)
        XCTAssertEqual(restoredSession.currentUserID, aliceID)
        XCTAssertEqual(restoredSession.currentAccessToken, "refreshed-jwt-2")

        // Sign out clears persisted token
        await restoredSession.signOut()
        XCTAssertFalse(restoredSession.isSignedIn)
        XCTAssertNil(store.load())
    }

    func testSignInAndAutomaticRetryOn401() async throws {
        let store = InMemoryTokenStore()
        var profileAttempts = 0

        let transport = MockHTTPTransport { req in
            let path = req.url?.path ?? ""
            let query = req.url?.query ?? ""
            if path == "/auth/v1/token" && query.contains("grant_type=password") {
                return jsonHTTPResponse([
                    "access_token": "stale-jwt",
                    "refresh_token": "rt-1",
                    "expires_in": 3600,
                    "user": [
                        "id": self.aliceID.uuidString.lowercased(),
                        "email": "alice@example.com",
                        "is_anonymous": false,
                    ],
                ])
            }
            if path == "/auth/v1/token" && query.contains("grant_type=refresh_token") {
                return jsonHTTPResponse([
                    "access_token": "fresh-jwt",
                    "refresh_token": "rt-2",
                    "expires_in": 3600,
                    "user": [
                        "id": self.aliceID.uuidString.lowercased(),
                        "email": "alice@example.com",
                        "is_anonymous": false,
                    ],
                ])
            }
            if path == "/rest/v1/profiles" {
                profileAttempts += 1
                if profileAttempts == 1 {
                    return jsonHTTPResponse(["error": ["code": "INVALID_TOKEN", "message": "Expired"]], statusCode: 401)
                }
                XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer fresh-jwt")
                return jsonHTTPResponse([[
                    "id": self.aliceID.uuidString.lowercased(),
                    "username": "Alice",
                    "rating": 1220,
                    "games_played": 3,
                    "wins": 2,
                    "losses": 1,
                    "draws": 0,
                    "is_guest": false,
                ]])
            }
            return HTTPResponse(statusCode: 404, data: Data())
        }

        let session = OnlineSession(config: config, tokenStore: store, transport: transport, realtimeEnabled: false)
        try await session.signIn(email: "alice@example.com", password: "secret")
        let profile = try await session.myProfile()
        XCTAssertEqual(profile.username, "Alice")
        XCTAssertEqual(profileAttempts, 2)
    }

    // MARK: 3. PostgREST & Edge Function Game Actions

    func testPostgRESTQueriesAndEdgeFunctionActions() async throws {
        let store = InMemoryTokenStore()
        let rematchID = UUID(uuidString: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb")!

        let transport = MockHTTPTransport { req in
            let path = req.url?.path ?? ""
            if path == "/auth/v1/signup" {
                return jsonHTTPResponse([
                    "access_token": "jwt-1",
                    "refresh_token": "rt-1",
                    "expires_in": 3600,
                    "user": ["id": self.aliceID.uuidString.lowercased(), "is_anonymous": true],
                ])
            }
            if path == "/rest/v1/rpc/set_username" {
                return jsonHTTPResponse([
                    "id": self.aliceID.uuidString.lowercased(),
                    "username": "GrandmasterVan",
                    "rating": 1200,
                    "games_played": 0,
                    "wins": 0,
                    "losses": 0,
                    "draws": 0,
                    "is_guest": true,
                ])
            }
            if path == "/rest/v1/rpc/get_leaderboard" {
                return jsonHTTPResponse([[
                    "id": self.aliceID.uuidString.lowercased(),
                    "username": "GrandmasterVan",
                    "rating": 1500,
                    "games_played": 20,
                    "wins": 15,
                    "losses": 3,
                    "draws": 2,
                    "is_guest": false,
                ]])
            }
            if path == "/rest/v1/rpc/get_my_matches" || path == "/rest/v1/games" {
                return jsonHTTPResponse([self.sampleGameDict(status: "finished", result: "1-0", endReason: "checkmate")])
            }
            if path == "/rest/v1/rpc/heartbeat" {
                return HTTPResponse(statusCode: 204, data: Data())
            }
            if path == "/functions/v1/game-action" {
                let body = (try? JSONSerialization.jsonObject(with: req.httpBody ?? Data())) as? [String: Any]
                let action = body?["action"] as? String ?? ""
                switch action {
                case "create_room":
                    return jsonHTTPResponse(["game": self.sampleGameDict(status: "waiting"), "server_now": "2026-01-01T12:00:05.000Z"])
                case "join_room", "find_match", "sync":
                    return jsonHTTPResponse(["game": self.sampleGameDict(status: "active"), "server_now": "2026-01-01T12:00:05.000Z"])
                case "cancel_match":
                    return jsonHTTPResponse(["cancelled": true, "server_now": "2026-01-01T12:00:05.000Z"])
                case "move":
                    if body?["uci"] as? String == "e2e5" {
                        return jsonHTTPResponse(
                            ["error": ["code": "ILLEGAL_MOVE", "message": "Move 'e2e5' is illegal"]],
                            statusCode: 400
                        )
                    }
                    return jsonHTTPResponse([
                        "game": self.sampleGameDict(ply: 1, moves: ["e2e4"]),
                        "server_now": "2026-01-01T12:00:06.000Z",
                    ])
                case "resign":
                    return jsonHTTPResponse([
                        "game": self.sampleGameDict(status: "finished", result: "0-1", endReason: "resignation"),
                        "server_now": "2026-01-01T12:00:07.000Z",
                    ])
                case "offer_draw":
                    return jsonHTTPResponse([
                        "game": self.sampleGameDict(drawOfferBy: self.aliceID),
                        "server_now": "2026-01-01T12:00:07.000Z",
                    ])
                case "respond_draw":
                    return jsonHTTPResponse([
                        "game": self.sampleGameDict(status: "finished", result: "1/2-1/2", endReason: "agreement"),
                        "server_now": "2026-01-01T12:00:07.000Z",
                    ])
                case "claim_timeout":
                    return jsonHTTPResponse([
                        "game": self.sampleGameDict(status: "finished", result: "1-0", endReason: "timeout"),
                        "server_now": "2026-01-01T12:00:07.000Z",
                    ])
                case "claim_draw":
                    return jsonHTTPResponse([
                        "game": self.sampleGameDict(status: "finished", result: "1/2-1/2", endReason: "threefoldRepetition"),
                        "server_now": "2026-01-01T12:00:07.000Z",
                    ])
                case "abort":
                    return jsonHTTPResponse([
                        "game": self.sampleGameDict(status: "aborted", result: "*", endReason: "abandoned"),
                        "server_now": "2026-01-01T12:00:07.000Z",
                    ])
                case "request_rematch":
                    return jsonHTTPResponse([
                        "game": self.sampleGameDict(status: "finished", rematchOfferBy: self.aliceID),
                        "server_now": "2026-01-01T12:00:07.000Z",
                    ])
                case "respond_rematch":
                    return jsonHTTPResponse([
                        "game": self.sampleGameDict(id: rematchID, status: "active"),
                        "original_game_id": self.gameID.uuidString.lowercased(),
                        "server_now": "2026-01-01T12:00:07.000Z",
                    ])
                default:
                    return HTTPResponse(statusCode: 400, data: Data())
                }
            }
            return HTTPResponse(statusCode: 404, data: Data())
        }

        let session = OnlineSession(config: config, tokenStore: store, transport: transport, realtimeEnabled: false)
        try await session.signInAsGuest()

        let updatedProfile = try await session.setUsername("GrandmasterVan")
        XCTAssertEqual(updatedProfile.username, "GrandmasterVan")
        let board = try await session.leaderboard(limit: 10)
        XCTAssertEqual(board.count, 1)
        let history = try await session.matchHistory(limit: 10)
        XCTAssertEqual(history.count, 1)
        let active = try await session.activeGames()
        XCTAssertEqual(active.count, 1)
        await session.heartbeat()

        let created = try await session.createPrivateRoom(initialSeconds: 300, incrementSeconds: 2, colorPreference: "white")
        XCTAssertEqual(created.status, .waiting)
        let joined = try await session.joinRoom(code: "ABC234")
        XCTAssertEqual(joined.status, .active)
        let found = try await session.findMatch(initialSeconds: 300, incrementSeconds: 2)
        XCTAssertEqual(found.status, .active)
        try await session.cancelMatchmaking()
        let fetched = try await session.fetchGame(id: gameID)
        XCTAssertEqual(fetched.id, gameID)

        let moved = try await session.submitMove(gameID: gameID, uci: "e2e4", expectedPly: 0)
        XCTAssertEqual(moved.ply, 1)
        XCTAssertEqual(moved.moves, ["e2e4"])

        // Structured server error handling
        do {
            _ = try await session.submitMove(gameID: gameID, uci: "e2e5", expectedPly: 0)
            XCTFail("Expected ILLEGAL_MOVE error")
        } catch let error as OnlineError {
            XCTAssertEqual(error, .server(code: "ILLEGAL_MOVE", message: "Move 'e2e5' is illegal"))
        }

        let resigned = try await session.resign(gameID: gameID)
        XCTAssertEqual(resigned.endReason, "resignation")
        let offered = try await session.offerDraw(gameID: gameID)
        XCTAssertEqual(offered.drawOfferBy, aliceID)
        let acceptedDraw = try await session.respondDraw(gameID: gameID, accept: true)
        XCTAssertEqual(acceptedDraw.endReason, "agreement")
        let timedOut = try await session.claimTimeout(gameID: gameID)
        XCTAssertEqual(timedOut.endReason, "timeout")
        let claimedDraw = try await session.claimDraw(gameID: gameID)
        XCTAssertEqual(claimedDraw.endReason, "threefoldRepetition")
        let aborted = try await session.abort(gameID: gameID)
        XCTAssertEqual(aborted.status, .aborted)
        let reqRematch = try await session.requestRematch(gameID: gameID)
        XCTAssertEqual(reqRematch.rematchOfferBy, aliceID)
        let respRematch = try await session.respondRematch(gameID: gameID, accept: true)
        XCTAssertEqual(respRematch.id, rematchID)
    }

    // MARK: 4. Subscription Polling Fallback & Phoenix Realtime Protocol

    func testSubscriptionPollingFallbackDeliversUpdatesAndCancelsCleanly() async throws {
        let store = InMemoryTokenStore()
        let lock = NSLock()
        var pollCount = 0

        let transport = MockHTTPTransport { req in
            if req.url?.path == "/auth/v1/signup" {
                return jsonHTTPResponse([
                    "access_token": "jwt-1",
                    "refresh_token": "rt-1",
                    "expires_in": 3600,
                    "user": ["id": self.aliceID.uuidString.lowercased(), "is_anonymous": true],
                ])
            }
            let current = lock.withLock { () -> Int in
                pollCount += 1
                return pollCount
            }

            if current <= 2 {
                return jsonHTTPResponse(["game": self.sampleGameDict(ply: 0), "server_now": "2026-01-01T12:00:05.000Z"])
            }
            return jsonHTTPResponse([
                "game": self.sampleGameDict(ply: 1, moves: ["e2e4"], serverNow: "2026-01-01T12:00:06.000Z"),
                "server_now": "2026-01-01T12:00:06.000Z",
            ])
        }

        let session = OnlineSession(
            config: config,
            tokenStore: store,
            transport: transport,
            realtimeEnabled: false,
            pollInterval: 0.06
        )
        try await session.signInAsGuest()

        let gotInitial = expectation(description: "Initial game state received")
        let gotMove = expectation(description: "Ply 1 move update received")
        let gotConnected = expectation(description: "Connection true reported")
        let gotPresence = expectation(description: "Local presence reported")

        var updates: [OnlineGame] = []
        let callbackLock = NSLock()

        let sub = session.subscribe(
            gameID: gameID,
            onUpdate: { game in
                let count = callbackLock.withLock { () -> Int in
                    updates.append(game)
                    return updates.count
                }
                if count == 1 && game.ply == 0 {
                    gotInitial.fulfill()
                } else if game.ply == 1 {
                    gotMove.fulfill()
                }
            },
            onPresence: { users in
                if users.contains(self.aliceID) {
                    gotPresence.fulfill()
                }
            },
            onConnectionChange: { connected in
                if connected {
                    gotConnected.fulfill()
                }
            }
        )

        await fulfillment(of: [gotInitial, gotMove, gotConnected, gotPresence], timeout: 3.0)
        sub.cancel()

        // Duplicate poll #2 (same ply 0) should have been deduplicated -> exactly 2 updates delivered.
        let finalCount = callbackLock.withLock { updates.count }
        XCTAssertEqual(finalCount, 2)
    }

    func testPhoenixRealtimeProtocolParsingAndBackoff() throws {
        let wsURL = try XCTUnwrap(PhoenixRealtimeProtocol.websocketURL(for: config))
        XCTAssertEqual(wsURL.scheme, "wss")
        XCTAssertEqual(wsURL.path, "/realtime/v1/websocket")
        XCTAssertTrue(wsURL.query?.contains("apikey=test-anon-key-123") == true)
        XCTAssertTrue(wsURL.query?.contains("vsn=1.0.0") == true)

        let join = try XCTUnwrap(
            PhoenixRealtimeProtocol.joinMessage(
                topic: "realtime:game:\(gameID.uuidString.lowercased())",
                gameID: gameID,
                userID: aliceID,
                accessToken: "jwt-abc",
                ref: "1"
            )
        )
        XCTAssertTrue(join.contains("phx_join"))
        XCTAssertTrue(join.contains("postgres_changes"))
        XCTAssertTrue(join.contains("jwt-abc"))

        XCTAssertEqual(
            PhoenixRealtimeProtocol.parseMessage(#"{"event":"phx_reply","payload":{"status":"ok"}}"#),
            .joinReply(ok: true)
        )

        // Presence state & diff parsing
        let stateMsg = """
        {"event":"presence_state","payload":{"\(aliceID.uuidString.lowercased())":{"metas":[{"user_id":"\(aliceID.uuidString.lowercased())"}]}}}
        """
        XCTAssertEqual(PhoenixRealtimeProtocol.parseMessage(stateMsg), .presenceState([aliceID]))

        let diffMsg = """
        {"event":"presence_diff","payload":{"joins":{"\(bobID.uuidString.lowercased())":{"metas":[]}},"leaves":{"\(aliceID.uuidString.lowercased())":{"metas":[]}}}}
        """
        XCTAssertEqual(PhoenixRealtimeProtocol.parseMessage(diffMsg), .presenceDiff(joins: [bobID], leaves: [aliceID]))

        // Postgres CDC v2 payload parsing
        let recordData = try JSONSerialization.data(withJSONObject: sampleGameDict(ply: 2, moves: ["e2e4", "e7e5"]))
        let recordJSON = String(data: recordData, encoding: .utf8)!
        let cdcFrame = #"{"event":"postgres_changes","payload":{"data":{"record":\#(recordJSON)}}}"#
        if case .gameRecord(let decoded) = PhoenixRealtimeProtocol.parseMessage(cdcFrame) {
            XCTAssertEqual(decoded.id, gameID)
            XCTAssertEqual(decoded.ply, 2)
            XCTAssertEqual(decoded.moves, ["e2e4", "e7e5"])
        } else {
            XCTFail("Expected .gameRecord event")
        }

        // Exponential backoff progression capped at 30s
        XCTAssertEqual(PhoenixRealtimeProtocol.reconnectDelay(attempt: 0), 1.0)
        XCTAssertEqual(PhoenixRealtimeProtocol.reconnectDelay(attempt: 1), 2.0)
        XCTAssertEqual(PhoenixRealtimeProtocol.reconnectDelay(attempt: 2), 4.0)
        XCTAssertEqual(PhoenixRealtimeProtocol.reconnectDelay(attempt: 5), 30.0)
    }
}
