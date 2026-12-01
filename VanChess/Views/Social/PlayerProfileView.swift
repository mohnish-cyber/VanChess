//
//  PlayerProfileView.swift
//  Van Chess
//

import SwiftUI

struct PlayerProfileView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    @State private var localNameDraft: String = ""
    @State private var onlineUsernameDraft: String = ""
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var isRegisterMode: Bool = true
    @State private var statusMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                // Local Profile Header
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 18) {
                        ZStack {
                            Circle()
                                .fill(VCPalette.goldGradient)
                                .frame(width: 72, height: 72)
                            Text(String((env.online.profile?.username ?? env.settings.playerDisplayName).prefix(2)).uppercased())
                                .font(.title2.weight(.bold))
                                .foregroundColor(Color(red: 0.08, green: 0.07, blue: 0.05))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(env.online.profile?.username ?? env.settings.playerDisplayName)
                                .font(.title2.weight(.bold))
                            HStack(spacing: 8) {
                                VCBadge(text: "Puzzle Rating \(env.puzzleProgress.rating)", color: VCPalette.gold)
                                if let onlineRating = env.online.profile?.rating {
                                    VCBadge(text: "Online \(onlineRating)", color: VCPalette.emerald)
                                }
                            }
                        }

                        Spacer()

                        Button("View Statistics") {
                            router.push(.statistics)
                        }
                        .buttonStyle(VCSecondaryButtonStyle())
                    }

                    Divider()

                    HStack(spacing: 12) {
                        TextField("Local Display Name", text: $localNameDraft)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))
                        Button("Save Name") {
                            let trimmed = localNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                env.settings.playerDisplayName = trimmed
                                statusMessage = "Local display name updated."
                            }
                        }
                        .buttonStyle(VCPrimaryButtonStyle())
                    }
                }
                .vcCard(highContrast: env.settings.highContrast)

                // Quick Overview KPIs
                HStack(spacing: 14) {
                    profileMetric("Matches", "\(env.statistics.stats.totalGames)")
                    profileMetric("Wins", "\(env.statistics.stats.wins)")
                    profileMetric("Puzzles Solved", "\(env.puzzleProgress.solvedIDs.count)")
                    profileMetric("Lessons Done", "\(env.trainingProgress.state.completedLessonIDs.count)")
                }

                // Online Account Section
                if !env.online.isConfigured {
                    OnlineNotConfiguredCard()
                } else {
                    onlineAccountCard
                }
            }
            .padding(28)
            .frame(maxWidth: 880)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("Player Profile")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            localNameDraft = env.settings.playerDisplayName
            onlineUsernameDraft = env.online.profile?.username ?? ""
        }
    }

    private func profileMetric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundColor(VCPalette.gold)
            Text(title)
                .font(.caption)
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity)
        .vcCard(cornerRadius: 16, padding: 14, highContrast: env.settings.highContrast)
    }

    private var onlineAccountCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VCSectionHeader(
                title: "Online Account",
                subtitle: env.online.isSignedIn
                    ? (env.online.isGuest ? "Signed in as Guest — upgrade to save your rating across devices." : "Signed in with registered account.")
                    : "Sign in to play rated online matches and appear on leaderboards."
            )

            if let msg = statusMessage ?? env.online.errorMessage {
                Text(msg)
                    .font(.subheadline)
                    .foregroundColor(VCPalette.gold)
            }

            if env.online.isSignedIn {
                HStack(spacing: 12) {
                    TextField("Online Username", text: $onlineUsernameDraft)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))
                    Button("Update Username") {
                        Task {
                            if await env.online.updateUsername(onlineUsernameDraft) {
                                statusMessage = "Online username updated."
                            }
                        }
                    }
                    .buttonStyle(VCPrimaryButtonStyle())
                    .disabled(env.online.isLoading || onlineUsernameDraft.trimmingCharacters(in: .whitespaces).count < 3)
                }

                if !env.online.isGuest {
                    Button("Sign Out", role: .destructive) {
                        Task { await env.online.signOut() }
                    }
                    .buttonStyle(VCSecondaryButtonStyle())
                }
            }

            if !env.online.isSignedIn || env.online.isGuest {
                Divider()

                Picker("Account Action", selection: $isRegisterMode) {
                    Text(env.online.isGuest ? "Upgrade Guest Account" : "Register").tag(true)
                    Text("Sign In").tag(false)
                }
                .pickerStyle(.segmented)

                TextField("Email", text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled(true)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))

                SecureField("Password (min 6 characters)", text: $password)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))

                HStack(spacing: 12) {
                    Button {
                        Task {
                            let ok: Bool
                            if isRegisterMode {
                                ok = await env.online.register(email: email, password: password)
                            } else {
                                ok = await env.online.signIn(email: email, password: password)
                            }
                            if ok {
                                statusMessage = isRegisterMode ? "Account registered!" : "Signed in!"
                                onlineUsernameDraft = env.online.profile?.username ?? ""
                            }
                        }
                    } label: {
                        Text(isRegisterMode ? "Save & Upgrade Account" : "Sign In")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(VCPrimaryButtonStyle())
                    .disabled(env.online.isLoading || email.isEmpty || password.count < 6)

                    if !env.online.isSignedIn {
                        Button("Continue as Guest") {
                            Task {
                                await env.online.signInAsGuest()
                                onlineUsernameDraft = env.online.profile?.username ?? ""
                            }
                        }
                        .buttonStyle(VCSecondaryButtonStyle())
                    }
                }
            }
        }
        .vcCard(highContrast: env.settings.highContrast)
    }
}
