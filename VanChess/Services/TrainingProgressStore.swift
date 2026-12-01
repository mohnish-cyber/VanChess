//
//  TrainingProgressStore.swift
//  Van Chess
//

import Foundation

struct TrainingProgressState: Codable, Hashable {
    var completedLessonIDs: Set<String> = []
    var completedStepsByLesson: [String: Set<Int>] = [:]
    var practicedOpeningIDs: Set<String> = []
}

@MainActor
final class TrainingProgressStore: ObservableObject {
    @Published private(set) var state: TrainingProgressState

    private let persistence: PersistenceService
    private let filename = "training_progress.json"

    init(persistence: PersistenceService = PersistenceService()) {
        self.persistence = persistence
        self.state = persistence.load(TrainingProgressState.self, from: filename) ?? TrainingProgressState()
    }

    func isLessonCompleted(_ lessonID: String) -> Bool {
        state.completedLessonIDs.contains(lessonID)
    }

    func completedSteps(for lessonID: String) -> Set<Int> {
        state.completedStepsByLesson[lessonID] ?? []
    }

    func isOpeningPracticed(_ openingID: String) -> Bool {
        state.practicedOpeningIDs.contains(openingID)
    }

    func markStepCompleted(lessonID: String, stepIndex: Int, totalSteps: Int) {
        var steps = state.completedStepsByLesson[lessonID] ?? []
        steps.insert(stepIndex)
        state.completedStepsByLesson[lessonID] = steps
        if steps.count >= totalSteps && totalSteps > 0 {
            state.completedLessonIDs.insert(lessonID)
        }
        save()
    }

    func markLessonCompleted(_ lessonID: String) {
        state.completedLessonIDs.insert(lessonID)
        save()
    }

    func markOpeningPracticed(_ openingID: String) {
        state.practicedOpeningIDs.insert(openingID)
        save()
    }

    func resetAll() {
        state = TrainingProgressState()
        persistence.delete(filename)
    }

    private func save() {
        try? persistence.save(state, to: filename)
    }
}
