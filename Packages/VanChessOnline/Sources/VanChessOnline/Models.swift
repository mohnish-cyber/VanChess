import Foundation

// MARK: - Error

public enum OnlineError: Error, LocalizedError, Equatable, Sendable {
    case notConfigured
    case notAuthenticated
    case network(String)
    case server(code: String, message: String)
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Online service is not configured."
        case .notAuthenticated:
            return "You must be signed in to perform this action."
        case .network(let detail):
            return "Network error: \(detail)"
        case .server(_, let message):
            return message
        case .decoding(let detail):
            return "Failed to decode server response: \(detail)"
        }
    }
}

// MARK: - ISO-8601 Date Utilities

enum DateParsing {
    private static let lock = NSLock()

    private static let isoWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoBasic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let postgresMicros: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSSXXXXX"
        return f
    }()

    private static let postgresSpace: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSSXXXXX"
        return f
    }()

    private static let httpDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f
    }()

    static func parseISO8601(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        lock.lock()
        defer { lock.unlock() }

        if let d = isoWithFractional.date(from: trimmed) { return d }
        if let d = isoBasic.date(from: trimmed) { return d }
        if let d = postgresMicros.date(from: trimmed) { return d }
        if let d = postgresSpace.date(from: trimmed) { return d }

        // Normalize Postgres "+00" short timezone suffix if present
        if trimmed.hasSuffix("+00") {
            let normalized = trimmed + ":00"
            if let d = isoWithFractional.date(from: normalized) { return d }
            if let d = isoBasic.date(from: normalized) { return d }
            if let d = postgresMicros.date(from: normalized) { return d }
        }
        return nil
    }

    static func formatISO8601(_ date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return isoWithFractional.string(from: date)
    }

    static func parseHTTPDate(_ value: String) -> Date? {
        lock.lock()
        defer { lock.unlock() }
        return httpDate.date(from: value)
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            if let str = try? container.decode(String.self) {
                if let date = DateParsing.parseISO8601(str) {
                    return date
                }
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid ISO-8601 date string: \(str)"
                )
            }
            if let seconds = try? container.decode(Double.self) {
                return Date(timeIntervalSince1970: seconds)
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Expected ISO-8601 string or epoch timestamp"
            )
        }
        return decoder
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(DateParsing.formatISO8601(date))
        }
        return encoder
    }
}

// MARK: - Profile

public struct OnlineProfile: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var username: String
    public var rating: Int
    public var gamesPlayed: Int
    public var wins: Int
    public var losses: Int
    public var draws: Int
    public var isGuest: Bool
    public var lastSeen: Date?

    /// True if `lastSeen` is within the last 60 seconds.
    public var isOnline: Bool {
        guard let lastSeen else { return false }
        return Date().timeIntervalSince(lastSeen) <= 60.0
    }

    public init(
        id: UUID,
        username: String,
        rating: Int = 1200,
        gamesPlayed: Int = 0,
        wins: Int = 0,
        losses: Int = 0,
        draws: Int = 0,
        isGuest: Bool = true,
        lastSeen: Date? = nil
    ) {
        self.id = id
        self.username = username
        self.rating = rating
        self.gamesPlayed = gamesPlayed
        self.wins = wins
        self.losses = losses
        self.draws = draws
        self.isGuest = isGuest
        self.lastSeen = lastSeen
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case username
        case rating
        case gamesPlayed = "games_played"
        case wins
        case losses
        case draws
        case isGuest = "is_guest"
        case lastSeen = "last_seen"
    }
}

// MARK: - Game

public enum OnlineGameStatus: String, Codable, Hashable, Sendable {
    case waiting
    case active
    case finished
    case aborted
}

