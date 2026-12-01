//
//  Board2DView.swift
//  Van Chess
//

import SwiftUI
import Combine
import ChessCore

struct Board2DView: View {
    @ObservedObject var model: BoardViewModel
    var pieceStyle: PieceStyle = .classic
    var highContrast: Bool = false

    @State private var draggedSquare: Square?
    @State private var dragLocation: CGPoint = .zero
    @State private var isDragging: Bool = false
    @State private var shakeSquare: Square?
    @State private var shakeOffset: CGFloat = 0
    @State private var checkmateKingSquare: Square?
    @State private var checkmatePulse: Bool = false

    init(model: BoardViewModel, pieceStyle: PieceStyle = .classic, highContrast: Bool = false) {
        self.model = model
        self.pieceStyle = pieceStyle
        self.highContrast = highContrast
    }

    private var theme: BoardTheme {
        BoardTheme.theme(id: model.themeID)
    }

    private var moveAnimation: Animation? {
        guard model.animationSpeed > 0 else { return nil }
        return .easeInOut(duration: max(0.08, 0.22 / model.animationSpeed))
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let framePadding = max(6, side * 0.018)
            let boardSide = max(80, side - framePadding * 2)
            let sqSize = boardSide / 8.0

            ZStack {
                // Luxury board frame
                RoundedRectangle(cornerRadius: max(10, side * 0.025), style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: theme.background.isEmpty
                                ? [Color(red: 0.14, green: 0.12, blue: 0.10), Color(red: 0.08, green: 0.07, blue: 0.06)]
                                : theme.background,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: max(10, side * 0.025), style: .continuous)
                            .stroke(theme.accent.opacity(highContrast ? 0.85 : 0.45), lineWidth: highContrast ? 2.5 : 1.5)
                    )
                    .shadow(color: Color.black.opacity(0.45), radius: 18, x: 0, y: 10)
                    .frame(width: side, height: side)

                // 8x8 Grid + Overlays
                ZStack(alignment: .topLeading) {
                    squaresGrid(sqSize: sqSize)

                    if let hint = model.hintMove {
                        HintArrowOverlay(
                            from: centerPoint(for: hint.from, sqSize: sqSize),
                            to: centerPoint(for: hint.to, sqSize: sqSize),
                            color: theme.accent
                        )
                        .allowsHitTesting(false)
                    }

                    // Dragged lifted piece
                    if isDragging, let fromSq = draggedSquare, let piece = model.position[fromSq] {
                        PieceVectorView(piece: piece, theme: theme, style: pieceStyle, size: sqSize * 0.96)
                            .scaleEffect(1.12)
                            .position(dragLocation)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: boardSide, height: boardSide)
                .clipShape(RoundedRectangle(cornerRadius: max(6, side * 0.012), style: .continuous))
                .coordinateSpace(name: "vc_board2d_space")
                .simultaneousGesture(boardDragGesture(sqSize: sqSize, boardSide: boardSide))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .onReceive(model.events) { event in
            handleBoardEvent(event)
        }
    }

    @ViewBuilder
    private func squaresGrid(sqSize: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<8, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { col in
                        let square = squareAt(row: row, col: col)
                        squareCell(square: square, row: row, col: col, sqSize: sqSize)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func squareCell(square: Square, row: Int, col: Int, sqSize: CGFloat) -> some View {
        let piece = model.position[square]
        let isSelected = model.selectedSquare == square
        let isLastMove = model.isHighlighted(square)
        let isCheck = model.checkSquare == square
        let isLegal = model.showLegalMoves && model.legalTargets.contains(square)
        let isCapture = model.showLegalMoves && model.captureTargets.contains(square)
        let isBeingDragged = isDragging && draggedSquare == square
        let isShaking = shakeSquare == square
        let isMatedKing = checkmateKingSquare == square

        ZStack {
            Rectangle()
                .fill(square.isLight ? theme.lightSquare : theme.darkSquare)

            if isLastMove {
                Rectangle()
                    .fill(theme.highlight.opacity(highContrast ? 0.55 : 0.42))
            }

            if isSelected {
                Rectangle()
                    .fill(theme.accent.opacity(highContrast ? 0.58 : 0.45))
                if highContrast {
                    Rectangle()
                        .stroke(Color.white, lineWidth: 2.5)
                }
            }

            if isCheck {
                RadialGradient(
                    colors: [VCPalette.crimson.opacity(0.92), VCPalette.crimson.opacity(0.20)],
                    center: .center,
                    startRadius: sqSize * 0.08,
                    endRadius: sqSize * 0.56
                )
            }

            if isMatedKing {
                Circle()
                    .stroke(VCPalette.goldLight, lineWidth: 3)
                    .scaleEffect(checkmatePulse ? 0.94 : 0.72)
                    .opacity(checkmatePulse ? 0.95 : 0.4)
                    .padding(4)
            }

            // Coordinates
            if model.showCoordinates {
                coordinateLabels(square: square, row: row, col: col, sqSize: sqSize)
            }

            // Piece silhouette
            if let piece = piece, !isBeingDragged {
                PieceVectorView(piece: piece, theme: theme, style: pieceStyle, size: sqSize * 0.84)
                    .offset(x: isShaking ? shakeOffset : 0)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            }

            // Legal move indicators
            if isLegal {
                if isCapture {
                    Circle()
                        .stroke(theme.accent.opacity(0.85), lineWidth: max(3, sqSize * 0.085))
                        .padding(sqSize * 0.08)
                } else {
                    Circle()
                        .fill(theme.accent.opacity(0.55))
                        .frame(width: sqSize * 0.28, height: sqSize * 0.28)
                }
            }
        }
        .frame(width: sqSize, height: sqSize)
        .contentShape(Rectangle())
        .onTapGesture {
            guard model.interactionEnabled else { return }
            model.onSquareTapped?(square)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("square_\(square.name)")
        .accessibilityLabel(accessibilityLabel(for: square, piece: piece))
        .accessibilityAddTraits(.isButton)
        .animation(moveAnimation, value: piece)
    }

    @ViewBuilder
    private func coordinateLabels(square: Square, row: Int, col: Int, sqSize: CGFloat) -> some View {
        let labelColor = square.isLight ? theme.darkSquare : theme.lightSquare
        let fontSize = max(9, sqSize * 0.16)

        ZStack {
            if col == 0 {
                Text("\(square.rank + 1)")
                    .font(.system(size: fontSize, weight: .bold, design: .rounded))
                    .foregroundColor(labelColor.opacity(0.85))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, max(2, sqSize * 0.05))
                    .padding(.top, max(1, sqSize * 0.03))
            }
            if row == 7 {
                let fileChar = String(UnicodeScalar(97 + square.file)!)
                Text(fileChar)
                    .font(.system(size: fontSize, weight: .bold, design: .rounded))
                    .foregroundColor(labelColor.opacity(0.85))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, max(2, sqSize * 0.05))
                    .padding(.bottom, max(1, sqSize * 0.02))
            }
        }
        .allowsHitTesting(false)
    }

    private func boardDragGesture(sqSize: CGFloat, boardSide: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("vc_board2d_space"))
            .onChanged { value in
                guard model.interactionEnabled else { return }
                if !isDragging {
                    guard let startSq = square(at: value.startLocation, sqSize: sqSize, boardSide: boardSide),
                          let piece = model.position[startSq],
                          piece.color == model.position.sideToMove else {
                        return
                    }
                    draggedSquare = startSq
                    isDragging = true
                    if model.selectedSquare != startSq {
                        model.onSquareTapped?(startSq)
                    }
                }
                dragLocation = value.location
            }
            .onEnded { value in
                defer {
                    isDragging = false
                    draggedSquare = nil
                }
                guard model.interactionEnabled, let fromSq = draggedSquare else { return }
                if let toSq = square(at: value.location, sqSize: sqSize, boardSide: boardSide) {
                    if toSq != fromSq {
                        model.onMoveAttempt?(fromSq, toSq)
                    }
                }
            }
    }

    private func squareAt(row: Int, col: Int) -> Square {
        if model.orientation == .white {
            return Square(file: col, rank: 7 - row)
        } else {
            return Square(file: 7 - col, rank: row)
        }
    }

    private func square(at point: CGPoint, sqSize: CGFloat, boardSide: CGFloat) -> Square? {
        guard point.x >= 0, point.x < boardSide, point.y >= 0, point.y < boardSide else {
            return nil
        }
        let col = min(7, max(0, Int(point.x / sqSize)))
        let row = min(7, max(0, Int(point.y / sqSize)))
        return squareAt(row: row, col: col)
    }

    private func centerPoint(for square: Square, sqSize: CGFloat) -> CGPoint {
        let col: Int
        let row: Int
        if model.orientation == .white {
            col = square.file
            row = 7 - square.rank
        } else {
            col = 7 - square.file
            row = square.rank
        }
        return CGPoint(
            x: (CGFloat(col) + 0.5) * sqSize,
            y: (CGFloat(row) + 0.5) * sqSize
        )
    }

    private func accessibilityLabel(for square: Square, piece: Piece?) -> String {
        if let piece = piece {
            return "\(square.name), \(piece.color.vcDisplayName) \(piece.kind.rawValue.capitalized)"
        }
        return "\(square.name), empty square"
    }

    private func handleBoardEvent(_ event: BoardEvent) {
        switch event {
        case .illegalAttempt(let sq):
            guard model.animationSpeed > 0 else { return }
            shakeSquare = sq
            withAnimation(.easeInOut(duration: 0.06)) { shakeOffset = -6 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
                withAnimation(.easeInOut(duration: 0.06)) { shakeOffset = 6 }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                withAnimation(.easeInOut(duration: 0.06)) { shakeOffset = 0 }
                shakeSquare = nil
            }
        case .checkmate(let kingSquare, _):
            checkmateKingSquare = kingSquare
            if model.animationSpeed > 0 {
                withAnimation(.easeInOut(duration: 0.7).repeatCount(4, autoreverses: true)) {
                    checkmatePulse = true
                }
            }
        case .reset:
            checkmateKingSquare = nil
            checkmatePulse = false
        case .moveApplied:
            checkmateKingSquare = nil
            checkmatePulse = false
        }
    }
}

private struct HintArrowOverlay: View {
    let from: CGPoint
    let to: CGPoint
    let color: Color

