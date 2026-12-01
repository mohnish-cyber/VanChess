//
//  Theme3D.swift
//  Van Chess
//
//  3D PBR material descriptors, lighting rigs, environment maps, and HDR/bloom
//  atmosphere profiles for all 10 chess board themes.
//

import UIKit
import simd

struct RGBA {
    let r: CGFloat
    let g: CGFloat
    let b: CGFloat
    let a: CGFloat

    init(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    var uiColor: UIColor {
        UIColor(red: r, green: g, blue: b, alpha: a)
    }
}

struct MaterialSpec {
    let diffuseColor: RGBA
    let diffuseTexture: String?
    let normalTexture: String?
    let normalIntensity: CGFloat
    let roughnessValue: CGFloat
    let roughnessTexture: String?
    let metalnessValue: CGFloat
    let clearCoat: CGFloat
    let clearCoatRoughness: CGFloat
    let emissionColor: RGBA?
    let transparency: CGFloat
    let isGlass: Bool
    let uvScale: Float
    let tintWithDiffuseColor: Bool

    init(
        diffuseColor: RGBA,
        diffuseTexture: String? = nil,
        normalTexture: String? = nil,
        normalIntensity: CGFloat = 0.65,
        roughnessValue: CGFloat = 0.45,
        roughnessTexture: String? = nil,
        metalnessValue: CGFloat = 0.0,
        clearCoat: CGFloat = 0.0,
        clearCoatRoughness: CGFloat = 0.12,
        emissionColor: RGBA? = nil,
        transparency: CGFloat = 1.0,
        isGlass: Bool = false,
        uvScale: Float = 1.0,
        tintWithDiffuseColor: Bool = false
    ) {
        self.diffuseColor = diffuseColor
        self.diffuseTexture = diffuseTexture
        self.normalTexture = normalTexture
        self.normalIntensity = normalIntensity
        self.roughnessValue = roughnessValue
        self.roughnessTexture = roughnessTexture
        self.metalnessValue = metalnessValue
        self.clearCoat = clearCoat
        self.clearCoatRoughness = clearCoatRoughness
        self.emissionColor = emissionColor
        self.transparency = transparency
        self.isGlass = isGlass
        self.uvScale = uvScale
        self.tintWithDiffuseColor = tintWithDiffuseColor
    }
}

struct LightingRig3D {
    let ambientColor: RGBA
    let ambientIntensity: CGFloat

    let keyColor: RGBA
    let keyIntensity: CGFloat
    let keyPosition: SIMD3<Float>
    let keyShadowOpacity: CGFloat

    let fillColor: RGBA
    let fillIntensity: CGFloat
    let fillPosition: SIMD3<Float>

    let rimColor: RGBA
    let rimIntensity: CGFloat
    let rimPosition: SIMD3<Float>
}

struct Atmosphere3D {
    let bloomIntensity: CGFloat
    let bloomThreshold: CGFloat
    let bloomBlurRadius: CGFloat
    let exposureOffset: CGFloat
    let contrast: CGFloat
    let saturation: CGFloat
    let floorReflectivity: CGFloat
}

struct Theme3D {
    let id: String
    let lightSquare: MaterialSpec
    let darkSquare: MaterialSpec
    let frame: MaterialSpec
    let frameAccent: MaterialSpec
    let coordinateTextColor: RGBA
    let whitePiece: MaterialSpec
    let blackPiece: MaterialSpec
    let table: MaterialSpec
    let backgroundColor: RGBA
    let environmentMap: String
    let environmentIntensity: CGFloat
    let lighting: LightingRig3D
    let atmosphere: Atmosphere3D

    let selectedColor: RGBA
    let legalDotColor: RGBA
    let captureRingColor: RGBA
    let lastMoveColor: RGBA
    let checkColor: RGBA
    let hintColor: RGBA

    // MARK: - Lookup

    static func theme(for id: String) -> Theme3D {
        switch id {
        case "classic_wood": return classicWood
        case "royal_marble": return royalMarble
        case "gold_black": return goldBlack
        case "midnight_obsidian": return midnightObsidian
        case "crystal_glass": return crystalGlass
        case "medieval_stone": return medievalStone
        case "modern_minimalist": return modernMinimalist
        case "emerald_royal": return emeraldRoyal
        case "silver_metallic": return silverMetallic
        case "tournament": return tournament
        default: return classicWood
        }
    }

    // MARK: - 1. Classic Wooden Chess

