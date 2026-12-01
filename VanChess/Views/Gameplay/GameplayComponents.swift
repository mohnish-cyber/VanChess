//
//  GameplayComponents.swift
//  Van Chess
//

import SwiftUI
import ChessCore

// MARK: - Evaluation Bar

struct EvaluationBarView: View {
    let score: EngineScore?
    let orientation: PieceColor

    var body: some View {
        let whiteProb = max(0.03, min(0.97, score?.whiteWinProbability ?? 0.5))
        let topFraction = orientation == .white ? (1.0 - whiteProb) : whiteProb

        GeometryReader { geo in
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(orientation == .white ? Color(red: 0.94, green: 0.93, blue: 0.90) : Color(red: 0.14, green: 0.15, blue: 0.18))

                Rectangle()
                    .fill(orientation == .white ? Color(red: 0.14, green: 0.15, blue: 0.18) : Color(red: 0.94, green: 0.93, blue: 0.90))
                    .frame(height: geo.size.height * topFraction)
                    .animation(.easeInOut(duration: 0.35), value: topFraction)

                VStack {
                    if let s = score, s.normalizedCentipawns < 0 {
                        Text(s.vcFormatted)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.top, 4)
                    }
                    Spacer()
                    if let s = score, s.normalizedCentipawns >= 0 {
                        Text(s.vcFormatted)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundColor(.black)
                            .padding(.bottom, 4)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(VCPalette.gold.opacity(0.35), lineWidth: 1)
            )
        }
        .frame(width: 26)
        .accessibilityLabel("Engine evaluation \(score?.vcFormatted ?? "0.0")")
    }
}

// MARK: - Player & Clock Banner

struct PlayerClockBanner: View {
    @Environment(\.colorScheme) private var colorScheme
    let name: String
    let color: PieceColor
    let ratingText: String?
    let timeRemaining: TimeInterval
    let isUnlimited: Bool
    let isActiveTurn: Bool
    let isThinking: Bool
    let capturedPieces: [Piece]
    let materialAdvantage: Int

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(color == .white ? Color(red: 0.95, green: 0.94, blue: 0.90) : Color(red: 0.16, green: 0.17, blue: 0.20))
                .frame(width: 18, height: 18)
                .overlay(
                    Circle()
                        .stroke(isActiveTurn ? VCPalette.gold : Color.gray.opacity(0.5), lineWidth: isActiveTurn ? 2.5 : 1)
                )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(VCPalette.primaryText(for: colorScheme))
                        .lineLimit(1)
                    if let ratingText = ratingText {
                        Text("(\(ratingText))")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                    }
                    if isThinking {
                        ProgressView()
                            .scaleEffect(0.7)
                            .tint(VCPalette.gold)
                    }
                }

                if !capturedPieces.isEmpty || materialAdvantage > 0 {
                    HStack(spacing: 2) {
                        Text(capturedPieces.map(\.unicodeSymbol).joined())
                            .font(.caption)
                            .lineLimit(1)
                        if materialAdvantage > 0 {
                            Text("+\(materialAdvantage)")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(VCPalette.gold)
                                .padding(.leading, 3)
                        }
                    }
                    .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                }
            }

            Spacer(minLength: 8)

            if !isUnlimited {
                let isLow = timeRemaining > 0 && timeRemaining <= 10
                Text(timeRemaining.vcClockFormatted)
                    .font(.system(.title3, design: .monospaced).weight(.bold))
                    .foregroundColor(
                        isLow ? .white : (isActiveTurn ? Color(red: 0.08, green: 0.07, blue: 0.05) : VCPalette.primaryText(for: colorScheme))
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                isLow ? VCPalette.crimson : (isActiveTurn ? VCPalette.gold : VCPalette.elevatedSurface(for: colorScheme))
                            )
                    )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(VCPalette.cardSurface(for: colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isActiveTurn ? VCPalette.gold.opacity(0.65) : VCPalette.border(for: colorScheme), lineWidth: isActiveTurn ? 1.5 : 1)
        )
    }
}

// MARK: - Move History List

