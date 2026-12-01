//
//  MatchHistoryStore.swift
//  Van Chess
//

import Foundation
import ChessCore

@MainActor
final class MatchHistoryStore: ObservableObject {
    @Published private(set) var matches: [SavedMatch] = []
    @Published private(set) var ongoingGame: SavedOngoingGame?

    private let persistence: PersistenceService
    private let matchesFile = "matches.json"
    private let ongoingFile = "ongoing_game.json"

    init(persistence: PersistenceService = PersistenceService()) {
        self.persistence = persistence
        load()
    }

    func load() {
        matches = persistence.load([SavedMatch].self, from: matchesFile) ?? []
        ongoingGame = persistence.load(SavedOngoingGame.self, from: ongoingFile)
    }

    func recordMatch(_ match: SavedMatch) {
        if let idx = matches.firstIndex(where: { $0.id == match.id }) {
            matches[idx] = match
        } else {
            matches.insert(match, at: 0)
        }
        if matches.count > 500 {
            matches = Array(matches.prefix(500))
        }
        try? persistence.save(matches, to: matchesFile)
    }

    func deleteMatch(id: UUID) {
        matches.removeAll { $0.id == id }
        try? persistence.save(matches, to: matchesFile)
    }

    func saveOngoingGame(_ game: SavedOngoingGame) {
        ongoingGame = game
        try? persistence.save(game, to: ongoingFile)
    }

    func clearOngoingGame() {
        ongoingGame = nil
        persistence.delete(ongoingFile)
    }

    func exportPGN(for match: SavedMatch) -> String {
        if !match.pgn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return match.pgn
        }
        if var game = try? ChessGame(fen: match.startFEN) {
            game.tags["White"] = match.whiteName
            game.tags["Black"] = match.blackName
            game.tags["Result"] = match.result.rawValue
            if let eco = match.openingECO { game.tags["ECO"] = eco }
            if let opening = match.openingName { game.tags["Opening"] = opening }
            for uci in match.uciMoves {
                if let move = Move(uci: uci) {
                    _ = try? game.make(move)
                }
            }
            return game.pgn()
        }
        return ""
    }

    @discardableResult
    func importPGN(_ pgnText: String, openingBook: OpeningBook? = nil) throws -> [SavedMatch] {
        let parsedGames = try ChessGame.parsePGN(pgnText)
        var imported: [SavedMatch] = []

        for game in parsedGames {
            let whiteName = game.tags["White"] ?? "White"
            let blackName = game.tags["Black"] ?? "Black"
            let resultRaw = game.tags["Result"] ?? game.outcome?.result.rawValue ?? GameResult.ongoing.rawValue
            let result = GameResult(rawValue: resultRaw) ?? .ongoing
            let reason = game.outcome?.reason ?? (result == .draw ? .agreement : .resignation)
            let sanMoves = game.moves.map { $0.san }
            let openingInfo = openingBook?.identify(sanMoves: sanMoves)
            let openingName = openingInfo?.name ?? game.tags["Opening"]
            let openingECO = openingInfo?.eco ?? game.tags["ECO"]

            let saved = SavedMatch(
                date: Date(),
                mode: .replay,
                whiteName: whiteName,
                blackName: blackName,
                result: result,
                endReason: reason,
                openingName: openingName,
                openingECO: openingECO,
                timeControl: .unlimited,
                pgn: game.pgn(),
                uciMoves: game.moves.map { $0.move.uci },
                startFEN: game.startPosition.fen,
                moveCount: game.moves.count
            )
            recordMatch(saved)
            imported.append(saved)
        }
        return imported
    }

    func resetAll() {
        matches = []
        ongoingGame = nil
        persistence.delete(matchesFile)
        persistence.delete(ongoingFile)
    }
}