    static let classicWood = Theme3D(
        id: "classic_wood",
        lightSquare: MaterialSpec(
            diffuseColor: RGBA(0.92, 0.82, 0.66),
            diffuseTexture: "wood_light",
            normalTexture: "wood_normal",
            normalIntensity: 0.45,
            roughnessValue: 0.36,
            roughnessTexture: "wood_rough",
            clearCoat: 0.35,
            clearCoatRoughness: 0.16,
            uvScale: 0.55
        ),
        darkSquare: MaterialSpec(
            diffuseColor: RGBA(0.52, 0.33, 0.19),
            diffuseTexture: "wood_dark",
            normalTexture: "wood_normal",
            normalIntensity: 0.50,
            roughnessValue: 0.34,
            roughnessTexture: "wood_rough",
            clearCoat: 0.40,
            clearCoatRoughness: 0.15,
            uvScale: 0.55
        ),
        frame: MaterialSpec(
            diffuseColor: RGBA(0.32, 0.19, 0.11),
            diffuseTexture: "walnut_frame",
            normalTexture: "wood_normal",
            normalIntensity: 0.55,
            roughnessValue: 0.30,
            roughnessTexture: "wood_rough",
            clearCoat: 0.55,
            clearCoatRoughness: 0.12,
            uvScale: 1.5
        ),
        frameAccent: MaterialSpec(
            diffuseColor: RGBA(0.84, 0.67, 0.32),
            diffuseTexture: "gold_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.25,
            roughnessValue: 0.24,
            metalnessValue: 0.88
        ),
        coordinateTextColor: RGBA(0.90, 0.78, 0.56, 0.90),
        whitePiece: MaterialSpec(
            diffuseColor: RGBA(0.96, 0.89, 0.74),
            diffuseTexture: "wood_light",
            normalTexture: "wood_normal",
            normalIntensity: 0.25,
            roughnessValue: 0.26,
            roughnessTexture: "wood_rough",
            clearCoat: 0.48,
            clearCoatRoughness: 0.12
        ),
        blackPiece: MaterialSpec(
            diffuseColor: RGBA(0.20, 0.12, 0.08),
            diffuseTexture: "wood_dark",
            normalTexture: "wood_normal",
            normalIntensity: 0.25,
            roughnessValue: 0.24,
            roughnessTexture: "wood_rough",
            clearCoat: 0.52,
            clearCoatRoughness: 0.12
        ),
        table: MaterialSpec(
            diffuseColor: RGBA(0.18, 0.12, 0.08),
            diffuseTexture: "walnut_frame",
            normalTexture: "wood_normal",
            normalIntensity: 0.35,
            roughnessValue: 0.58,
            roughnessTexture: "wood_rough",
            uvScale: 4.0
        ),
        backgroundColor: RGBA(0.10, 0.07, 0.05),
        environmentMap: "env_studio",
        environmentIntensity: 0.85,
        lighting: LightingRig3D(
            ambientColor: RGBA(1.00, 0.94, 0.86),
            ambientIntensity: 260,
            keyColor: RGBA(1.00, 0.96, 0.88),
            keyIntensity: 1150,
            keyPosition: SIMD3<Float>(6.5, 11.5, 7.5),
            keyShadowOpacity: 0.52,
            fillColor: RGBA(0.84, 0.90, 1.00),
            fillIntensity: 380,
            fillPosition: SIMD3<Float>(-8.0, 7.0, 4.0),
            rimColor: RGBA(1.00, 0.90, 0.76),
            rimIntensity: 480,
            rimPosition: SIMD3<Float>(-3.5, 8.0, -9.0)
        ),
        atmosphere: Atmosphere3D(
            bloomIntensity: 0.18,
            bloomThreshold: 0.92,
            bloomBlurRadius: 6.0,
            exposureOffset: 0.05,
            contrast: 0.06,
            saturation: 1.04,
            floorReflectivity: 0.10
        ),
        selectedColor: RGBA(0.98, 0.78, 0.24),
        legalDotColor: RGBA(0.24, 0.76, 0.48),
        captureRingColor: RGBA(0.94, 0.30, 0.24),
        lastMoveColor: RGBA(0.94, 0.74, 0.22, 0.44),
        checkColor: RGBA(0.96, 0.16, 0.16),
        hintColor: RGBA(0.22, 0.74, 0.98)
    )

    // MARK: - 2. Royal White Marble

    static let royalMarble = Theme3D(
        id: "royal_marble",
        lightSquare: MaterialSpec(
            diffuseColor: RGBA(0.96, 0.95, 0.93),
            diffuseTexture: "marble_white",
            normalTexture: "marble_normal",
            normalIntensity: 0.30,
            roughnessValue: 0.16,
            roughnessTexture: "marble_rough",
            clearCoat: 0.78,
            clearCoatRoughness: 0.06,
            uvScale: 0.50
        ),
        darkSquare: MaterialSpec(
            diffuseColor: RGBA(0.22, 0.24, 0.28),
            diffuseTexture: "marble_black",
            normalTexture: "marble_normal",
            normalIntensity: 0.32,
            roughnessValue: 0.15,
            roughnessTexture: "marble_rough",
            clearCoat: 0.82,
            clearCoatRoughness: 0.05,
            uvScale: 0.50
        ),
        frame: MaterialSpec(
            diffuseColor: RGBA(0.88, 0.87, 0.85),
            diffuseTexture: "marble_white",
            normalTexture: "marble_normal",
            normalIntensity: 0.30,
            roughnessValue: 0.18,
            roughnessTexture: "marble_rough",
            clearCoat: 0.70,
            clearCoatRoughness: 0.07,
            uvScale: 1.8
        ),
        frameAccent: MaterialSpec(
            diffuseColor: RGBA(0.88, 0.74, 0.42),
            diffuseTexture: "gold_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.20,
            roughnessValue: 0.20,
            metalnessValue: 0.92
        ),
        coordinateTextColor: RGBA(0.24, 0.25, 0.30, 0.90),
        whitePiece: MaterialSpec(
            diffuseColor: RGBA(0.98, 0.97, 0.95),
            diffuseTexture: "marble_white",
            normalTexture: "marble_normal",
            normalIntensity: 0.20,
            roughnessValue: 0.14,
            roughnessTexture: "marble_rough",
            clearCoat: 0.85,
            clearCoatRoughness: 0.05
        ),
        blackPiece: MaterialSpec(
            diffuseColor: RGBA(0.13, 0.14, 0.17),
            diffuseTexture: "marble_black",
            normalTexture: "marble_normal",
            normalIntensity: 0.22,
            roughnessValue: 0.13,
            roughnessTexture: "marble_rough",
            clearCoat: 0.88,
            clearCoatRoughness: 0.04
        ),
        table: MaterialSpec(
            diffuseColor: RGBA(0.17, 0.18, 0.21),
            diffuseTexture: "marble_black",
            normalTexture: "marble_normal",
            normalIntensity: 0.25,
            roughnessValue: 0.28,
            roughnessTexture: "marble_rough",
            uvScale: 3.5
        ),
        backgroundColor: RGBA(0.10, 0.11, 0.14),
        environmentMap: "env_studio",
        environmentIntensity: 1.05,
        lighting: LightingRig3D(
            ambientColor: RGBA(0.96, 0.97, 1.00),
            ambientIntensity: 280,
            keyColor: RGBA(1.00, 0.99, 0.97),
            keyIntensity: 1200,
            keyPosition: SIMD3<Float>(6.0, 12.0, 7.0),
            keyShadowOpacity: 0.46,
            fillColor: RGBA(0.86, 0.91, 1.00),
            fillIntensity: 420,
            fillPosition: SIMD3<Float>(-8.0, 8.0, 3.0),
            rimColor: RGBA(1.00, 0.95, 0.86),
            rimIntensity: 520,
            rimPosition: SIMD3<Float>(-3.0, 8.5, -9.5)
        ),
        atmosphere: Atmosphere3D(
            bloomIntensity: 0.22,
            bloomThreshold: 0.88,
            bloomBlurRadius: 7.0,
            exposureOffset: 0.04,
            contrast: 0.05,
            saturation: 1.02,
            floorReflectivity: 0.18
        ),
        selectedColor: RGBA(0.90, 0.72, 0.26),
        legalDotColor: RGBA(0.22, 0.74, 0.56),
        captureRingColor: RGBA(0.92, 0.26, 0.24),
        lastMoveColor: RGBA(0.88, 0.72, 0.30, 0.42),
        checkColor: RGBA(0.96, 0.16, 0.18),
        hintColor: RGBA(0.24, 0.70, 0.98)
    )

