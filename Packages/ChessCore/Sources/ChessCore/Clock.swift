import Foundation

/// Chess time control specification (initial time + Fischer increment per move).
public struct TimeControl: Codable, Hashable, Identifiable, Sendable {
    /// Initial time per player in seconds. `0` indicates unlimited time.
    public var initialSeconds: Int
    /// Fischer increment added after each move in seconds.
    public var incrementSeconds: Int

    public init(initialSeconds: Int, incrementSeconds: Int = 0) {
        self.initialSeconds = max(0, initialSeconds)
        self.incrementSeconds = max(0, incrementSeconds)
    }

    public var id: String {
        isUnlimited ? "unlimited" : "\(initialSeconds)+\(incrementSeconds)"
    }

    public var isUnlimited: Bool {
        initialSeconds <= 0
    }

    public var displayName: String {
        if isUnlimited { return "Unlimited" }
        if initialSeconds % 60 == 0 {
            return "\(initialSeconds / 60)+\(incrementSeconds)"
        }
        if initialSeconds < 60 {
            return "\(initialSeconds)s+\(incrementSeconds)"
        }
        return "\(initialSeconds / 60)m\(initialSeconds % 60)s+\(incrementSeconds)"
    }

    /// Standard chess category based on estimated 40-move game duration (`initial + 40 * increment`).
    public var category: String {
        if isUnlimited { return "Unlimited" }
        let estimated = initialSeconds + 40 * incrementSeconds
        if estimated < 180 { return "Bullet" }
        if estimated < 600 { return "Blitz" }
        if estimated < 1800 { return "Rapid" }
        return "Classical"
    }

    public static let bullet1     = TimeControl(initialSeconds: 60, incrementSeconds: 0)
    public static let bullet2     = TimeControl(initialSeconds: 120, incrementSeconds: 0)
    public static let blitz3      = TimeControl(initialSeconds: 180, incrementSeconds: 0)
    public static let blitz5      = TimeControl(initialSeconds: 300, incrementSeconds: 0)
    public static let rapid10     = TimeControl(initialSeconds: 600, incrementSeconds: 0)
    public static let rapid15     = TimeControl(initialSeconds: 900, incrementSeconds: 0)
    public static let classical30 = TimeControl(initialSeconds: 1800, incrementSeconds: 0)
    public static let classical60 = TimeControl(initialSeconds: 3600, incrementSeconds: 0)
    public static let unlimited   = TimeControl(initialSeconds: 0, incrementSeconds: 0)

    public static let presets: [TimeControl] = [
        .bullet1, .bullet2, .blitz3, .blitz5, .rapid10, .rapid15, .classical30, .classical60, .unlimited
    ]
}

/// Monotonic two-player chess clock with injected timestamps for deterministic testing.
public struct ChessClock: Codable, Hashable, Sendable {
    public var timeControl: TimeControl
    public private(set) var activeColor: PieceColor?
    public private(set) var isPaused: Bool

    private var whiteRemaining: TimeInterval
    private var blackRemaining: TimeInterval
    private var lastTick: TimeInterval?

    public init(timeControl: TimeControl) {
        self.timeControl = timeControl
        self.activeColor = nil
        self.isPaused = false
        self.whiteRemaining = TimeInterval(timeControl.initialSeconds)
        self.blackRemaining = TimeInterval(timeControl.initialSeconds)
        self.lastTick = nil
    }

    /// Remaining time in seconds for `color` at monotonic timestamp `now`.
    /// Returns `.infinity` for unlimited time controls.
    public func remaining(_ color: PieceColor, now: TimeInterval) -> TimeInterval {
        if timeControl.isUnlimited {
            return .infinity
        }
        let base = (color == .white) ? whiteRemaining : blackRemaining
        if activeColor == color, !isPaused, let started = lastTick {
            let elapsed = max(0, now - started)
            return max(0, base - elapsed)
        }
        return max(0, base)
    }

    /// Starts (or switches) the clock for `color` at timestamp `now`.
    public mutating func start(_ color: PieceColor, now: TimeInterval) {
        activeColor = color
        isPaused = false
        lastTick = now
    }

    /// Ends the active color's turn: deducts elapsed time, adds Fischer increment (if not flagged),
    /// and switches the active clock to the opponent.
    public mutating func press(now: TimeInterval) {
        guard let active = activeColor else { return }

        if !timeControl.isUnlimited {
            let elapsed: TimeInterval
            if !isPaused, let started = lastTick {
                elapsed = max(0, now - started)
            } else {
                elapsed = 0
            }

            if active == .white {
                let updated = max(0, whiteRemaining - elapsed)
                whiteRemaining = updated > 0 ? updated + TimeInterval(timeControl.incrementSeconds) : 0
            } else {
                let updated = max(0, blackRemaining - elapsed)
                blackRemaining = updated > 0 ? updated + TimeInterval(timeControl.incrementSeconds) : 0
            }
        }

        activeColor = active.opposite
        isPaused = false
        lastTick = now
    }

    /// Pauses the clock, committing elapsed time up to `now`.
    public mutating func pause(now: TimeInterval) {
        guard !isPaused else { return }
        if let active = activeColor, !timeControl.isUnlimited, let started = lastTick {
            let elapsed = max(0, now - started)
            if active == .white {
                whiteRemaining = max(0, whiteRemaining - elapsed)
            } else {
                blackRemaining = max(0, blackRemaining - elapsed)
            }
        }
        isPaused = true
        lastTick = nil
    }

    /// Resumes a paused clock starting at timestamp `now`.
    public mutating func resume(now: TimeInterval) {
        guard isPaused else { return }
        isPaused = false
        if activeColor != nil {
            lastTick = now
        }
    }

    /// Overwrites remaining times directly (used for server-authoritative online clock synchronization).
    public mutating func setRemaining(white: TimeInterval, black: TimeInterval) {
        whiteRemaining = max(0, white)
        blackRemaining = max(0, black)
    }

    /// Returns the color whose clock has expired at `now`, or `nil` if neither player has flagged.
    public func flagged(now: TimeInterval) -> PieceColor? {
        if timeControl.isUnlimited { return nil }
        if let active = activeColor, remaining(active, now: now) <= 0 {
            return active
        }
        if remaining(.white, now: now) <= 0 { return .white }
        if remaining(.black, now: now) <= 0 { return .black }
        return nil
    }
}
