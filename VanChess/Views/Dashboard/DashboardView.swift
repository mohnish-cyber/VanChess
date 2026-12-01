//
//  DashboardView.swift
//  Van Chess
//

import SwiftUI
import ChessCore

struct DashboardView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme
    @State private var showFriendSheet = false

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let columnCount = isLandscape ? 3 : 2
            let columns = Array(repeating: GridItem(.flexible(), spacing: 18), count: columnCount)

            ScrollView {
                VStack(spacing: 22) {
                    headerBar

                    if let ongoing = env.matchHistory.ongoingGame {
                        resumeGameBanner(ongoing)
                    }

                    LazyVGrid(columns: columns, spacing: 18) {
                        DashboardTileCard(
                            title: L10n.string("dashboard.play_computer", fallback: "Play Computer"),
                            subtitle: L10n.string("dashboard.play_computer_sub", fallback: "Challenge Stockfish across 10 skill levels"),
                            systemImage: "cpu.fill",
                            accent: VCPalette.gold,
                            badge: "Lvl \(env.settings.lastDifficultyLevel)"
                        ) {
                            env.audio.play(.click)
                            router.push(.playComputerSetup)
                        }
                        .accessibilityIdentifier("dashboard_play_computer")

                        DashboardTileCard(
                            title: L10n.string("dashboard.play_online", fallback: "Play Online"),
                            subtitle: L10n.string("dashboard.play_online_sub", fallback: "Live matchmaking & rated games"),
                            systemImage: "globe.americas.fill",
                            accent: Color(red: 0.25, green: 0.66, blue: 0.92),
                            badge: env.online.isConfigured ? "Live" : "Offline Build"
                        ) {
                            env.audio.play(.click)
                            router.push(.onlineLobby)
                        }
                        .accessibilityIdentifier("dashboard_play_online")

                        DashboardTileCard(
                            title: L10n.string("dashboard.play_friend", fallback: "Play With Friend"),
                            subtitle: L10n.string("dashboard.play_friend_sub", fallback: "Create or join a private room"),
                            systemImage: "person.2.fill",
                            accent: VCPalette.emerald,
                            badge: "Invite"
                        ) {
                            env.audio.play(.click)
                            showFriendSheet = true
                        }
                        .accessibilityIdentifier("dashboard_play_friend")

                        DashboardTileCard(
                            title: L10n.string("dashboard.local_multiplayer", fallback: "Local Multiplayer"),
                            subtitle: L10n.string("dashboard.local_multiplayer_sub", fallback: "Over-the-board pass & play"),
                            systemImage: "checkerboard.rectangle",
                            accent: Color(red: 0.84, green: 0.56, blue: 0.28),
                            badge: "2 Players"
                        ) {
                            env.audio.play(.click)
                            router.push(.localMultiplayerSetup)
                        }
                        .accessibilityIdentifier("dashboard_local_multiplayer")

                        DashboardTileCard(
                            title: L10n.string("dashboard.puzzles", fallback: "Chess Puzzles"),
                            subtitle: L10n.string("dashboard.puzzles_sub", fallback: "Sharpen tactics & calculation"),
                            systemImage: "puzzlepiece.extension.fill",
                            accent: Color(red: 0.72, green: 0.45, blue: 0.90),
                            badge: "Rating \(env.puzzleProgress.rating)"
                        ) {
                            env.audio.play(.click)
                            router.push(.puzzles)
                        }
                        .accessibilityIdentifier("dashboard_puzzles")

                        DashboardTileCard(
                            title: L10n.string("dashboard.learn", fallback: "Learn Chess"),
                            subtitle: L10n.string("dashboard.learn_sub", fallback: "Interactive lessons & opening guide"),
                            systemImage: "graduationcap.fill",
                            accent: Color(red: 0.24, green: 0.74, blue: 0.68),
                            badge: "\(env.content.lessons.count) Lessons"
                        ) {
                            env.audio.play(.click)
                            router.push(.tutorials)
                        }
                        .accessibilityIdentifier("dashboard_learn")

                        DashboardTileCard(
                            title: L10n.string("dashboard.history", fallback: "Game History"),
                            subtitle: L10n.string("dashboard.history_sub", fallback: "Replay matches, analyze & export PGN"),
                            systemImage: "clock.arrow.circlepath",
                            accent: Color(red: 0.58, green: 0.68, blue: 0.88),
                            badge: "\(env.matchHistory.matches.count) Saved"
                        ) {
                            env.audio.play(.click)
                            router.push(.matchHistory)
                        }
                        .accessibilityIdentifier("dashboard_history")

                        DashboardTileCard(
                            title: L10n.string("dashboard.customize", fallback: "Customize"),
                            subtitle: L10n.string("dashboard.customize_sub", fallback: "10 luxury 3D/2D themes & piece sets"),
                            systemImage: "paintpalette.fill",
                            accent: VCPalette.goldLight,
                            badge: env.settings.currentTheme.name
                        ) {
                            env.audio.play(.click)
                            router.push(.themeCustomization)
                        }
                        .accessibilityIdentifier("dashboard_customize")

                        DashboardTileCard(
                            title: L10n.string("dashboard.settings", fallback: "Settings"),
                            subtitle: L10n.string("dashboard.settings_sub", fallback: "Graphics, audio, board & accessibility"),
                            systemImage: "gearshape.fill",
                            accent: Color(red: 0.65, green: 0.68, blue: 0.74),
                            badge: env.settings.graphicsQuality.displayName
                        ) {
                            env.audio.play(.click)
                            router.push(.settings)
                        }
                        .accessibilityIdentifier("dashboard_settings")
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
            }
        }
        .vcScreenBackground()
        .navigationBarHidden(true)
        .sheet(isPresented: $showFriendSheet) {
            friendChoiceSheet
        }
    }

    private var headerBar: some View {
        HStack(spacing: 16) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(VCPalette.gold.opacity(0.16))
                        .frame(width: 52, height: 52)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(VCPalette.gold.opacity(0.5), lineWidth: 1.2)
                        )
                    PieceVectorView(
                        piece: Piece(.knight, .white),
                        theme: env.settings.currentTheme,
                        style: env.settings.pieceStyle,
                        size: 36
                    )
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("VAN CHESS")
                        .font(.system(size: 26, weight: .bold, design: .serif))
                        .tracking(2.5)
                        .foregroundStyle(VCPalette.goldGradient)
                    Text(L10n.string("app.tagline", fallback: "Precision 3D & 2D Chess for iPad"))
                        .font(.caption)
                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                }
            }

            Spacer()

            HStack(spacing: 10) {
                QuickHeaderPill(title: "Openings", systemImage: "book.closed.fill") {
                    env.audio.play(.click)
                    router.push(.openingExplorer)
                }
                .accessibilityIdentifier("header_openings")

                QuickHeaderPill(title: "Stats", systemImage: "chart.bar.fill") {
                    env.audio.play(.click)
                    router.push(.statistics)
                }
                .accessibilityIdentifier("header_statistics")

                QuickHeaderPill(title: "Leaders", systemImage: "trophy.fill") {
                    env.audio.play(.click)
                    router.push(.leaderboards)
                }
                .accessibilityIdentifier("header_leaderboards")

                QuickHeaderPill(
                    title: env.online.profile?.username ?? env.settings.playerDisplayName,
                    systemImage: "person.crop.circle.fill"
                ) {
                    env.audio.play(.click)
                    router.push(.playerProfile)
                }
                .accessibilityIdentifier("header_profile")
            }
        }
        .vcCard(cornerRadius: 20, padding: 16, highContrast: env.settings.highContrast)
    }

    private func resumeGameBanner(_ ongoing: SavedOngoingGame) -> some View {
        HStack(spacing: 16) {
            Image(systemName: "play.circle.fill")
                .font(.system(size: 36))
                .foregroundColor(VCPalette.gold)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("Resume Unfinished Game")
                        .font(.headline.weight(.bold))
                        .foregroundColor(VCPalette.primaryText(for: colorScheme))
                    VCBadge(text: "\(ongoing.uciMoves.count) ply", color: VCPalette.gold)
                }
                Text("\(ongoing.summaryTitle) • \(ongoing.openingName ?? ongoing.timeControl.displayName)")
                    .font(.subheadline)
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
            }

            Spacer()

            Button("Discard") {
                env.audio.play(.click)
                env.matchHistory.clearOngoingGame()
            }
            .buttonStyle(VCSecondaryButtonStyle())

            Button("Resume") {
                env.audio.play(.click)
                let launch = GameLaunchConfig(
                    mode: ongoing.mode,
                    playerColor: ongoing.playerColor,
                    difficultyLevel: ongoing.difficultyLevel,
                    aiThinkTimeMs: ongoing.aiThinkTimeMs,
                    timeControl: ongoing.timeControl,
                    initialBoardMode: ongoing.boardMode,
                    whitePlayerName: ongoing.whiteName,
                    blackPlayerName: ongoing.blackName,
                    savedOngoing: ongoing
                )
                router.push(.gameplay(launch))
            }
            .buttonStyle(VCPrimaryButtonStyle())
            .accessibilityIdentifier("dashboard_resume_game")
        }
        .vcCard(cornerRadius: 18, padding: 16, highContrast: env.settings.highContrast)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(VCPalette.gold.opacity(0.45), lineWidth: 1.2)
        )
    }

    private var friendChoiceSheet: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Play With a Friend")
                    .font(.title2.weight(.bold))
                    .foregroundColor(VCPalette.primaryText(for: colorScheme))
                Text("Host a private online room with a shareable invite code, or join an existing room.")
                    .font(.subheadline)
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)

                HStack(spacing: 16) {
                    Button {
                        showFriendSheet = false
                        router.push(.createRoom)
                    } label: {
                        VStack(spacing: 10) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 32))
                            Text("Create Private Room")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 110)
                    }
                    .buttonStyle(VCPrimaryButtonStyle())

                    Button {
                        showFriendSheet = false
                        router.push(.joinRoom)
                    } label: {
                        VStack(spacing: 10) {
                            Image(systemName: "key.fill")
                                .font(.system(size: 32))
                            Text("Join With Code")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 110)
                    }
                    .buttonStyle(VCSecondaryButtonStyle())
                }
                .padding(.top, 8)
            }
            .padding(28)
            .vcScreenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { showFriendSheet = false }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct DashboardTileCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var env: AppEnvironment
    let title: String
    let subtitle: String
    let systemImage: String
    let accent: Color
    let badge: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(accent.opacity(0.18))
                            .frame(width: 52, height: 52)
                        Image(systemName: systemImage)
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundColor(accent)
                    }
                    Spacer()
                    VCBadge(text: badge, color: accent)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.title3.weight(.bold))
                        .foregroundColor(VCPalette.primaryText(for: colorScheme))
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 152, alignment: .topLeading)
            .vcCard(cornerRadius: 20, padding: 18, highContrast: env.settings.highContrast)
        }
        .buttonStyle(.plain)
    }
}

private struct QuickHeaderPill: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(VCPalette.gold)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(VCPalette.primaryText(for: colorScheme))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(minHeight: 40)
            .background(
                Capsule()
                    .fill(VCPalette.elevatedSurface(for: colorScheme))
            )
            .overlay(
                Capsule()
                    .stroke(VCPalette.border(for: colorScheme), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
