import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - Internal Session Persistence & Auth DTOs

struct PersistedSession: Codable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var userID: UUID
    var isGuest: Bool
    var email: String?
}

private struct GoTrueUserDTO: Decodable {
    let id: UUID
    let email: String?
    let isAnonymous: Bool?

    private enum CodingKeys: String, CodingKey {
        case id
        case email
        case isAnonymous = "is_anonymous"
    }
}

private struct GoTrueAuthResponseDTO: Decodable {
    let accessToken: String?
    let refreshToken: String?
    let expiresIn: Double?
    let expiresAt: Double?
    let user: GoTrueUserDTO?

    private enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case expiresAt = "expires_at"
        case user
    }
}

private struct EdgeGameEnvelopeDTO: Decodable {
    let game: OnlineGame
    let serverNow: Date?

    private enum CodingKeys: String, CodingKey {
        case game
        case serverNow = "server_now"
    }
}

private struct EdgeCancelEnvelopeDTO: Decodable {
    let cancelled: Bool?
    let serverNow: Date?

    private enum CodingKeys: String, CodingKey {
        case cancelled
        case serverNow = "server_now"
    }
}

private struct StructuredErrorEnvelopeDTO: Decodable {
    struct Inner: Decodable {
        let code: String
        let message: String
    }
    let error: Inner
}

private struct FlatErrorEnvelopeDTO: Decodable {
    let code: String?
    let errorCode: String?
    let error: String?
    let errorDescription: String?
    let msg: String?
    let message: String?

    private enum CodingKeys: String, CodingKey {
        case code
        case errorCode = "error_code"
        case error
        case errorDescription = "error_description"
        case msg
        case message
    }
}

// MARK: - OnlineSession

public final class OnlineSession: @unchecked Sendable {
    public let config: OnlineConfig
    private let tokenStore: TokenStore
    private let transport: HTTPTransport
    let realtimeEnabled: Bool
    let pollInterval: TimeInterval

    private let stateLock = NSLock()
    private var session: PersistedSession?
    private var _serverClockOffset: TimeInterval = 0

    public convenience init(config: OnlineConfig, tokenStore: TokenStore) {
        self.init(
            config: config,
            tokenStore: tokenStore,
            transport: URLSessionHTTPTransport(),
            realtimeEnabled: true,
            pollInterval: 2.0
        )
    }

    public init(
        config: OnlineConfig,
        tokenStore: TokenStore,
        transport: HTTPTransport,
        realtimeEnabled: Bool = true,
        pollInterval: TimeInterval = 2.0
    ) {
        self.config = config
        self.tokenStore = tokenStore
        self.transport = transport
        self.realtimeEnabled = realtimeEnabled
        self.pollInterval = max(0.05, pollInterval)
    }

    // MARK: - Public State