    // MARK: - 3. Luxury Gold and Black

    static let goldBlack = Theme3D(
        id: "gold_black",
        lightSquare: MaterialSpec(
            diffuseColor: RGBA(0.38, 0.33, 0.23),
            diffuseTexture: "gold_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.30,
            roughnessValue: 0.30,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.65,
            clearCoat: 0.45,
            clearCoatRoughness: 0.10,
            uvScale: 0.65
        ),
        darkSquare: MaterialSpec(
            diffuseColor: RGBA(0.08, 0.08, 0.09),
            diffuseTexture: "obsidian",
            normalTexture: "marble_normal",
            normalIntensity: 0.18,
            roughnessValue: 0.14,
            roughnessTexture: "marble_rough",
            metalnessValue: 0.18,
            clearCoat: 0.90,
            clearCoatRoughness: 0.04,
            uvScale: 0.55
        ),
        frame: MaterialSpec(
            diffuseColor: RGBA(0.09, 0.09, 0.10),
            diffuseTexture: "obsidian",
            normalTexture: "marble_normal",
            normalIntensity: 0.20,
            roughnessValue: 0.16,
            clearCoat: 0.85,
            clearCoatRoughness: 0.05,
            uvScale: 1.6
        ),
        frameAccent: MaterialSpec(
            diffuseColor: RGBA(0.96, 0.78, 0.32),
            diffuseTexture: "gold_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.25,
            roughnessValue: 0.16,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.96
        ),
        coordinateTextColor: RGBA(0.96, 0.80, 0.38, 0.92),
        whitePiece: MaterialSpec(
            diffuseColor: RGBA(0.96, 0.79, 0.34),
            diffuseTexture: "gold_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.25,
            roughnessValue: 0.18,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.95,
            clearCoat: 0.40,
            clearCoatRoughness: 0.08
        ),
        blackPiece: MaterialSpec(
            diffuseColor: RGBA(0.14, 0.14, 0.16),
            diffuseTexture: "obsidian",
            normalTexture: "metal_normal",
            normalIntensity: 0.22,
            roughnessValue: 0.20,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.72,
            clearCoat: 0.65,
            clearCoatRoughness: 0.08
        ),
        table: MaterialSpec(
            diffuseColor: RGBA(0.06, 0.06, 0.07),
            diffuseTexture: "obsidian",
            normalTexture: "marble_normal",
            normalIntensity: 0.20,
            roughnessValue: 0.22,
            uvScale: 3.5
        ),
        backgroundColor: RGBA(0.04, 0.04, 0.045),
        environmentMap: "env_dark",
        environmentIntensity: 1.25,
        lighting: LightingRig3D(
            ambientColor: RGBA(0.98, 0.92, 0.80),
            ambientIntensity: 200,
            keyColor: RGBA(1.00, 0.94, 0.80),
            keyIntensity: 1350,
            keyPosition: SIMD3<Float>(6.5, 11.5, 7.0),
            keyShadowOpacity: 0.60,
            fillColor: RGBA(0.88, 0.82, 0.72),
            fillIntensity: 380,
            fillPosition: SIMD3<Float>(-8.0, 6.5, 4.0),
            rimColor: RGBA(1.00, 0.86, 0.56),
            rimIntensity: 780,
            rimPosition: SIMD3<Float>(-2.5, 7.5, -9.0)
        ),
        atmosphere: Atmosphere3D(
            bloomIntensity: 0.30,
            bloomThreshold: 0.82,
            bloomBlurRadius: 8.0,
            exposureOffset: 0.12,
            contrast: 0.08,
            saturation: 1.08,
            floorReflectivity: 0.20
        ),
        selectedColor: RGBA(1.00, 0.84, 0.30),
        legalDotColor: RGBA(0.96, 0.78, 0.28),
        captureRingColor: RGBA(0.98, 0.28, 0.24),
        lastMoveColor: RGBA(0.96, 0.78, 0.28, 0.44),
        checkColor: RGBA(1.00, 0.18, 0.18),
        hintColor: RGBA(0.36, 0.84, 1.00)
    )

    // MARK: - 4. Midnight Obsidian

