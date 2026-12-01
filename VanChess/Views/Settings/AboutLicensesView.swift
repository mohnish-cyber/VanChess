//
//  AboutLicensesView.swift
//  Van Chess
//

import SwiftUI
import ChessCore

struct AboutLicensesView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedLicense: LicenseDocument?

    private var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Header card
                VStack(spacing: 12) {
                    PieceVectorView(
                        piece: Piece(.king, .white),
                        theme: BoardTheme.theme(id: "gold_black"),
                        style: .royal,
                        size: 68
                    )
                    Text("VAN CHESS")
                        .font(.system(size: 28, weight: .bold, design: .serif))
                        .tracking(4)
                        .foregroundStyle(VCPalette.goldGradient)
                    Text("Version \(appVersion) • Native iPadOS")
                        .font(.subheadline)
                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                    Text("Bundle ID: com.vanchess.game")
                        .font(.caption.monospaced())
                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                }
                .frame(maxWidth: .infinity)
                .vcCard(cornerRadius: 20, padding: 24, highContrast: env.settings.highContrast)

                // GPL-3.0 Notice
                VStack(alignment: .leading, spacing: 10) {
                    VCSectionHeader(
                        title: "GNU General Public License v3.0 (GPL-3.0)",
                        subtitle: "Open-source license compliance for embedded Stockfish"
                    )
                    Text("Van Chess embeds the Stockfish chess engine and is distributed under the terms of the GNU General Public License, version 3 (GPL-3.0). You are free to inspect, modify, and redistribute the complete corresponding source code under the same GPL-3.0 terms.")
                        .font(.subheadline)
                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                }
                .vcCard(highContrast: env.settings.highContrast)

                // Content & Engine Attributions
                VStack(alignment: .leading, spacing: 12) {
                    VCSectionHeader(title: "Third-Party Engine & Content Licenses")
                    attributionRow(
                        title: "Stockfish Chess Engine",
                        license: "GPL-3.0",
                        detail: "Official Stockfish C++ UCI engine with embedded NNUE evaluation networks."
                    )
                    Divider()
                    attributionRow(
                        title: "Lichess Chess Openings (ECO)",
                        license: "CC0-1.0",
                        detail: "Opening classification dataset used by the Opening Book and Opening Explorer."
                    )
                    Divider()
                    attributionRow(
                        title: "Lichess Tactical Puzzles",
                        license: "CC0-1.0",
                        detail: "Curated tactical puzzle positions verified with ChessCore."
                    )
                    Divider()
                    attributionRow(
                        title: "Original Art, 3D Geometry, Textures & Audio",
                        license: "GPL-3.0",
                        detail: "All procedural PBR textures, 3D SceneKit pieces, vector Staunton silhouettes, and sound effects were created originally for Van Chess."
                    )
                }
                .vcCard(highContrast: env.settings.highContrast)

                // Bundled License Texts from Resources/Licenses/
                VStack(alignment: .leading, spacing: 12) {
                    VCSectionHeader(
                        title: "Bundled License Documents",
                        subtitle: "Loaded directly from app bundle Resources/Licenses/"
                    )

                    if env.content.licenseDocuments.isEmpty {
                        Text("No additional license documents found in bundle.")
                            .font(.subheadline)
                            .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                    } else {
                        ForEach(env.content.licenseDocuments) { doc in
                            Button {
                                selectedLicense = doc
                            } label: {
                                HStack {
                                    Image(systemName: "doc.plaintext.fill")
                                        .foregroundColor(VCPalette.gold)
                                    Text(doc.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(VCPalette.primaryText(for: colorScheme))
                                    Spacer()
                                    Text(doc.id)
                                        .font(.caption.monospaced())
                                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundColor(VCPalette.gold)
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .vcCard(highContrast: env.settings.highContrast)
            }
            .padding(28)
            .frame(maxWidth: 880)
            .frame(maxWidth: .infinity)
        }
        .vcScreenBackground()
        .navigationTitle("About & Licenses")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedLicense) { doc in
            NavigationStack {
                ScrollView {
                    Text(doc.body)
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                }
                .navigationTitle(doc.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { selectedLicense = nil }
                    }
                }
            }
        }
    }

    private func attributionRow(title: String, license: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline.weight(.bold))
                Spacer()
                VCBadge(text: license, color: VCPalette.gold)
            }
            Text(detail)
                .font(.caption)
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
        }
    }
}
