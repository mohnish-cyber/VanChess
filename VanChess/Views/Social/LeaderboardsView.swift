//
//  LeaderboardsView.swift
//  Van Chess
//

import SwiftUI
import VanChessOnline

struct LeaderboardsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if !env.online.isConfigured {
                    OnlineNotConfiguredCard()
                } else if env.online.isLoading && env.online.leaderboard.isEmpty {
                    ProgressView("Loading Leaderboard...")
                        .tint(VCPalette.gold)
                        .padding(48)
                } else if env.online.leaderboard.isEmpty {
                    VCEmptyStateView(
                        systemImage: "trophy",
                        title: "No Ranked Players Yet",
                        message: "Play online games to establish your rating and claim the top spot.",
                        actionTitle: "Refresh"
                    ) {
                        Task { await env.online.refreshLeaderboard() }
                    }
                    .vcCard()
                } else {
                    if env.online.leaderboard.count >= 3 {
                        podiumHeader(Array(env.online.leaderboard.prefix(3)))
                    }

                    VStack(spacing: 8) {
                        ForEach(Array(env.online.leaderboard.enumerated()), id: \.element.id) { index, player in
                            leaderboardRow(rank: index + 1, player: player)
                        }
                    }
                    .vcCard(cornerRadius: 18, padding: 14, highContrast: env.settings.highContrast)
                }
            }
            .padding(28)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("Leaderboards")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if env.online.isConfigured {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { await env.online.refreshLeaderboard() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
        .task {
            if env.online.isConfigured {
                await env.online.refreshLeaderboard()
            }
        }
    }

    private func podiumHeader(_ topThree: [OnlineProfile]) -> some View {
        HStack(alignment: .bottom, spacing: 14) {
            podiumCard(rank: 2, player: topThree[1], accent: Color(red: 0.78, green: 0.80, blue: 0.84), height: 140)
            podiumCard(rank: 1, player: topThree[0], accent: VCPalette.gold, height: 168)
            podiumCard(rank: 3, player: topThree[2], accent: Color(red: 0.78, green: 0.52, blue: 0.30), height: 128)
        }
    }

    private func podiumCard(rank: Int, player: OnlineProfile, accent: Color, height: CGFloat) -> some View {
        VStack(spacing: 8) {
            Image(systemName: rank == 1 ? "crown.fill" : "medal.fill")
                .font(.title2)
                .foregroundColor(accent)
            Text("#\(rank)")
                .font(.caption.weight(.bold))
                .foregroundColor(accent)
            Text(player.username)
                .font(.headline.weight(.bold))
                .lineLimit(1)
            Text("\(player.rating)")
                .font(.title3.monospacedDigit().weight(.bold))
                .foregroundColor(VCPalette.gold)
            Text("\(player.wins)W / \(player.losses)L")
                .font(.caption2)
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity, minHeight: height)
        .vcCard(cornerRadius: 18, padding: 14, highContrast: env.settings.highContrast)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(accent.opacity(0.6), lineWidth: 1.5)
        )
    }

    private func leaderboardRow(rank: Int, player: OnlineProfile) -> some View {
        let isMe = (player.id == env.online.currentUserID)
        return HStack(spacing: 14) {
            Text("#\(rank)")
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundColor(rank <= 3 ? VCPalette.gold : VCPalette.secondaryText(for: colorScheme))
                .frame(width: 40, alignment: .trailing)

            Circle()
                .fill(player.isOnline ? VCPalette.emerald : Color.gray.opacity(0.4))
                .frame(width: 9, height: 9)

            Text(player.username)
                .font(.subheadline.weight(isMe ? .bold : .semibold))
            if isMe {
                VCBadge(text: "You", color: VCPalette.gold)
            }

            Spacer()

            Text("\(player.gamesPlayed) games")
                .font(.caption)
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))

            Text("\(player.wins)W-\(player.losses)L-\(player.draws)D")
                .font(.caption.monospacedDigit())
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                .frame(width: 100, alignment: .trailing)

            Text("\(player.rating)")
                .font(.headline.monospacedDigit().weight(.bold))
                .foregroundColor(VCPalette.gold)
                .frame(width: 60, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isMe ? VCPalette.gold.opacity(0.16) : VCPalette.elevatedSurface(for: colorScheme))
        )
    }
}