    static let midnightObsidian = Theme3D(
        id: "midnight_obsidian",
        lightSquare: MaterialSpec(
            diffuseColor: RGBA(0.38, 0.46, 0.58),
            diffuseTexture: "marble_white",
            normalTexture: "stone_normal",
            normalIntensity: 0.30,
            roughnessValue: 0.22,
            roughnessTexture: "stone_rough",
            metalnessValue: 0.26,
            clearCoat: 0.65,
            clearCoatRoughness: 0.09,
            uvScale: 0.60,
            tintWithDiffuseColor: true
        ),
        darkSquare: MaterialSpec(
            diffuseColor: RGBA(0.08, 0.10, 0.15),
            diffuseTexture: "obsidian",
            normalTexture: "stone_normal",
            normalIntensity: 0.25,
            roughnessValue: 0.14,
            roughnessTexture: "stone_rough",
            metalnessValue: 0.22,
            clearCoat: 0.88,
            clearCoatRoughness: 0.05,
            uvScale: 0.60
        ),
        frame: MaterialSpec(
            diffuseColor: RGBA(0.07, 0.09, 0.14),
            diffuseTexture: "obsidian",
            normalTexture: "stone_normal",
            normalIntensity: 0.28,
            roughnessValue: 0.18,
            clearCoat: 0.80,
            clearCoatRoughness: 0.06,
            uvScale: 1.5
        ),
        frameAccent: MaterialSpec(
            diffuseColor: RGBA(0.56, 0.74, 0.98),
            diffuseTexture: "silver_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.20,
            roughnessValue: 0.18,
            metalnessValue: 0.88,
            emissionColor: RGBA(0.06, 0.14, 0.28),
            tintWithDiffuseColor: true
        ),
        coordinateTextColor: RGBA(0.68, 0.82, 0.98, 0.90),
        whitePiece: MaterialSpec(
            diffuseColor: RGBA(0.88, 0.93, 1.00),
            diffuseTexture: "silver_brushed",
            normalTexture: "marble_normal",
            normalIntensity: 0.18,
            roughnessValue: 0.18,
            roughnessTexture: "marble_rough",
            metalnessValue: 0.45,
            clearCoat: 0.72,
            clearCoatRoughness: 0.06,
            tintWithDiffuseColor: true
        ),
        blackPiece: MaterialSpec(
            diffuseColor: RGBA(0.11, 0.14, 0.22),
            diffuseTexture: "obsidian",
            normalTexture: "stone_normal",
            normalIntensity: 0.22,
            roughnessValue: 0.16,
            roughnessTexture: "stone_rough",
            metalnessValue: 0.35,
            clearCoat: 0.85,
            clearCoatRoughness: 0.05
        ),
        table: MaterialSpec(
            diffuseColor: RGBA(0.04, 0.06, 0.11),
            diffuseTexture: "obsidian",
            normalTexture: "stone_normal",
            normalIntensity: 0.25,
            roughnessValue: 0.24,
            uvScale: 3.5
        ),
        backgroundColor: RGBA(0.025, 0.035, 0.075),
        environmentMap: "env_dark",
        environmentIntensity: 1.15,
        lighting: LightingRig3D(
            ambientColor: RGBA(0.76, 0.86, 1.00),
            ambientIntensity: 220,
            keyColor: RGBA(0.88, 0.94, 1.00),
            keyIntensity: 1220,
            keyPosition: SIMD3<Float>(6.0, 11.5, 7.5),
            keyShadowOpacity: 0.62,
            fillColor: RGBA(0.46, 0.64, 0.98),
            fillIntensity: 420,
            fillPosition: SIMD3<Float>(-8.5, 6.5, 3.5),
            rimColor: RGBA(0.56, 0.78, 1.00),
            rimIntensity: 820,
            rimPosition: SIMD3<Float>(-3.0, 8.0, -9.0)
        ),
        atmosphere: Atmosphere3D(
            bloomIntensity: 0.32,
            bloomThreshold: 0.80,
            bloomBlurRadius: 8.5,
            exposureOffset: 0.14,
            contrast: 0.09,
            saturation: 1.10,
            floorReflectivity: 0.22
        ),
        selectedColor: RGBA(0.42, 0.78, 1.00),
        legalDotColor: RGBA(0.32, 0.82, 0.96),
        captureRingColor: RGBA(1.00, 0.30, 0.38),
        lastMoveColor: RGBA(0.36, 0.66, 0.98, 0.44),
        checkColor: RGBA(1.00, 0.16, 0.26),
        hintColor: RGBA(0.50, 0.94, 0.74)
    )

    // MARK: - 5. Crystal Glass

