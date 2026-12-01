//
//  BoardTheme.swift
//  Van Chess
//
//  Defines all 10 visual board themes (shared between 2D rendering, UI accents,
//  and the 3D SceneKit renderer).
//

import SwiftUI

struct BoardTheme: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let lightSquare: Color
    let darkSquare: Color
    let whitePiece2D: Color
    let blackPiece2D: Color
    let highlight: Color
    let accent: Color
    let background: [Color]

    static func == (lhs: BoardTheme, rhs: BoardTheme) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    // MARK: - Built-in Themes

    static let classicWood = BoardTheme(
        id: "classic_wood",
        name: "Classic Wooden Chess",
        subtitle: "Warm maple and walnut heirloom Staunton craftsmanship",
        lightSquare: Color(red: 0.90, green: 0.80, blue: 0.64),
        darkSquare: Color(red: 0.52, green: 0.33, blue: 0.19),
        whitePiece2D: Color(red: 0.98, green: 0.94, blue: 0.85),
        blackPiece2D: Color(red: 0.19, green: 0.12, blue: 0.08),
        highlight: Color(red: 0.89, green: 0.72, blue: 0.25),
        accent: Color(red: 0.82, green: 0.62, blue: 0.28),
        background: [
            Color(red: 0.16, green: 0.11, blue: 0.08),
            Color(red: 0.09, green: 0.06, blue: 0.04)
        ]
    )

    static let royalMarble = BoardTheme(
        id: "royal_marble",
        name: "Royal White Marble",
        subtitle: "Polished Carrara white and Nero Marquina stone gallery",
        lightSquare: Color(red: 0.94, green: 0.93, blue: 0.91),
        darkSquare: Color(red: 0.25, green: 0.27, blue: 0.30),
        whitePiece2D: Color(red: 0.99, green: 0.98, blue: 0.96),
        blackPiece2D: Color(red: 0.12, green: 0.13, blue: 0.16),
        highlight: Color(red: 0.85, green: 0.71, blue: 0.36),
        accent: Color(red: 0.83, green: 0.69, blue: 0.38),
        background: [
            Color(red: 0.15, green: 0.16, blue: 0.19),
            Color(red: 0.08, green: 0.09, blue: 0.11)
        ]
    )

    static let goldBlack = BoardTheme(
        id: "gold_black",
        name: "Luxury Gold and Black",
        subtitle: "Brushed 24k gold pieces over jet-black obsidian lacquer",
        lightSquare: Color(red: 0.36, green: 0.31, blue: 0.22),
        darkSquare: Color(red: 0.10, green: 0.10, blue: 0.11),
        whitePiece2D: Color(red: 0.94, green: 0.78, blue: 0.36),
        blackPiece2D: Color(red: 0.16, green: 0.16, blue: 0.18),
        highlight: Color(red: 0.98, green: 0.81, blue: 0.32),
        accent: Color(red: 0.93, green: 0.74, blue: 0.29),
        background: [
            Color(red: 0.10, green: 0.09, blue: 0.07),
            Color(red: 0.03, green: 0.03, blue: 0.04)
        ]
    )

    static let midnightObsidian = BoardTheme(
        id: "midnight_obsidian",
        name: "Midnight Obsidian",
        subtitle: "Volcanic black glass bathed in cool lunar twilight",
        lightSquare: Color(red: 0.32, green: 0.37, blue: 0.46),
        darkSquare: Color(red: 0.11, green: 0.13, blue: 0.19),
        whitePiece2D: Color(red: 0.86, green: 0.91, blue: 0.98),
        blackPiece2D: Color(red: 0.11, green: 0.14, blue: 0.22),
        highlight: Color(red: 0.36, green: 0.66, blue: 0.98),
        accent: Color(red: 0.44, green: 0.72, blue: 1.00),
        background: [
            Color(red: 0.06, green: 0.08, blue: 0.15),
            Color(red: 0.02, green: 0.03, blue: 0.07)
        ]
    )

    static let crystalGlass = BoardTheme(
        id: "crystal_glass",
        name: "Crystal Glass",
        subtitle: "Luminous frosted crystal and smoked sapphire glass",
        lightSquare: Color(red: 0.78, green: 0.88, blue: 0.95),
        darkSquare: Color(red: 0.24, green: 0.38, blue: 0.50),
        whitePiece2D: Color(red: 0.94, green: 0.98, blue: 1.00),
        blackPiece2D: Color(red: 0.16, green: 0.28, blue: 0.40),
        highlight: Color(red: 0.34, green: 0.84, blue: 0.96),
        accent: Color(red: 0.42, green: 0.86, blue: 0.98),
        background: [
            Color(red: 0.08, green: 0.14, blue: 0.21),
            Color(red: 0.03, green: 0.06, blue: 0.11)
        ]
    )

    static let medievalStone = BoardTheme(
        id: "medieval_stone",
        name: "Medieval Stone",
        subtitle: "Hand-carved castle limestone and weathered fortress slate",
        lightSquare: Color(red: 0.77, green: 0.73, blue: 0.66),
        darkSquare: Color(red: 0.38, green: 0.37, blue: 0.35),
        whitePiece2D: Color(red: 0.92, green: 0.88, blue: 0.80),
        blackPiece2D: Color(red: 0.20, green: 0.19, blue: 0.18),
        highlight: Color(red: 0.86, green: 0.58, blue: 0.26),
        accent: Color(red: 0.84, green: 0.56, blue: 0.26),
        background: [
            Color(red: 0.15, green: 0.13, blue: 0.11),
            Color(red: 0.07, green: 0.06, blue: 0.06)
        ]
    )

    static let modernMinimalist = BoardTheme(
        id: "modern_minimalist",
        name: "Modern Minimalist",
        subtitle: "Matte architectural alabaster and graphite studio design",
        lightSquare: Color(red: 0.93, green: 0.93, blue: 0.92),
        darkSquare: Color(red: 0.32, green: 0.33, blue: 0.35),
        whitePiece2D: Color(red: 0.98, green: 0.98, blue: 0.97),
        blackPiece2D: Color(red: 0.14, green: 0.15, blue: 0.17),
        highlight: Color(red: 0.27, green: 0.62, blue: 0.95),
        accent: Color(red: 0.31, green: 0.65, blue: 0.96),
        background: [
            Color(red: 0.14, green: 0.15, blue: 0.17),
            Color(red: 0.08, green: 0.09, blue: 0.10)
        ]
    )

    static let emeraldRoyal = BoardTheme(
        id: "emerald_royal",
        name: "Emerald Royal",
        subtitle: "Imperial green marble inlaid with burnished brass",
        lightSquare: Color(red: 0.91, green: 0.90, blue: 0.84),
        darkSquare: Color(red: 0.11, green: 0.38, blue: 0.26),
        whitePiece2D: Color(red: 0.98, green: 0.95, blue: 0.86),
        blackPiece2D: Color(red: 0.09, green: 0.21, blue: 0.15),
        highlight: Color(red: 0.91, green: 0.75, blue: 0.30),
        accent: Color(red: 0.24, green: 0.74, blue: 0.50),
        background: [
            Color(red: 0.06, green: 0.16, blue: 0.12),
            Color(red: 0.03, green: 0.08, blue: 0.06)
        ]
    )

    static let silverMetallic = BoardTheme(
        id: "silver_metallic",
        name: "Silver Metallic",
        subtitle: "Machined brushed platinum and blackened titanium steel",
        lightSquare: Color(red: 0.78, green: 0.80, blue: 0.84),
        darkSquare: Color(red: 0.24, green: 0.27, blue: 0.31),
        whitePiece2D: Color(red: 0.92, green: 0.94, blue: 0.97),
        blackPiece2D: Color(red: 0.17, green: 0.19, blue: 0.23),
        highlight: Color(red: 0.56, green: 0.78, blue: 0.98),
        accent: Color(red: 0.68, green: 0.81, blue: 0.95),
        background: [
            Color(red: 0.13, green: 0.15, blue: 0.18),
            Color(red: 0.06, green: 0.07, blue: 0.09)
        ]
    )

    static let tournament = BoardTheme(
        id: "tournament",
        name: "Traditional Tournament",
        subtitle: "Classic championship green and buff club board",
        lightSquare: Color(red: 0.93, green: 0.93, blue: 0.82),
        darkSquare: Color(red: 0.46, green: 0.59, blue: 0.34),
        whitePiece2D: Color(red: 0.99, green: 0.97, blue: 0.90),
        blackPiece2D: Color(red: 0.15, green: 0.15, blue: 0.15),
        highlight: Color(red: 0.96, green: 0.84, blue: 0.32),
        accent: Color(red: 0.46, green: 0.68, blue: 0.36),
        background: [
            Color(red: 0.11, green: 0.16, blue: 0.12),
            Color(red: 0.06, green: 0.09, blue: 0.07)
        ]
    )

    static let all: [BoardTheme] = [
        classicWood,
        royalMarble,
        goldBlack,
        midnightObsidian,
        crystalGlass,
        medievalStone,
        modernMinimalist,
        emeraldRoyal,
        silverMetallic,
        tournament
    ]

    static func theme(id: String) -> BoardTheme {
        all.first(where: { $0.id == id }) ?? classicWood
    }
}
