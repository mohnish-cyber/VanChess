import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - Phoenix Realtime Protocol Parser (cross-platform, unit-testable)

enum PhoenixEvent: Equatable {
    case joinReply(ok: Bool)
    case gameRecord(OnlineGame)
    case presenceState(Set<UUID>)
    case presenceDiff(joins: Set<UUID>, leaves: Set<UUID>)
    case ignored
}

enum PhoenixRealtimeProtocol {
    static func websocketURL(for config: OnlineConfig) -> URL? {
        guard var comps = URLComponents(url: config.url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        comps.scheme = (comps.scheme?.lowercased() == "http") ? "ws" : "wss"
        var path = comps.path
        while path.hasSuffix("/") { path.removeLast() }
        comps.path = path + "/realtime/v1/websocket"
        comps.queryItems = [
            URLQueryItem(name: "apikey", value: config.anonKey),
            URLQueryItem(name: "vsn", value: "1.0.0"),
        ]
        return comps.url
    }

    static func joinMessage(
        topic: String,
        gameID: UUID,
        userID: UUID?,
        accessToken: String,
        ref: String
    ) -> String? {
        let payload: [String: Any] = [
            "config": [
                "broadcast": ["self": false],
                "presence": ["key": userID?.uuidString.lowercased() ?? ""],
                "postgres_changes": [
                    [
                        "event": "*",
                        "schema": "public",
                        "table": "games",
                        "filter": "id=eq.\(gameID.uuidString.lowercased())",
                    ]
                ],
            ],
            "access_token": accessToken,
        ]
        let frame: [String: Any] = [
            "topic": topic,
            "event": "phx_join",
            "payload": payload,
            "ref": ref,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: frame) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func heartbeatMessage(ref: String) -> String? {
        let frame: [String: Any] = [
            "topic": "phoenix",
            "event": "heartbeat",
            "payload": [String: Any](),
            "ref": ref,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: frame) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func presenceTrackMessage(topic: String, userID: UUID, ref: String) -> String? {
        let frame: [String: Any] = [
            "topic": topic,
            "event": "presence",
            "payload": [
                "type": "presence",
                "event": "track",
                "payload": [
                    "user_id": userID.uuidString.lowercased(),
                    "online_at": DateParsing.formatISO8601(Date()),
                ],
            ],
            "ref": ref,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: frame) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func parseMessage(_ text: String) -> PhoenixEvent {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let event = json["event"] as? String
        else {
            return .ignored
        }

        let payload = json["payload"] as? [String: Any] ?? [:]

        switch event {
        case "phx_reply":
            let status = payload["status"] as? String
            return .joinReply(ok: status == "ok")

        case "postgres_changes":
            // Supabase Realtime wraps the changed row under payload.data.record (v2) or payload.record (v1).
            let recordObj: Any?
            if let innerData = payload["data"] as? [String: Any], let rec = innerData["record"] {
                recordObj = rec
            } else {
                recordObj = payload["record"]
            }
            guard let recordDict = recordObj as? [String: Any],
                  let recData = try? JSONSerialization.data(withJSONObject: recordDict),
                  let game = try? DateParsing.makeDecoder().decode(OnlineGame.self, from: recData)
            else {
                return .ignored
            }
            return .gameRecord(game)

        case "presence_state":
            return .presenceState(extractUUIDs(from: payload))

        case "presence_diff":
            let joins = extractUUIDs(from: payload["joins"] as? [String: Any] ?? [:])
            let leaves = extractUUIDs(from: payload["leaves"] as? [String: Any] ?? [:])
            return .presenceDiff(joins: joins, leaves: leaves)

        default:
            return .ignored
        }
    }

    static func reconnectDelay(attempt: Int, base: TimeInterval = 1.0, maxDelay: TimeInterval = 30.0) -> TimeInterval {
        let clamped = max(0, min(attempt, 10))
        return min(maxDelay, base * pow(2.0, Double(clamped)))
    }

    private static func extractUUIDs(from dict: [String: Any]) -> Set<UUID> {
        var result = Set<UUID>()
        for (key, value) in dict {
            if let uuid = UUID(uuidString: key) {
                result.insert(uuid)
            }
            if let entry = value as? [String: Any],
               let metas = entry["metas"] as? [[String: Any]] {
                for meta in metas {
                    if let uidStr = meta["user_id"] as? String, let uuid = UUID(uuidString: uidStr) {
                        result.insert(uuid)
                    }
                }
            }
        }
        return result
    }
}

// MARK: - OnlineSubscription

public final class OnlineSubscription: @unchecked Sendable {
    private weak var session: OnlineSession?
    private let gameID: UUID
    private let onUpdate: (OnlineGame) -> Void
    private let onPresence: (Set<UUID>) -> Void
    private let onConnectionChange: (Bool) -> Void

    private let lock = NSLock()
    private var isCancelled = false
    private var isWebSocketConnected = false
    private var lastReportedConnection: Bool?
    private var lastDeliveredGame: OnlineGame?
    private var presentUsers: Set<UUID> = []
    private var refCounter = 0

    private var pollingTask: Task<Void, Never>?
    #if canImport(Darwin)
    private var wsTask: URLSessionWebSocketTask?
    private var wsSession: URLSession?
    private var wsLoopTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectAttempt = 0
    #endif

    init(
        session: OnlineSession,
        gameID: UUID,
        onUpdate: @escaping (OnlineGame) -> Void,
        onPresence: @escaping (Set<UUID>) -> Void,
        onConnectionChange: @escaping (Bool) -> Void
    ) {
        self.session = session
        self.gameID = gameID
        self.onUpdate = onUpdate
        self.onPresence = onPresence
        self.onConnectionChange = onConnectionChange

        startPollingLoop()
        #if canImport(Darwin)
        if session.realtimeEnabled {
            startWebSocketLoop()
        }
        #endif
    }

    deinit {
        cancel()
    }

    public func cancel() {
        lock.lock()
        if isCancelled {
            lock.unlock()
            return
        }
        isCancelled = true
        let poll = pollingTask
        pollingTask = nil
        #if canImport(Darwin)
        let ws = wsTask
        let wsSess = wsSession
        let wsLoop = wsLoopTask
        let hb = heartbeatTask
        wsTask = nil
        wsSession = nil
        wsLoopTask = nil
        heartbeatTask = nil
        #endif
        lock.unlock()

        poll?.cancel()
        #if canImport(Darwin)
        hb?.cancel()
        wsLoop?.cancel()
        ws?.cancel(with: .normalClosure, reason: nil)
        wsSess?.invalidateAndCancel()
        #endif
    }

    // MARK: - Polling Fallback (always active on Linux and whenever WS is disconnected)

    private func startPollingLoop() {
        let task = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled && !self.cancelled {
                guard let session = self.session else { break }

                let wsActive = self.wsConnected
                if !wsActive {
                    do {
                        let game = try await session.fetchGame(id: self.gameID)
                        if self.cancelled { break }
                        self.reportConnection(true)
                        self.deliverGameIfChanged(game)
                        if let uid = session.currentUserID {
                            self.updateFallbackPresence(localUserID: uid)
                        }
                    } catch {
                        if self.cancelled { break }
                        self.reportConnection(false)
                    }
                }

                let interval = session.pollInterval
                let nanos = UInt64(max(0.05, interval) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanos)
            }
        }
        lock.lock()
        pollingTask = task
        lock.unlock()
    }

    // MARK: - Darwin Phoenix WebSocket with Exponential Backoff

    #if canImport(Darwin)
    private func startWebSocketLoop() {
        let task = Task { [weak self] in
            guard let self else { return }
            let topic = "realtime:game:\(self.gameID.uuidString.lowercased())"

            while !Task.isCancelled && !self.cancelled {
                guard let session = self.session,
                      let wsURL = PhoenixRealtimeProtocol.websocketURL(for: session.config)
                else {
                    break
                }

                let token: String
                do {
                    token = try await session.validAccessToken()
                } catch {
                    self.setWSConnected(false)
                    let delay = self.nextBackoffDelay()
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    continue
                }

                let urlSession = URLSession(configuration: .default)
                let socket = urlSession.webSocketTask(with: wsURL)
                self.lock.withLock {
                    self.wsSession = urlSession
                    self.wsTask = socket
                }

                socket.resume()

                if let joinText = PhoenixRealtimeProtocol.joinMessage(
                    topic: topic,
                    gameID: self.gameID,
                    userID: session.currentUserID,
                    accessToken: token,
                    ref: self.nextRef()
                ) {
                    try? await socket.send(.string(joinText))
                }

                self.startHeartbeat(socket: socket)

                // Receive loop
                var disconnected = false
                while !disconnected && !Task.isCancelled && !self.cancelled {
                    do {
                        let message = try await socket.receive()
                        let text: String?
                        switch message {
                        case .string(let s): text = s
                        case .data(let d): text = String(data: d, encoding: .utf8)
                        @unknown default: text = nil
                        }
                        if let text {
                            await self.handlePhoenixFrame(text, topic: topic, socket: socket)
                        }
                    } catch {
                        disconnected = true
                    }
                }

                self.stopHeartbeat()
                socket.cancel(with: .goingAway, reason: nil)
                urlSession.invalidateAndCancel()

                if self.cancelled { break }
                self.setWSConnected(false)
                self.reportConnection(false)

                let delay = self.nextBackoffDelay()
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
        lock.withLock {
            wsLoopTask = task
        }
    }

    private func startHeartbeat(socket: URLSessionWebSocketTask) {
        stopHeartbeat()
        let hb = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 25_000_000_000)
                guard let self, !self.cancelled else { break }
                if let msg = PhoenixRealtimeProtocol.heartbeatMessage(ref: self.nextRef()) {
                    try? await socket.send(.string(msg))
                }
            }
        }
        lock.withLock {
            heartbeatTask = hb
        }
    }

    private func stopHeartbeat() {
        let hb = lock.withLock { () -> Task<Void, Never>? in
            let current = heartbeatTask
            heartbeatTask = nil
            return current
        }
        hb?.cancel()
    }

    private func handlePhoenixFrame(
        _ text: String,
        topic: String,
        socket: URLSessionWebSocketTask
    ) async {
        guard let session = self.session, !self.cancelled else { return }

        switch PhoenixRealtimeProtocol.parseMessage(text) {
        case .joinReply(let ok):
            if ok {
                lock.withLock {
                    reconnectAttempt = 0
                    isWebSocketConnected = true
                }
                reportConnection(true)

                if let uid = session.currentUserID,
                   let trackMsg = PhoenixRealtimeProtocol.presenceTrackMessage(
                       topic: topic,
                       userID: uid,
                       ref: nextRef()
                   ) {
                    try? await socket.send(.string(trackMsg))
                }
                // Sync immediately on connect to close any gap during reconnect.
                if let synced = try? await session.fetchGame(id: gameID) {
                    deliverGameIfChanged(synced)
                }
            }

        case .gameRecord(var game):
            // Realtime Postgres CDC records omit joined profile names/ratings; preserve cached values
            // or trigger a quick sync if a player just joined.
            let previous = lock.withLock { lastDeliveredGame }
            if game.whiteName == nil, let prev = previous, prev.whiteID == game.whiteID {
                game.whiteName = prev.whiteName
                game.whiteRating = prev.whiteRating
            }
            if game.blackName == nil, let prev = previous, prev.blackID == game.blackID {
                game.blackName = prev.blackName
                game.blackRating = prev.blackRating
            }
            if (game.whiteID != nil && game.whiteName == nil) || (game.blackID != nil && game.blackName == nil) {
                if let synced = try? await session.fetchGame(id: gameID) {
                    deliverGameIfChanged(synced)
                    return
                }
            }
            deliverGameIfChanged(game)

        case .presenceState(let users):
            lock.withLock {
                presentUsers = users
            }
            onPresence(users)

        case .presenceDiff(let joins, let leaves):
            let snapshot = lock.withLock { () -> Set<UUID> in
                presentUsers.formUnion(joins)
                presentUsers.subtract(leaves)
                return presentUsers
            }
            onPresence(snapshot)

        case .ignored:
            break
        }
    }

    private func setWSConnected(_ connected: Bool) {
        lock.lock()
        isWebSocketConnected = connected
        lock.unlock()
    }

    private func nextBackoffDelay() -> TimeInterval {
        lock.lock()
        let attempt = reconnectAttempt
        reconnectAttempt += 1
        lock.unlock()
        return PhoenixRealtimeProtocol.reconnectDelay(attempt: attempt)
    }
    #endif

    // MARK: - Helpers

    private var cancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isCancelled
    }

    private var wsConnected: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isWebSocketConnected
    }

