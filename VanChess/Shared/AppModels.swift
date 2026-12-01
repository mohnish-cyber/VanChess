//
//  AppModels.swift
//  Van Chess
//

import Foundation
import SwiftUI
import ChessCore
import VanChessOnline

enum BoardViewMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case mode3D = "3d"
    case mode2D = "2d"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .mode3D: return "3D Board"
        case .mode2D: return "2D Board"
        }
    }

    var shortLabel: String {
        switch self {
        case .mode3D: return "3D"
        case .mode2D: return "2D"
        }
    }
}

enum AppearanceMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case system
    case dark
    case light

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .dark: return "Dark Luxury"
        case .light: return "Light Ivory"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

enum PieceStyle: String, Codable, CaseIterable, Identifiable, Hashable {
    case classic
    case modern
    case minimal
    case royal

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .classic: return "Classic Staunton"
        case .modern: return "Modern Sleek"
        case .minimal: return "Minimalist"
        case .royal: return "Royal Crest"
        }
    }

    var subtitle: String {
        switch self {
        case .classic: return "Traditional tournament silhouette with crisp trim"
        case .modern: return "Clean geometric contours with subtle depth"
        case .minimal: return "High-clarity flat silhouettes for rapid play"
        case .royal: return "Ornate luxury accents with gilded highlights"
        }
    }
}

enum GameMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case vsComputer
    case localPassAndPlay
    case online
    case puzzle
    case lesson
    case openingPractice
    case replay

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .vsComputer: return "vs Computer"
        case .localPassAndPlay: return "Local Pass & Play"
        case .online: return "Online Match"
        case .puzzle: return "Puzzle"
        case .lesson: return "Lesson"
        case .openingPractice: return "Opening Practice"
        case .replay: return "Match Replay"
        }
    }
}

enum PlayerColorChoice: String, Codable, CaseIterable, Identifiable, Hashable {
    case white
    case black
    case random

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .white: return "White"
        case .black: return "Black"
        case .random: return "Random"
        }
    }

    func resolvedColor() -> PieceColor {
        switch self {
        case .white: return .white
        case .black: return .black
        case .random: return Bool.random() ? .white : .black
        }
    }
}

struct GameLaunchConfig: Hashable, Identifiable {
    let id: UUID
    var mode: GameMode
    var playerColor: PieceColor
    var difficultyLevel: Int
    var aiThinkTimeMs: Int?
    var timeControl: TimeControl
    var initialBoardMode: BoardViewMode
    var whitePlayerName: String
    var blackPlayerName: String
    var onlineGame: OnlineGame?
    var savedOngoing: SavedOngoingGame?
    var replayMatch: SavedMatch?
    var puzzle: PuzzleItem?
    var opening: FeaturedOpening?
    var lesson: Lesson?

    init(
        id: UUID = UUID(),
        mode: GameMode,
        playerColor: PieceColor = .white,
        difficultyLevel: Int = 3,
        aiThinkTimeMs: Int? = nil,
        timeControl: TimeControl = .rapid10,
        initialBoardMode: BoardViewMode = .mode3D,
        whitePlayerName: String = "White",
        blackPlayerName: String = "Black",
        onlineGame: OnlineGame? = nil,
        savedOngoing: SavedOngoingGame? = nil,
        replayMatch: SavedMatch? = nil,
        puzzle: PuzzleItem? = nil,
        opening: FeaturedOpening? = nil,
        lesson: Lesson? = nil
    ) {
        self.id = id
        self.mode = mode
        self.playerColor = playerColor
        self.difficultyLevel = difficultyLevel
        self.aiThinkTimeMs = aiThinkTimeMs
        self.timeControl = timeControl
        self.initialBoardMode = initialBoardMode
        self.whitePlayerName = whitePlayerName
        self.blackPlayerName = blackPlayerName
        self.onlineGame = onlineGame
        self.savedOngoing = savedOngoing
        self.replayMatch = replayMatch
        self.puzzle = puzzle
        self.opening = opening
        self.lesson = lesson
    }
}

