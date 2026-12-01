//
//  StatisticsStore.swift
//  Van Chess
//

import Foundation
import ChessCore

@MainActor
final class StatisticsStore: ObservableObject {
    @Published private(set) var stats: PlayerStatistics

    private let persistence: PersistenceService
    private let filename = "statistics.json"

    init(persistence: PersistenceService = PersistenceService()) {
        self.persistence = persistence
        self.stats = persistence.load(PlayerStatistics.self, from: filename) ?? PlayerStatistics()
    }

    func recordCompletedMatch(_ match: SavedMatch) {
        guard match.mode == .vsComputer || match.mode == .localPassAndPlay || match.mode == .online else {
            return
        }

        stats.totalGames += 1
        stats.totalPlayTimeSeconds += max(0, match.durationSeconds)

        if let openingName = match.openingName, !openingName.isEmpty {
            stats.openingCounts[openingName, default: 0] += 1
        }

        if match.mode == .localPassAndPlay {
            stats.localGames += 1
            if match.result == .draw {
                stats.draws += 1
            }
            save()
            return
        }

        let userColor = match.playerColor ?? .white
        if userColor == .white {
            stats.whiteGames += 1
        } else {
            stats.blackGames += 1
        }

        let userWon: Bool
        let isDraw = (match.result == .draw)
        if isDraw {
            userWon = false
        } else if userColor == .white {
            userWon = (match.result == .whiteWins)
        } else {
            userWon = (match.result == .blackWins)
        }

        if isDraw {
            stats.draws += 1
            stats.currentWinStreak = 0
            if match.mode == .vsComputer { stats.vsComputerDraws += 1 }
            if match.mode == .online { stats.onlineDraws += 1 }
        } else if userWon {
            stats.wins += 1
            stats.currentWinStreak += 1
            stats.bestWinStreak = max(stats.bestWinStreak, stats.currentWinStreak)
            if userColor == .white { stats.whiteWins += 1 } else { stats.blackWins += 1 }

            switch match.endReason {
            case .checkmate: stats.checkmateWins += 1
            case .resignation: stats.resignationWins += 1
            case .timeout: stats.timeoutWins += 1
            default: break
            }

            if match.mode == .vsComputer {
                stats.vsComputerWins += 1
                if let level = match.difficultyLevel {
                    stats.highestBeatenDifficulty = max(stats.highestBeatenDifficulty, level)
                }
            }
            if match.mode == .online {
                stats.onlineWins += 1
            }
        } else {
            stats.losses += 1
            stats.currentWinStreak = 0
            if match.mode == .vsComputer { stats.vsComputerLosses += 1 }
            if match.mode == .online { stats.onlineLosses += 1 }
        }

        save()
    }

    func resetAll() {
        stats = PlayerStatistics()
        persistence.delete(filename)
    }

    private func save() {
        try? persistence.save(stats, to: filename)
    }
}
