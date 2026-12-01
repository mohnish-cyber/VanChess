//
//  JoinRoomView.swift
//  Van Chess
//

import SwiftUI
import ChessCore
import VanChessOnline
#if canImport(UIKit)
import UIKit
#endif

struct JoinRoomView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    @State private var roomCode: String = ""
    @State private var isJoining: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                if !env.online.isConfigured {
                    OnlineNotConfiguredCard()
                } else {
                    VStack(spacing: 20) {
                        Image(systemName: "key.viewfinder")
                            .font(.system(size: 44))
                            .foregroundColor(VCPalette.gold)

                        Text("Join Private Room")
                            .font(.title2.weight(.bold))

                        Text("Enter the invite code shared by your friend.")
                            .font(.subheadline)
                            .foregroundColor(VCPalette.secondaryText(for: colorScheme))

                        TextField("ROOM CODE", text: $roomCode)
                            .font(.system(size: 32, weight: .bold, design: .monospaced))
                            .multilineTextAlignment(.center)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled(true)
                            .padding(.vertical, 16)
                            .padding(.horizontal, 20)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(VCPalette.elevatedSurface(for: colorScheme))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(VCPalette.gold.opacity(0.5), lineWidth: 1.5)
                            )
                            .frame(maxWidth: 360)
                            .onChange(of: roomCode) { newValue in
                                let filtered = newValue.uppercased().filter { $0.isLetter || $0.isNumber }
                                if filtered != roomCode {
                                    roomCode = String(filtered.prefix(10))
                                }
                            }

                        if let errorMessage = errorMessage {
                            Text(errorMessage)
                                .font(.subheadline)
                                .foregroundColor(VCPalette.crimson)
                        }

                        HStack(spacing: 14) {
                            Button {
                                #if canImport(UIKit)
                                if let pasted = UIPasteboard.general.string {
                                    roomCode = pasted.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                                }
                                #endif
                            } label: {
                                Label("Paste Code", systemImage: "doc.on.clipboard")
                            }
                            .buttonStyle(VCSecondaryButtonStyle())

                            Button {
                                joinRoom()
                            } label: {
                                HStack(spacing: 8) {
                                    if isJoining { ProgressView().tint(.black) }
                                    Text(isJoining ? "Joining..." : "Join Match")
                                }
                                .frame(minWidth: 160)
                            }
                            .buttonStyle(VCPrimaryButtonStyle())
                            .disabled(isJoining || roomCode.trimmingCharacters(in: .whitespacesAndNewlines).count < 4)
                        }
                    }
                    .vcCard(cornerRadius: 20, padding: 30, highContrast: env.settings.highContrast)
                }
            }
            .padding(28)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("Join Room")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func joinRoom() {
        isJoining = true
        errorMessage = nil
        let code = roomCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        Task {
            do {
                let joined = try await env.online.joinRoom(code: code)
                isJoining = false
                let userColor: PieceColor
                if let uid = env.online.currentUserID, joined.color(of: uid) == "black" {
                    userColor = .black
                } else {
                    userColor = .white
                }
                let tc = GameController.makeTimeControl(
                    initialSeconds: joined.initialSeconds,
                    incrementSeconds: joined.incrementSeconds
                )
                let config = GameLaunchConfig(
                    mode: .online,
                    playerColor: userColor,
                    timeControl: tc,
                    initialBoardMode: env.settings.preferredBoardMode,
                    whitePlayerName: joined.whiteName ?? "White",
                    blackPlayerName: joined.blackName ?? "Black",
                    onlineGame: joined
                )
                router.replaceTop(with: .gameplay(config))
            } catch {
                isJoining = false
                errorMessage = error.localizedDescription
            }
        }
    }
}
