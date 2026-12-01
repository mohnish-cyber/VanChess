//
//  AppRouter.swift
//  Van Chess
//

import Foundation
import SwiftUI

enum AppRoute: Hashable {
    case playComputerSetup
    case aiDifficultySelection
    case onlineLobby
    case createRoom
    case joinRoom
    case localMultiplayerSetup
    case gameplay(GameLaunchConfig)
    case puzzles
    case openingExplorer
    case tutorials
    case gameAnalysis(SavedMatch)
    case matchHistory
    case playerProfile
    case leaderboards
    case themeCustomization
    case statistics
    case settings
    case aboutLicenses
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var path: [AppRoute] = []

    func push(_ route: AppRoute) {
        path.append(route)
    }

    func pop() {
        if !path.isEmpty {
            path.removeLast()
        }
    }

    func popToRoot() {
        path.removeAll()
    }

    func replaceTop(with route: AppRoute) {
        if !path.isEmpty {
            path.removeLast()
        }
        path.append(route)
    }
}
