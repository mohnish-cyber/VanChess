//
//  StatisticsView.swift
//  Van Chess
//

import SwiftUI

struct StatisticsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.colorScheme) private var colorScheme

    private var s: PlayerStatistics { env.statistics.stats }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Headline KPIs
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 14)], spacing: 14) {
                    kpiCard("Total Matches", "\(s.totalGames)", icon: "checkerboard.rectangle", accent: VCPalette.gold)
                    kpiCard("Win Rate", "\(Int((s.winRate * 100).rounded()))%", icon: "percent", accent: VCPalette.emerald)
                    kpiCard("Best Win Streak", "\(s.bestWinStreak)", icon: "flame.fill", accent: VCPalette.amber)
                    kpiCard("Time Played", s.totalPlayTimeSeconds.vcDurationFormatted, icon: "clock.fill", accent: Color(red: 0.34, green: 0.72, blue: 0.90))
                }

                // Mode Breakdown
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        VCSectionHeader(title: "Overall Record")
                        statRow("Wins", "\(s.wins)", color: VCPalette.emerald)
                        statRow("Losses", "\(s.losses)", color: VCPalette.crimson)
                        statRow("Draws", "\(s.draws)", color: VCPalette.amber)
                        statRow("Current Win Streak", "\(s.currentWinStreak)", color: VCPalette.gold)
                        statRow("Local Pass & Play Games", "\(s.localGames)", color: VCPalette.primaryText(for: colorScheme))
                    }
                    .vcCard(highContrast: env.settings.highContrast)

                    VStack(alignment: .leading, spacing: 12) {
                        VCSectionHeader(title: "Mode & Color Breakdown")
                        statRow("vs Computer", "\(s.vsComputerWins)W / \(s.vsComputerLosses)L / \(s.vsComputerDraws)D", color: VCPalette.gold)
                        statRow("Highest AI Defeated", s.highestBeatenDifficulty > 0 ? "Level \(s.highestBeatenDifficulty) (\(EngineDifficulty.level(s.highestBeatenDifficulty).name))" : "None yet", color: VCPalette.emerald)
                        statRow("Online", "\(s.onlineWins)W / \(s.onlineLosses)L / \(s.onlineDraws)D", color: Color(red: 0.34, green: 0.72, blue: 0.90))
                        statRow("As White", "\(s.whiteWins)/\(s.whiteGames) wins", color: VCPalette.primaryText(for: colorScheme))
                        statRow("As Black", "\(s.blackWins)/\(s.blackGames) wins", color: VCPalette.primaryText(for: colorScheme))
                    }
                    .vcCard(highContrast: env.settings.highContrast)
                }

                // Victory Methods & Training Progress
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        VCSectionHeader(title: "Victory Methods")
                        statRow("Checkmate", "\(s.checkmateWins)", color: VCPalette.gold)
                        statRow("Resignation", "\(s.resignationWins)", color: VCPalette.emerald)
                        statRow("Timeout", "\(s.timeoutWins)", color: VCPalette.amber)
                    }
                    .vcCard(highContrast: env.settings.highContrast)

                    VStack(alignment: .leading, spacing: 12) {
                        VCSectionHeader(title: "Training & Puzzles")
                        statRow("Puzzle Rating", "\(env.puzzleProgress.rating)", color: VCPalette.gold)
                        statRow("Puzzles Solved", "\(env.puzzleProgress.solvedIDs.count)", color: VCPalette.emerald)
                        statRow("Puzzle Best Streak", "\(env.puzzleProgress.bestStreak)", color: VCPalette.amber)
                        statRow("Lessons Completed", "\(env.trainingProgress.state.completedLessonIDs.count) / \(env.content.lessons.count)", color: Color(red: 0.34, green: 0.72, blue: 0.90))
                        statRow("Openings Practiced", "\(env.trainingProgress.state.practicedOpeningIDs.count) / \(env.content.featuredOpenings.count)", color: VCPalette.primaryText(for: colorScheme))
                    }
                    .vcCard(highContrast: env.settings.highContrast)
                }

                // Favorite Openings
                VStack(alignment: .leading, spacing: 12) {
                    VCSectionHeader(title: "Favorite Openings", subtitle: "Most frequently reached openings across your completed matches")
                    if s.favoriteOpenings.isEmpty {
                        Text("Complete matches to discover your favorite openings.")
                            .font(.subheadline)
                            .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                    } else {
                        let maxCount = max(1, s.favoriteOpenings.first?.count ?? 1)
                        ForEach(s.favoriteOpenings, id: \.name) { item in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(item.name)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text("\(item.count) games")
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(VCPalette.gold)
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(VCPalette.border(for: colorScheme))
                                        Capsule()
                                            .fill(VCPalette.goldGradient)
                                            .frame(width: geo.size.width * (CGFloat(item.count) / CGFloat(maxCount)))
                                    }
                                }
                                .frame(height: 7)
                            }
                        }
                    }
                }
                .vcCard(highContrast: env.settings.highContrast)
            }
            .padding(28)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func kpiCard(_ title: String, _ value: String, icon: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(accent)
            Text(value)
                .font(.title.weight(.bold).monospacedDigit())
                .foregroundColor(VCPalette.primaryText(for: colorScheme))
            Text(title)
                .font(.caption)
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .vcCard(cornerRadius: 18, padding: 16, highContrast: env.settings.highContrast)
    }

    private func statRow(_ label: String, _ value: String, color: Color) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
            Spacer()
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundColor(color)
        }
    }
}
