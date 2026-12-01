//
//  PuzzlesView.swift
//  Van Chess
//

import SwiftUI
import ChessCore

struct PuzzlesView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.colorScheme) private var colorScheme

    enum DifficultyBand: String, CaseIterable, Identifiable {
        case all = "All"
        case easy = "< 1200"
        case medium = "1200–1600"
        case hard = "1600+"
        var id: String { rawValue }
    }

    @StateObject private var board = BoardViewModel()
    @State private var selectedCategory: String = "all"
    @State private var difficultyBand: DifficultyBand = .all
    @State private var boardMode: BoardViewMode = .mode2D
    @State private var activePuzzle: PuzzleItem?
    @State private var isDailyActive: Bool = false
    @State private var game = ChessGame()
    @State private var currentMoveIndex: Int = 0
    @State private var usedHint: Bool = false
    @State private var hadMistake: Bool = false
    @State private var isSolved: Bool = false
    @State private var showExplanation: Bool = false
    @State private var feedbackText: String = "Find the best move."
    @State private var feedbackColor: Color = VCPalette.gold
    @State private var pendingPromotion: PendingPromotion?

    private var filteredPuzzles: [PuzzleItem] {
        env.content.puzzles.filter { item in
            let catOK = (selectedCategory == "all") || (item.category == selectedCategory)
            let diffOK: Bool
            switch difficultyBand {
            case .all: diffOK = true
            case .easy: diffOK = item.rating < 1200
            case .medium: diffOK = item.rating >= 1200 && item.rating < 1600
            case .hard: diffOK = item.rating >= 1600
            }
            return catOK && diffOK
        }
    }

    var body: some View {
        ZStack {
            if env.content.puzzles.isEmpty {
                VCEmptyStateView(
                    systemImage: "puzzlepiece.extension",
                    title: "No Puzzles Loaded",
                    message: "Puzzle data could not be loaded from app resources."
                )
            } else {
                GeometryReader { geo in
                    let isLandscape = geo.size.width > geo.size.height
                    if isLandscape {
                        HStack(spacing: 18) {
                            boardArea
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            sidebarPanel
                                .frame(width: min(410, max(330, geo.size.width * 0.34)))
                        }
                        .padding(18)
                    } else {
                        ScrollView {
                            VStack(spacing: 16) {
                                statsStrip
                                boardArea
                                    .frame(height: min(geo.size.width - 32, 520))
                                puzzleControlsCard
                                filterAndQueueCard
                            }
                            .padding(16)
                        }
                    }
                }
            }

            if let promotion = pendingPromotion {
                PromotionPickerOverlay(
                    promotion: promotion,
                    theme: env.settings.currentTheme,
                    pieceStyle: env.settings.pieceStyle,
                    onSelect: { kind in
                        let move = Move(from: promotion.from, to: promotion.to, promotion: kind)
                        pendingPromotion = nil
                        evaluateSolverMove(move)
                    },
                    onCancel: { pendingPromotion = nil }
                )
            }
        }
        .vcScreenBackground()
        .navigationTitle("Chess Puzzles")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    boardMode = (boardMode == .mode2D) ? .mode3D : .mode2D
                } label: {
                    Label(boardMode.shortLabel, systemImage: boardMode == .mode3D ? "cube.fill" : "square.grid.2x2.fill")
                }
            }
        }
        .onAppear {
            configureBoardSettings()
            wireBoardCallbacks()
            if activePuzzle == nil {
                if let first = filteredPuzzles.first ?? env.content.puzzles.first {
                    loadPuzzle(first, isDaily: false)
                }
            }
        }
    }

    private var boardArea: some View {
        VStack(spacing: 10) {
            if let puzzle = activePuzzle {
                HStack {
                    VCBadge(text: isDailyActive ? "Daily Puzzle" : puzzle.categoryDisplayName, color: VCPalette.gold)
                    VCBadge(text: "Rating \(puzzle.rating)", color: Color(red: 0.25, green: 0.66, blue: 0.92))
                    Spacer()
                    Text("\(board.orientation.vcDisplayName) to move")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(VCPalette.primaryText(for: colorScheme))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.cardSurface(for: colorScheme)))
            }

            if boardMode == .mode3D {
                Board3DView(model: board)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                Board2DView(
                    model: board,
                    pieceStyle: env.settings.pieceStyle,
                    highContrast: env.settings.highContrast
                )
            }
        }
    }

    private var sidebarPanel: some View {
        ScrollView {
            VStack(spacing: 14) {
                statsStrip
                puzzleControlsCard
                filterAndQueueCard
            }
        }
    }

    private var statsStrip: some View {
        HStack(spacing: 10) {
            miniStat("Rating", "\(env.puzzleProgress.rating)", color: VCPalette.gold)
            miniStat("Solved", "\(env.puzzleProgress.solvedIDs.count)", color: VCPalette.emerald)
            miniStat("Streak", "\(env.puzzleProgress.currentStreak)", color: VCPalette.amber)
            miniStat("Accuracy", "\(Int((env.puzzleProgress.successRate * 100).rounded()))%", color: Color(red: 0.34, green: 0.72, blue: 0.90))
        }
    }

    private func miniStat(_ label: String, _ value: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.headline.weight(.bold).monospacedDigit())
                .foregroundColor(color)
            Text(label)
                .font(.caption2)
                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.cardSurface(for: colorScheme)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(VCPalette.border(for: colorScheme), lineWidth: 1))
    }

    private var puzzleControlsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: isSolved ? "checkmark.seal.fill" : "lightbulb.circle.fill")
                    .font(.title2)
                    .foregroundColor(feedbackColor)
                Text(feedbackText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(VCPalette.primaryText(for: colorScheme))
            }

            if showExplanation, let puzzle = activePuzzle {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Explanation")
                        .font(.caption.weight(.bold))
                        .foregroundColor(VCPalette.gold)
                    Text(puzzle.explanation)
                        .font(.subheadline)
                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))
            }

            HStack(spacing: 10) {
                Button {
                    showHint()
                } label: {
                    Label("Hint", systemImage: "lightbulb.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(VCSecondaryButtonStyle())
                .disabled(isSolved)

                Button {
                    if let p = activePuzzle { loadPuzzle(p, isDaily: isDailyActive) }
                } label: {
                    Label("Retry", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(VCSecondaryButtonStyle())
            }

            HStack(spacing: 10) {
                Button {
                    revealSolution()
                } label: {
                    Label("Solution", systemImage: "eye.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(VCSecondaryButtonStyle())
                .disabled(isSolved)

                Button {
                    loadNextPuzzle()
                } label: {
                    Label("Next Puzzle", systemImage: "arrow.right.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(VCPrimaryButtonStyle())
            }

            if let daily = env.content.dailyPuzzle() {
                Button {
                    loadPuzzle(daily, isDaily: true)
                } label: {
                    HStack {
                        Image(systemName: "star.circle.fill")
                            .foregroundColor(VCPalette.gold)
                        Text(env.puzzleProgress.isDailyCompleted() ? "Replay Daily Puzzle (Completed)" : "Play Daily Puzzle")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("Rating \(daily.rating)")
                            .font(.caption)
                            .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))
                }
                .buttonStyle(.plain)
            }
        }
        .vcCard(cornerRadius: 16, padding: 16, highContrast: env.settings.highContrast)
    }

    private var filterAndQueueCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VCSectionHeader(title: "Categories & Difficulty", subtitle: "\(filteredPuzzles.count) puzzles available")

            Picker("Difficulty", selection: $difficultyBand) {
                ForEach(DifficultyBand.allCases) { band in
                    Text(band.rawValue).tag(band)
                }
            }
            .pickerStyle(.segmented)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    categoryChip(id: "all", label: "All")
                    ForEach(env.content.puzzleCategories(), id: \.self) { cat in
                        let sample = PuzzleItem(id: "", fen: "", moves: [], rating: 0, themes: [], category: cat, explanation: "")
                        categoryChip(id: cat, label: sample.categoryDisplayName)
                    }
                }
            }

            Divider()

            VStack(spacing: 6) {
                ForEach(Array(filteredPuzzles.prefix(20))) { item in
                    let solved = env.puzzleProgress.isSolved(item.id)
                    let isCurrent = activePuzzle?.id == item.id
                    Button {
                        loadPuzzle(item, isDaily: false)
                    } label: {
                        HStack {
                            Image(systemName: solved ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(solved ? VCPalette.emerald : VCPalette.secondaryText(for: colorScheme))
                            Text(item.categoryDisplayName)
                                .font(.subheadline.weight(isCurrent ? .bold : .medium))
                            Spacer()
                            Text("\(item.rating)")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundColor(VCPalette.gold)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(isCurrent ? VCPalette.gold.opacity(0.18) : VCPalette.elevatedSurface(for: colorScheme))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .vcCard(cornerRadius: 16, padding: 16, highContrast: env.settings.highContrast)
    }

    private func categoryChip(id: String, label: String) -> some View {
        let selected = selectedCategory == id
        return Button {
            selectedCategory = id
            if let first = filteredPuzzles.first {
                loadPuzzle(first, isDaily: false)
            }
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundColor(selected ? Color(red: 0.08, green: 0.07, blue: 0.05) : VCPalette.primaryText(for: colorScheme))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(selected ? VCPalette.gold : VCPalette.elevatedSurface(for: colorScheme)))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Puzzle Logic

    private func configureBoardSettings() {
        board.themeID = env.settings.themeID
        board.graphicsQuality = env.settings.graphicsQuality
        board.showLegalMoves = env.settings.showLegalMoves
        board.showCoordinates = env.settings.showCoordinates
        board.animationSpeed = env.settings.effectiveAnimationSpeed
    }

    private func wireBoardCallbacks() {
        board.onSquareTapped = { sq in
            handleSquareTap(sq)
        }
        board.onMoveAttempt = { from, to in
            attemptMove(from: from, to: to)
        }
    }

    private func loadPuzzle(_ puzzle: PuzzleItem, isDaily: Bool) {
        activePuzzle = puzzle
        isDailyActive = isDaily
        usedHint = false
        hadMistake = false
        isSolved = false
        showExplanation = false
        pendingPromotion = nil
        board.hintMove = nil
        board.selectedSquare = nil
        board.legalTargets = []
        board.captureTargets = []

        var fresh = (try? ChessGame(fen: puzzle.fen)) ?? ChessGame()
        // Auto-play opponent's setup move (moves[0]) per Lichess puzzle format
        if let firstUCI = puzzle.moves.first, let setupMove = Move(uci: firstUCI), fresh.position.isLegal(setupMove) {
            _ = try? fresh.make(setupMove)
            currentMoveIndex = 1
            board.lastMove = setupMove
        } else {
            currentMoveIndex = 0
            board.lastMove = nil
        }

        game = fresh
        board.position = fresh.position
        board.orientation = fresh.position.sideToMove
        board.checkSquare = fresh.position.isInCheck ? fresh.position.kingSquare(of: fresh.position.sideToMove) : nil
        board.interactionEnabled = true
        board.events.send(.reset(fresh.position))

        feedbackText = "\(fresh.position.sideToMove.vcDisplayName) to move — find the best tactic."
        feedbackColor = VCPalette.gold
    }

    private func handleSquareTap(_ square: Square) {
        guard !isSolved, board.interactionEnabled else { return }
        if let selected = board.selectedSquare {
            if selected == square {
                clearSelection()
                return
            }
            if board.legalTargets.contains(square) {
                attemptMove(from: selected, to: square)
                return
            }
        }
        if let piece = game.position[square], piece.color == game.position.sideToMove {
            let legal = game.position.legalMoves(from: square)
            board.selectedSquare = square
            board.legalTargets = Set(legal.map(\.to))
            board.captureTargets = Set(legal.filter {
                let d = game.position.details(for: $0)
                return d?.captured != nil || d?.isEnPassant == true
            }.map(\.to))
            env.haptics.selection()
        } else {
            clearSelection()
        }
    }

    private func attemptMove(from: Square, to: Square) {
        guard !isSolved, board.interactionEnabled else { return }
        let matching = game.position.legalMoves(from: from).filter { $0.to == to }
        guard !matching.isEmpty else {
            board.events.send(.illegalAttempt(from))
            env.audio.play(.illegal)
            clearSelection()
            return
        }
        if matching.contains(where: { $0.promotion != nil }) {
            pendingPromotion = PendingPromotion(from: from, to: to, color: game.position.sideToMove)
            clearSelection()
            return
        }
        if let move = matching.first {
            evaluateSolverMove(move)
        }
    }

    private func evaluateSolverMove(_ move: Move) {
        guard let puzzle = activePuzzle, currentMoveIndex < puzzle.moves.count else { return }
        let expectedUCI = puzzle.moves[currentMoveIndex]
        let givesImmediateMate = game.position.applying(move).isCheckmate

        if move.uci == expectedUCI || givesImmediateMate {
            clearSelection()
            board.hintMove = nil
            if let played = try? game.make(move) {
                board.position = game.position
                board.lastMove = played.move
                board.checkSquare = game.position.isInCheck ? game.position.kingSquare(of: game.position.sideToMove) : nil
                board.events.send(.moveApplied(played.details, resulting: game.position))
                env.audio.play(played.details.captured != nil ? .capture : .move)
                env.haptics.pieceMove()
            }
            currentMoveIndex += 1

            if givesImmediateMate || currentMoveIndex >= puzzle.moves.count {
                markPuzzleSolved(puzzle)
            } else {
                feedbackText = "Great move! Keep going..."
                feedbackColor = VCPalette.emerald
                board.interactionEnabled = false
                let replyUCI = puzzle.moves[currentMoveIndex]
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    if let reply = Move(uci: replyUCI), let played = try? game.make(reply) {
                        board.position = game.position
                        board.lastMove = played.move
                        board.checkSquare = game.position.isInCheck ? game.position.kingSquare(of: game.position.sideToMove) : nil
                        board.events.send(.moveApplied(played.details, resulting: game.position))
                        env.audio.play(played.details.captured != nil ? .capture : .move)
                        currentMoveIndex += 1
                    }
                    if currentMoveIndex >= puzzle.moves.count {
                        markPuzzleSolved(puzzle)
                    } else {
                        board.interactionEnabled = true
                    }
                }
            }
        } else {
            hadMistake = true
            clearSelection()
            board.events.send(.illegalAttempt(move.from))
            env.audio.play(.illegal)
            env.haptics.illegalMove()
            feedbackText = "Not the best move. Try again or tap Hint."
            feedbackColor = VCPalette.crimson
        }
    }

    private func markPuzzleSolved(_ puzzle: PuzzleItem) {
        isSolved = true
        showExplanation = true
        board.interactionEnabled = false
        feedbackText = hadMistake ? "Puzzle completed!" : "Brilliant! Solved cleanly."
        feedbackColor = VCPalette.emerald
        env.audio.play(.gameEnd)
        env.haptics.victory()
        env.puzzleProgress.recordResult(
            puzzle: puzzle,
            solved: !hadMistake,
            usedHint: usedHint,
            isDaily: isDailyActive
        )
    }

    private func showHint() {
        guard let puzzle = activePuzzle, currentMoveIndex < puzzle.moves.count else { return }
        if let move = Move(uci: puzzle.moves[currentMoveIndex]) {
            usedHint = true
            board.hintMove = move
            env.audio.play(.notify)
            feedbackText = "Hint highlighted on the board."
            feedbackColor = VCPalette.gold
        }
    }

    private func revealSolution() {
        guard let puzzle = activePuzzle else { return }
        hadMistake = true
        usedHint = true
        showExplanation = true
        while currentMoveIndex < puzzle.moves.count {
            if let m = Move(uci: puzzle.moves[currentMoveIndex]) {
                _ = try? game.make(m)
                board.lastMove = m
            }
            currentMoveIndex += 1
        }
        board.position = game.position
        board.checkSquare = game.position.isInCheck ? game.position.kingSquare(of: game.position.sideToMove) : nil
        board.events.send(.reset(game.position))
        board.interactionEnabled = false
        isSolved = true
        feedbackText = "Solution shown."
        feedbackColor = VCPalette.amber
        env.puzzleProgress.recordResult(puzzle: puzzle, solved: false, usedHint: true, isDaily: isDailyActive)
    }

    private func loadNextPuzzle() {
        let pool = filteredPuzzles.isEmpty ? env.content.puzzles : filteredPuzzles
        guard !pool.isEmpty else { return }
        if let current = activePuzzle, let idx = pool.firstIndex(where: { $0.id == current.id }) {
            let nextIdx = (idx + 1) % pool.count
            loadPuzzle(pool[nextIdx], isDaily: false)
        } else {
            loadPuzzle(pool[0], isDaily: false)
        }
    }

    private func clearSelection() {
        board.selectedSquare = nil
        board.legalTargets = []
        board.captureTargets = []
    }
}
