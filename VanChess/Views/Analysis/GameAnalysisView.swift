//
//  GameAnalysisView.swift
//  Van Chess
//

import SwiftUI
import ChessCore

struct GameAnalysisView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.colorScheme) private var colorScheme

    let match: SavedMatch

    @StateObject private var analyzer = GameAnalysisController()
    @StateObject private var board = BoardViewModel()
    @State private var positions: [Position] = [.start]
    @State private var playedMoves: [PlayedMove] = []
    @State private var selectedPly: Int = 0

    private var selectedAnalysis: AnalyzedMove? {
        guard selectedPly > 0, selectedPly <= analyzer.analyzedMoves.count else { return nil }
        return analyzer.analyzedMoves[selectedPly - 1]
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            if isLandscape {
                HStack(spacing: 18) {
                    boardColumn
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    analysisSidebar
                        .frame(width: min(440, max(350, geo.size.width * 0.38)))
                }
                .padding(18)
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        boardColumn
                            .frame(height: min(geo.size.width - 32, 480))
                        analysisContentCards
                    }
                    .padding(16)
                }
            }
        }
        .vcScreenBackground()
        .navigationTitle("Game Analysis")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            prepareMatchPositions()
            analyzer.analyze(match: match)
        }
        .onDisappear {
            analyzer.cancel()
        }
    }

    private var boardColumn: some View {
        VStack(spacing: 12) {
            HStack {
                Text("\(match.whiteName) vs \(match.blackName)")
                    .font(.headline.weight(.bold))
                Spacer()
                VCBadge(text: match.result.rawValue, color: VCPalette.gold)
                if let selected = selectedAnalysis {
                    VCBadge(text: selected.evalAfter.vcFormatted, color: Color(red: 0.34, green: 0.72, blue: 0.90))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.cardSurface(for: colorScheme)))

            HStack(spacing: 10) {
                EvaluationBarView(
                    score: selectedAnalysis?.evalAfter,
                    orientation: board.orientation
                )
                Board2DView(
                    model: board,
                    pieceStyle: env.settings.pieceStyle,
                    highContrast: env.settings.highContrast
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 10) {
                stepBtn("backward.end.fill", disabled: selectedPly <= 0) { selectPly(0) }
                stepBtn("chevron.left", disabled: selectedPly <= 0) { selectPly(selectedPly - 1) }
                stepBtn("chevron.right", disabled: selectedPly >= playedMoves.count) { selectPly(selectedPly + 1) }
                stepBtn("forward.end.fill", disabled: selectedPly >= playedMoves.count) { selectPly(playedMoves.count) }
                stepBtn("arrow.up.arrow.down", disabled: false) {
                    board.orientation = board.orientation.opposite
                }
            }
        }
    }

    private var analysisSidebar: some View {
        ScrollView {
            analysisContentCards
        }
    }

    private var analysisContentCards: some View {
        VStack(spacing: 14) {
            // Progress or Summary Card
            if analyzer.isAnalyzing {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ProgressView().tint(VCPalette.gold)
                        Text("Analyzing with Stockfish...")
                            .font(.headline)
                        Spacer()
                        Text("\(Int((analyzer.progress * 100).rounded()))%")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .foregroundColor(VCPalette.gold)
                    }
                    ProgressView(value: analyzer.progress)
                        .tint(VCPalette.gold)
                    Button("Stop Analysis") {
                        analyzer.cancel()
                    }
                    .buttonStyle(VCSecondaryButtonStyle())
                }
                .vcCard(cornerRadius: 16, padding: 16, highContrast: env.settings.highContrast)
            } else if let err = analyzer.errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Analysis Notice")
                        .font(.headline)
                    Text(err)
                        .font(.subheadline)
                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                    Button("Retry Analysis") {
                        analyzer.analyze(match: match)
                    }
                    .buttonStyle(VCPrimaryButtonStyle())
                }
                .vcCard(cornerRadius: 16, padding: 16)
            }

            if let report = analyzer.report {
                summaryCard(report)
            }

            if !analyzer.analyzedMoves.isEmpty {
                evalGraphCard
            }

            if let selected = selectedAnalysis {
                selectedMoveDetailCard(selected)
            }

            movesListCard
        }
    }

    private func summaryCard(_ report: GameAnalysisReport) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 16) {
                accuracyBox(name: report.whiteName, accuracy: report.whiteAccuracy, isWhite: true)
                accuracyBox(name: report.blackName, accuracy: report.blackAccuracy, isWhite: false)
            }

            Divider()

            VStack(spacing: 6) {
                ForEach([MoveQuality.best, .excellent, .good, .inaccuracy, .mistake, .blunder], id: \.rawValue) { quality in
                    HStack {
                        Text("\(report.count(for: quality, color: .white))")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .frame(width: 36, alignment: .trailing)
                        Spacer()
                        HStack(spacing: 6) {
                            Circle()
                                .fill(quality.vcColor)
                                .frame(width: 9, height: 9)
                            Text(quality.vcDisplayName)
                                .font(.caption.weight(.semibold))
                        }
                        Spacer()
                        Text("\(report.count(for: quality, color: .black))")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .frame(width: 36, alignment: .leading)
                    }
                }
            }
        }
        .vcCard(cornerRadius: 16, padding: 16, highContrast: env.settings.highContrast)
    }

    private func accuracyBox(name: String, accuracy: Double, isWhite: Bool) -> some View {
        VStack(spacing: 4) {
            Text(name)
                .font(.caption.weight(.semibold))
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                .lineLimit(1)
            Text(String(format: "%.1f%%", accuracy))
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundColor(VCPalette.gold)
            Text(isWhite ? "White Accuracy" : "Black Accuracy")
                .font(.caption2)
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))
    }

    private var evalGraphCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Evaluation Advantage Graph")
                .font(.caption.weight(.bold))
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))

            EvaluationChartView(
                moves: analyzer.analyzedMoves,
                selectedPly: selectedPly,
                onSelectPly: { selectPly($0) }
            )
            .frame(height: 110)
        }
        .vcCard(cornerRadius: 16, padding: 14, highContrast: env.settings.highContrast)
    }

    private func selectedMoveDetailCard(_ item: AnalyzedMove) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(item.moveNumber)\(item.color == .white ? "." : "...") \(item.san)")
                    .font(.headline.monospaced())
                VCBadge(text: item.quality.vcDisplayName, color: item.quality.vcColor)
                Spacer()
                Text("Eval \(item.evalAfter.vcFormatted)")
                    .font(.caption.monospacedDigit().weight(.semibold))
            }

            if item.centipawnLoss > 0 {
                Text("Centipawn loss: \(item.centipawnLoss)")
                    .font(.caption)
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
            }

            if let bestSAN = item.bestMoveSAN, bestSAN != item.san,
               item.quality == .inaccuracy || item.quality == .mistake || item.quality == .blunder {
                HStack(spacing: 6) {
                    Image(systemName: "lightbulb.fill")
                        .foregroundColor(VCPalette.gold)
                    Text("Better move: \(bestSAN)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(VCPalette.gold)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .vcCard(cornerRadius: 16, padding: 14, highContrast: env.settings.highContrast)
    }

    private var movesListCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Move-by-Move Breakdown")
                .font(.caption.weight(.bold))
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))

            LazyVStack(spacing: 6) {
                ForEach(analyzer.analyzedMoves) { item in
                    let isSelected = (selectedPly == item.ply)
                    Button {
                        selectPly(item.ply)
                    } label: {
                        HStack(spacing: 10) {
                            Text("\(item.moveNumber)\(item.color == .white ? "." : "...")")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                .frame(width: 34, alignment: .trailing)

                            Text("\(item.san)\(item.quality.symbol)")
                                .font(.subheadline.monospaced().weight(.bold))
                                .foregroundColor(VCPalette.primaryText(for: colorScheme))

                            VCBadge(text: item.quality.vcDisplayName, color: item.quality.vcColor)

                            Spacer()

                            if let best = item.bestMoveSAN, best != item.san,
                               item.quality == .mistake || item.quality == .blunder {
                                Text("Best: \(best)")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(VCPalette.gold)
                            }

                            Text(item.evalAfter.vcFormatted)
                                .font(.caption.monospacedDigit())
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                .frame(width: 44, alignment: .trailing)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(isSelected ? VCPalette.gold.opacity(0.22) : VCPalette.elevatedSurface(for: colorScheme))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .vcCard(cornerRadius: 16, padding: 14, highContrast: env.settings.highContrast)
    }

    private func stepBtn(_ icon: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .frame(maxWidth: .infinity, minHeight: 38)
        }
        .buttonStyle(VCSecondaryButtonStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1.0)
    }

    private func prepareMatchPositions() {
        board.themeID = env.settings.themeID
        board.showCoordinates = env.settings.showCoordinates
        board.showLegalMoves = false
        board.interactionEnabled = false

        var game = (try? ChessGame(fen: match.startFEN)) ?? ChessGame()
        for uci in match.uciMoves {
            if let m = Move(uci: uci) {
                _ = try? game.make(m)
            }
        }
        positions = game.positions
        playedMoves = game.moves
        selectPly(0)
    }

    private func selectPly(_ ply: Int) {
        let clamped = max(0, min(ply, playedMoves.count))
        selectedPly = clamped
        let pos = positions[clamped]
        board.position = pos
        board.lastMove = clamped > 0 ? playedMoves[clamped - 1].move : nil
        board.checkSquare = pos.isInCheck ? pos.kingSquare(of: pos.sideToMove) : nil

        if clamped > 0, clamped <= analyzer.analyzedMoves.count {
            let item = analyzer.analyzedMoves[clamped - 1]
            if (item.quality == .inaccuracy || item.quality == .mistake || item.quality == .blunder),
               let bestUCI = item.bestMoveUCI,
               let bestMove = Move(uci: bestUCI) {
                board.hintMove = bestMove
            } else {
                board.hintMove = nil
            }
        } else {
            board.hintMove = nil
        }
        board.events.send(.reset(pos))
    }
}

private struct EvaluationChartView: View {
    let moves: [AnalyzedMove]
    let selectedPly: Int
    let onSelectPly: (Int) -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(red: 0.12, green: 0.13, blue: 0.16))

                Canvas { context, size in
                    let midY = size.height * 0.5
                    var midLine = Path()
                    midLine.move(to: CGPoint(x: 0, y: midY))
                    midLine.addLine(to: CGPoint(x: size.width, y: midY))
                    context.stroke(midLine, with: .color(Color.white.opacity(0.22)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                    guard !moves.isEmpty else { return }
                    let stepX = size.width / CGFloat(max(1, moves.count - 1))

                    var area = Path()
                    var line = Path()

                    for (idx, m) in moves.enumerated() {
                        let x = moves.count == 1 ? size.width * 0.5 : CGFloat(idx) * stepX
                        let prob = max(0.02, min(0.98, m.evalAfter.whiteWinProbability))
                        let y = size.height * (1.0 - prob)
                        if idx == 0 {
                            line.move(to: CGPoint(x: x, y: y))
                            area.move(to: CGPoint(x: x, y: midY))
                            area.addLine(to: CGPoint(x: x, y: y))
                        } else {
                            line.addLine(to: CGPoint(x: x, y: y))
                            area.addLine(to: CGPoint(x: x, y: y))
                        }
                    }

                    let lastX = moves.count == 1 ? size.width * 0.5 : CGFloat(moves.count - 1) * stepX
                    area.addLine(to: CGPoint(x: lastX, y: midY))
                    area.closeSubpath()

                    context.fill(area, with: .color(VCPalette.gold.opacity(0.25)))
                    context.stroke(line, with: .color(VCPalette.goldLight), lineWidth: 2)

                    if selectedPly > 0, selectedPly <= moves.count {
                        let idx = selectedPly - 1
                        let x = moves.count == 1 ? size.width * 0.5 : CGFloat(idx) * stepX
                        let prob = max(0.02, min(0.98, moves[idx].evalAfter.whiteWinProbability))
                        let y = size.height * (1.0 - prob)
                        var cursor = Path()
                        cursor.move(to: CGPoint(x: x, y: 0))
                        cursor.addLine(to: CGPoint(x: x, y: size.height))
                        context.stroke(cursor, with: .color(Color.white.opacity(0.45)), lineWidth: 1)
                        let dot = CGRect(x: x - 4.5, y: y - 4.5, width: 9, height: 9)
                        context.fill(Path(ellipseIn: dot), with: .color(moves[idx].quality.vcColor))
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        guard !moves.isEmpty else { return }
                        let fraction = max(0, min(1, value.location.x / max(1, geo.size.width)))
                        let idx = Int((fraction * CGFloat(moves.count - 1)).rounded())
                        onSelectPly(idx + 1)
                    }
            )
        }
    }
}