    var body: some View {
        Canvas { context, _ in
            let dx = to.x - from.x
            let dy = to.y - from.y
            let length = hypot(dx, dy)
            guard length > 4 else { return }

            let ux = dx / length
            let uy = dy / length
            let headLength = min(22.0, length * 0.36)
            let shaftEnd = CGPoint(x: to.x - ux * (headLength * 0.65), y: to.y - uy * (headLength * 0.65))

            var shaft = Path()
            shaft.move(to: from)
            shaft.addLine(to: shaftEnd)
            context.stroke(
                shaft,
                with: .color(color.opacity(0.85)),
                style: StrokeStyle(lineWidth: 7, lineCap: .round)
            )

            let perpX = -uy
            let perpY = ux
            let headHalfWidth = headLength * 0.58
            var head = Path()
            head.move(to: to)
            head.addLine(to: CGPoint(
                x: to.x - ux * headLength + perpX * headHalfWidth,
                y: to.y - uy * headLength + perpY * headHalfWidth
            ))
            head.addLine(to: CGPoint(
                x: to.x - ux * headLength - perpX * headHalfWidth,
                y: to.y - uy * headLength - perpY * headHalfWidth
            ))
            head.closeSubpath()
            context.fill(head, with: .color(color.opacity(0.90)))
        }
    }
}
