//
//  CreateRoomView.swift
//  Van Chess
//

import SwiftUI
import ChessCore
import VanChessOnline
#if canImport(UIKit)
import UIKit
#endif

struct CreateRoomView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedTimeControl: TimeControl = .rapid10
    @State private var colorChoice: PlayerColorChoice = .random
    @State private var createdGame: OnlineGame?
    @State private var isCreating: Bool = false
    @State private var copiedFeedback: Bool = false
    @State private var errorMessage: String?
    @State private var subscription: OnlineSubscription?

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                if !env.online.isConfigured {
                    OnlineNotConfiguredCard()
                } else if let room = createdGame {
                    waitingRoomCard(room)
                } else {
                    configurationForm
                }
            }
            .padding(28)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("Create Private Room")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            subscription?.cancel()
            subscription = nil
        }
    }

    private var configurationForm: some View {
        VStack(spacing: 20) {
            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .font(.subheadline)
                    .foregroundColor(VCPalette.crimson)
                    .vcCard(cornerRadius: 12, padding: 12)
            }

            VStack(alignment: .leading, spacing: 14) {
                VCSectionHeader(title: "Your Color")
                HStack(spacing: 12) {
                    ForEach(PlayerColorChoice.allCases) { choice in
                        Button {
                            env.audio.play(.click)
                            colorChoice = choice
                        } label: {
                            Text(choice.displayName)
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(colorChoice == choice ? VCPalette.gold.opacity(0.22) : VCPalette.elevatedSurface(for: colorScheme))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(colorChoice == choice ? VCPalette.gold : VCPalette.border(for: colorScheme), lineWidth: colorChoice == choice ? 2 : 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .vcCard(highContrast: env.settings.highContrast)

            VStack(alignment: .leading, spacing: 14) {
                VCSectionHeader(title: "Time Control")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                    ForEach(TimeControl.presets.filter { !$0.isUnlimited }) { tc in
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
                createRoom()
            } label: {
                HStack(spacing: 10) {
                    if isCreating {
                        ProgressView().tint(.black)
                    } else {
                        Image(systemName: "plus.circle.fill")
                    }
                    Text(isCreating ? "Creating Room..." : "Generate Room & Invite Code")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(VCPrimaryButtonStyle())
            .disabled(isCreating)
        }
    }

    private func waitingRoomCard(_ room: OnlineGame) -> some View {
        let code = room.roomCode ?? "------"
        return VStack(spacing: 20) {
            Image(systemName: "person.2.wave.2.fill")
                .font(.system(size: 44))
                .foregroundColor(VCPalette.gold)

            Text("Room Ready — Waiting for Friend")
                .font(.title2.weight(.bold))

            Text("Share this invite code with your friend to start the match:")
                .font(.subheadline)
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))

            Text(code)
                .font(.system(size: 46, weight: .bold, design: .monospaced))
                .tracking(8)
                .foregroundStyle(VCPalette.goldGradient)
                .padding(.horizontal, 28)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(VCPalette.elevatedSurface(for: colorScheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(VCPalette.gold.opacity(0.6), lineWidth: 1.5)
                )

            HStack(spacing: 14) {
                Button {
                    #if canImport(UIKit)
                    UIPasteboard.general.string = code
                    #endif
                    copiedFeedback = true
                    env.haptics.selection()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        copiedFeedback = false
                    }
                } label: {
                    Label(copiedFeedback ? "Copied!" : "Copy Code", systemImage: copiedFeedback ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(VCPrimaryButtonStyle())

                ShareLink(item: "Join my Van Chess match! Room code: \(code)") {
                    Label("Share Invite", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(VCSecondaryButtonStyle())

                Button("Cancel Room") {
                    cancelRoom(room)
                }
                .buttonStyle(VCSecondaryButtonStyle())
            }

            HStack(spacing: 10) {
                ProgressView().tint(VCPalette.gold)
                Text("Listening for opponent to join...")
                    .font(.caption)
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
            }
            .padding(.top, 6)
        }
        .vcCard(cornerRadius: 20, padding: 28, highContrast: env.settings.highContrast)
    }

    private func createRoom() {
        isCreating = true
        errorMessage = nil
        Task {
            do {
                let room = try await env.online.createPrivateRoom(
                    initialSeconds: selectedTimeControl.initialSeconds,
                    incrementSeconds: selectedTimeControl.incrementSeconds,
                    colorPreference: colorChoice.rawValue
                )
                isCreating = false
                createdGame = room
                if room.status == .active {
                    enterGame(room)
                } else {
                    subscription?.cancel()
                    subscription = env.online.subscribe(
                        gameID: room.id,
                        onUpdate: { updated in
                            if updated.status == .active {
                                subscription?.cancel()
                                subscription = nil
                                enterGame(updated)
                            }
                        },
                        onPresence: { _ in },
                        onConnectionChange: { _ in }
                    )
                }
            } catch {
                isCreating = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func cancelRoom(_ room: OnlineGame) {
        subscription?.cancel()
        subscription = nil
        createdGame = nil
        Task {
            _ = try? await env.online.abort(gameID: room.id)
        }
    }

    private func enterGame(_ onlineGame: OnlineGame) {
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
        router.replaceTop(with: .gameplay(config))
    }
}