    static let crystalGlass = Theme3D(
        id: "crystal_glass",
        lightSquare: MaterialSpec(
            diffuseColor: RGBA(0.82, 0.91, 0.98),
            diffuseTexture: "glass_noise",
            normalTexture: "marble_normal",
            normalIntensity: 0.08,
            roughnessValue: 0.12,
            metalnessValue: 0.04,
            clearCoat: 0.95,
            clearCoatRoughness: 0.03,
            transparency: 0.82,
            isGlass: true,
            uvScale: 0.8,
            tintWithDiffuseColor: true
        ),
        darkSquare: MaterialSpec(
            diffuseColor: RGBA(0.18, 0.31, 0.44),
            diffuseTexture: "glass_noise",
            normalTexture: "marble_normal",
            normalIntensity: 0.08,
            roughnessValue: 0.10,
            metalnessValue: 0.08,
            clearCoat: 0.95,
            clearCoatRoughness: 0.03,
            transparency: 0.88,
            isGlass: true,
            uvScale: 0.8,
            tintWithDiffuseColor: true
        ),
        frame: MaterialSpec(
            diffuseColor: RGBA(0.24, 0.32, 0.40),
            diffuseTexture: "silver_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.22,
            roughnessValue: 0.20,
            metalnessValue: 0.82,
            clearCoat: 0.60,
            clearCoatRoughness: 0.06,
            uvScale: 1.6,
            tintWithDiffuseColor: true
        ),
        frameAccent: MaterialSpec(
            diffuseColor: RGBA(0.76, 0.92, 1.00),
            roughnessValue: 0.08,
            metalnessValue: 0.35,
            clearCoat: 1.0,
            clearCoatRoughness: 0.02,
            emissionColor: RGBA(0.12, 0.28, 0.42)
        ),
        coordinateTextColor: RGBA(0.84, 0.94, 1.00, 0.92),
        whitePiece: MaterialSpec(
            diffuseColor: RGBA(0.92, 0.97, 1.00),
            diffuseTexture: "glass_noise",
            normalTexture: "marble_normal",
            normalIntensity: 0.06,
            roughnessValue: 0.12,
            metalnessValue: 0.05,
            clearCoat: 1.0,
            clearCoatRoughness: 0.03,
            emissionColor: RGBA(0.10, 0.15, 0.20),
            transparency: 0.64,
            isGlass: true,
            tintWithDiffuseColor: true
        ),
        blackPiece: MaterialSpec(
            diffuseColor: RGBA(0.14, 0.28, 0.44),
            diffuseTexture: "glass_noise",
            normalTexture: "marble_normal",
            normalIntensity: 0.06,
            roughnessValue: 0.08,
            metalnessValue: 0.12,
            clearCoat: 1.0,
            clearCoatRoughness: 0.02,
            emissionColor: RGBA(0.02, 0.06, 0.12),
            transparency: 0.78,
            isGlass: true,
            tintWithDiffuseColor: true
        ),
        table: MaterialSpec(
            diffuseColor: RGBA(0.07, 0.12, 0.18),
            diffuseTexture: "obsidian",
            normalTexture: "marble_normal",
            normalIntensity: 0.15,
            roughnessValue: 0.18,
            uvScale: 3.0
        ),
        backgroundColor: RGBA(0.04, 0.08, 0.13),
        environmentMap: "env_studio",
        environmentIntensity: 1.35,
        lighting: LightingRig3D(
            ambientColor: RGBA(0.86, 0.94, 1.00),
            ambientIntensity: 260,
            keyColor: RGBA(0.96, 0.99, 1.00),
            keyIntensity: 1250,
            keyPosition: SIMD3<Float>(6.0, 12.0, 7.0),
            keyShadowOpacity: 0.34,
            fillColor: RGBA(0.68, 0.88, 1.00),
            fillIntensity: 480,
            fillPosition: SIMD3<Float>(-8.0, 7.5, 4.0),
            rimColor: RGBA(0.80, 0.95, 1.00),
            rimIntensity: 860,
            rimPosition: SIMD3<Float>(-3.0, 8.0, -9.0)
        ),
        atmosphere: Atmosphere3D(
            bloomIntensity: 0.34,
            bloomThreshold: 0.78,
            bloomBlurRadius: 8.0,
            exposureOffset: 0.08,
            contrast: 0.06,
            saturation: 1.08,
            floorReflectivity: 0.24
        ),
        selectedColor: RGBA(0.38, 0.90, 1.00),
        legalDotColor: RGBA(0.32, 0.92, 0.82),
        captureRingColor: RGBA(1.00, 0.34, 0.36),
        lastMoveColor: RGBA(0.34, 0.84, 0.98, 0.44),
        checkColor: RGBA(1.00, 0.20, 0.28),
        hintColor: RGBA(0.98, 0.86, 0.34)
    )

    // MARK: - 6. Medieval Stone

    static let medievalStone = Theme3D(
        id: "medieval_stone",
        lightSquare: MaterialSpec(
            diffuseColor: RGBA(0.79, 0.74, 0.66),
            diffuseTexture: "stone_light",
            normalTexture: "stone_normal",
            normalIntensity: 0.80,
            roughnessValue: 0.78,
            roughnessTexture: "stone_rough",
            clearCoat: 0.0,
            uvScale: 0.65
        ),
        darkSquare: MaterialSpec(
            diffuseColor: RGBA(0.36, 0.35, 0.33),
            diffuseTexture: "stone_dark",
            normalTexture: "stone_normal",
            normalIntensity: 0.85,
            roughnessValue: 0.82,
            roughnessTexture: "stone_rough",
            clearCoat: 0.0,
            uvScale: 0.65
        ),
        frame: MaterialSpec(
            diffuseColor: RGBA(0.29, 0.27, 0.25),
            diffuseTexture: "stone_dark",
            normalTexture: "stone_normal",
            normalIntensity: 0.90,
            roughnessValue: 0.84,
            roughnessTexture: "stone_rough",
            uvScale: 1.8
        ),
        frameAccent: MaterialSpec(
            diffuseColor: RGBA(0.45, 0.37, 0.28),
            diffuseTexture: "silver_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.50,
            roughnessValue: 0.56,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.75,
            tintWithDiffuseColor: true
        ),
        coordinateTextColor: RGBA(0.86, 0.78, 0.66, 0.90),
        whitePiece: MaterialSpec(
            diffuseColor: RGBA(0.90, 0.85, 0.76),
            diffuseTexture: "stone_light",
            normalTexture: "stone_normal",
            normalIntensity: 0.55,
            roughnessValue: 0.68,
            roughnessTexture: "stone_rough"
        ),
        blackPiece: MaterialSpec(
            diffuseColor: RGBA(0.22, 0.21, 0.20),
            diffuseTexture: "stone_dark",
            normalTexture: "stone_normal",
            normalIntensity: 0.60,
            roughnessValue: 0.64,
            roughnessTexture: "stone_rough",
            metalnessValue: 0.14
        ),
        table: MaterialSpec(
            diffuseColor: RGBA(0.17, 0.14, 0.12),
            diffuseTexture: "stone_dark",
            normalTexture: "stone_normal",
            normalIntensity: 0.65,
            roughnessValue: 0.85,
            uvScale: 4.0
        ),
        backgroundColor: RGBA(0.08, 0.07, 0.06),
        environmentMap: "env_dark",
        environmentIntensity: 0.75,
        lighting: LightingRig3D(
            ambientColor: RGBA(0.96, 0.86, 0.74),
            ambientIntensity: 240,
            keyColor: RGBA(1.00, 0.86, 0.66),
            keyIntensity: 1280,
            keyPosition: SIMD3<Float>(7.0, 10.5, 6.5),
            keyShadowOpacity: 0.62,
            fillColor: RGBA(0.66, 0.76, 0.94),
            fillIntensity: 340,
            fillPosition: SIMD3<Float>(-8.5, 7.0, 4.0),
            rimColor: RGBA(1.00, 0.78, 0.52),
            rimIntensity: 560,
            rimPosition: SIMD3<Float>(-3.0, 7.5, -8.5)
        ),
        atmosphere: Atmosphere3D(
            bloomIntensity: 0.16,
            bloomThreshold: 0.90,
            bloomBlurRadius: 6.0,
            exposureOffset: 0.08,
            contrast: 0.08,
            saturation: 1.02,
            floorReflectivity: 0.05
        ),
        selectedColor: RGBA(0.96, 0.68, 0.24),
        legalDotColor: RGBA(0.46, 0.80, 0.42),
        captureRingColor: RGBA(0.94, 0.28, 0.20),
        lastMoveColor: RGBA(0.90, 0.60, 0.22, 0.45),
        checkColor: RGBA(0.98, 0.16, 0.14),
        hintColor: RGBA(0.32, 0.76, 0.96)
    )

