//
//  LocalMultiplayerSetupView.swift
//  Van Chess
//

import SwiftUI
import ChessCore

struct LocalMultiplayerSetupView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    @State private var whiteName: String = "White Player"
    @State private var blackName: String = "Black Player"
    @State private var selectedTimeControl: TimeControl = .rapid10
    @State private var boardMode: BoardViewMode = .mode3D

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                // Player Names
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(
                        title: "Players",
                        subtitle: "Pass & play together on a single iPad"
                    )

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("White", systemImage: "circle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                            TextField("White Player", text: $whiteName)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(VCPalette.elevatedSurface(for: colorScheme))
                                )
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Label("Black", systemImage: "circle")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                            TextField("Black Player", text: $blackName)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(VCPalette.elevatedSurface(for: colorScheme))
                                )
                        }
                    }
                }
                .vcCard(highContrast: env.settings.highContrast)

                // Board Mode & Auto-Rotate
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        VCSectionHeader(title: "Board Mode")
                        HStack(spacing: 10) {
                            ForEach(BoardViewMode.allCases) { mode in
                                Button {
                                    env.audio.play(.click)
                                    boardMode = mode
                                } label: {
                                    VStack(spacing: 8) {
                                        Image(systemName: mode == .mode3D ? "cube.fill" : "square.grid.2x2.fill")
                                            .font(.title2)
                                            .foregroundColor(boardMode == mode ? VCPalette.gold : VCPalette.secondaryText(for: colorScheme))
                                        Text(mode.displayName)
                                            .font(.subheadline.weight(.semibold))
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 72)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(boardMode == mode ? VCPalette.gold.opacity(0.22) : VCPalette.elevatedSurface(for: colorScheme))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(boardMode == mode ? VCPalette.gold : VCPalette.border(for: colorScheme), lineWidth: boardMode == mode ? 2 : 1)
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("local_board_mode_\(mode.rawValue)")
                            }
                        }
                    }
                    .vcCard(highContrast: env.settings.highContrast)

                    VStack(alignment: .leading, spacing: 14) {
                        VCSectionHeader(title: "Tabletop Options")
                        Toggle(isOn: $env.settings.autoRotate) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Auto-Rotate Board")
                                    .font(.subheadline.weight(.semibold))
                                Text("Automatically turn the board toward the active player")
                                    .font(.caption)
                                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                            }
                        }
                        .tint(VCPalette.gold)
                    }
                    .vcCard(highContrast: env.settings.highContrast)
                }

                // Time Control
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(title: "Time Control")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                        ForEach(TimeControl.presets) { tc in
                            Button {
                                env.audio.play(.click)
                                selectedTimeControl = tc
                            } label: {
                                VStack(spacing: 3) {
                                    Text(tc.displayName).font(.headline.weight(.bold))
                                    Text(tc.category).font(.caption).foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                }
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(selectedTimeControl == tc ? VCPalette.gold.opacity(0.22) : VCPalette.elevatedSurface(for: colorScheme))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(selectedTimeControl == tc ? VCPalette.gold : VCPalette.border(for: colorScheme), lineWidth: selectedTimeControl == tc ? 2 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .vcCard(highContrast: env.settings.highContrast)

                Button {
                    startLocalMatch()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill")
                        Text("Start Local Match")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(VCPrimaryButtonStyle())
                .accessibilityIdentifier("local_start_match")
            }
            .padding(28)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("Local Multiplayer")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            boardMode = env.settings.preferredBoardMode
        }
    }

    private func startLocalMatch() {
        env.audio.play(.click)
        let w = whiteName.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = blackName.trimmingCharacters(in: .whitespacesAndNewlines)
        let config = GameLaunchConfig(
            mode: .localPassAndPlay,
            playerColor: .white,
            timeControl: selectedTimeControl,
            initialBoardMode: boardMode,
            whitePlayerName: w.isEmpty ? "White Player" : w,
            blackPlayerName: b.isEmpty ? "Black Player" : b
        )
        router.push(.gameplay(config))
    }
}
