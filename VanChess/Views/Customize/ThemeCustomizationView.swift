//
//  ThemeCustomizationView.swift
//  Van Chess
//

import SwiftUI
import ChessCore

struct ThemeCustomizationView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.colorScheme) private var colorScheme

    @StateObject private var previewBoardModel = BoardViewModel()
    @State private var previewMode: BoardViewMode = .mode3D

    private var activeTheme: BoardTheme {
        BoardTheme.theme(id: env.settings.themeID)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                // Live 3D / 2D Preview Card
                VStack(spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(activeTheme.name)
                                .font(.title2.weight(.bold))
                            Text(activeTheme.subtitle)
                                .font(.subheadline)
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                        }
                        Spacer()
                        Picker("Preview", selection: $previewMode) {
                            ForEach(BoardViewMode.allCases) { m in
                                Text(m.displayName).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 220)
                    }

                    ZStack {
                        if previewMode == .mode3D {
                            ThemePreview3DView(
                                themeID: activeTheme.id,
                                quality: env.settings.graphicsQuality
                            )
                            .id("\(activeTheme.id)_\(env.settings.graphicsQuality.rawValue)")
                            .frame(height: 300)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        } else {
                            Board2DView(
                                model: previewBoardModel,
                                pieceStyle: env.settings.pieceStyle,
                                highContrast: env.settings.highContrast
                            )
                            .frame(width: 300, height: 300)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .vcCard(cornerRadius: 20, padding: 18, highContrast: env.settings.highContrast)

                // All 10 Themes Grid
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(
                        title: "Board Themes",
                        subtitle: "10 handcrafted 3D PBR & 2D luxury board palettes"
                    )

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
                        ForEach(BoardTheme.all) { theme in
                            let isSelected = env.settings.themeID == theme.id
                            Button {
                                env.audio.play(.click)
                                env.haptics.selection()
                                env.settings.themeID = theme.id
                                previewBoardModel.themeID = theme.id
                            } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    // Swatch grid preview
                                    HStack(spacing: 0) {
                                        VStack(spacing: 0) {
                                            theme.lightSquare
                                            theme.darkSquare
                                        }
                                        VStack(spacing: 0) {
                                            theme.darkSquare
                                            theme.lightSquare
                                        }
                                        theme.accent
                                            .frame(width: 28)
                                    }
                                    .frame(height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(theme.accent.opacity(0.6), lineWidth: 1)
                                    )

                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(theme.name)
                                                .font(.subheadline.weight(.bold))
                                                .foregroundColor(VCPalette.primaryText(for: colorScheme))
                                                .lineLimit(1)
                                            Text(theme.subtitle)
                                                .font(.caption2)
                                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                                .lineLimit(2)
                                        }
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundColor(VCPalette.gold)
                                        }
                                    }
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(isSelected ? theme.accent.opacity(0.16) : VCPalette.elevatedSurface(for: colorScheme))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(isSelected ? VCPalette.gold : VCPalette.border(for: colorScheme), lineWidth: isSelected ? 2 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("theme_\(theme.id)")
                        }
                    }
                }
                .vcCard(cornerRadius: 20, padding: 18, highContrast: env.settings.highContrast)

                // 2D Piece Style Picker
                VStack(alignment: .leading, spacing: 14) {
                    VCSectionHeader(
                        title: "2D Piece Silhouette Style",
                        subtitle: "Original vector Staunton silhouettes rendered with SwiftUI Path"
                    )

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                        ForEach(PieceStyle.allCases) { style in
                            let isSelected = env.settings.pieceStyle == style
                            Button {
                                env.audio.play(.click)
                                env.haptics.selection()
                                env.settings.pieceStyle = style
                            } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(spacing: 8) {
                                        PieceVectorView(piece: Piece(.king, .white), theme: activeTheme, style: style, size: 36)
                                        PieceVectorView(piece: Piece(.queen, .black), theme: activeTheme, style: style, size: 36)
                                        PieceVectorView(piece: Piece(.knight, .white), theme: activeTheme, style: style, size: 36)
                                        PieceVectorView(piece: Piece(.rook, .black), theme: activeTheme, style: style, size: 36)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(activeTheme.darkSquare.opacity(0.35)))

                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(style.displayName)
                                                .font(.subheadline.weight(.bold))
                                                .foregroundColor(VCPalette.primaryText(for: colorScheme))
                                            Text(style.subtitle)
                                                .font(.caption2)
                                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                                .lineLimit(2)
                                        }
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundColor(VCPalette.gold)
                                        }
                                    }
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill(isSelected ? VCPalette.gold.opacity(0.16) : VCPalette.elevatedSurface(for: colorScheme))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(isSelected ? VCPalette.gold : VCPalette.border(for: colorScheme), lineWidth: isSelected ? 2 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .vcCard(cornerRadius: 20, padding: 18, highContrast: env.settings.highContrast)
            }
            .padding(28)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("Customize Themes")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            previewBoardModel.themeID = env.settings.themeID
            previewBoardModel.interactionEnabled = false
            previewBoardModel.showCoordinates = true
        }
    }
}
