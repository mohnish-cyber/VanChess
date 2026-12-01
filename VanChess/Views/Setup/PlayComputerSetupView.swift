//
//  PlayComputerSetupView.swift
//  Van Chess
//

import SwiftUI
import ChessCore

struct PlayComputerSetupView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    @State private var colorChoice: PlayerColorChoice = .white
    @State private var selectedTimeControl: TimeControl = .rapid10
    @State private var boardMode: BoardViewMode = .mode3D
    @State private var customThinkTimeEnabled: Bool = false
    @State private var customThinkTimeSeconds: Double = 1.0

    private var selectedDifficulty: EngineDifficulty {
        EngineDifficulty.level(env.settings.lastDifficultyLevel)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                // Difficulty Card
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(
                        title: "AI Opponent Strength",
                        subtitle: "Powered by embedded Stockfish across 10 calibrated levels"
                    )

                    Button {
                        env.audio.play(.click)
                        router.push(.aiDifficultySelection)
                    } label: {
                        HStack(spacing: 16) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(VCPalette.gold.opacity(0.18))
                                    .frame(width: 56, height: 56)
                                Text("\(selectedDifficulty.level)")
                                    .font(.title2.weight(.bold))
                                    .foregroundColor(VCPalette.gold)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(selectedDifficulty.name)
                                        .font(.headline.weight(.bold))
                                        .foregroundColor(VCPalette.primaryText(for: colorScheme))
                                    VCBadge(text: selectedDifficulty.vcEloBadge, color: VCPalette.gold)
                                }
                                Text("\(selectedDifficulty.vcTierLabel) tier • Default think time \(selectedDifficulty.moveTimeMs) ms")
                                    .font(.subheadline)
                                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                            }

                            Spacer()

                            HStack(spacing: 4) {
                                Text("Change")
                                    .font(.subheadline.weight(.semibold))
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundColor(VCPalette.gold)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(VCPalette.elevatedSurface(for: colorScheme))
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("computer_select_difficulty")
                }
                .vcCard(highContrast: env.settings.highContrast)

                // Color & Board Mode
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        VCSectionHeader(title: "Play As")
                        HStack(spacing: 10) {
                            ForEach(PlayerColorChoice.allCases) { choice in
                                Button {
                                    env.audio.play(.click)
                                    colorChoice = choice
                                } label: {
                                    VStack(spacing: 8) {
                                        sidePreviewIcon(for: choice)
                                        Text(choice.displayName)
                                            .font(.subheadline.weight(.semibold))
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 74)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(colorChoice == choice ? VCPalette.gold.opacity(0.22) : VCPalette.elevatedSurface(for: colorScheme))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(colorChoice == choice ? VCPalette.gold : VCPalette.border(for: colorScheme), lineWidth: colorChoice == choice ? 2 : 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .vcCard(highContrast: env.settings.highContrast)

                    VStack(alignment: .leading, spacing: 14) {
                        VCSectionHeader(title: "Board View")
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
                                    .frame(maxWidth: .infinity, minHeight: 74)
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
                            }
                        }
                    }
                    .vcCard(highContrast: env.settings.highContrast)
                }

                // Time Control
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(title: "Time Control", subtitle: "Select a clock preset or unlimited casual play")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                        ForEach(TimeControl.presets) { tc in
                            Button {
                                env.audio.play(.click)
                                selectedTimeControl = tc
                            } label: {
                                VStack(spacing: 3) {
                                    Text(tc.displayName)
                                        .font(.headline.weight(.bold))
                                        .foregroundColor(VCPalette.primaryText(for: colorScheme))
                                    Text(tc.category)
                                        .font(.caption)
                                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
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

                // Engine Think Time Override
                VStack(alignment: .leading, spacing: 12) {
                    Toggle(isOn: $customThinkTimeEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Custom AI Think Time")
                                .font(.headline)
                            Text("Override the default move time for this difficulty level")
                                .font(.caption)
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                        }
                    }
                    .tint(VCPalette.gold)

                    if customThinkTimeEnabled {
                        HStack {
                            Text("Think Time")
                                .font(.subheadline)
                            Slider(value: $customThinkTimeSeconds, in: 0.2...5.0, step: 0.2)
                                .tint(VCPalette.gold)
                            Text(String(format: "%.1fs", customThinkTimeSeconds))
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                }
                .vcCard(highContrast: env.settings.highContrast)

                // Start Match CTA
                Button {
                    startMatch()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill")
                        Text("Start Match Against \(selectedDifficulty.name)")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(VCPrimaryButtonStyle())
                .accessibilityIdentifier("computer_start_match")
            }
            .padding(28)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("Play Against Computer")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            boardMode = env.settings.preferredBoardMode
        }
    }

    @ViewBuilder
    private func sidePreviewIcon(for choice: PlayerColorChoice) -> some View {
        switch choice {
        case .white:
            PieceVectorView(piece: Piece(.king, .white), theme: env.settings.currentTheme, style: env.settings.pieceStyle, size: 30)
        case .black:
            PieceVectorView(piece: Piece(.king, .black), theme: env.settings.currentTheme, style: env.settings.pieceStyle, size: 30)
        case .random:
            Image(systemName: "shuffle")
                .font(.title2.weight(.semibold))
                .foregroundColor(VCPalette.gold)
                .frame(height: 30)
        }
    }

    private func startMatch() {
        env.audio.play(.click)
        let resolvedColor = colorChoice.resolvedColor()
        let aiName = "Stockfish • \(selectedDifficulty.name)"
        let playerName = env.settings.playerDisplayName
        let config = GameLaunchConfig(
            mode: .vsComputer,
            playerColor: resolvedColor,
            difficultyLevel: selectedDifficulty.level,
            aiThinkTimeMs: customThinkTimeEnabled ? Int(customThinkTimeSeconds * 1000.0) : nil,
            timeControl: selectedTimeControl,
            initialBoardMode: boardMode,
            whitePlayerName: resolvedColor == .white ? playerName : aiName,
            blackPlayerName: resolvedColor == .black ? playerName : aiName
        )
        router.push(.gameplay(config))
    }
}