struct MoveHistoryPanel: View {
    @Environment(\.colorScheme) private var colorScheme
    let moves: [PlayedMove]
    let viewingPly: Int
    let onSelectPly: (Int) -> Void
    let onJumpStart: () -> Void
    let onStepBack: () -> Void
    let onStepForward: () -> Void
    let onJumpLatest: () -> Void

    private var pairedRows: [(moveNumber: Int, white: (ply: Int, san: String)?, black: (ply: Int, san: String)?)] {
        var rows: [(Int, (Int, String)?, (Int, String)?)] = []
        var idx = 0
        var num = 1
        while idx < moves.count {
            let w = (idx + 1, moves[idx].san)
            let b: (Int, String)? = (idx + 1 < moves.count) ? (idx + 2, moves[idx + 1].san) : nil
            rows.append((num, w, b))
            idx += 2
            num += 1
        }
        return rows
    }

    var body: some View {
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView {
                    if moves.isEmpty {
                        Text("No moves played yet")
                            .font(.caption)
                            .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                            .frame(maxWidth: .infinity, minHeight: 60)
                    } else {
                        LazyVStack(spacing: 4) {
                            ForEach(pairedRows, id: \.moveNumber) { row in
                                HStack(spacing: 8) {
                                    Text("\(row.moveNumber).")
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                                        .frame(width: 28, alignment: .trailing)

                                    if let white = row.white {
                                        moveChip(ply: white.ply, san: white.san)
                                    }
                                    if let black = row.black {
                                        moveChip(ply: black.ply, san: black.san)
                                    } else {
                                        Spacer().frame(maxWidth: .infinity)
                                    }
                                }
                                .id(row.moveNumber)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                    }
                }
                .onChange(of: moves.count) { _ in
                    if let last = pairedRows.last {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(last.moveNumber, anchor: .bottom)
                        }
                    }
                }
            }

            Divider()

            HStack(spacing: 12) {
                stepButton(icon: "backward.end.fill", disabled: viewingPly <= 0, action: onJumpStart)
                stepButton(icon: "chevron.left", disabled: viewingPly <= 0, action: onStepBack)
                stepButton(icon: "chevron.right", disabled: viewingPly >= moves.count, action: onStepForward)
                stepButton(icon: "forward.end.fill", disabled: viewingPly >= moves.count, action: onJumpLatest)
            }
            .padding(.bottom, 4)
        }
    }

    private func moveChip(ply: Int, san: String) -> some View {
        let isSelected = (viewingPly == ply)
        return Button {
            onSelectPly(ply)
        } label: {
            Text(san)
                .font(.system(.subheadline, design: .monospaced).weight(isSelected ? .bold : .medium))
                .foregroundColor(isSelected ? Color(red: 0.08, green: 0.07, blue: 0.05) : VCPalette.primaryText(for: colorScheme))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isSelected ? VCPalette.gold : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    private func stepButton(icon: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(VCPalette.elevatedSurface(for: colorScheme))
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1.0)
    }
}

// MARK: - 3D Camera Controls Bar

struct CameraControlsBar: View {
    @Environment(\.colorScheme) private var colorScheme
    let onCommand: (CameraCommand) -> Void

