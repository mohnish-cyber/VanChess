//
//  TutorialsView.swift
//  Van Chess
//

import SwiftUI
import ChessCore

struct TutorialsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    @StateObject private var board = BoardViewModel()
    @State private var selectedCategory: String = "All"
    @State private var activeLesson: Lesson?
    @State private var stepIndex: Int = 0
    @State private var stepSolved: Bool = false
    @State private var feedback: String = ""
    @State private var feedbackPositive: Bool = true
    @State private var currentPosition: Position = .start

    private var categories: [String] {
        var seen: [String] = ["All"]
        for l in env.content.lessons where !seen.contains(l.category) {
            seen.append(l.category)
        }
        return seen
    }

    private var filteredLessons: [Lesson] {
        if selectedCategory == "All" { return env.content.lessons }
        return env.content.lessons.filter { $0.category == selectedCategory }
    }

    private var activeStep: LessonStep? {
        guard let lesson = activeLesson, stepIndex >= 0, stepIndex < lesson.steps.count else { return nil }
        return lesson.steps[stepIndex]
    }

    var body: some View {
        Group {
            if env.content.lessons.isEmpty {
                VCEmptyStateView(
                    systemImage: "graduationcap",
                    title: "No Tutorials Loaded",
                    message: "Lesson data could not be loaded from app resources."
                )
            } else {
                GeometryReader { geo in
                    let isLandscape = geo.size.width > geo.size.height
                    if isLandscape {
                        HStack(spacing: 18) {
                            lessonSidebar
                                .frame(width: min(320, max(260, geo.size.width * 0.27)))
                            lessonWorkspace
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .padding(18)
                    } else {
                        ScrollView {
                            VStack(spacing: 16) {
                                categoryStrip
                                lessonHorizontalStrip
                                lessonWorkspace
                            }
                            .padding(16)
                        }
                    }
                }
            }
        }
        .vcScreenBackground()
        .navigationTitle("Learn Chess")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    router.push(.openingExplorer)
                } label: {
                    Label("Opening Explorer", systemImage: "book.closed.fill")
                }
            }
        }
        .onAppear {
            configureBoard()
            if activeLesson == nil, let first = env.content.lessons.first {
                selectLesson(first)
            }
        }
    }

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categories, id: \.self) { cat in
                    let selected = selectedCategory == cat
                    Button {
                        selectedCategory = cat
                        if let first = filteredLessons.first {
                            selectLesson(first)
                        }
                    } label: {
                        Text(cat)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(selected ? Color(red: 0.08, green: 0.07, blue: 0.05) : VCPalette.primaryText(for: colorScheme))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(selected ? VCPalette.gold : VCPalette.elevatedSurface(for: colorScheme)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var lessonSidebar: some View {
        VStack(spacing: 12) {
            categoryStrip

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(filteredLessons) { lesson in
                        let isSelected = activeLesson?.id == lesson.id
                        let completed = env.trainingProgress.isLessonCompleted(lesson.id)
                        let doneCount = env.trainingProgress.completedSteps(for: lesson.id).count

                        Button {
                            selectLesson(lesson)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    VCBadge(text: lesson.category, color: VCPalette.gold)
                                    Spacer()
                                    if completed {
                                        Image(systemName: "checkmark.seal.fill")
                                            .foregroundColor(VCPalette.emerald)
                                    } else {
                                        Text("\(doneCount)/\(lesson.steps.count)")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                    }
                                }
                                Text(lesson.title)
                                    .font(.headline)
                                    .foregroundColor(VCPalette.primaryText(for: colorScheme))
                                Text(lesson.summary)
                                    .font(.caption)
                                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(isSelected ? VCPalette.gold.opacity(0.20) : VCPalette.cardSurface(for: colorScheme))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(isSelected ? VCPalette.gold : VCPalette.border(for: colorScheme), lineWidth: isSelected ? 1.5 : 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var lessonHorizontalStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filteredLessons) { lesson in
                    let isSelected = activeLesson?.id == lesson.id
                    Button {
                        selectLesson(lesson)
                    } label: {
                        Text(lesson.title)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(isSelected ? VCPalette.gold.opacity(0.25) : VCPalette.cardSurface(for: colorScheme)))
                            .overlay(Capsule().stroke(isSelected ? VCPalette.gold : VCPalette.border(for: colorScheme), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var lessonWorkspace: some View {
        if let lesson = activeLesson, let step = activeStep {
            HStack(alignment: .top, spacing: 18) {
                Board2DView(
                    model: board,
                    pieceStyle: env.settings.pieceStyle,
                    highContrast: env.settings.highContrast
                )
                .frame(maxWidth: 520, maxHeight: 520)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            VCBadge(text: lesson.category, color: VCPalette.gold)
                            Spacer()
                            Text("Step \(stepIndex + 1) of \(lesson.steps.count)")
                                .font(.caption.weight(.bold))
                                .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                        }

                        Text(lesson.title)
                            .font(.title2.weight(.bold))

                        Text(step.text)
                            .font(.body)
                            .foregroundColor(VCPalette.primaryText(for: colorScheme))

                        if let task = step.task {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Interactive Exercise", systemImage: "hand.tap.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(VCPalette.gold)
                                Text(task.prompt)
                                    .font(.headline)

                                if !feedback.isEmpty {
                                    Text(feedback)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(feedbackPositive ? VCPalette.emerald : VCPalette.crimson)
                                }

                                if !stepSolved {
                                    Button {
                                        showStepHint(task)
                                    } label: {
                                        Label("Show Hint", systemImage: "lightbulb.fill")
                                    }
                                    .buttonStyle(VCSecondaryButtonStyle())
                                    .padding(.top, 4)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 14).fill(VCPalette.elevatedSurface(for: colorScheme)))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(stepSolved ? VCPalette.emerald : VCPalette.gold.opacity(0.45), lineWidth: 1.2))
                        }

                        HStack(spacing: 12) {
                            Button {
                                if stepIndex > 0 {
                                    loadStep(index: stepIndex - 1)
                                }
                            } label: {
                                Label("Previous", systemImage: "chevron.left")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(VCSecondaryButtonStyle())
                            .disabled(stepIndex == 0)

                            Button {
                                advanceStep()
                            } label: {
                                Label(stepIndex + 1 < lesson.steps.count ? "Next Step" : "Complete Lesson", systemImage: "chevron.right")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(VCPrimaryButtonStyle())
                            .disabled(step.task != nil && !stepSolved)
                        }
                    }
                    .vcCard(cornerRadius: 16, padding: 18, highContrast: env.settings.highContrast)
                }
            }
        }
    }

    private func configureBoard() {
        board.themeID = env.settings.themeID
        board.showLegalMoves = true
        board.showCoordinates = env.settings.showCoordinates
        board.animationSpeed = env.settings.effectiveAnimationSpeed
        board.onSquareTapped = { sq in handleTap(sq) }
        board.onMoveAttempt = { from, to in handleMove(from: from, to: to) }
    }

    private func selectLesson(_ lesson: Lesson) {
        activeLesson = lesson
        loadStep(index: 0)
    }

    private func loadStep(index: Int) {
        guard let lesson = activeLesson, index >= 0, index < lesson.steps.count else { return }
        stepIndex = index
        let step = lesson.steps[index]
        let pos = (try? Position(fen: step.fen)) ?? .start
        currentPosition = pos
        stepSolved = (step.task == nil)
        feedback = ""
        feedbackPositive = true

        board.position = pos
        board.orientation = pos.sideToMove
        board.selectedSquare = nil
        board.hintMove = nil
        board.lastMove = nil
        board.checkSquare = pos.isInCheck ? pos.kingSquare(of: pos.sideToMove) : nil
        board.captureTargets = []
        board.legalTargets = Set(step.highlights.compactMap { Square($0) })
        board.interactionEnabled = (step.task != nil)
        board.events.send(.reset(pos))
    }

    private func advanceStep() {
        guard let lesson = activeLesson else { return }
        env.trainingProgress.markStepCompleted(lessonID: lesson.id, stepIndex: stepIndex, totalSteps: lesson.steps.count)
        if stepIndex + 1 < lesson.steps.count {
            loadStep(index: stepIndex + 1)
        } else {
            env.trainingProgress.markLessonCompleted(lesson.id)
            env.audio.play(.gameEnd)
            env.haptics.victory()
            if let idx = filteredLessons.firstIndex(where: { $0.id == lesson.id }), idx + 1 < filteredLessons.count {
                selectLesson(filteredLessons[idx + 1])
            }
        }
    }

    private func showStepHint(_ task: LessonTask) {
        if let first = task.solution.first, let m = Move(uci: first) {
            board.hintMove = m
            env.audio.play(.notify)
        }
    }

    private func handleTap(_ sq: Square) {
        guard let step = activeStep, step.task != nil, !stepSolved else { return }
        if let selected = board.selectedSquare {
            if selected == sq {
                board.selectedSquare = nil
                board.legalTargets = Set(step.highlights.compactMap { Square($0) })
                return
            }
            if board.legalTargets.contains(sq) {
                handleMove(from: selected, to: sq)
                return
            }
        }
        if let piece = currentPosition[sq], piece.color == currentPosition.sideToMove {
            let legal = currentPosition.legalMoves(from: sq)
            board.selectedSquare = sq
            board.legalTargets = Set(legal.map(\.to))
            board.captureTargets = Set(legal.filter { currentPosition.details(for: $0)?.captured != nil }.map(\.to))
        }
    }

    private func handleMove(from: Square, to: Square) {
        guard let lesson = activeLesson, let step = activeStep, let task = step.task, !stepSolved else { return }
        let candidates = currentPosition.legalMoves(from: from).filter { $0.to == to }
        let matched = candidates.first { task.solution.contains($0.uci) }
            ?? candidates.first { cand in task.solution.contains(where: { $0.hasPrefix(cand.from.name + cand.to.name) }) }

        board.selectedSquare = nil
        board.legalTargets = []
        board.captureTargets = []

        if let move = matched {
            let nextPos = currentPosition.applying(move)
            currentPosition = nextPos
            board.position = nextPos
            board.lastMove = move
            board.hintMove = nil
            board.interactionEnabled = false
            board.events.send(.reset(nextPos))
            stepSolved = true
            feedback = "Well done! That's the right move."
            feedbackPositive = true
            env.audio.play(.move)
            env.haptics.victory()
            env.trainingProgress.markStepCompleted(lessonID: lesson.id, stepIndex: stepIndex, totalSteps: lesson.steps.count)
        } else {
            board.events.send(.illegalAttempt(from))
            env.audio.play(.illegal)
            env.haptics.illegalMove()
            feedback = "Not quite — try again or tap Show Hint."
            feedbackPositive = false
            board.legalTargets = Set(step.highlights.compactMap { Square($0) })
        }
    }
}
