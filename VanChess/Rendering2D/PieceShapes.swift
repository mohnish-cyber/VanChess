//
//  PieceShapes.swift
//  Van Chess
//
//  Original vector Staunton chess piece silhouettes built with SwiftUI Path.
//

import SwiftUI
import ChessCore

// MARK: - Piece Silhouette Shapes (normalized in 0...100 coordinate space)

private func pt(_ x: CGFloat, _ y: CGFloat, in rect: CGRect) -> CGPoint {
    CGPoint(x: rect.minX + (x / 100.0) * rect.width, y: rect.minY + (y / 100.0) * rect.height)
}

struct PawnShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        // Head circle
        let headRect = CGRect(
            x: rect.minX + rect.width * 0.35,
            y: rect.minY + rect.height * 0.14,
            width: rect.width * 0.30,
            height: rect.height * 0.30
        )
        p.addEllipse(in: headRect)

        // Collar, stem, and flared Staunton base
        p.move(to: pt(36, 44, in: rect))
        p.addLine(to: pt(64, 44, in: rect))
        p.addQuadCurve(to: pt(60, 50, in: rect), control: pt(66, 48, in: rect))
        p.addCurve(to: pt(72, 76, in: rect), control1: pt(61, 60, in: rect), control2: pt(68, 69, in: rect))
        p.addLine(to: pt(78, 81, in: rect))
        p.addLine(to: pt(78, 89, in: rect))
        p.addLine(to: pt(22, 89, in: rect))
        p.addLine(to: pt(22, 81, in: rect))
        p.addLine(to: pt(28, 76, in: rect))
        p.addCurve(to: pt(40, 50, in: rect), control1: pt(32, 69, in: rect), control2: pt(39, 60, in: rect))
        p.addQuadCurve(to: pt(36, 44, in: rect), control: pt(34, 48, in: rect))
        p.closeSubpath()
        return p
    }
}

struct RookShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        // Crenellated turret
        p.move(to: pt(24, 16, in: rect))
        p.addLine(to: pt(36, 16, in: rect))
        p.addLine(to: pt(36, 26, in: rect))
        p.addLine(to: pt(44, 26, in: rect))
        p.addLine(to: pt(44, 16, in: rect))
        p.addLine(to: pt(56, 16, in: rect))
        p.addLine(to: pt(56, 26, in: rect))
        p.addLine(to: pt(64, 26, in: rect))
        p.addLine(to: pt(64, 16, in: rect))
        p.addLine(to: pt(76, 16, in: rect))
        p.addLine(to: pt(76, 36, in: rect))
        // Neck & tapered tower
        p.addLine(to: pt(68, 42, in: rect))
        p.addLine(to: pt(71, 74, in: rect))
        // Base
        p.addLine(to: pt(80, 80, in: rect))
        p.addLine(to: pt(80, 89, in: rect))
        p.addLine(to: pt(20, 89, in: rect))
        p.addLine(to: pt(20, 80, in: rect))
        p.addLine(to: pt(29, 74, in: rect))
        p.addLine(to: pt(32, 42, in: rect))
        p.addLine(to: pt(24, 36, in: rect))
        p.closeSubpath()
        return p
    }
}

struct KnightShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        // Sculpted Staunton horse profile facing left
        p.move(to: pt(21, 89, in: rect))
        p.addLine(to: pt(79, 89, in: rect))
        p.addLine(to: pt(79, 80, in: rect))
        p.addLine(to: pt(72, 74, in: rect))
        // Sweeping mane along the back
        p.addCurve(to: pt(75, 42, in: rect), control1: pt(78, 63, in: rect), control2: pt(79, 51, in: rect))
        p.addCurve(to: pt(58, 18, in: rect), control1: pt(72, 28, in: rect), control2: pt(66, 20, in: rect))
        // Ears
        p.addLine(to: pt(53, 12, in: rect))
        p.addLine(to: pt(47, 19, in: rect))
        p.addLine(to: pt(41, 14, in: rect))
        p.addLine(to: pt(38, 22, in: rect))
        // Forehead & muzzle
        p.addCurve(to: pt(21, 46, in: rect), control1: pt(28, 28, in: rect), control2: pt(21, 38, in: rect))
        p.addQuadCurve(to: pt(25, 53, in: rect), control: pt(19, 51, in: rect))
        p.addLine(to: pt(35, 51, in: rect))
        p.addQuadCurve(to: pt(46, 46, in: rect), control: pt(42, 50, in: rect))
        // Chest curving to base
        p.addCurve(to: pt(28, 74, in: rect), control1: pt(44, 58, in: rect), control2: pt(33, 65, in: rect))
        p.addLine(to: pt(21, 80, in: rect))
        p.closeSubpath()
        return p
    }
}