    // MARK: - 7. Modern Minimalist

    static let modernMinimalist = Theme3D(
        id: "modern_minimalist",
        lightSquare: MaterialSpec(
            diffuseColor: RGBA(0.94, 0.94, 0.93),
            roughnessValue: 0.52,
            metalnessValue: 0.0,
            clearCoat: 0.12,
            clearCoatRoughness: 0.28
        ),
        darkSquare: MaterialSpec(
            diffuseColor: RGBA(0.30, 0.31, 0.34),
            roughnessValue: 0.50,
            metalnessValue: 0.04,
            clearCoat: 0.12,
            clearCoatRoughness: 0.28
        ),
        frame: MaterialSpec(
            diffuseColor: RGBA(0.18, 0.19, 0.21),
            roughnessValue: 0.46,
            metalnessValue: 0.12
        ),
        frameAccent: MaterialSpec(
            diffuseColor: RGBA(0.76, 0.78, 0.80),
            roughnessValue: 0.32,
            metalnessValue: 0.55
        ),
        coordinateTextColor: RGBA(0.82, 0.84, 0.86, 0.88),
        whitePiece: MaterialSpec(
            diffuseColor: RGBA(0.97, 0.97, 0.96),
            roughnessValue: 0.34,
            metalnessValue: 0.0,
            clearCoat: 0.22,
            clearCoatRoughness: 0.20
        ),
        blackPiece: MaterialSpec(
            diffuseColor: RGBA(0.15, 0.16, 0.18),
            roughnessValue: 0.36,
            metalnessValue: 0.05,
            clearCoat: 0.22,
            clearCoatRoughness: 0.20
        ),
        table: MaterialSpec(
            diffuseColor: RGBA(0.12, 0.13, 0.15),
            roughnessValue: 0.66
        ),
        backgroundColor: RGBA(0.09, 0.10, 0.12),
        environmentMap: "env_studio",
        environmentIntensity: 0.92,
        lighting: LightingRig3D(
            ambientColor: RGBA(0.98, 0.98, 1.00),
            ambientIntensity: 310,
            keyColor: RGBA(1.00, 1.00, 1.00),
            keyIntensity: 1120,
            keyPosition: SIMD3<Float>(5.5, 12.5, 7.0),
            keyShadowOpacity: 0.42,
            fillColor: RGBA(0.90, 0.94, 1.00),
            fillIntensity: 440,
            fillPosition: SIMD3<Float>(-8.0, 8.0, 4.0),
            rimColor: RGBA(0.95, 0.97, 1.00),
            rimIntensity: 450,
            rimPosition: SIMD3<Float>(-3.0, 8.5, -9.0)
        ),
        atmosphere: Atmosphere3D(
            bloomIntensity: 0.14,
            bloomThreshold: 0.94,
            bloomBlurRadius: 5.5,
            exposureOffset: 0.02,
            contrast: 0.04,
            saturation: 1.00,
            floorReflectivity: 0.08
        ),
        selectedColor: RGBA(0.28, 0.64, 0.98),
        legalDotColor: RGBA(0.26, 0.68, 0.96),
        captureRingColor: RGBA(0.95, 0.30, 0.30),
        lastMoveColor: RGBA(0.28, 0.64, 0.96, 0.42),
        checkColor: RGBA(0.98, 0.20, 0.22),
        hintColor: RGBA(0.20, 0.84, 0.64)
    )

    // MARK: - 8. Emerald Royal

