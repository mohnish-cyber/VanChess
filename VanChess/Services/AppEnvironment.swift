//
//  AppEnvironment.swift
//  Van Chess
//

import Foundation
import Combine

@MainActor
final class AppEnvironment: ObservableObject {
    let persistence: PersistenceService
    let settings: SettingsStore
    let audio: AudioManager
    let haptics: HapticsManager
    let matchHistory: MatchHistoryStore
    let statistics: StatisticsStore
    let puzzleProgress: PuzzleProgressStore
    let trainingProgress: TrainingProgressStore
    let content: ContentLibrary
    let online: OnlineService

    private var cancellables: Set<AnyCancellable> = []

    init(
        persistence: PersistenceService = PersistenceService(),
        settings: SettingsStore = SettingsStore(),
        audio: AudioManager = .shared,
        haptics: HapticsManager = .shared,
        content: ContentLibrary = ContentLibrary(),
        online: OnlineService = OnlineService()
    ) {
        self.persistence = persistence
        self.settings = settings
        self.audio = audio
        self.haptics = haptics
        self.matchHistory = MatchHistoryStore(persistence: persistence)
        self.statistics = StatisticsStore(persistence: persistence)
        self.puzzleProgress = PuzzleProgressStore(persistence: persistence)
        self.trainingProgress = TrainingProgressStore(persistence: persistence)
        self.content = content
        self.online = online

        syncAudioAndHaptics()

        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.syncAudioAndHaptics()
                }
            }
            .store(in: &cancellables)
    }

    func syncAudioAndHaptics() {
        audio.apply(settings: settings)
        haptics.isEnabled = settings.hapticsEnabled
        L10n.preferredLanguageCode = settings.languageCode
    }

    func resetAllData() {
        matchHistory.resetAll()
        statistics.resetAll()
        puzzleProgress.resetAll()
        trainingProgress.resetAll()
        persistence.clearAll()
        settings.resetDefaults()
        syncAudioAndHaptics()
    }
}