struct BishopShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        // Top finial
        let finial = CGRect(
            x: rect.minX + rect.width * 0.44,
            y: rect.minY + rect.height * 0.09,
            width: rect.width * 0.12,
            height: rect.height * 0.12
        )
        p.addEllipse(in: finial)

        // Miter & body
        p.move(to: pt(50, 20, in: rect))
        p.addCurve(to: pt(68, 45, in: rect), control1: pt(62, 24, in: rect), control2: pt(70, 35, in: rect))
        p.addQuadCurve(to: pt(60, 56, in: rect), control: pt(66, 53, in: rect))
        p.addLine(to: pt(65, 59, in: rect))
        p.addLine(to: pt(62, 63, in: rect))
        p.addCurve(to: pt(73, 76, in: rect), control1: pt(64, 68, in: rect), control2: pt(68, 72, in: rect))
        p.addLine(to: pt(80, 81, in: rect))
        p.addLine(to: pt(80, 89, in: rect))
        p.addLine(to: pt(20, 89, in: rect))
        p.addLine(to: pt(20, 81, in: rect))
        p.addLine(to: pt(27, 76, in: rect))
        p.addCurve(to: pt(38, 63, in: rect), control1: pt(32, 72, in: rect), control2: pt(36, 68, in: rect))
        p.addLine(to: pt(35, 59, in: rect))
        p.addLine(to: pt(40, 56, in: rect))
        p.addQuadCurve(to: pt(32, 45, in: rect), control: pt(34, 53, in: rect))
        p.addCurve(to: pt(50, 20, in: rect), control1: pt(30, 35, in: rect), control2: pt(38, 24, in: rect))
        p.closeSubpath()
        return p
    }
}

struct QueenShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        // Five crown pearls
        let pearls: [(CGFloat, CGFloat)] = [
            (16, 26), (32, 18), (50, 14), (68, 18), (84, 26)
        ]
        for (cx, cy) in pearls {
            let r: CGFloat = 0.045
            p.addEllipse(in: CGRect(
                x: rect.minX + rect.width * (cx / 100.0 - r),
                y: rect.minY + rect.height * (cy / 100.0 - r),
                width: rect.width * r * 2,
                height: rect.height * r * 2
            ))
        }

        // Five-pointed coronet + flared body
        p.move(to: pt(18, 30, in: rect))
        p.addLine(to: pt(31, 49, in: rect))
        p.addLine(to: pt(33, 22, in: rect))
        p.addLine(to: pt(44, 46, in: rect))
        p.addLine(to: pt(50, 19, in: rect))
        p.addLine(to: pt(56, 46, in: rect))
        p.addLine(to: pt(67, 22, in: rect))
        p.addLine(to: pt(69, 49, in: rect))
        p.addLine(to: pt(82, 30, in: rect))
        p.addLine(to: pt(73, 66, in: rect))
        p.addLine(to: pt(76, 75, in: rect))
        p.addLine(to: pt(82, 81, in: rect))
        p.addLine(to: pt(82, 89, in: rect))
        p.addLine(to: pt(18, 89, in: rect))
        p.addLine(to: pt(18, 81, in: rect))
        p.addLine(to: pt(24, 75, in: rect))
        p.addLine(to: pt(27, 66, in: rect))
        p.closeSubpath()
        return p
    }
}

struct KingShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        // Cross at crown summit
        p.addRect(CGRect(
            x: rect.minX + rect.width * 0.46,
            y: rect.minY + rect.height * 0.08,
            width: rect.width * 0.08,
            height: rect.height * 0.21
        ))
        p.addRect(CGRect(
            x: rect.minX + rect.width * 0.39,
            y: rect.minY + rect.height * 0.13,
            width: rect.width * 0.22,
            height: rect.height * 0.065
        ))

        // Imperial crown arches & broad base
        p.move(to: pt(50, 28, in: rect))
        p.addCurve(to: pt(80, 46, in: rect), control1: pt(66, 28, in: rect), control2: pt(82, 34, in: rect))
        p.addCurve(to: pt(70, 68, in: rect), control1: pt(79, 57, in: rect), control2: pt(73, 63, in: rect))
        p.addLine(to: pt(74, 75, in: rect))
        p.addLine(to: pt(82, 81, in: rect))
        p.addLine(to: pt(82, 89, in: rect))
        p.addLine(to: pt(18, 89, in: rect))
        p.addLine(to: pt(18, 81, in: rect))
        p.addLine(to: pt(26, 75, in: rect))
        p.addLine(to: pt(30, 68, in: rect))
        p.addCurve(to: pt(20, 46, in: rect), control1: pt(27, 63, in: rect), control2: pt(21, 57, in: rect))
        p.addCurve(to: pt(50, 28, in: rect), control1: pt(18, 34, in: rect), control2: pt(34, 28, in: rect))
        p.closeSubpath()
        return p
    }
}