    static let emeraldRoyal = Theme3D(
        id: "emerald_royal",
        lightSquare: MaterialSpec(
            diffuseColor: RGBA(0.93, 0.91, 0.84),
            diffuseTexture: "marble_white",
            normalTexture: "marble_normal",
            normalIntensity: 0.28,
            roughnessValue: 0.18,
            roughnessTexture: "marble_rough",
            clearCoat: 0.72,
            clearCoatRoughness: 0.07,
            uvScale: 0.55
        ),
        darkSquare: MaterialSpec(
            diffuseColor: RGBA(0.11, 0.40, 0.27),
            diffuseTexture: "marble_green",
            normalTexture: "marble_normal",
            normalIntensity: 0.32,
            roughnessValue: 0.16,
            roughnessTexture: "marble_rough",
            clearCoat: 0.80,
            clearCoatRoughness: 0.06,
            uvScale: 0.55
        ),
        frame: MaterialSpec(
            diffuseColor: RGBA(0.08, 0.24, 0.16),
            diffuseTexture: "marble_green",
            normalTexture: "marble_normal",
            normalIntensity: 0.30,
            roughnessValue: 0.20,
            clearCoat: 0.75,
            clearCoatRoughness: 0.07,
            uvScale: 1.6
        ),
        frameAccent: MaterialSpec(
            diffuseColor: RGBA(0.92, 0.75, 0.32),
            diffuseTexture: "gold_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.22,
            roughnessValue: 0.18,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.94
        ),
        coordinateTextColor: RGBA(0.94, 0.80, 0.42, 0.92),
        whitePiece: MaterialSpec(
            diffuseColor: RGBA(0.97, 0.93, 0.80),
            diffuseTexture: "marble_white",
            normalTexture: "marble_normal",
            normalIntensity: 0.18,
            roughnessValue: 0.16,
            roughnessTexture: "marble_rough",
            clearCoat: 0.80,
            clearCoatRoughness: 0.06
        ),
        blackPiece: MaterialSpec(
            diffuseColor: RGBA(0.08, 0.20, 0.14),
            diffuseTexture: "marble_green",
            normalTexture: "marble_normal",
            normalIntensity: 0.22,
            roughnessValue: 0.15,
            roughnessTexture: "marble_rough",
            clearCoat: 0.84,
            clearCoatRoughness: 0.05
        ),
        table: MaterialSpec(
            diffuseColor: RGBA(0.05, 0.13, 0.09),
            diffuseTexture: "walnut_frame",
            normalTexture: "wood_normal",
            normalIntensity: 0.30,
            roughnessValue: 0.42,
            uvScale: 3.5
        ),
        backgroundColor: RGBA(0.03, 0.08, 0.06),
        environmentMap: "env_studio",
        environmentIntensity: 1.00,
        lighting: LightingRig3D(
            ambientColor: RGBA(0.94, 0.98, 0.92),
            ambientIntensity: 250,
            keyColor: RGBA(1.00, 0.96, 0.86),
            keyIntensity: 1220,
            keyPosition: SIMD3<Float>(6.5, 11.5, 7.0),
            keyShadowOpacity: 0.50,
            fillColor: RGBA(0.76, 0.94, 0.86),
            fillIntensity: 380,
            fillPosition: SIMD3<Float>(-8.0, 7.5, 4.0),
            rimColor: RGBA(1.00, 0.88, 0.62),
            rimIntensity: 560,
            rimPosition: SIMD3<Float>(-3.0, 8.0, -9.0)
        ),
        atmosphere: Atmosphere3D(
            bloomIntensity: 0.22,
            bloomThreshold: 0.88,
            bloomBlurRadius: 7.0,
            exposureOffset: 0.06,
            contrast: 0.06,
            saturation: 1.06,
            floorReflectivity: 0.16
        ),
        selectedColor: RGBA(0.96, 0.80, 0.28),
        legalDotColor: RGBA(0.32, 0.88, 0.58),
        captureRingColor: RGBA(0.96, 0.28, 0.26),
        lastMoveColor: RGBA(0.94, 0.78, 0.28, 0.44),
        checkColor: RGBA(0.98, 0.16, 0.18),
        hintColor: RGBA(0.32, 0.82, 0.98)
    )

    // MARK: - 9. Silver Metallic

