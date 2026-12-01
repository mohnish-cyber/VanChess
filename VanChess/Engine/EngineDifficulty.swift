import Foundation

/// Represents one of the 10 selectable Stockfish AI difficulty presets in Van Chess.
///
/// Calibrated against Stockfish 17.1's real UCI options:
/// - `Skill Level`: 0...20 (20 = full engine strength)
/// - `UCI_LimitStrength`: boolean
/// - `UCI_Elo`: 1320...3190 (`Stockfish::Search::Skill::LowestElo` ... `HighestElo`)
///
/// Levels 1–3 combine low `Skill Level` with shallow depth caps for genuinely approachable
/// beginner play; levels 4–9 use `UCI_LimitStrength` + `UCI_Elo` across Stockfish's
/// calibrated Elo range; level 10 unlocks full Stockfish 17.1 strength.
struct EngineDifficulty: Identifiable, Codable, Hashable, Sendable {
    /// Stockfish 17.1 `UCI_Elo` lower bound (`Search::Skill::LowestElo`).
    static let stockfishMinElo = 1320
    /// Stockfish 17.1 `UCI_Elo` upper bound (`Search::Skill::HighestElo`).
    static let stockfishMaxElo = 3190

    let level: Int
    let name: String
    let skillLevel: Int
    let limitStrength: Bool
    let elo: Int?
    let depth: Int?
    let moveTimeMs: Int

    var id: Int { level }

    /// Approximate display rating label for UI presentation.
    var approximateEloLabel: String {
        if let elo = elo {
            return "~\(elo) Elo"
        }
        switch level {
        case 1: return "~400 Elo"
        case 2: return "~700 Elo"
        case 3: return "~1050 Elo"
        default: return "3500+ Elo"
        }
    }

    /// Clamped UCI_Elo value guaranteed to be within Stockfish 17.1's valid option bounds.
    var clampedUCIElo: Int? {
        guard let elo = elo else { return nil }
        return max(Self.stockfishMinElo, min(Self.stockfishMaxElo, elo))
    }

    static let all: [EngineDifficulty] = [
        EngineDifficulty(
            level: 1,
            name: "Absolute Beginner",
            skillLevel: 0,
            limitStrength: false,
            elo: nil,
            depth: 1,
            moveTimeMs: 150
        ),
        EngineDifficulty(
            level: 2,
            name: "Beginner",
            skillLevel: 2,
            limitStrength: false,
            elo: nil,
            depth: 2,
            moveTimeMs: 250
        ),
        EngineDifficulty(
            level: 3,
            name: "Easy",
            skillLevel: 5,
            limitStrength: false,
            elo: nil,
            depth: 4,
            moveTimeMs: 350
        ),
        EngineDifficulty(
            level: 4,
            name: "Casual",
            skillLevel: 7,
            limitStrength: true,
            elo: 1320,
            depth: 6,
            moveTimeMs: 450
        ),
        EngineDifficulty(
            level: 5,
            name: "Intermediate",
            skillLevel: 10,
            limitStrength: true,
            elo: 1550,
            depth: 8,
            moveTimeMs: 600
        ),
        EngineDifficulty(
            level: 6,
            name: "Advanced",
            skillLevel: 13,
            limitStrength: true,
            elo: 1850,
            depth: 10,
            moveTimeMs: 800
        ),
        EngineDifficulty(
            level: 7,
            name: "Expert",
            skillLevel: 15,
            limitStrength: true,
            elo: 2150,
            depth: 12,
            moveTimeMs: 1000
        ),
        EngineDifficulty(
            level: 8,
            name: "Master",
            skillLevel: 17,
            limitStrength: true,
            elo: 2500,
            depth: 15,
            moveTimeMs: 1300
        ),
        EngineDifficulty(
            level: 9,
            name: "Grandmaster",
            skillLevel: 19,
            limitStrength: true,
            elo: 2900,
            depth: 18,
            moveTimeMs: 1600
        ),
        EngineDifficulty(
            level: 10,
            name: "Maximum Engine Strength",
            skillLevel: 20,
            limitStrength: false,
            elo: nil,
            depth: nil,
            moveTimeMs: 2000
        )
    ]

    /// Returns the difficulty preset for 1-based level `n`, clamped to `1...10`.
    static func level(_ n: Int) -> EngineDifficulty {
        let clamped = max(1, min(all.count, n))
        return all[clamped - 1]
    }
}