    public var currentUserID: UUID? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return session?.userID
    }

    public var isSignedIn: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return session != nil
    }

    public var isGuest: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return session?.isGuest ?? false
    }

    public var serverClockOffset: TimeInterval {
        stateLock.lock()
        defer { stateLock.unlock() }
        return _serverClockOffset
    }

    var currentAccessToken: String? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return session?.accessToken
    }

    // MARK: - Auth

    public func restoreSession() async -> Bool {
        guard let data = tokenStore.load(),
              let saved = try? DateParsing.makeDecoder().decode(PersistedSession.self, from: data)
        else {
            return false
        }

        setSession(saved, persist: false)

        // Refresh proactively if expired or within 60 seconds of expiry.
        if saved.expiresAt.timeIntervalSinceNow <= 60 {
            do {
                try await refreshToken(using: saved.refreshToken)
                return true
            } catch {
                clearLocalSession()
                return false
            }
        }
        return true
    }

    public func signInAsGuest() async throws {
        let req = try makeRequest(
            path: "/auth/v1/signup",
            method: "POST",
            body: [:],
            accessToken: nil
        )
        let response = try await transport.send(req)
        updateClockOffset(from: response)
        let auth = try decodeAuthResponse(response)
        let persisted = try makePersistedSession(from: auth, fallbackGuest: true)
        setSession(persisted, persist: true)
    }

    /// Upgrades the current guest account to an email/password account via `PUT /auth/v1/user`.
    /// If no session is currently active, creates a new email/password account via `POST /auth/v1/signup`.
    public func register(email: String, password: String) async throws {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanEmail.isEmpty, !password.isEmpty else {
            throw OnlineError.server(code: "INVALID_CREDENTIALS", message: "Email and password are required.")
        }

        if let current = getSession(), current.isGuest {
            let token = try await validAccessToken()
            let req = try makeRequest(
                path: "/auth/v1/user",
                method: "PUT",
                body: ["email": cleanEmail, "password": password],
                accessToken: token
            )
            let response = try await transport.send(req)
            updateClockOffset(from: response)
            try throwIfError(response)

            var updated = current
            if let userDTO = try? DateParsing.makeDecoder().decode(GoTrueUserDTO.self, from: response.data) {
                updated.email = userDTO.email ?? cleanEmail
                updated.isGuest = userDTO.isAnonymous ?? false
            } else {
                updated.email = cleanEmail
                updated.isGuest = false
            }
            setSession(updated, persist: true)

            // Best-effort refresh so subsequent JWTs include the updated email / non-anonymous claim.
            if !updated.refreshToken.isEmpty {
                try? await refreshToken(using: updated.refreshToken)
            }
            return
        }

        // Not signed in as a guest: sign up directly with email + password.
        let req = try makeRequest(
            path: "/auth/v1/signup",
            method: "POST",
            body: ["email": cleanEmail, "password": password],
            accessToken: nil
        )
        let response = try await transport.send(req)
        updateClockOffset(from: response)
        let auth = try decodeAuthResponse(response)
        let persisted = try makePersistedSession(from: auth, fallbackGuest: false)
        setSession(persisted, persist: true)
    }

    public func signIn(email: String, password: String) async throws {
        let req = try makeRequest(
            path: "/auth/v1/token",
            queryItems: [URLQueryItem(name: "grant_type", value: "password")],
            method: "POST",
            body: ["email": email.trimmingCharacters(in: .whitespacesAndNewlines), "password": password],
            accessToken: nil
        )
        let response = try await transport.send(req)
        updateClockOffset(from: response)
        let auth = try decodeAuthResponse(response)
        let persisted = try makePersistedSession(from: auth, fallbackGuest: false)
        setSession(persisted, persist: true)
    }

    public func signOut() async {
        if let token = currentAccessToken,
           let req = try? makeRequest(path: "/auth/v1/logout", method: "POST", body: nil, accessToken: token) {
            _ = try? await transport.send(req)
        }
        clearLocalSession()
    }

    // MARK: - Profiles & Queries (PostgREST)

    public func myProfile() async throws -> OnlineProfile {
        guard let uid = currentUserID else {
            throw OnlineError.notAuthenticated
        }
        return try await profile(id: uid)
    }

    public func setUsername(_ name: String) async throws -> OnlineProfile {
        let response = try await sendAuthenticated(
            path: "/rest/v1/rpc/set_username",
            method: "POST",
            body: ["p_username": name]
        )
        return try decodeJSON(OnlineProfile.self, from: response.data)
    }

    public func profile(id: UUID) async throws -> OnlineProfile {
        let response = try await sendAuthenticated(
            path: "/rest/v1/profiles",
            queryItems: [
                URLQueryItem(name: "id", value: "eq.\(id.uuidString.lowercased())"),
                URLQueryItem(name: "select", value: "*"),
                URLQueryItem(name: "limit", value: "1"),
            ],
            method: "GET",
            body: nil
        )
        let rows = try decodeJSON([OnlineProfile].self, from: response.data)
        guard let first = rows.first else {
            throw OnlineError.server(code: "PROFILE_NOT_FOUND", message: "Profile not found.")
        }
        return first
    }

    public func leaderboard(limit: Int) async throws -> [OnlineProfile] {
        let response = try await sendAuthenticated(
            path: "/rest/v1/rpc/get_leaderboard",
            method: "POST",
            body: ["p_limit": limit]
        )
        return try decodeJSON([OnlineProfile].self, from: response.data)
    }

    public func matchHistory(limit: Int) async throws -> [OnlineGame] {
        let response = try await sendAuthenticated(
            path: "/rest/v1/rpc/get_my_matches",
            method: "POST",
            body: ["p_limit": limit]
        )
        return try decodeJSON([OnlineGame].self, from: response.data)
    }

    public func activeGames() async throws -> [OnlineGame] {
        guard let uid = currentUserID else {
            throw OnlineError.notAuthenticated
        }
        let uidStr = uid.uuidString.lowercased()
        let response = try await sendAuthenticated(
            path: "/rest/v1/games",
            queryItems: [
                URLQueryItem(name: "status", value: "in.(waiting,active)"),
                URLQueryItem(name: "or", value: "(white_id.eq.\(uidStr),black_id.eq.\(uidStr))"),
                URLQueryItem(
                    name: "select",
                    value: "*,white:profiles!games_white_id_fkey(username,rating),black:profiles!games_black_id_fkey(username,rating)"
                ),
                URLQueryItem(name: "order", value: "updated_at.desc"),
            ],
            method: "GET",
            body: nil
        )
        return try decodeJSON([OnlineGame].self, from: response.data)
    }

    public func heartbeat() async {
        guard isSignedIn else { return }
        _ = try? await sendAuthenticated(
            path: "/rest/v1/rpc/heartbeat",
            method: "POST",
            body: [:]
        )
    }

    // MARK: - Game Actions (Edge Function /functions/v1/game-action)

    public func createPrivateRoom(
        initialSeconds: Int,
        incrementSeconds: Int,
        colorPreference: String
    ) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "create_room",
            "initial_seconds": initialSeconds,
            "increment_seconds": incrementSeconds,
            "color_preference": colorPreference,
        ])
    }

    public func joinRoom(code: String) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "join_room",
            "room_code": code,
        ])
    }

    public func findMatch(initialSeconds: Int, incrementSeconds: Int) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "find_match",
            "initial_seconds": initialSeconds,
            "increment_seconds": incrementSeconds,
        ])
    }

    public func cancelMatchmaking() async throws {
        let response = try await sendAuthenticated(
            path: "/functions/v1/game-action",
            method: "POST",
            body: ["action": "cancel_match"]
        )
        if let envelope = try? DateParsing.makeDecoder().decode(EdgeCancelEnvelopeDTO.self, from: response.data),
           let serverNow = envelope.serverNow {
            setClockOffset(serverNow.timeIntervalSince(Date()))
        }
    }

    public func fetchGame(id: UUID) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "sync",
            "game_id": id.uuidString.lowercased(),
        ])
    }

    public func submitMove(gameID: UUID, uci: String, expectedPly: Int) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "move",
            "game_id": gameID.uuidString.lowercased(),
            "uci": uci,
            "expected_ply": expectedPly,
        ])
    }

    public func resign(gameID: UUID) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "resign",
            "game_id": gameID.uuidString.lowercased(),
        ])
    }

    public func offerDraw(gameID: UUID) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "offer_draw",
            "game_id": gameID.uuidString.lowercased(),
        ])
    }

    public func respondDraw(gameID: UUID, accept: Bool) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "respond_draw",
            "game_id": gameID.uuidString.lowercased(),
            "accept": accept,
        ])
    }

    public func claimTimeout(gameID: UUID) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "claim_timeout",
            "game_id": gameID.uuidString.lowercased(),
        ])
    }

    public func claimDraw(gameID: UUID) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "claim_draw",
            "game_id": gameID.uuidString.lowercased(),
        ])
    }

    public func abort(gameID: UUID) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "abort",
            "game_id": gameID.uuidString.lowercased(),
        ])
    }

    public func requestRematch(gameID: UUID) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "request_rematch",
            "game_id": gameID.uuidString.lowercased(),
        ])
    }

    public func respondRematch(gameID: UUID, accept: Bool) async throws -> OnlineGame {
        try await invokeGameAction([
            "action": "respond_rematch",
            "game_id": gameID.uuidString.lowercased(),
            "accept": accept,
        ])
    }

    // MARK: - Realtime Subscription

    public func subscribe(
        gameID: UUID,
        onUpdate: @escaping (OnlineGame) -> Void,
        onPresence: @escaping (Set<UUID>) -> Void,
        onConnectionChange: @escaping (Bool) -> Void
    ) -> OnlineSubscription {
        OnlineSubscription(
            session: self,
            gameID: gameID,
            onUpdate: onUpdate,
            onPresence: onPresence,
            onConnectionChange: onConnectionChange
        )
    }

    // MARK: - Internal Helpers

    private func invokeGameAction(_ payload: [String: Any]) async throws -> OnlineGame {
        let response = try await sendAuthenticated(
            path: "/functions/v1/game-action",
            method: "POST",
            body: payload
        )
        let envelope = try decodeJSON(EdgeGameEnvelopeDTO.self, from: response.data)
        var game = envelope.game
        if let serverNow = envelope.serverNow ?? game.serverNow {
            setClockOffset(serverNow.timeIntervalSince(Date()))
            game.serverNow = serverNow
        }
        return game
    }

    private func sendAuthenticated(
        path: String,
        queryItems: [URLQueryItem] = [],
        method: String,
        body: [String: Any]?
    ) async throws -> HTTPResponse {
        let token = try await validAccessToken()
        let req = try makeRequest(path: path, queryItems: queryItems, method: method, body: body, accessToken: token)
        let response = try await transport.send(req)
        updateClockOffset(from: response)

        // Retry once after token refresh on 401.
        if response.statusCode == 401, let current = getSession(), !current.refreshToken.isEmpty {
            do {
                try await refreshToken(using: current.refreshToken)
                if let freshToken = currentAccessToken {
                    let retryReq = try makeRequest(
                        path: path,
                        queryItems: queryItems,
                        method: method,
                        body: body,
                        accessToken: freshToken
                    )
                    let retryResponse = try await transport.send(retryReq)
                    updateClockOffset(from: retryResponse)
                    try throwIfError(retryResponse)
                    return retryResponse
                }
            } catch {
                clearLocalSession()
                throw OnlineError.notAuthenticated
            }
        }

        try throwIfError(response)
        return response
    }

    func validAccessToken() async throws -> String {
        guard let current = getSession() else {
            throw OnlineError.notAuthenticated
        }
        if current.expiresAt.timeIntervalSinceNow <= 60, !current.refreshToken.isEmpty {
            try await refreshToken(using: current.refreshToken)
            guard let refreshed = getSession() else {
                throw OnlineError.notAuthenticated
            }
            return refreshed.accessToken
        }
        return current.accessToken
    }

    private func refreshToken(using refreshToken: String) async throws {
        let req = try makeRequest(
            path: "/auth/v1/token",
            queryItems: [URLQueryItem(name: "grant_type", value: "refresh_token")],
            method: "POST",
            body: ["refresh_token": refreshToken],
            accessToken: nil
        )
        let response = try await transport.send(req)
        updateClockOffset(from: response)
        let auth = try decodeAuthResponse(response)
        let existingGuest = getSession()?.isGuest ?? false
        let persisted = try makePersistedSession(from: auth, fallbackGuest: existingGuest)
        setSession(persisted, persist: true)
    }

    private func makeRequest(
        path: String,
        queryItems: [URLQueryItem] = [],
        method: String,
        body: [String: Any]?,
        accessToken: String?
    ) throws -> URLRequest {
        var baseString = config.url.absoluteString
        while baseString.hasSuffix("/") {
            baseString.removeLast()
        }
        guard var components = URLComponents(string: baseString + path) else {
            throw OnlineError.network("Invalid endpoint URL for \(path)")
        }
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw OnlineError.network("Could not compose URL for \(path)")
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        }
        return request
    }

    private func decodeAuthResponse(_ response: HTTPResponse) throws -> GoTrueAuthResponseDTO {
        try throwIfError(response)
        return try decodeJSON(GoTrueAuthResponseDTO.self, from: response.data)
    }

    private func makePersistedSession(
        from dto: GoTrueAuthResponseDTO,
        fallbackGuest: Bool
    ) throws -> PersistedSession {
        guard let accessToken = dto.accessToken,
              let refreshToken = dto.refreshToken,
              let user = dto.user
        else {
            throw OnlineError.decoding("Auth response missing access_token, refresh_token, or user")
        }

        let expiresAt: Date
        if let epoch = dto.expiresAt {
            expiresAt = Date(timeIntervalSince1970: epoch)
        } else if let seconds = dto.expiresIn {
            expiresAt = Date().addingTimeInterval(seconds)
        } else {
            expiresAt = Date().addingTimeInterval(3600)
        }

        let isGuestUser: Bool
        if let anon = user.isAnonymous {
            isGuestUser = anon
        } else if let email = user.email, !email.isEmpty {
            isGuestUser = false
        } else {
            isGuestUser = fallbackGuest
        }

        return PersistedSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: expiresAt,
            userID: user.id,
            isGuest: isGuestUser,
            email: user.email
        )
    }

    private func decodeJSON<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try DateParsing.makeDecoder().decode(type, from: data)
        } catch {
            throw OnlineError.decoding(error.localizedDescription)
        }
    }

    private func throwIfError(_ response: HTTPResponse) throws {
        guard (200...299).contains(response.statusCode) else {
            if let structured = try? JSONDecoder().decode(StructuredErrorEnvelopeDTO.self, from: response.data) {
                if response.statusCode == 401 && structured.error.code == "UNAUTHORIZED" {
                    throw OnlineError.notAuthenticated
                }
                throw OnlineError.server(code: structured.error.code, message: structured.error.message)
            }
            if let flat = try? JSONDecoder().decode(FlatErrorEnvelopeDTO.self, from: response.data) {
                let code = flat.errorCode ?? flat.code ?? flat.error ?? "HTTP_\(response.statusCode)"
                let msg = flat.message ?? flat.msg ?? flat.errorDescription ?? "Server returned status \(response.statusCode)"
                throw OnlineError.server(code: code, message: msg)
            }
            if response.statusCode == 401 {
                throw OnlineError.notAuthenticated
            }
            let rawText = String(data: response.data, encoding: .utf8) ?? ""
            throw OnlineError.server(
                code: "HTTP_\(response.statusCode)",
                message: rawText.isEmpty ? "HTTP \(response.statusCode)" : rawText
            )
        }
    }

    private func getSession() -> PersistedSession? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return session
    }

    private func setSession(_ newSession: PersistedSession, persist: Bool) {
        stateLock.lock()
        session = newSession
        stateLock.unlock()
        if persist, let encoded = try? DateParsing.makeEncoder().encode(newSession) {
            tokenStore.save(encoded)
        }
    }

    private func clearLocalSession() {
        stateLock.lock()
        session = nil
        stateLock.unlock()
        tokenStore.clear()
    }

    private func setClockOffset(_ offset: TimeInterval) {
        stateLock.lock()
        _serverClockOffset = offset
        stateLock.unlock()
    }

    private func updateClockOffset(from response: HTTPResponse) {
        if let dateHeader = response.header(named: "Date"),
           let serverDate = DateParsing.parseHTTPDate(dateHeader) {
            setClockOffset(serverDate.timeIntervalSince(Date()))
        }
    }
}