struct SavedMatch: Identifiable, Codable, Hashable {
    let id: UUID
    var date: Date
    var mode: GameMode
    var whiteName: String
    var blackName: String
    var whiteRating: Int?
    var blackRating: Int?
    var result: GameResult
    var endReason: GameEndReason
    var openingName: String?
    var openingECO: String?
    var timeControl: TimeControl
    var pgn: String
    var uciMoves: [String]
    var startFEN: String
    var moveCount: Int
    var durationSeconds: TimeInterval
    var difficultyLevel: Int?
    var playerColor: PieceColor?
    var isOnline: Bool
    var onlineGameID: UUID?

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        mode: GameMode,
        whiteName: String,
        blackName: String,
        whiteRating: Int? = nil,
        blackRating: Int? = nil,
        result: GameResult,
        endReason: GameEndReason,
        openingName: String? = nil,
        openingECO: String? = nil,
        timeControl: TimeControl = .unlimited,
        pgn: String,
        uciMoves: [String],
        startFEN: String = Position.startFEN,
        moveCount: Int,
        durationSeconds: TimeInterval = 0,
        difficultyLevel: Int? = nil,
        playerColor: PieceColor? = nil,
        isOnline: Bool = false,
        onlineGameID: UUID? = nil
    ) {
        self.id = id
        self.date = date
        self.mode = mode
        self.whiteName = whiteName
        self.blackName = blackName
        self.whiteRating = whiteRating
        self.blackRating = blackRating
        self.result = result
        self.endReason = endReason
        self.openingName = openingName
        self.openingECO = openingECO
        self.timeControl = timeControl
        self.pgn = pgn
        self.uciMoves = uciMoves
        self.startFEN = startFEN
        self.moveCount = moveCount
        self.durationSeconds = durationSeconds
        self.difficultyLevel = difficultyLevel
        self.playerColor = playerColor
        self.isOnline = isOnline
        self.onlineGameID = onlineGameID
    }
}

struct SavedOngoingGame: Identifiable, Codable, Hashable {
    let id: UUID
    var updatedAt: Date
    var mode: GameMode
    var playerColor: PieceColor
    var difficultyLevel: Int
    var aiThinkTimeMs: Int?
    var timeControl: TimeControl
    var whiteName: String
    var blackName: String
    var startFEN: String
    var uciMoves: [String]
    var whiteRemainingSeconds: TimeInterval
    var blackRemainingSeconds: TimeInterval
    var elapsedSeconds: TimeInterval
    var openingName: String?
    var boardMode: BoardViewMode

    var summaryTitle: String {
        switch mode {
        case .vsComputer:
            return "vs \(EngineDifficulty.level(difficultyLevel).name)"
        case .localPassAndPlay:
            return "\(whiteName) vs \(blackName)"
        default:
            return mode.displayName
        }
    }
}

// MARK: - Content Datasets (matching docs/ARCHITECTURE.md schemas)

struct PuzzleDataset: Codable, Hashable {
    let source: String?
    let license: String?
    let puzzles: [PuzzleItem]
}

struct PuzzleItem: Identifiable, Codable, Hashable {
    let id: String
    let fen: String
    let moves: [String]
    let rating: Int
    let themes: [String]
    let category: String
    let explanation: String

    var categoryDisplayName: String {
        switch category {
        case "mateIn1": return "Mate in 1"
        case "mateIn2": return "Mate in 2"
        case "mateIn3": return "Mate in 3"
        case "fork": return "Fork"
        case "pin": return "Pin"
        case "skewer": return "Skewer"
        case "discoveredAttack": return "Discovered Attack"
        case "endgame": return "Endgame"
        case "opening": return "Opening"
        case "beginner": return "Beginner"
        default: return category.capitalized
        }
    }
}

struct FeaturedOpeningsDataset: Codable, Hashable {
    let openings: [FeaturedOpening]
}

struct FeaturedOpening: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let eco: String
    let family: String
    let description: String
    let ideas: [String]
    let moves: [String]
    let explanations: [String]
    let variations: [OpeningVariation]
}

struct OpeningVariation: Identifiable, Codable, Hashable {
    let name: String
    let moves: [String]

    var id: String { name }
}

struct LessonsDataset: Codable, Hashable {
    let lessons: [Lesson]
}

struct Lesson: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let category: String
    let summary: String
    let steps: [LessonStep]
}

struct LessonStep: Codable, Hashable {
    let text: String
    let fen: String
    let highlights: [String]
    let task: LessonTask?
}

struct LessonTask: Codable, Hashable {
    let prompt: String
    let solution: [String]
}

// MARK: - Analysis Models

struct AnalyzedMove: Identifiable, Codable, Hashable {
    let id: Int
    let ply: Int
    let moveNumber: Int
    let color: PieceColor
    let san: String
    let uci: String
    let fenBefore: String
    let fenAfter: String
    let evalBefore: EngineScore
    let evalAfter: EngineScore
    let centipawnLoss: Int
    let quality: MoveQuality
    let bestMoveUCI: String?
    let bestMoveSAN: String?
}

