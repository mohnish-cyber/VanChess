//
//  PuzzleProgressStore.swift
//  Van Chess
//

import Foundation

struct PuzzleProgressState: Codable, Hashable {
    var rating: Int = 1200
    var solvedIDs: Set<String> = []
    var attemptedCount: Int = 0
    var solvedCount: Int = 0
    var currentStreak: Int = 0
    var bestStreak: Int = 0
    var completedDailyDates: Set<String> = []
}

@MainActor
final class PuzzleProgressStore: ObservableObject {
    @Published private(set) var state: PuzzleProgressState

    private let persistence: PersistenceService
    private let filename = "puzzle_progress.json"

    init(persistence: PersistenceService = PersistenceService()) {
        self.persistence = persistence
        self.state = persistence.load(PuzzleProgressState.self, from: filename) ?? PuzzleProgressState()
    }

    var rating: Int { state.rating }
    var solvedIDs: Set<String> { state.solvedIDs }
    var currentStreak: Int { state.currentStreak }
    var bestStreak: Int { state.bestStreak }
    var attemptedCount: Int { state.attemptedCount }
    var solvedCount: Int { state.solvedCount }

    var successRate: Double {
        guard state.attemptedCount > 0 else { return 0 }
        return Double(state.solvedCount) / Double(state.attemptedCount)
    }

    func isSolved(_ puzzleID: String) -> Bool {
        state.solvedIDs.contains(puzzleID)
    }

    func isDailyCompleted(for date: Date = Date()) -> Bool {
        state.completedDailyDates.contains(Self.dateKey(for: date))
    }

    func recordResult(puzzle: PuzzleItem, solved: Bool, usedHint: Bool, isDaily: Bool = false) {
        state.attemptedCount += 1

        let expected = 1.0 / (1.0 + pow(10.0, Double(puzzle.rating - state.rating) / 400.0))
        let kFactor: Double = usedHint ? 12.0 : 28.0
        let actual: Double = solved ? 1.0 : 0.0
        let delta = Int((kFactor * (actual - expected)).rounded())
        state.rating = max(400, min(3200, state.rating + delta))

        if solved {
            state.solvedCount += 1
            state.solvedIDs.insert(puzzle.id)
            state.currentStreak += 1
            state.bestStreak = max(state.bestStreak, state.currentStreak)
            if isDaily {
                state.completedDailyDates.insert(Self.dateKey(for: Date()))
            }
        } else {
            state.currentStreak = 0
        }

        save()
    }

    func resetAll() {
        state = PuzzleProgressState()
        persistence.delete(filename)
    }

    private func save() {
        try? persistence.save(state, to: filename)
    }

    private static func dateKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
