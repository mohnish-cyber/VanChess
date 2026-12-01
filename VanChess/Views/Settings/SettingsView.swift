//
//  SettingsView.swift
//  Van Chess
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    @State private var showResetConfirm: Bool = false
    @State private var resetSuccessToast: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Appearance & Accessibility
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(title: "Appearance & Accessibility")

                    HStack {
                        Text("Theme Appearance")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Picker("Appearance", selection: Binding(
                            get: { env.settings.appearance },
                            set: { env.settings.appearance = $0 }
                        )) {
                            ForEach(AppearanceMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 340)
                    }

                    Toggle("High Contrast Borders & Highlights", isOn: $env.settings.highContrast)
                        .tint(VCPalette.gold)

                    Toggle("Reduce Motion (Disable Board Animations)", isOn: $env.settings.reduceMotionOverride)
                        .tint(VCPalette.gold)
                }
                .vcCard(highContrast: env.settings.highContrast)

                // Audio & Haptics
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(title: "Audio & Haptics", subtitle: "Respects hardware silent switch via ambient audio session")

                    Toggle("Sound Effects", isOn: $env.settings.soundEnabled)
                        .tint(VCPalette.gold)

                    HStack {
                        Text("SFX Volume")
                            .font(.subheadline)
                            .frame(width: 120, alignment: .leading)
                        Slider(value: $env.settings.soundVolume, in: 0...1)
                            .tint(VCPalette.gold)
                            .disabled(!env.settings.soundEnabled)
                        Text("\(Int((env.settings.soundVolume * 100).rounded()))%")
                            .font(.caption.monospacedDigit())
                            .frame(width: 42, alignment: .trailing)
                    }

                    Divider()

                    Toggle("Ambient Background Music", isOn: $env.settings.musicEnabled)
                        .tint(VCPalette.gold)

                    HStack {
                        Text("Music Volume")
                            .font(.subheadline)
                            .frame(width: 120, alignment: .leading)
                        Slider(value: $env.settings.musicVolume, in: 0...1)
                            .tint(VCPalette.gold)
                            .disabled(!env.settings.musicEnabled)
                        Text("\(Int((env.settings.musicVolume * 100).rounded()))%")
                            .font(.caption.monospacedDigit())
                            .frame(width: 42, alignment: .trailing)
                    }

                    Divider()

                    Toggle("Haptic Feedback", isOn: $env.settings.hapticsEnabled)
                        .tint(VCPalette.gold)
                }
                .vcCard(highContrast: env.settings.highContrast)

                // Graphics & 3D Camera
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(
                        title: "Graphics & 3D Camera",
                        subtitle: "Recommended for this iPad: \(GraphicsQuality.recommendedForDevice.displayName)"
                    )

                    Picker("Graphics Quality", selection: Binding(
                        get: { env.settings.graphicsQuality },
                        set: { env.settings.graphicsQuality = $0 }
                    )) {
                        ForEach(GraphicsQuality.allCases) { q in
                            Text(q.displayName).tag(q)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(env.settings.graphicsQuality.detail)
                        .font(.caption)
                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))

                    Divider()

                    HStack {
                        Text("Animation Speed")
                            .font(.subheadline)
                            .frame(width: 140, alignment: .leading)
                        Slider(value: $env.settings.animationSpeed, in: 0.5...2.0, step: 0.1)
                            .tint(VCPalette.gold)
                            .disabled(env.settings.reduceMotionOverride)
                        Text(String(format: "%.1fx", env.settings.animationSpeed))
                            .font(.caption.monospacedDigit())
                            .frame(width: 42, alignment: .trailing)
                    }

                    HStack {
                        Text("3D Camera Sensitivity")
                            .font(.subheadline)
                            .frame(width: 160, alignment: .leading)
                        Slider(value: $env.settings.cameraSensitivity, in: 0.25...2.0, step: 0.05)
                            .tint(VCPalette.gold)
                        Text(String(format: "%.2fx", env.settings.cameraSensitivity))
                            .font(.caption.monospacedDigit())
                            .frame(width: 46, alignment: .trailing)
                    }

                    Toggle("Cinematic Checkmate Camera", isOn: $env.settings.cinematicCheckmate)
                        .tint(VCPalette.gold)
                }
                .vcCard(highContrast: env.settings.highContrast)

                // Board & Gameplay
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(title: "Board & Gameplay")

                    HStack {
                        Text("Default Board View")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Picker("Board Mode", selection: Binding(
                            get: { env.settings.preferredBoardMode },
                            set: { env.settings.preferredBoardMode = $0 }
                        )) {
                            ForEach(BoardViewMode.allCases) { m in
                                Text(m.displayName).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 240)
                    }

                    Toggle("Show Legal Move Indicators", isOn: $env.settings.showLegalMoves)
                        .tint(VCPalette.gold)

                    Toggle("Show Board Coordinates (a–h, 1–8)", isOn: $env.settings.showCoordinates)
                        .tint(VCPalette.gold)

                    Toggle("Auto-Rotate Board (Pass & Play / 3D Camera)", isOn: $env.settings.autoRotate)
                        .tint(VCPalette.gold)

                    HStack {
                        Text("Language")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Picker("Language", selection: $env.settings.languageCode) {
                            Text("English").tag("en")
                            Text("System Default").tag("system")
                        }
                        .pickerStyle(.menu)
                    }

                    Button {
                        router.push(.themeCustomization)
                    } label: {
                        HStack {
                            Label("Board Theme & Piece Styles", systemImage: "paintpalette.fill")
                            Spacer()
                            Text(env.settings.currentTheme.name)
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(VCPalette.gold)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
                .vcCard(highContrast: env.settings.highContrast)

                // About & Data Reset
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(title: "About & Data")

                    Button {
                        router.push(.aboutLicenses)
                    } label: {
                        HStack {
                            Label("About Van Chess & Open Source Licenses", systemImage: "doc.text.fill")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(VCPalette.gold)
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings_about_licenses")

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Reset All Local Data")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(VCPalette.crimson)
                            Text("Clears saved matches, unfinished games, statistics, puzzle progress, and restores default settings.")
                                .font(.caption)
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                        }
                        Spacer()
                        Button("Reset All") {
                            showResetConfirm = true
                        }
                        .buttonStyle(VCPrimaryButtonStyle(isDestructive: true))
                    }

                    if resetSuccessToast {
                        Text("All local data and preferences have been reset.")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(VCPalette.emerald)
                    }
                }
                .vcCard(highContrast: env.settings.highContrast)
            }
            .padding(28)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Reset All Data?", isPresented: $showResetConfirm) {
            Button("Reset Everything", role: .destructive) {
                env.resetAllData()
                resetSuccessToast = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes local match history, statistics, puzzle progress, lesson completion, and resets settings to defaults.")
        }
    }
}
