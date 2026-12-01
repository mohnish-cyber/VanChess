//
//  MatchHistoryView.swift
//  Van Chess
//

import SwiftUI
import ChessCore
import VanChessOnline
#if canImport(UIKit)
import UIKit
#endif

struct MatchHistoryView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    enum HistoryFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case offline = "Offline & AI"
        case online = "Online"
        var id: String { rawValue }
    }

    @State private var filter: HistoryFilter = .all
    @State private var showImportSheet: Bool = false
    @State private var pgnImportText: String = ""
    @State private var importError: String?
    @State private var exportMatch: SavedMatch?
    @State private var copiedPGN: Bool = false

    private var combinedMatches: [SavedMatch] {
        var list = env.matchHistory.matches
        let existingOnlineIDs = Set(list.compactMap(\.onlineGameID))

        for online in env.online.onlineMatches where !existingOnlineIDs.contains(online.id) {
            let res = online.result.flatMap(GameResult.init(rawValue:)) ?? .ongoing
            let reason = online.endReason.flatMap(GameEndReason.init(rawValue:)) ?? .resignation
            let tc = GameController.makeTimeControl(
                initialSeconds: online.initialSeconds,
                incrementSeconds: online.incrementSeconds
            )
            let userColor: PieceColor?
            if let uid = env.online.currentUserID, let side = online.color(of: uid) {
                userColor = (side == "black") ? .black : .white
            } else {
                userColor = nil
            }
            list.append(
                SavedMatch(
                    id: online.id,
                    date: online.createdAt ?? Date(),
                    mode: .online,
                    whiteName: online.whiteName ?? "White",
                    blackName: online.blackName ?? "Black",
                    whiteRating: online.whiteRating,
                    blackRating: online.blackRating,
                    result: res,
                    endReason: reason,
                    timeControl: tc,
                    pgn: "",
                    uciMoves: online.moves,
                    startFEN: Position.startFEN,
                    moveCount: online.moves.count,
                    playerColor: userColor,
                    isOnline: true,
                    onlineGameID: online.id
                )
            )
        }

        let sorted = list.sorted { $0.date > $1.date }
        switch filter {
        case .all: return sorted
        case .offline: return sorted.filter { !$0.isOnline }
        case .online: return sorted.filter { $0.isOnline }
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            Picker("Filter", selection: $filter) {
                ForEach(HistoryFilter.allCases) { f in
                    Text(f.rawValue).tag(f)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 28)
            .padding(.top, 14)

            if combinedMatches.isEmpty {
                Spacer()
                VCEmptyStateView(
                    systemImage: "clock.arrow.circlepath",
                    title: "No Saved Matches Yet",
                    message: "Finished games against Stockfish, local matches, online games, and imported PGNs appear here.",
                    actionTitle: "Import PGN"
                ) {
                    showImportSheet = true
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(combinedMatches) { match in
                            matchRowCard(match)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 28)
                }
            }
        }
        .vcScreenBackground()
        .navigationTitle("Match History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    pgnImportText = ""
                    importError = nil
                    showImportSheet = true
                } label: {
                    Label("Import PGN", systemImage: "square.and.arrow.down")
                }
            }
        }
        .sheet(isPresented: $showImportSheet) {
            importPGNSheet
        }
        .sheet(item: $exportMatch) { match in
            exportPGNSheet(match)
        }
        .task {
            if env.online.isConfigured && env.online.isSignedIn {
                await env.online.refreshProfileAndGames()
            }
        }
    }

    private func matchRowCard(_ match: SavedMatch) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("\(match.whiteName) vs \(match.blackName)")
                            .font(.headline.weight(.bold))
                        VCBadge(text: match.result.rawValue, color: resultColor(match.result))
                        VCBadge(text: match.mode.displayName, color: VCPalette.gold)
                    }
                    HStack(spacing: 10) {
                        Text(match.endReason.displayText)
                        Text("•")
                        Text("\(match.moveCount) ply")
                        if let opening = match.openingName {
                            Text("•")
                            Text(opening)
                                .lineLimit(1)
                        }
                    }
                    .font(.caption)
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                }

                Spacer()

                Text(match.date, style: .date)
                    .font(.caption)
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
            }

            HStack(spacing: 10) {
                Button {
                    let config = GameLaunchConfig(
                        mode: .replay,
                        timeControl: match.timeControl,
                        initialBoardMode: .mode2D,
                        whitePlayerName: match.whiteName,
                        blackPlayerName: match.blackName,
                        replayMatch: match
                    )
                    router.push(.gameplay(config))
                } label: {
                    Label("Replay", systemImage: "play.fill")
                }
                .buttonStyle(VCSecondaryButtonStyle())

                Button {
                    router.push(.gameAnalysis(match))
                } label: {
                    Label("Analyze", systemImage: "waveform.path.ecg")
                }
                .buttonStyle(VCPrimaryButtonStyle())

                Button {
                    copiedPGN = false
                    exportMatch = match
                } label: {
                    Label("PGN", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(VCSecondaryButtonStyle())

                Spacer()

                if !match.isOnline {
                    Button(role: .destructive) {
                        env.matchHistory.deleteMatch(id: match.id)
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(VCPalette.crimson)
                            .padding(10)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .vcCard(cornerRadius: 16, padding: 16, highContrast: env.settings.highContrast)
    }

    private func resultColor(_ result: GameResult) -> Color {
        switch result {
        case .whiteWins, .blackWins: return VCPalette.emerald
        case .draw: return VCPalette.amber
        case .ongoing: return VCPalette.gold
        }
    }

    private var importPGNSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Paste a PGN game below to add it to your match history for replay and Stockfish analysis.")
                    .font(.subheadline)
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))

                TextEditor(text: $pgnImportText)
                    .font(.system(.footnote, design: .monospaced))
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(VCPalette.border(for: colorScheme), lineWidth: 1))
                    .frame(minHeight: 220)

                if let importError = importError {
                    Text(importError)
                        .font(.caption)
                        .foregroundColor(VCPalette.crimson)
                }

                HStack {
                    Button("Paste Clipboard") {
                        #if canImport(UIKit)
                        if let str = UIPasteboard.general.string {
                            pgnImportText = str
                        }
                        #endif
                    }
                    .buttonStyle(VCSecondaryButtonStyle())

                    Spacer()

                    Button("Import PGN") {
                        do {
                            let imported = try env.matchHistory.importPGN(
                                pgnImportText,
                                openingBook: env.content.openingBook
                            )
                            if imported.isEmpty {
                                importError = "No valid games found in the provided PGN."
                            } else {
                                showImportSheet = false
                            }
                        } catch {
                            importError = "Invalid PGN: \(error.localizedDescription)"
                        }
                    }
                    .buttonStyle(VCPrimaryButtonStyle())
                    .disabled(pgnImportText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(24)
            .navigationTitle("Import PGN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showImportSheet = false }
                }
            }
        }
    }

    private func exportPGNSheet(_ match: SavedMatch) -> some View {
        let pgn = env.matchHistory.exportPGN(for: match)
        return NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView {
                    Text(pgn)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))
                }

                HStack(spacing: 12) {
                    Button {
                        #if canImport(UIKit)
                        UIPasteboard.general.string = pgn
                        #endif
                        copiedPGN = true
                    } label: {
                        Label(copiedPGN ? "Copied!" : "Copy PGN", systemImage: copiedPGN ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(VCPrimaryButtonStyle())

                    ShareLink(item: pgn) {
                        Label("Share PGN", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(VCSecondaryButtonStyle())
                }
            }
            .padding(24)
            .navigationTitle("Export PGN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { exportMatch = nil }
                }
            }
        }
    }
}