public struct OnlineGame: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var roomCode: String?
    public var isPrivate: Bool
    public var status: OnlineGameStatus
    public var whiteID: UUID?
    public var blackID: UUID?
    public var whiteName: String?
    public var blackName: String?
    public var whiteRating: Int?
    public var blackRating: Int?
    public var initialSeconds: Int
    public var incrementSeconds: Int
    public var fen: String
    public var moves: [String]
    public var ply: Int
    public var whiteMsLeft: Int
    public var blackMsLeft: Int
    public var turnStartedAt: Date?
    public var serverNow: Date?
    public var result: String?
    public var endReason: String?
    public var drawOfferBy: UUID?
    public var rematchOfferBy: UUID?
    public var rematchGameID: UUID?
    public var whiteRatingDelta: Int?
    public var blackRatingDelta: Int?
    public var createdAt: Date?
    public var updatedAt: Date?

    public init(
        id: UUID,
        roomCode: String? = nil,
        isPrivate: Bool = false,
        status: OnlineGameStatus = .waiting,
        whiteID: UUID? = nil,
        blackID: UUID? = nil,
        whiteName: String? = nil,
        blackName: String? = nil,
        whiteRating: Int? = nil,
        blackRating: Int? = nil,
        initialSeconds: Int = 300,
        incrementSeconds: Int = 0,
        fen: String = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",
        moves: [String] = [],
        ply: Int = 0,
        whiteMsLeft: Int = 300_000,
        blackMsLeft: Int = 300_000,
        turnStartedAt: Date? = nil,
        serverNow: Date? = nil,
        result: String? = nil,
        endReason: String? = nil,
        drawOfferBy: UUID? = nil,
        rematchOfferBy: UUID? = nil,
        rematchGameID: UUID? = nil,
        whiteRatingDelta: Int? = nil,
        blackRatingDelta: Int? = nil,
        createdAt: Date? = nil,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.roomCode = roomCode
        self.isPrivate = isPrivate
        self.status = status
        self.whiteID = whiteID
        self.blackID = blackID
        self.whiteName = whiteName
        self.blackName = blackName
        self.whiteRating = whiteRating
        self.blackRating = blackRating
        self.initialSeconds = initialSeconds
        self.incrementSeconds = incrementSeconds
        self.fen = fen
        self.moves = moves
        self.ply = ply
        self.whiteMsLeft = whiteMsLeft
        self.blackMsLeft = blackMsLeft
        self.turnStartedAt = turnStartedAt
        self.serverNow = serverNow
        self.result = result
        self.endReason = endReason
        self.drawOfferBy = drawOfferBy
        self.rematchOfferBy = rematchOfferBy
        self.rematchGameID = rematchGameID
        self.whiteRatingDelta = whiteRatingDelta
        self.blackRatingDelta = blackRatingDelta
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public func color(of user: UUID) -> String? {
        if whiteID == user { return "white" }
        if blackID == user { return "black" }
        return nil
    }

    /// Display-only live clock remaining in milliseconds for either side, adjusted by `serverOffset` (`serverNow - clientNow`).
    public func liveMsLeft(white: Bool, clientNow: Date, serverOffset: TimeInterval) -> Int {
        guard initialSeconds > 0 else { return 0 }
        let base = max(0, white ? whiteMsLeft : blackMsLeft)
        guard status == .active else { return base }

        let fenParts = fen.split(separator: " ")
        let isWhiteTurn: Bool
        if fenParts.count >= 2 {
            isWhiteTurn = fenParts[1] == "w"
        } else {
            isWhiteTurn = (ply % 2 == 0)
        }

        guard white == isWhiteTurn, let turnStartedAt else {
            return base
        }

        let estimatedServerNow = clientNow.addingTimeInterval(serverOffset)
        let elapsedSeconds = max(0, estimatedServerNow.timeIntervalSince(turnStartedAt))
        let elapsedMs = Int((elapsedSeconds * 1000.0).rounded(.down))
        return max(0, base - elapsedMs)
    }

    private struct EmbeddedPlayer: Decodable {
        let username: String?
        let rating: Int?
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case roomCode = "room_code"
        case isPrivate = "is_private"
        case status
        case whiteID = "white_id"
        case blackID = "black_id"
        case whiteName = "white_name"
        case blackName = "black_name"
        case whiteRating = "white_rating"
        case blackRating = "black_rating"
        case white
        case black
        case initialSeconds = "initial_seconds"
        case incrementSeconds = "increment_seconds"
        case fen
        case moves
        case ply
        case whiteMsLeft = "white_ms_left"
        case blackMsLeft = "black_ms_left"
        case turnStartedAt = "turn_started_at"
        case serverNow = "server_now"
        case result
        case endReason = "end_reason"
        case drawOfferBy = "draw_offer_by"
        case rematchOfferBy = "rematch_offer_by"
        case rematchGameID = "rematch_game_id"
        case whiteRatingDelta = "white_rating_delta"
        case blackRatingDelta = "black_rating_delta"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        roomCode = try c.decodeIfPresent(String.self, forKey: .roomCode)
        isPrivate = try c.decodeIfPresent(Bool.self, forKey: .isPrivate) ?? false
        status = try c.decode(OnlineGameStatus.self, forKey: .status)
        whiteID = try c.decodeIfPresent(UUID.self, forKey: .whiteID)
        blackID = try c.decodeIfPresent(UUID.self, forKey: .blackID)

        let embeddedWhite = try? c.decodeIfPresent(EmbeddedPlayer.self, forKey: .white)
        let embeddedBlack = try? c.decodeIfPresent(EmbeddedPlayer.self, forKey: .black)

        whiteName = try c.decodeIfPresent(String.self, forKey: .whiteName) ?? embeddedWhite?.username
        blackName = try c.decodeIfPresent(String.self, forKey: .blackName) ?? embeddedBlack?.username
        whiteRating = try c.decodeIfPresent(Int.self, forKey: .whiteRating) ?? embeddedWhite?.rating
        blackRating = try c.decodeIfPresent(Int.self, forKey: .blackRating) ?? embeddedBlack?.rating

        initialSeconds = try c.decode(Int.self, forKey: .initialSeconds)
        incrementSeconds = try c.decodeIfPresent(Int.self, forKey: .incrementSeconds) ?? 0
        fen = try c.decode(String.self, forKey: .fen)
        moves = try c.decodeIfPresent([String].self, forKey: .moves) ?? []
        ply = try c.decodeIfPresent(Int.self, forKey: .ply) ?? moves.count
        whiteMsLeft = try c.decodeIfPresent(Int.self, forKey: .whiteMsLeft) ?? (initialSeconds * 1000)
        blackMsLeft = try c.decodeIfPresent(Int.self, forKey: .blackMsLeft) ?? (initialSeconds * 1000)
        turnStartedAt = try c.decodeIfPresent(Date.self, forKey: .turnStartedAt)
        serverNow = try c.decodeIfPresent(Date.self, forKey: .serverNow)
        result = try c.decodeIfPresent(String.self, forKey: .result)
        endReason = try c.decodeIfPresent(String.self, forKey: .endReason)
        drawOfferBy = try c.decodeIfPresent(UUID.self, forKey: .drawOfferBy)
        rematchOfferBy = try c.decodeIfPresent(UUID.self, forKey: .rematchOfferBy)
        rematchGameID = try c.decodeIfPresent(UUID.self, forKey: .rematchGameID)
        whiteRatingDelta = try c.decodeIfPresent(Int.self, forKey: .whiteRatingDelta)
        blackRatingDelta = try c.decodeIfPresent(Int.self, forKey: .blackRatingDelta)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(roomCode, forKey: .roomCode)
        try c.encode(isPrivate, forKey: .isPrivate)
        try c.encode(status, forKey: .status)
        try c.encodeIfPresent(whiteID, forKey: .whiteID)
        try c.encodeIfPresent(blackID, forKey: .blackID)
        try c.encodeIfPresent(whiteName, forKey: .whiteName)
        try c.encodeIfPresent(blackName, forKey: .blackName)
        try c.encodeIfPresent(whiteRating, forKey: .whiteRating)
        try c.encodeIfPresent(blackRating, forKey: .blackRating)
        try c.encode(initialSeconds, forKey: .initialSeconds)
        try c.encode(incrementSeconds, forKey: .incrementSeconds)
        try c.encode(fen, forKey: .fen)
        try c.encode(moves, forKey: .moves)
        try c.encode(ply, forKey: .ply)
        try c.encode(whiteMsLeft, forKey: .whiteMsLeft)
        try c.encode(blackMsLeft, forKey: .blackMsLeft)
        try c.encodeIfPresent(turnStartedAt, forKey: .turnStartedAt)
        try c.encodeIfPresent(serverNow, forKey: .serverNow)
        try c.encodeIfPresent(result, forKey: .result)
        try c.encodeIfPresent(endReason, forKey: .endReason)
        try c.encodeIfPresent(drawOfferBy, forKey: .drawOfferBy)
        try c.encodeIfPresent(rematchOfferBy, forKey: .rematchOfferBy)
        try c.encodeIfPresent(rematchGameID, forKey: .rematchGameID)
        try c.encodeIfPresent(whiteRatingDelta, forKey: .whiteRatingDelta)
        try c.encodeIfPresent(blackRatingDelta, forKey: .blackRatingDelta)
        try c.encodeIfPresent(createdAt, forKey: .createdAt)
        try c.encodeIfPresent(updatedAt, forKey: .updatedAt)
    }
}
