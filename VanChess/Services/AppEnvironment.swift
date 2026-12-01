//
//  AppEnvironment.swift
//  Van Chess
//

import Foundation
import Combine

@MainActor
final class AppEnvironment: ObservableObject {
    let persistence: PersistenceService
    var settings: SettingsStore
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
        settings: SettingsStore? = nil,
        audio: AudioManager? = nil,
        haptics: HapticsManager? = nil,
        content: ContentLibrary? = nil,
        online: OnlineService? = nil
    ) {
        let resolvedSettings = settings ?? SettingsStore()
        self.persistence = persistence
        self.settings = resolvedSettings
        self.audio = audio ?? .shared
        self.haptics = haptics ?? .shared
        self.matchHistory = MatchHistoryStore(persistence: persistence)
        self.statistics = StatisticsStore(persistence: persistence)
        self.puzzleProgress = PuzzleProgressStore(persistence: persistence)
        self.trainingProgress = TrainingProgressStore(persistence: persistence)
        self.content = content ?? ContentLibrary()
        self.online = online ?? OnlineService()

        syncAudioAndHaptics()

        resolvedSettings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.objectWillChange.send()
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