    static let silverMetallic = Theme3D(
        id: "silver_metallic",
        lightSquare: MaterialSpec(
            diffuseColor: RGBA(0.86, 0.89, 0.93),
            diffuseTexture: "silver_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.35,
            roughnessValue: 0.24,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.86,
            clearCoat: 0.30,
            clearCoatRoughness: 0.10,
            uvScale: 0.60,
            tintWithDiffuseColor: true
        ),
        darkSquare: MaterialSpec(
            diffuseColor: RGBA(0.24, 0.27, 0.33),
            diffuseTexture: "silver_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.38,
            roughnessValue: 0.26,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.84,
            clearCoat: 0.35,
            clearCoatRoughness: 0.10,
            uvScale: 0.60,
            tintWithDiffuseColor: true
        ),
        frame: MaterialSpec(
            diffuseColor: RGBA(0.36, 0.40, 0.46),
            diffuseTexture: "silver_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.32,
            roughnessValue: 0.22,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.90,
            uvScale: 1.6,
            tintWithDiffuseColor: true
        ),
        frameAccent: MaterialSpec(
            diffuseColor: RGBA(0.95, 0.97, 1.00),
            diffuseTexture: "silver_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.18,
            roughnessValue: 0.12,
            metalnessValue: 0.98,
            tintWithDiffuseColor: true
        ),
        coordinateTextColor: RGBA(0.90, 0.93, 0.98, 0.92),
        whitePiece: MaterialSpec(
            diffuseColor: RGBA(0.95, 0.97, 1.00),
            diffuseTexture: "silver_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.22,
            roughnessValue: 0.16,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.94,
            clearCoat: 0.45,
            clearCoatRoughness: 0.06,
            tintWithDiffuseColor: true
        ),
        blackPiece: MaterialSpec(
            diffuseColor: RGBA(0.20, 0.23, 0.28),
            diffuseTexture: "silver_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.24,
            roughnessValue: 0.20,
            roughnessTexture: "metal_rough",
            metalnessValue: 0.90,
            clearCoat: 0.45,
            clearCoatRoughness: 0.08,
            tintWithDiffuseColor: true
        ),
        table: MaterialSpec(
            diffuseColor: RGBA(0.14, 0.16, 0.20),
            diffuseTexture: "silver_brushed",
            normalTexture: "metal_normal",
            normalIntensity: 0.22,
            roughnessValue: 0.30,
            metalnessValue: 0.55,
            uvScale: 3.5,
            tintWithDiffuseColor: true
        ),
        backgroundColor: RGBA(0.06, 0.07, 0.09),
        environmentMap: "env_studio",
        environmentIntensity: 1.35,
        lighting: LightingRig3D(
            ambientColor: RGBA(0.92, 0.95, 1.00),
            ambientIntensity: 240,
            keyColor: RGBA(0.98, 0.99, 1.00),
            keyIntensity: 1280,
            keyPosition: SIMD3<Float>(6.5, 12.0, 7.0),
            keyShadowOpacity: 0.50,
            fillColor: RGBA(0.76, 0.86, 1.00),
            fillIntensity: 460,
            fillPosition: SIMD3<Float>(-8.5, 7.5, 4.0),
            rimColor: RGBA(0.88, 0.94, 1.00),
            rimIntensity: 740,
            rimPosition: SIMD3<Float>(-2.5, 8.0, -9.0)
        ),
        atmosphere: Atmosphere3D(
            bloomIntensity: 0.28,
            bloomThreshold: 0.84,
            bloomBlurRadius: 7.5,
            exposureOffset: 0.06,
            contrast: 0.07,
            saturation: 1.02,
            floorReflectivity: 0.20
        ),
        selectedColor: RGBA(0.46, 0.78, 1.00),
        legalDotColor: RGBA(0.36, 0.84, 0.72),
        captureRingColor: RGBA(0.98, 0.30, 0.30),
        lastMoveColor: RGBA(0.52, 0.78, 0.98, 0.44),
        checkColor: RGBA(1.00, 0.18, 0.22),
        hintColor: RGBA(0.98, 0.80, 0.30)
    )

    // MARK: - 10. Traditional Tournament

    static let tournament = Theme3D(
        id: "tournament",
        lightSquare: MaterialSpec(
            diffuseColor: RGBA(0.93, 0.92, 0.82),
            roughnessValue: 0.56,
            metalnessValue: 0.0,
            clearCoat: 0.08,
            clearCoatRoughness: 0.32
        ),
        darkSquare: MaterialSpec(
            diffuseColor: RGBA(0.28, 0.48, 0.28),
            roughnessValue: 0.56,
            metalnessValue: 0.0,
            clearCoat: 0.08,
            clearCoatRoughness: 0.32
        ),
        frame: MaterialSpec(
            diffuseColor: RGBA(0.14, 0.17, 0.14),
            diffuseTexture: "walnut_frame",
            normalTexture: "wood_normal",
            normalIntensity: 0.25,
            roughnessValue: 0.48,
            uvScale: 1.5
        ),
        frameAccent: MaterialSpec(
            diffuseColor: RGBA(0.86, 0.84, 0.72),
            roughnessValue: 0.42,
            metalnessValue: 0.15
        ),
        coordinateTextColor: RGBA(0.92, 0.91, 0.82, 0.92),
        whitePiece: MaterialSpec(
            diffuseColor: RGBA(0.98, 0.95, 0.85),
            roughnessValue: 0.28,
            metalnessValue: 0.0,
            clearCoat: 0.38,
            clearCoatRoughness: 0.14
        ),
        blackPiece: MaterialSpec(
            diffuseColor: RGBA(0.14, 0.14, 0.15),
            roughnessValue: 0.26,
            metalnessValue: 0.0,
            clearCoat: 0.42,
            clearCoatRoughness: 0.14
        ),
        table: MaterialSpec(
            diffuseColor: RGBA(0.12, 0.16, 0.13),
            diffuseTexture: "wood_dark",
            normalTexture: "wood_normal",
            normalIntensity: 0.28,
            roughnessValue: 0.62,
            uvScale: 4.0
        ),
        backgroundColor: RGBA(0.07, 0.10, 0.08),
        environmentMap: "env_studio",
        environmentIntensity: 0.88,
        lighting: LightingRig3D(
            ambientColor: RGBA(0.98, 0.98, 0.96),
            ambientIntensity: 300,
            keyColor: RGBA(1.00, 0.99, 0.96),
            keyIntensity: 1140,
            keyPosition: SIMD3<Float>(6.0, 12.0, 7.0),
            keyShadowOpacity: 0.46,
            fillColor: RGBA(0.88, 0.94, 1.00),
            fillIntensity: 420,
            fillPosition: SIMD3<Float>(-8.0, 7.5, 4.0),
            rimColor: RGBA(0.98, 0.96, 0.90),
            rimIntensity: 440,
            rimPosition: SIMD3<Float>(-3.0, 8.0, -9.0)
        ),
        atmosphere: Atmosphere3D(
            bloomIntensity: 0.14,
            bloomThreshold: 0.94,
            bloomBlurRadius: 5.5,
            exposureOffset: 0.02,
            contrast: 0.04,
            saturation: 1.02,
            floorReflectivity: 0.07
        ),
        selectedColor: RGBA(0.96, 0.82, 0.22),
        legalDotColor: RGBA(0.20, 0.72, 0.40),
        captureRingColor: RGBA(0.94, 0.26, 0.22),
        lastMoveColor: RGBA(0.96, 0.86, 0.28, 0.48),
        checkColor: RGBA(0.96, 0.16, 0.16),
        hintColor: RGBA(0.22, 0.72, 0.98)
    )
}