struct GameAnalysisReport: Identifiable, Codable, Hashable {
    let id: UUID
    let createdAt: Date
    let whiteName: String
    let blackName: String
    let moves: [AnalyzedMove]
    let whiteAccuracy: Double
    let blackAccuracy: Double
    let whiteQualityCounts: [String: Int]
    let blackQualityCounts: [String: Int]

    func count(for quality: MoveQuality, color: PieceColor) -> Int {
        let map = color == .white ? whiteQualityCounts : blackQualityCounts
        return map[quality.rawValue] ?? 0
    }
}

// MARK: - Statistics

struct PlayerStatistics: Codable, Hashable {
    var totalGames: Int = 0
    var wins: Int = 0
    var losses: Int = 0
    var draws: Int = 0

    var vsComputerWins: Int = 0
    var vsComputerLosses: Int = 0
    var vsComputerDraws: Int = 0

    var localGames: Int = 0

    var onlineWins: Int = 0
    var onlineLosses: Int = 0
    var onlineDraws: Int = 0

    var currentWinStreak: Int = 0
    var bestWinStreak: Int = 0
    var totalPlayTimeSeconds: TimeInterval = 0
    var highestBeatenDifficulty: Int = 0

    var whiteGames: Int = 0
    var whiteWins: Int = 0
    var blackGames: Int = 0
    var blackWins: Int = 0

    var checkmateWins: Int = 0
    var resignationWins: Int = 0
    var timeoutWins: Int = 0

    var openingCounts: [String: Int] = [:]

    var winRate: Double {
        guard totalGames > 0 else { return 0 }
        return Double(wins) / Double(totalGames)
    }

    var favoriteOpenings: [(name: String, count: Int)] {
        openingCounts
            .sorted { $0.value > $1.value }
            .prefix(5)
            .map { (name: $0.key, count: $0.value) }
    }
}

enum BoardSoundEffect: String, CaseIterable {
    case move
    case capture
    case castle
    case check
    case promote
    case gameStart
    case gameEnd
    case lowTime
    case illegal
    case notify
    case click
}

// MARK: - Non-conflicting Contract Extensions

extension PieceColor {
    var vcDisplayName: String {
        self == .white ? "White" : "Black"
    }
}

extension MoveQuality {
    var vcDisplayName: String {
        switch self {
        case .best: return "Best"
        case .excellent: return "Excellent"
        case .good: return "Good"
        case .inaccuracy: return "Inaccuracy"
        case .mistake: return "Mistake"
        case .blunder: return "Blunder"
        }
    }

    var vcColor: Color {
        switch self {
        case .best: return Color(red: 0.22, green: 0.78, blue: 0.45)
        case .excellent: return Color(red: 0.34, green: 0.72, blue: 0.90)
        case .good: return Color(red: 0.56, green: 0.76, blue: 0.56)
        case .inaccuracy: return Color(red: 0.94, green: 0.76, blue: 0.25)
        case .mistake: return Color(red: 0.95, green: 0.53, blue: 0.22)
        case .blunder: return Color(red: 0.88, green: 0.27, blue: 0.27)
        }
    }
}

extension EngineDifficulty {
    var vcEloBadge: String {
        if let elo = elo {
            return "~\(elo) ELO"
        }
        return "Full Strength"
    }

    var vcTierLabel: String {
        switch level {
        case 1...2: return "Beginner"
        case 3...4: return "Casual"
        case 5...6: return "Club"
        case 7...8: return "Master"
        default: return "Grandmaster"
        }
    }
}

extension EngineScore {
    var vcFormatted: String {
        if let mate = mateIn {
            if mate > 0 { return "M\(mate)" }
            if mate < 0 { return "-M\(abs(mate))" }
            return "M0"
        }
        let cp = centipawns ?? normalizedCentipawns
        let pawns = Double(cp) / 100.0
        if abs(pawns) < 0.05 { return "0.0" }
        return String(format: "%+.1f", pawns)
    }
}

extension TimeInterval {
    var vcClockFormatted: String {
        let clamped = max(0, self)
        let totalTenths = Int(clamped * 10.0)
        let totalSeconds = Int(ceil(clamped))
        if clamped < 10.0 {
            let secs = totalTenths / 10
            let tenths = totalTenths % 10
            return String(format: "0:%02d.%d", secs, tenths)
        }
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    var vcDurationFormatted: String {
        let totalSeconds = max(0, Int(self))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        if minutes > 0 {
            return "\(minutes)m \(seconds)s"
        }
        return "\(seconds)s"
    }
}
