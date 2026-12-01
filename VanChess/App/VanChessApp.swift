//
//  VanChessApp.swift
//  Van Chess
//

import SwiftUI

@main
struct VanChessApp: App {
    @StateObject private var env = AppEnvironment()
    @StateObject private var router = AppRouter()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSplash: Bool

    init() {
        let isUITesting = CommandLine.arguments.contains("-uiTesting")
        _showSplash = State(initialValue: !isUITesting)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                NavigationStack(path: $router.path) {
                    DashboardView()
                        .navigationDestination(for: AppRoute.self) { route in
                            destinationView(for: route)
                        }
                }
                .opacity(showSplash ? 0 : 1)

                if showSplash {
                    SplashScreenView {
                        withAnimation(.easeInOut(duration: 0.35)) {
                            showSplash = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(10)
                }
            }
            .environmentObject(env)
            .environmentObject(router)
            .preferredColorScheme(env.settings.appearance.colorScheme)
            .task {
                await env.online.bootstrap()
            }
            .onChange(of: scenePhase) { newPhase in
                switch newPhase {
                case .active:
                    env.audio.resumeMusicIfEnabled()
                    if env.online.isSignedIn {
                        env.online.startHeartbeat()
                    }
                case .background, .inactive:
                    env.audio.pauseMusicForBackground()
                    env.online.stopHeartbeat()
                @unknown default:
                    break
                }
            }
        }
    }

    @ViewBuilder
    private func destinationView(for route: AppRoute) -> some View {
        switch route {
        case .playComputerSetup:
            PlayComputerSetupView()
        case .aiDifficultySelection:
            AIDifficultySelectionView()
        case .onlineLobby:
            OnlineLobbyView()
        case .createRoom:
            CreateRoomView()
        case .joinRoom:
            JoinRoomView()
        case .localMultiplayerSetup:
            LocalMultiplayerSetupView()
        case .gameplay(let config):
            GameplayView(config: config, env: env)
        case .puzzles:
            PuzzlesView()
        case .openingExplorer:
            OpeningExplorerView()
        case .tutorials:
            TutorialsView()
        case .gameAnalysis(let match):
            GameAnalysisView(match: match)
        case .matchHistory:
            MatchHistoryView()
        case .playerProfile:
            PlayerProfileView()
        case .leaderboards:
            LeaderboardsView()
        case .themeCustomization:
            ThemeCustomizationView()
        case .statistics:
            StatisticsView()
        case .settings:
            SettingsView()
        case .aboutLicenses:
            AboutLicensesView()
        }
    }
}
