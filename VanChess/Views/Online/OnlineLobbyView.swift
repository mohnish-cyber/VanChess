//
//  OnlineLobbyView.swift
//  Van Chess
//

import SwiftUI
import ChessCore
import VanChessOnline

struct OnlineLobbyView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    @State private var isSearching: Bool = false
    @State private var searchingLabel: String = ""
    @State private var waitingGameID: UUID?
    @State private var searchSubscription: OnlineSubscription?
    @State private var errorBanner: String?

    private let matchmakingPresets: [TimeControl] = [
        .bullet1, .bullet2, .blitz3, .blitz5, .rapid10, .rapid15, .classical30
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                if !env.online.isConfigured {
                    OnlineNotConfiguredCard()
                } else {
                    accountHeaderCard

                    if let errorBanner = errorBanner ?? env.online.errorMessage {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(VCPalette.amber)
                            Text(errorBanner)
                                .font(.subheadline)
                            Spacer()
                            Button("Dismiss") {
                                self.errorBanner = nil
                                env.online.errorMessage = nil
                            }
                            .font(.caption.weight(.semibold))
                        }
                        .vcCard(cornerRadius: 14, padding: 14)
                    }

                    if isSearching {
                        searchingCard
                    }

                    // Active games to resume
                    if !env.online.activeGames.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            VCSectionHeader(title: "Active Online Games", subtitle: "Tap any ongoing match to reconnect")
                            ForEach(env.online.activeGames) { active in
                                activeGameRow(active)
                            }
                        }
                        .vcCard(highContrast: env.settings.highContrast)
                    }

                    // Quick Matchmaking grid
                    VStack(alignment: .leading, spacing: 14) {
                        VCSectionHeader(
                            title: "Quick Matchmaking",
                            subtitle: "Select a time control to get paired against an opponent"
                        )
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                            ForEach(matchmakingPresets) { tc in
                                Button {
                                    startMatchmaking(tc)
                                } label: {
                                    VStack(spacing: 6) {
                                        Text(tc.displayName)
                                            .font(.title3.weight(.bold))
                                            .foregroundColor(VCPalette.primaryText(for: colorScheme))
                                        Text(tc.category)
                                            .font(.caption.weight(.medium))
                                            .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 78)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(VCPalette.elevatedSurface(for: colorScheme))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(VCPalette.border(for: colorScheme), lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(isSearching)
                            }
                        }
                    }
                    .vcCard(highContrast: env.settings.highContrast)

                    // Private rooms
                    HStack(spacing: 16) {
                        Button {
                            env.audio.play(.click)
                            router.push(.createRoom)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus.circle.fill")
                                Text("Create Private Room")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(VCPrimaryButtonStyle())

                        Button {
                            env.audio.play(.click)
                            router.push(.joinRoom)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "key.fill")
                                Text("Join With Room Code")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(VCSecondaryButtonStyle())
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 960)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("Online Multiplayer")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if env.online.isConfigured {
                if !env.online.isSignedIn {
                    await env.online.signInAsGuest()
                } else {
                    await env.online.refreshProfileAndGames()
                }
            }
        }
        .onDisappear {
            searchSubscription?.cancel()
            searchSubscription = nil
        }
    }

    private var accountHeaderCard: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(VCPalette.gold.opacity(0.18))
                    .frame(width: 54, height: 54)
                Image(systemName: "person.fill")
                    .font(.title2)
                    .foregroundColor(VCPalette.gold)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(env.online.profile?.username ?? "Connecting...")
                        .font(.headline.weight(.bold))
                    if let rating = env.online.profile?.rating {
                        VCBadge(text: "Rating \(rating)", color: VCPalette.gold)
                    }
                    if env.online.isGuest {
                        VCBadge(text: "Guest", color: VCPalette.secondaryText(for: colorScheme))
                    }
                }
                if let p = env.online.profile {
                    Text("\(p.gamesPlayed) games • \(p.wins)W / \(p.losses)L / \(p.draws)D")
                        .font(.subheadline)
                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                }
            }

            Spacer()

            Button("Profile") {
                router.push(.playerProfile)
            }
            .buttonStyle(VCSecondaryButtonStyle())

            Button("Leaderboards") {
                router.push(.leaderboards)
            }
            .buttonStyle(VCSecondaryButtonStyle())
        }
        .vcCard(highContrast: env.settings.highContrast)
    }

    private var searchingCard: some View {
        HStack(spacing: 16) {
            ProgressView()
                .tint(VCPalette.gold)
            VStack(alignment: .leading, spacing: 3) {
                Text("Searching for opponent (\(searchingLabel))...")
                    .font(.headline)
                Text("Match will launch automatically once a player joins.")
                    .font(.caption)
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
            }
            Spacer()
            Button("Cancel") {
                cancelSearch()
            }
            .buttonStyle(VCSecondaryButtonStyle())
        }
        .vcCard(cornerRadius: 16, padding: 16)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(VCPalette.gold.opacity(0.6), lineWidth: 1.5)
        )
    }

    private func activeGameRow(_ game: OnlineGame) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(game.whiteName ?? "White") vs \(game.blackName ?? "Black")")
                    .font(.headline)
                Text("Status: \(game.status.rawValue.capitalized) • Move \(max(1, (game.ply + 1) / 2))")
                    .font(.caption)
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
            }
            Spacer()
            Button("Reconnect") {
                launchOnlineGame(game)
            }
            .buttonStyle(VCPrimaryButtonStyle())
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(VCPalette.elevatedSurface(for: colorScheme))
        )
    }

    private func startMatchmaking(_ tc: TimeControl) {
        errorBanner = nil
        isSearching = true
        searchingLabel = tc.displayName
        env.audio.play(.click)

        Task {
            do {
                let matched = try await env.online.findMatch(
                    initialSeconds: tc.initialSeconds,
                    incrementSeconds: tc.incrementSeconds
                )
                if matched.status == .active {
                    isSearching = false
                    launchOnlineGame(matched)
                } else {
                    waitingGameID = matched.id
                    searchSubscription?.cancel()
                    searchSubscription = env.online.subscribe(
                        gameID: matched.id,
                        onUpdate: { updated in
                            if updated.status == .active {
                                searchSubscription?.cancel()
                                searchSubscription = nil
                                isSearching = false
                                launchOnlineGame(updated)
                            }
                        },
                        onPresence: { _ in },
                        onConnectionChange: { _ in }
                    )
                }
            } catch {
                isSearching = false
                errorBanner = error.localizedDescription
            }
        }
    }

    private func cancelSearch() {
        searchSubscription?.cancel()
        searchSubscription = nil
        isSearching = false
        Task {
            await env.online.cancelMatchmaking()
        }
    }

    private func launchOnlineGame(_ onlineGame: OnlineGame) {
        let userColor: PieceColor
        if let uid = env.online.currentUserID, onlineGame.color(of: uid) == "black" {
            userColor = .black
        } else {
            userColor = .white
        }
        let tc = GameController.makeTimeControl(
            initialSeconds: onlineGame.initialSeconds,
            incrementSeconds: onlineGame.incrementSeconds
        )
        let config = GameLaunchConfig(
            mode: .online,
            playerColor: userColor,
            timeControl: tc,
            initialBoardMode: env.settings.preferredBoardMode,
            whitePlayerName: onlineGame.whiteName ?? "White",
            blackPlayerName: onlineGame.blackName ?? "Black",
            onlineGame: onlineGame
        )
        router.push(.gameplay(config))
    }
}

struct OnlineNotConfiguredCard: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VCEmptyStateView(
            systemImage: "wifi.slash",
            title: L10n.string("online.not_configured_title", fallback: "Online Service Not Configured"),
            message: L10n.string("online.not_configured_body", fallback: "This build does not include Supabase server credentials. Offline play, Stockfish AI, puzzles, lessons, opening explorer, and post-game analysis are fully available.")
        )
        .vcCard(cornerRadius: 20, padding: 24)
    }
}