struct PieceDetailLines: Shape {
    let kind: PieceKind

    func path(in rect: CGRect) -> Path {
        var p = Path()
        // Shared base trim line
        p.move(to: pt(25, 81, in: rect))
        p.addLine(to: pt(75, 81, in: rect))

        switch kind {
        case .pawn:
            p.move(to: pt(38, 48, in: rect))
            p.addLine(to: pt(62, 48, in: rect))
        case .rook:
            p.move(to: pt(30, 39, in: rect))
            p.addLine(to: pt(70, 39, in: rect))
            p.move(to: pt(31, 74, in: rect))
            p.addLine(to: pt(69, 74, in: rect))
        case .knight:
            // Eye dot + nostril + mane curve
            p.addEllipse(in: CGRect(
                x: rect.minX + rect.width * 0.35,
                y: rect.minY + rect.height * 0.31,
                width: rect.width * 0.055,
                height: rect.height * 0.055
            ))
            p.move(to: pt(63, 28, in: rect))
            p.addCurve(to: pt(65, 67, in: rect), control1: pt(70, 40, in: rect), control2: pt(70, 55, in: rect))
        case .bishop:
            // Characteristic miter diagonal slit
            p.move(to: pt(45, 34, in: rect))
            p.addLine(to: pt(59, 44, in: rect))
            p.move(to: pt(39, 59, in: rect))
            p.addLine(to: pt(61, 59, in: rect))
        case .queen:
            p.move(to: pt(29, 65, in: rect))
            p.addLine(to: pt(71, 65, in: rect))
            p.move(to: pt(26, 74, in: rect))
            p.addLine(to: pt(74, 74, in: rect))
        case .king:
            p.move(to: pt(50, 31, in: rect))
            p.addLine(to: pt(50, 64, in: rect))
            p.move(to: pt(31, 66, in: rect))
            p.addLine(to: pt(69, 66, in: rect))
            p.move(to: pt(27, 74, in: rect))
            p.addLine(to: pt(73, 74, in: rect))
        }
        return p
    }
}

// MARK: - Rendered Piece View

struct PieceVectorView: View {
    let piece: Piece
    let theme: BoardTheme
    var style: PieceStyle = .classic
    var size: CGFloat

    var body: some View {
        let baseColor = piece.color == .white ? theme.whitePiece2D : theme.blackPiece2D
        let strokeColor: Color = {
            if style == .royal {
                return piece.color == .white ? VCPalette.goldDeep : VCPalette.goldLight
            }
            return piece.color == .white
                ? Color.black.opacity(0.75)
                : Color.white.opacity(0.60)
        }()
        let detailColor: Color = {
            if style == .royal {
                return piece.color == .white ? VCPalette.goldDeep.opacity(0.85) : VCPalette.goldLight.opacity(0.85)
            }
            return piece.color == .white
                ? Color.black.opacity(0.42)
                : Color.white.opacity(0.38)
        }()
        let lineWidth = max(1.0, size * (style == .minimal ? 0.022 : 0.032))

        ZStack {
            pieceShape(for: piece.kind)
                .fill(fillGradient(base: baseColor))
            pieceShape(for: piece.kind)
                .stroke(strokeColor, style: StrokeStyle(lineWidth: lineWidth, lineJoin: .round))
            if style != .minimal {
                PieceDetailLines(kind: piece.kind)
                    .stroke(detailColor, style: StrokeStyle(lineWidth: max(0.9, size * 0.024), lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .shadow(
            color: Color.black.opacity(style == .minimal ? 0.14 : 0.34),
            radius: style == .minimal ? 1 : max(1.5, size * 0.045),
            x: 0,
            y: style == .minimal ? 1 : max(1.2, size * 0.035)
        )
    }

    private func fillGradient(base: Color) -> LinearGradient {
        switch style {
        case .minimal:
            return LinearGradient(colors: [base, base], startPoint: .top, endPoint: .bottom)
        case .modern:
            return LinearGradient(
                colors: [base.opacity(1.0), base.opacity(0.82)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .royal:
            let sheen = piece.color == .white ? VCPalette.goldLight.opacity(0.28) : VCPalette.gold.opacity(0.20)
            return LinearGradient(
                colors: [base, base.opacity(0.92), sheen],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .classic:
            return LinearGradient(
                colors: [base, base.opacity(0.88)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private func pieceShape(for kind: PieceKind) -> AnyShape {
        switch kind {
        case .pawn: return AnyShape(PawnShape())
        case .rook: return AnyShape(RookShape())
        case .knight: return AnyShape(KnightShape())
        case .bishop: return AnyShape(BishopShape())
        case .queen: return AnyShape(QueenShape())
        case .king: return AnyShape(KingShape())
        }
    }
}
