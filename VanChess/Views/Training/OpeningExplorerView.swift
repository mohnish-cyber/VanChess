//
//  OpeningExplorerView.swift
//  Van Chess
//

import SwiftUI
import ChessCore

struct OpeningExplorerView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.colorScheme) private var colorScheme

    enum ExplorerMode: String, CaseIterable, Identifiable {
        case walkthrough = "Walkthrough"
        case practice = "Practice"
        var id: String { rawValue }
    }

    @StateObject private var board = BoardViewModel()
    @State private var selectedOpening: FeaturedOpening?
    @State private var selectedVariationIndex: Int? = nil
    @State private var explorerMode: ExplorerMode = .walkthrough
    @State private var practiceSide: PieceColor = .white
    @State private var currentPly: Int = 0
    @State private var positions: [Position] = [.start]
    @State private var moves: [Move] = []
    @State private var practiceFeedback: String = ""
    @State private var searchText: String = ""

    private var filteredOpenings: [FeaturedOpening] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return env.content.featuredOpenings }
        return env.content.featuredOpenings.filter {
            $0.name.lowercased().contains(q)
                || $0.eco.lowercased().contains(q)
                || $0.family.lowercased().contains(q)
        }
    }

    private var activeMoveSANs: [String] {
        guard let opening = selectedOpening else { return [] }
        if let varIdx = selectedVariationIndex, varIdx < opening.variations.count {
            return opening.variations[varIdx].moves
        }
        return opening.moves
    }

    var body: some View {
        Group {
            if env.content.featuredOpenings.isEmpty {
                VCEmptyStateView(
                    systemImage: "book.closed",
                    title: "Opening Library Empty",
                    message: "Featured openings data could not be loaded from app resources."
                )
            } else {
                GeometryReader { geo in
                    let isLandscape = geo.size.width > geo.size.height
                    if isLandscape {
                        HStack(spacing: 18) {
                            openingListColumn
                                .frame(width: min(310, max(250, geo.size.width * 0.25)))
                            detailWorkspace
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .padding(18)
                    } else {
                        ScrollView {
                            VStack(spacing: 16) {
                                openingHorizontalPicker
                                detailWorkspace
                            }
                            .padding(16)
                        }
                    }
                }
            }
        }
        .vcScreenBackground()
        .navigationTitle("Opening Explorer")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            configureBoard()
            if selectedOpening == nil, let first = env.content.featuredOpenings.first {
                selectOpening(first)
            }
        }
    }

    private var openingListColumn: some View {
        VStack(spacing: 10) {
            TextField("Search 14 openings...", text: $searchText)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(filteredOpenings) { opening in
                        let isSelected = selectedOpening?.id == opening.id
                        let practiced = env.trainingProgress.isOpeningPracticed(opening.id)
                        Button {
                            selectOpening(opening)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    VCBadge(text: opening.eco, color: VCPalette.gold)
                                    Spacer()
                                    if practiced {
                                        Image(systemName: "checkmark.seal.fill")
                                            .font(.caption)
                                            .foregroundColor(VCPalette.emerald)
                                    }
                                }
                                Text(opening.name)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(VCPalette.primaryText(for: colorScheme))
                                    .multilineTextAlignment(.leading)
                                Text(opening.family)
                                    .font(.caption)
                                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(isSelected ? VCPalette.gold.opacity(0.20) : VCPalette.cardSurface(for: colorScheme))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(isSelected ? VCPalette.gold : VCPalette.border(for: colorScheme), lineWidth: isSelected ? 1.5 : 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var openingHorizontalPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(filteredOpenings) { opening in
                    let isSelected = selectedOpening?.id == opening.id
                    Button {
                        selectOpening(opening)
                    } label: {
                        HStack(spacing: 6) {
                            Text(opening.eco).font(.caption.weight(.bold)).foregroundColor(VCPalette.gold)
                            Text(opening.name).font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(isSelected ? VCPalette.gold.opacity(0.24) : VCPalette.cardSurface(for: colorScheme)))
                        .overlay(Capsule().stroke(isSelected ? VCPalette.gold : VCPalette.border(for: colorScheme), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var detailWorkspace: some View {
        if let opening = selectedOpening {
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 12) {
                    Board2DView(
                        model: board,
                        pieceStyle: env.settings.pieceStyle,
                        highContrast: env.settings.highContrast
                    )
                    .frame(maxWidth: 520, maxHeight: 520)

                    if explorerMode == .walkthrough {
                        HStack(spacing: 12) {
                            Button { jumpToPly(0) } label: { Image(systemName: "backward.end.fill").frame(maxWidth: .infinity) }
                                .buttonStyle(VCSecondaryButtonStyle())
                            Button { jumpToPly(currentPly - 1) } label: { Image(systemName: "chevron.left").frame(maxWidth: .infinity) }
                                .buttonStyle(VCSecondaryButtonStyle())
                            Button { jumpToPly(currentPly + 1) } label: { Image(systemName: "chevron.right").frame(maxWidth: .infinity) }
                                .buttonStyle(VCSecondaryButtonStyle())
                            Button { jumpToPly(moves.count) } label: { Image(systemName: "forward.end.fill").frame(maxWidth: .infinity) }
                                .buttonStyle(VCSecondaryButtonStyle())
                        }
                    } else {
                        HStack(spacing: 10) {
                            Button("Hint") {
                                if currentPly < moves.count {
                                    board.hintMove = moves[currentPly]
                                }
                            }
                            .buttonStyle(VCSecondaryButtonStyle())
                            Button("Restart Drill") {
                                startPracticeDrill()
                            }
                            .buttonStyle(VCPrimaryButtonStyle())
                        }
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VCBadge(text: opening.eco, color: VCPalette.gold)
                            Text(opening.family)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                        }

                        Text(opening.name)
                            .font(.title2.weight(.bold))

                        Text(opening.description)
                            .font(.subheadline)
                            .foregroundColor(VCPalette.secondaryText(for: colorScheme))

                        Picker("Mode", selection: $explorerMode) {
                            ForEach(ExplorerMode.allCases) { m in
                                Text(m.rawValue).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: explorerMode) { newMode in
                            if newMode == .practice {
                                startPracticeDrill()
                            } else {
                                board.interactionEnabled = false
                                jumpToPly(currentPly)
                            }
                        }

                        if explorerMode == .practice {
                            Picker("Practice Side", selection: $practiceSide) {
                                Text("Play White").tag(PieceColor.white)
                                Text("Play Black").tag(PieceColor.black)
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: practiceSide) { _ in
                                startPracticeDrill()
                            }

                            if !practiceFeedback.isEmpty {
                                Text(practiceFeedback)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(VCPalette.gold)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(VCPalette.elevatedSurface(for: colorScheme)))
                            }
                        }

                        // Move explanation card
                        if selectedVariationIndex == nil, currentPly > 0, currentPly <= opening.explanations.count {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Move \(currentPly): \(activeMoveSANs[currentPly - 1])")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(VCPalette.gold)
                                Text(opening.explanations[currentPly - 1])
                                    .font(.subheadline)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12).fill(VCPalette.elevatedSurface(for: colorScheme)))
                        }

                        // Line & Variations selector
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Lines & Variations")
                                .font(.caption.weight(.bold))
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    lineChip(title: "Main Line", selected: selectedVariationIndex == nil) {
                                        selectedVariationIndex = nil
                                        rebuildLine(jumpToEnd: false)
                                    }
                                    ForEach(Array(opening.variations.enumerated()), id: \.offset) { idx, variation in
                                        lineChip(title: variation.name, selected: selectedVariationIndex == idx) {
                                            selectedVariationIndex = idx
                                            rebuildLine(jumpToEnd: false)
                                        }
                                    }
                                }
                            }
                        }

                        // Move chips
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 6)], spacing: 6) {
                            ForEach(Array(activeMoveSANs.enumerated()), id: \.offset) { idx, san in
                                let ply = idx + 1
                                let label = idx % 2 == 0 ? "\((idx / 2) + 1). \(san)" : san
                                Button {
                                    if explorerMode == .walkthrough {
                                        jumpToPly(ply)
                                    }
                                } label: {
                                    Text(label)
                                        .font(.caption.monospaced().weight(currentPly == ply ? .bold : .medium))
                                        .foregroundColor(currentPly == ply ? Color(red: 0.08, green: 0.07, blue: 0.05) : VCPalette.primaryText(for: colorScheme))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 6)
                                        .frame(maxWidth: .infinity)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(currentPly == ply ? VCPalette.gold : VCPalette.elevatedSurface(for: colorScheme)))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // Strategic Ideas
                        if !opening.ideas.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Key Strategic Ideas")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(VCPalette.gold)
                                ForEach(opening.ideas, id: \.self) { idea in
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "sparkle")
                                            .font(.caption2)
                                            .foregroundColor(VCPalette.gold)
                                            .padding(.top, 3)
                                        Text(idea)
                                            .font(.caption)
                                            .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                    }
                                }
                            }
                        }
                    }
                    .vcCard(cornerRadius: 16, padding: 16, highContrast: env.settings.highContrast)
                }
            }
        }
    }

    private func lineChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(selected ? Color(red: 0.08, green: 0.07, blue: 0.05) : VCPalette.primaryText(for: colorScheme))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(selected ? VCPalette.gold : VCPalette.elevatedSurface(for: colorScheme)))
        }
        .buttonStyle(.plain)
    }

    private func configureBoard() {
        board.themeID = env.settings.themeID
        board.showLegalMoves = env.settings.showLegalMoves
        board.showCoordinates = env.settings.showCoordinates
        board.animationSpeed = env.settings.effectiveAnimationSpeed
        board.onSquareTapped = { sq in handlePracticeTap(sq) }
        board.onMoveAttempt = { from, to in handlePracticeMove(from: from, to: to) }
    }

    private func selectOpening(_ opening: FeaturedOpening) {
        selectedOpening = opening
        selectedVariationIndex = nil
        rebuildLine(jumpToEnd: false)
    }

    private func rebuildLine(jumpToEnd: Bool) {
        var game = ChessGame()
        var builtMoves: [Move] = []
        for san in activeMoveSANs {
            if let played = try? game.makeSAN(san) {
                builtMoves.append(played.move)
            }
        }
        positions = game.positions
        moves = builtMoves
        if explorerMode == .practice {
            startPracticeDrill()
        } else {
            board.interactionEnabled = false
            jumpToPly(jumpToEnd ? builtMoves.count : min(1, builtMoves.count))
        }
    }

    private func jumpToPly(_ ply: Int) {
        let clamped = max(0, min(ply, moves.count))
        currentPly = clamped
        board.hintMove = nil
        board.selectedSquare = nil
        board.legalTargets = []
        board.captureTargets = []
        board.position = positions[clamped]
        board.lastMove = clamped > 0 ? moves[clamped - 1] : nil
        board.checkSquare = board.position.isInCheck ? board.position.kingSquare(of: board.position.sideToMove) : nil
        board.events.send(.reset(board.position))
    }

    private func startPracticeDrill() {
        currentPly = 0
        board.orientation = practiceSide
        board.hintMove = nil
        board.selectedSquare = nil
        board.legalTargets = []
        board.captureTargets = []
        board.position = positions[0]
        board.lastMove = nil
        board.checkSquare = nil
        board.events.send(.reset(positions[0]))
        practiceFeedback = "Play the \(selectedOpening?.name ?? "opening") moves as \(practiceSide.vcDisplayName)."
        advanceOpponentMoveIfNeeded()
    }

    private func advanceOpponentMoveIfNeeded() {
        guard explorerMode == .practice else { return }
        if currentPly >= moves.count {
            board.interactionEnabled = false
            practiceFeedback = "Opening line mastered!"
            if let id = selectedOpening?.id {
                env.trainingProgress.markOpeningPracticed(id)
            }
            env.audio.play(.gameEnd)
            env.haptics.victory()
            return
        }
        let pos = positions[currentPly]
        if pos.sideToMove != practiceSide {
            board.interactionEnabled = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                guard explorerMode == .practice, currentPly < moves.count else { return }
                currentPly += 1
                board.position = positions[currentPly]
                board.lastMove = moves[currentPly - 1]
                board.events.send(.reset(board.position))
                env.audio.play(.move)
                advanceOpponentMoveIfNeeded()
            }
        } else {
            board.interactionEnabled = true
        }
    }

    private func handlePracticeTap(_ sq: Square) {
        guard explorerMode == .practice, board.interactionEnabled else { return }
        if let selected = board.selectedSquare {
            if selected == sq {
                board.selectedSquare = nil
                board.legalTargets = []
                board.captureTargets = []
                return
            }
            if board.legalTargets.contains(sq) {
                handlePracticeMove(from: selected, to: sq)
                return
            }
        }
        let pos = positions[currentPly]
        if let piece = pos[sq], piece.color == pos.sideToMove {
            let legal = pos.legalMoves(from: sq)
            board.selectedSquare = sq
            board.legalTargets = Set(legal.map(\.to))
            board.captureTargets = Set(legal.filter { pos.details(for: $0)?.captured != nil }.map(\.to))
        }
    }

    private func handlePracticeMove(from: Square, to: Square) {
        guard explorerMode == .practice, board.interactionEnabled, currentPly < moves.count else { return }
        let expected = moves[currentPly]
        board.selectedSquare = nil
        board.legalTargets = []
        board.captureTargets = []

        if from == expected.from && to == expected.to {
            board.hintMove = nil
            currentPly += 1
            board.position = positions[currentPly]
            board.lastMove = expected
            board.events.send(.reset(board.position))
            env.audio.play(.move)
            env.haptics.pieceMove()
            practiceFeedback = "Correct! (\(activeMoveSANs[currentPly - 1]))"
            advanceOpponentMoveIfNeeded()
        } else {
            board.events.send(.illegalAttempt(from))
            env.audio.play(.illegal)
            env.haptics.illegalMove()
            practiceFeedback = "Try the book move (\(activeMoveSANs[currentPly])) — tap Hint if needed."
        }
    }
}