    private func nextRef() -> String {
        lock.lock()
        defer { lock.unlock() }
        refCounter += 1
        return String(refCounter)
    }

    private func reportConnection(_ connected: Bool) {
        lock.lock()
        if isCancelled || lastReportedConnection == connected {
            lock.unlock()
            return
        }
        lastReportedConnection = connected
        lock.unlock()
        onConnectionChange(connected)
    }

    private func deliverGameIfChanged(_ game: OnlineGame) {
        lock.lock()
        if isCancelled {
            lock.unlock()
            return
        }
        let changed: Bool
        if let prev = lastDeliveredGame {
            changed =
                prev.status != game.status ||
                prev.ply != game.ply ||
                prev.fen != game.fen ||
                prev.whiteID != game.whiteID ||
                prev.blackID != game.blackID ||
                prev.drawOfferBy != game.drawOfferBy ||
                prev.rematchOfferBy != game.rematchOfferBy ||
                prev.rematchGameID != game.rematchGameID ||
                prev.result != game.result ||
                prev.endReason != game.endReason ||
                prev.whiteMsLeft != game.whiteMsLeft ||
                prev.blackMsLeft != game.blackMsLeft ||
                prev.updatedAt != game.updatedAt
        } else {
            changed = true
        }
        if changed {
            lastDeliveredGame = game
        }
        lock.unlock()

        if changed {
            onUpdate(game)
        }
    }

    private func updateFallbackPresence(localUserID: UUID) {
        lock.lock()
        if isCancelled || presentUsers.contains(localUserID) {
            lock.unlock()
            return
        }
        presentUsers.insert(localUserID)
        let snapshot = presentUsers
        lock.unlock()
        onPresence(snapshot)
    }
}
