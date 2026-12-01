//
//  AIDifficultySelectionView.swift
//  Van Chess
//

import SwiftUI

struct AIDifficultySelectionView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VCSectionHeader(
                    title: "Select Engine Strength",
                    subtitle: "Choose from 10 Stockfish strength profiles, from Absolute Beginner to Maximum Engine Strength."
                )

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 14)], spacing: 14) {
                    ForEach(EngineDifficulty.all) { diff in
                        let isSelected = env.settings.lastDifficultyLevel == diff.level
                        let isBeaten = env.statistics.stats.highestBeatenDifficulty >= diff.level

                        Button {
                            env.audio.play(.click)
                            env.haptics.selection()
                            env.settings.lastDifficultyLevel = diff.level
                            router.pop()
                        } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(spacing: 14) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(isSelected ? VCPalette.gold : VCPalette.gold.opacity(0.16))
                                            .frame(width: 48, height: 48)
                                        Text("\(diff.level)")
                                            .font(.title3.weight(.bold))
                                            .foregroundColor(isSelected ? Color(red: 0.08, green: 0.07, blue: 0.05) : VCPalette.gold)
                                    }

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(diff.name)
                                            .font(.headline.weight(.bold))
                                            .foregroundColor(VCPalette.primaryText(for: colorScheme))
                                        HStack(spacing: 6) {
                                            VCBadge(text: diff.vcEloBadge, color: VCPalette.gold)
                                            VCBadge(text: diff.vcTierLabel, color: tierColor(for: diff.level))
                                            if isBeaten {
                                                VCBadge(text: "Defeated", color: VCPalette.emerald)
                                            }
                                        }
                                    }

                                    Spacer()

                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.title2)
                                            .foregroundColor(VCPalette.gold)
                                    }
                                }

                                // Strength meter
                                VStack(alignment: .leading, spacing: 4) {
                                    GeometryReader { barGeo in
                                        ZStack(alignment: .leading) {
                                            Capsule()
                                                .fill(VCPalette.border(for: colorScheme))
                                            Capsule()
                                                .fill(tierColor(for: diff.level))
                                                .frame(width: barGeo.size.width * (CGFloat(diff.level) / 10.0))
                                        }
                                    }
                                    .frame(height: 6)

                                    HStack {
                                        Text("Skill Level \(diff.skillLevel)/20")
                                        Spacer()
                                        if let depth = diff.depth {
                                            Text("Depth \(depth) • \(diff.moveTimeMs) ms")
                                        } else {
                                            Text("Adaptive Depth • \(diff.moveTimeMs) ms")
                                        }
                                    }
                                    .font(.caption)
                                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                }
                            }
                            .vcCard(cornerRadius: 16, padding: 16, highContrast: env.settings.highContrast)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(isSelected ? VCPalette.gold : Color.clear, lineWidth: 2)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("difficulty_level_\(diff.level)")
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("AI Difficulty")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tierColor(for level: Int) -> Color {
        switch level {
        case 1...2: return VCPalette.emerald
        case 3...4: return Color(red: 0.25, green: 0.66, blue: 0.92)
        case 5...6: return VCPalette.gold
        case 7...8: return VCPalette.amber
        default: return VCPalette.crimson
        }
    }
}
