//
//  GameAnalysisController.swift
//  Van Chess
//

import Foundation
import ChessCore

@MainActor
final class GameAnalysisController: ObservableObject {
    @Published private(set) var isAnalyzing: Bool = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var analyzedMoves: [AnalyzedMove] = []
    @Published private(set) var report: GameAnalysisReport?
    @Published private(set) var errorMessage: String?

    private var task: Task<Void, Never>?

    deinit {
        task?.cancel()
    }

    func cancel() {
        task?.cancel()
        task = nil
        isAnalyzing = false
        Task {
            await StockfishEngine.shared.stop()
        }
    }

    func analyze(match: SavedMatch, depth: Int = 11) {
        cancel()
        isAnalyzing = true
        progress = 0
        analyzedMoves = []
        report = nil
        errorMessage = nil

        task = Task { [weak self] in
            guard let self = self else { return }
            do {
                try await StockfishEngine.shared.start()
                await StockfishEngine.shared.newGame()

                var game = (try? ChessGame(fen: match.startFEN)) ?? ChessGame()
                for uci in match.uciMoves {
                    if let m = Move(uci: uci) {
                        _ = try? game.make(m)
                    }
                }

                let playedMoves = game.moves
                guard !playedMoves.isEmpty else {
                    self.isAnalyzing = false
                    self.errorMessage = "This game has no moves to analyze."
                    return
                }

                var results: [AnalyzedMove] = []
                var whiteCPLs: [Int] = []
                var blackCPLs: [Int] = []
                var whiteCounts: [String: Int] = [:]
                var blackCounts: [String: Int] = [:]

                var previousEval: EngineScore? = nil

                for (index, played) in playedMoves.enumerated() {
                    if Task.isCancelled { return }

                    let fenBefore = played.fenBefore
                    let fenAfter = played.fenAfter
                    let moverColor = played.details.piece.color

                    let beforeSearch = try await StockfishEngine.shared.analyse(
                        fen: fenBefore,
                        depth: depth,
                        multiPV: 1
                    )
                    if Task.isCancelled { return }

                    let evalBefore = beforeSearch.score
                        ?? previousEval
                        ?? EngineScore(centipawns: 0, mateIn: nil)

                    let evalAfter: EngineScore
                    if let posAfter = try? Position(fen: fenAfter), posAfter.isCheckmate {
                        evalAfter = EngineScore(centipawns: nil, mateIn: moverColor == .white ? 1 : -1)
                    } else {
                        evalAfter = try await StockfishEngine.shared.evaluate(fen: fenAfter, depth: depth)
                    }
                    if Task.isCancelled { return }

                    let bestMove = beforeSearch.bestMove
                    var bestSAN: String? = nil
                    if let best = bestMove, let posBefore = try? Position(fen: fenBefore), posBefore.isLegal(best) {
                        bestSAN = posBefore.san(for: best)
                    }

                    let cpl: Int
                    if let best = bestMove, best == played.move {
                        cpl = 0
                    } else {
                        let beforeWhite = evalBefore.normalizedCentipawns
                        let afterWhite = evalAfter.normalizedCentipawns
                        if moverColor == .white {
                            cpl = max(0, beforeWhite - afterWhite)
                        } else {
                            cpl = max(0, afterWhite - beforeWhite)
                        }
                    }

                    let quality = MoveQuality.classify(centipawnLoss: cpl)
                    let moveNumber = (index / 2) + 1

                    let entry = AnalyzedMove(
                        id: index + 1,
                        ply: index + 1,
                        moveNumber: moveNumber,
                        color: moverColor,
                        san: played.san,
                        uci: played.move.uci,
                        fenBefore: fenBefore,
                        fenAfter: fenAfter,
                        evalBefore: evalBefore,
                        evalAfter: evalAfter,
                        centipawnLoss: cpl,
                        quality: quality,
                        bestMoveUCI: bestMove?.uci,
                        bestMoveSAN: bestSAN
                    )
                    results.append(entry)
                    previousEval = evalAfter

                    if moverColor == .white {
                        whiteCPLs.append(cpl)
                        whiteCounts[quality.rawValue, default: 0] += 1
                    } else {
                        blackCPLs.append(cpl)
                        blackCounts[quality.rawValue, default: 0] += 1
                    }

                    self.analyzedMoves = results
                    self.progress = Double(index + 1) / Double(playedMoves.count)
                }

                let report = GameAnalysisReport(
                    id: UUID(),
                    createdAt: Date(),
                    whiteName: match.whiteName,
                    blackName: match.blackName,
                    moves: results,
                    whiteAccuracy: Self.computeAccuracy(cpls: whiteCPLs),
                    blackAccuracy: Self.computeAccuracy(cpls: blackCPLs),
                    whiteQualityCounts: whiteCounts,
                    blackQualityCounts: blackCounts
                )
                self.report = report
                self.isAnalyzing = false
            } catch {
                if !Task.isCancelled {
                    self.errorMessage = error.localizedDescription
                    self.isAnalyzing = false
                }
            }
        }
    }

    static func computeAccuracy(cpls: [Int]) -> Double {
        guard !cpls.isEmpty else { return 100.0 }
        let perMoveScores = cpls.map { cpl -> Double in
            let capped = min(Double(max(0, cpl)), 600.0)
            return max(0.0, min(100.0, 100.0 * exp(-0.0038 * capped)))
        }
        let average = perMoveScores.reduce(0, +) / Double(perMoveScores.count)
        return (average * 10.0).rounded() / 10.0
    }
}
