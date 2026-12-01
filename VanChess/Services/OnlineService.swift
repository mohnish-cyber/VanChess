//
//  OnlineService.swift
//  Van Chess
//

import Foundation
import VanChessOnline

@MainActor
final class OnlineService: ObservableObject {
    @Published private(set) var isConfigured: Bool
    @Published private(set) var isSignedIn: Bool = false
    @Published private(set) var isGuest: Bool = true
    @Published private(set) var currentUserID: UUID?
    @Published private(set) var profile: OnlineProfile?
    @Published private(set) var leaderboard: [OnlineProfile] = []
    @Published private(set) var onlineMatches: [OnlineGame] = []
    @Published private(set) var activeGames: [OnlineGame] = []
    @Published private(set) var isLoading: Bool = false
    @Published var errorMessage: String?

    private(set) var session: OnlineSession?
    private var heartbeatTask: Task<Void, Never>?

    init(config: OnlineConfig? = OnlineConfig.load(from: .main)) {
        if let config = config {
            self.isConfigured = true
            #if canImport(Security)
            let tokenStore: TokenStore = KeychainTokenStore(service: "com.vanchess.game.session")
            #else
            let tokenStore: TokenStore = UserDefaultsTokenStore(key: "vc.online.session")
            #endif
            self.session = OnlineSession(config: config, tokenStore: tokenStore)
        } else {
            self.isConfigured = false
            self.session = nil
        }
    }

    var serverClockOffset: TimeInterval {
        session?.serverClockOffset ?? 0
    }

    func bootstrap() async {
        guard let session = session else { return }
        let restored = await session.restoreSession()
        syncAuthFlags()
        if restored {
            await refreshProfileAndGames()
            startHeartbeat()
        }
    }

    func ensureSignedIn() async throws {
        guard let session = session else {
            throw OnlineError.notConfigured
        }
        if !session.isSignedIn {
            try await session.signInAsGuest()
            syncAuthFlags()
            startHeartbeat()
        }
        if profile == nil {
            profile = try? await session.myProfile()
        }
    }

    func signInAsGuest() async {
        guard let session = session else {
            errorMessage = "Online service is not configured."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await session.signInAsGuest()
            syncAuthFlags()
            await refreshProfileAndGames()
            startHeartbeat()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func register(email: String, password: String) async -> Bool {
        guard let session = session else {
            errorMessage = "Online service is not configured."
            return false
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            if !session.isSignedIn {
                try await session.signInAsGuest()
            }
            try await session.register(email: email, password: password)
            syncAuthFlags()
            await refreshProfileAndGames()
            startHeartbeat()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func signIn(email: String, password: String) async -> Bool {
        guard let session = session else {
            errorMessage = "Online service is not configured."
            return false
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await session.signIn(email: email, password: password)
            syncAuthFlags()
            await refreshProfileAndGames()
            startHeartbeat()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func signOut() async {
        stopHeartbeat()
        await session?.signOut()
        syncAuthFlags()
        profile = nil
        activeGames = []
        onlineMatches = []
    }

    func updateUsername(_ name: String) async -> Bool {
        guard let session = session else { return false }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await ensureSignedIn()
            profile = try await session.setUsername(name)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func refreshProfileAndGames() async {
        guard let session = session, session.isSignedIn else { return }
        do {
            profile = try await session.myProfile()
            activeGames = try await session.activeGames()
            onlineMatches = try await session.matchHistory(limit: 50)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refreshLeaderboard(limit: Int = 50) async {
        guard let session = session else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            if !session.isSignedIn {
                try await session.signInAsGuest()
                syncAuthFlags()
            }
            leaderboard = try await session.leaderboard(limit: limit)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func findMatch(initialSeconds: Int, incrementSeconds: Int) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        try await ensureSignedIn()
        return try await session.findMatch(initialSeconds: initialSeconds, incrementSeconds: incrementSeconds)
    }

    func cancelMatchmaking() async {
        try? await session?.cancelMatchmaking()
    }

    func createPrivateRoom(initialSeconds: Int, incrementSeconds: Int, colorPreference: String) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        try await ensureSignedIn()
        return try await session.createPrivateRoom(
            initialSeconds: initialSeconds,
            incrementSeconds: incrementSeconds,
            colorPreference: colorPreference
        )
    }

    func joinRoom(code: String) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        try await ensureSignedIn()
        return try await session.joinRoom(code: code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
    }

    func fetchGame(id: UUID) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        return try await session.fetchGame(id: id)
    }

    func submitMove(gameID: UUID, uci: String, expectedPly: Int) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        return try await session.submitMove(gameID: gameID, uci: uci, expectedPly: expectedPly)
    }

    func resign(gameID: UUID) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        return try await session.resign(gameID: gameID)
    }

    func offerDraw(gameID: UUID) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        return try await session.offerDraw(gameID: gameID)
    }

    func respondDraw(gameID: UUID, accept: Bool) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        return try await session.respondDraw(gameID: gameID, accept: accept)
    }

    func claimTimeout(gameID: UUID) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        return try await session.claimTimeout(gameID: gameID)
    }

    func abort(gameID: UUID) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        return try await session.abort(gameID: gameID)
    }

    func requestRematch(gameID: UUID) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        return try await session.requestRematch(gameID: gameID)
    }

    func respondRematch(gameID: UUID, accept: Bool) async throws -> OnlineGame {
        guard let session = session else { throw OnlineError.notConfigured }
        return try await session.respondRematch(gameID: gameID, accept: accept)
    }

    func subscribe(
        gameID: UUID,
        onUpdate: @escaping @MainActor (OnlineGame) -> Void,
        onPresence: @escaping @MainActor (Set<UUID>) -> Void,
        onConnectionChange: @escaping @MainActor (Bool) -> Void
    ) -> OnlineSubscription? {
        guard let session = session else { return nil }
        return session.subscribe(
            gameID: gameID,
            onUpdate: { game in
                Task { @MainActor in onUpdate(game) }
            },
            onPresence: { users in
                Task { @MainActor in onPresence(users) }
            },
            onConnectionChange: { connected in
                Task { @MainActor in onConnectionChange(connected) }
            }
        )
    }

    func sendHeartbeat() async {
        guard let session = session, session.isSignedIn else { return }
        await session.heartbeat()
    }

    func startHeartbeat() {
        heartbeatTask?.cancel()
        guard session != nil else { return }
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sendHeartbeat()
                try? await Task.sleep(nanoseconds: 25_000_000_000)
            }
        }
    }

    func stopHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
    }

    private func syncAuthFlags() {
        isSignedIn = session?.isSignedIn ?? false
        isGuest = session?.isGuest ?? true
        currentUserID = session?.currentUserID
    }
}