    var body: some View {
        HStack(spacing: 8) {
            cameraButton("Reset", icon: "arrow.counterclockwise") { onCommand(.reset) }
            cameraButton("Top", icon: "arrow.down.to.line") { onCommand(.topDown) }
            cameraButton("Left", icon: "rotate.left") { onCommand(.rotateLeft) }
            cameraButton("Right", icon: "rotate.right") { onCommand(.rotateRight) }
            cameraButton("In", icon: "plus.magnifyingglass") { onCommand(.zoomIn) }
            cameraButton("Out", icon: "minus.magnifyingglass") { onCommand(.zoomOut) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(VCPalette.cardSurface(for: colorScheme).opacity(0.92))
        )
        .overlay(
            Capsule()
                .stroke(VCPalette.border(for: colorScheme), lineWidth: 1)
        )
    }

    private func cameraButton(_ label: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                Text(label)
                    .font(.caption2.weight(.semibold))
            }
            .foregroundColor(VCPalette.primaryText(for: colorScheme))
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Promotion Picker Overlay

struct PromotionPickerOverlay: View {
    @Environment(\.colorScheme) private var colorScheme
    let promotion: PendingPromotion
    let theme: BoardTheme
    let pieceStyle: PieceStyle
    let onSelect: (PieceKind) -> Void
    let onCancel: () -> Void

    private let options: [PieceKind] = [.queen, .rook, .bishop, .knight]

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)

            VStack(spacing: 18) {
                Text("Promote Pawn")
                    .font(.title3.weight(.bold))
                    .foregroundColor(VCPalette.primaryText(for: colorScheme))

                HStack(spacing: 14) {
                    ForEach(options, id: \.self) { kind in
                        Button {
                            onSelect(kind)
                        } label: {
                            VStack(spacing: 6) {
                                PieceVectorView(
                                    piece: Piece(kind, promotion.color),
                                    theme: theme,
                                    style: pieceStyle,
                                    size: 56
                                )
                                Text(kind.rawValue.capitalized)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(VCPalette.primaryText(for: colorScheme))
                            }
                            .frame(width: 82, height: 94)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(VCPalette.elevatedSurface(for: colorScheme))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(VCPalette.gold.opacity(0.5), lineWidth: 1.2)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("promote_\(kind.rawValue)")
                    }
                }

                Button("Cancel", action: onCancel)
                    .buttonStyle(VCSecondaryButtonStyle())
            }
            .vcCard(cornerRadius: 22, padding: 24)
        }
    }
}

// MARK: - Game Over Overlay

struct GameOverOverlayView: View {
    @Environment(\.colorScheme) private var colorScheme
    let outcome: GameOutcome
    let whiteName: String
    let blackName: String
    let isOnline: Bool
    let ratingDeltaText: String?
    let incomingRematchOffer: Bool
    let outgoingRematchOffer: Bool
    let canAnalyze: Bool
    let onAnalyze: () -> Void
    let onPlayAgain: () -> Void
    let onAcceptRematch: () -> Void
    let onDismiss: () -> Void
    let onExit: () -> Void

    private var headline: String {
        switch outcome.result {
        case .whiteWins: return "\(whiteName) Wins"
        case .blackWins: return "\(blackName) Wins"
        case .draw: return "Draw"
        case .ongoing: return "Game Ended"
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(spacing: 18) {
                Image(systemName: outcome.result == .draw ? "equal.circle.fill" : "crown.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(VCPalette.goldGradient)

                VStack(spacing: 6) {
                    Text(headline)
                        .font(.title.weight(.bold))
                        .foregroundColor(VCPalette.primaryText(for: colorScheme))
                    Text("\(outcome.result.rawValue) • \(outcome.reason.displayText)")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(VCPalette.secondaryText(for: colorScheme))
                    if let delta = ratingDeltaText {
                        VCBadge(text: "Rating \(delta)", color: delta.hasPrefix("+") ? VCPalette.emerald : VCPalette.crimson)
                            .padding(.top, 4)
                    }
                }

                VStack(spacing: 10) {
                    if canAnalyze {
                        Button(action: onAnalyze) {
                            Label("Analyze Game With Stockfish", systemImage: "waveform.path.ecg")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(VCPrimaryButtonStyle())
                    }

                    if isOnline {
                        if incomingRematchOffer {
                            Button(action: onAcceptRematch) {
                                Label("Accept Rematch", systemImage: "arrow.triangle.2.circlepath")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(VCPrimaryButtonStyle(accent: VCPalette.emerald))
                        } else {
                            Button(action: onPlayAgain) {
                                Label(outgoingRematchOffer ? "Rematch Requested..." : "Request Rematch", systemImage: "arrow.triangle.2.circlepath")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(VCSecondaryButtonStyle())
                            .disabled(outgoingRematchOffer)
                        }
                    } else {
                        Button(action: onPlayAgain) {
                            Label("Play Again", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(VCSecondaryButtonStyle())
                    }

                    HStack(spacing: 10) {
                        Button("Inspect Board", action: onDismiss)
                            .buttonStyle(VCSecondaryButtonStyle())
                            .frame(maxWidth: .infinity)
                        Button("Dashboard", action: onExit)
                            .buttonStyle(VCSecondaryButtonStyle())
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(maxWidth: 420)
            .vcCard(cornerRadius: 24, padding: 28)
        }
    }
}
