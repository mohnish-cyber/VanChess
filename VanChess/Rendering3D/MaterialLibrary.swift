//
//  MaterialLibrary.swift
//  Van Chess
//
//  PBR material builder and texture loader for SceneKit.
//  Loads _hi (medium/ultra) and _lo (low) textures from Bundle.main ("Textures/"
//  subdirectory with fallback to bundle root) and generates rich procedural
//  CoreGraphics UIImage fallbacks if any texture file is absent.
//

import SceneKit
import UIKit

final class MaterialLibrary {
    static let shared = MaterialLibrary()

    struct ThemeMaterials {
        let lightSquare: SCNMaterial
        let darkSquare: SCNMaterial
        let frame: SCNMaterial
        let frameAccent: SCNMaterial
        let whitePiece: SCNMaterial
        let blackPiece: SCNMaterial
        let table: SCNMaterial
        let environmentImage: UIImage
    }

    private struct ThemeCacheKey: Hashable {
        let themeID: String
        let quality: GraphicsQuality
    }

    private var imageCache: [String: UIImage] = [:]
    private var themeMaterialCache: [ThemeCacheKey: ThemeMaterials] = [:]
    private let lock = NSLock()

    private init() {}

    // MARK: - Public API

    func materials(for theme: Theme3D, quality: GraphicsQuality) -> ThemeMaterials {
        let key = ThemeCacheKey(themeID: theme.id, quality: quality)
        lock.lock()
        if let cached = themeMaterialCache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let built = ThemeMaterials(
            lightSquare: makeMaterial(from: theme.lightSquare, quality: quality),
            darkSquare: makeMaterial(from: theme.darkSquare, quality: quality),
            frame: makeMaterial(from: theme.frame, quality: quality),
            frameAccent: makeMaterial(from: theme.frameAccent, quality: quality),
            whitePiece: makeMaterial(from: theme.whitePiece, quality: quality),
            blackPiece: makeMaterial(from: theme.blackPiece, quality: quality),
            table: makeMaterial(from: theme.table, quality: quality),
            environmentImage: loadTexture(named: theme.environmentMap, quality: quality)
        )

        lock.lock()
        themeMaterialCache[key] = built
        lock.unlock()
        return built
    }

    func makeMaterial(from spec: MaterialSpec, quality: GraphicsQuality) -> SCNMaterial {
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased

        let anisotropy: CGFloat
        switch quality {
        case .low: anisotropy = 1.0
        case .medium: anisotropy = 4.0
        case .ultra: anisotropy = 8.0
        }

        let uvTransform: SCNMatrix4 = spec.uvScale != 1.0
            ? SCNMatrix4MakeScale(spec.uvScale, spec.uvScale, 1.0)
            : SCNMatrix4Identity

        // Diffuse
        if let diffuseName = spec.diffuseTexture {
            let img = loadTexture(named: diffuseName, quality: quality)
            mat.diffuse.contents = img
            configureSampler(mat.diffuse, transform: uvTransform, anisotropy: anisotropy)
            if spec.tintWithDiffuseColor {
                mat.multiply.contents = spec.diffuseColor.uiColor
            }
        } else {
            mat.diffuse.contents = spec.diffuseColor.uiColor
        }

        // Normal map (skip micro-normals on low quality for glass, keep for wood/marble/stone/metal)
        if let normalName = spec.normalTexture, spec.normalIntensity > 0.01 {
            let img = loadTexture(named: normalName, quality: quality)
            mat.normal.contents = img
            mat.normal.intensity = quality == .low ? spec.normalIntensity * 0.65 : spec.normalIntensity
            configureSampler(mat.normal, transform: uvTransform, anisotropy: anisotropy)
        }

        // Roughness
        if let roughName = spec.roughnessTexture, quality != .low {
            let img = loadTexture(named: roughName, quality: quality)
            mat.roughness.contents = img
            // Modulate texture roughness around spec.roughnessValue
            mat.roughness.intensity = max(0.08, min(1.0, spec.roughnessValue * 1.4))
            configureSampler(mat.roughness, transform: uvTransform, anisotropy: anisotropy)
        } else {
            mat.roughness.contents = NSNumber(value: Double(spec.roughnessValue))
        }

        // Metalness
        mat.metalness.contents = NSNumber(value: Double(spec.metalnessValue))

        // Clear coat (supported on iOS 13+)
        if spec.clearCoat > 0.01 && quality != .low {
            mat.clearCoat.contents = NSNumber(value: Double(spec.clearCoat))
            mat.clearCoatRoughness.contents = NSNumber(value: Double(spec.clearCoatRoughness))
        }

        // Emission
        if let emission = spec.emissionColor {
            mat.emission.contents = emission.uiColor
        }

        // Glass transparency & fresnel
        if spec.isGlass {
            mat.transparencyMode = .dualLayer
            mat.transparency = spec.transparency
            mat.fresnelExponent = 2.2
            mat.isDoubleSided = false
        } else if spec.transparency < 0.999 {
            mat.transparencyMode = .aOne
            mat.transparency = spec.transparency
        }

        return mat
    }

    /// Creates a glowing translucent highlight material for overlays, rings, dots, and hint arrows.
    func makeHighlightMaterial(
        color: RGBA,
        emissionBoost: CGFloat = 0.75,
        opacity: CGFloat = 0.88,
        writesToDepthBuffer: Bool = false
    ) -> SCNMaterial {
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = color.uiColor
        mat.emission.contents = UIColor(
            red: min(1.0, color.r * emissionBoost),
            green: min(1.0, color.g * emissionBoost),
            blue: min(1.0, color.b * emissionBoost),
            alpha: 1.0
        )
        mat.roughness.contents = NSNumber(value: 0.25)
        mat.metalness.contents = NSNumber(value: 0.05)
        mat.transparency = opacity
        mat.writesToDepthBuffer = writesToDepthBuffer
        mat.isDoubleSided = true
        return mat
    }

    /// Creates a crisp transparent coordinate glyph texture ("a"..."h", "1"..."8").
    func makeCoordinateImage(text: String, color: RGBA) -> UIImage {
        let size = CGSize(width: 96, height: 96)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let font = UIFont.systemFont(ofSize: 58, weight: .semibold)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color.uiColor,
                .paragraphStyle: paragraph
            ]
            let attributed = NSAttributedString(string: text, attributes: attrs)
            let textSize = attributed.size()
            let rect = CGRect(
                x: (size.width - textSize.width) * 0.5,
                y: (size.height - textSize.height) * 0.5,
                width: textSize.width,
                height: textSize.height
            )
            attributed.draw(in: rect)
        }
    }

    /// Loads a named texture using `_hi` on medium/ultra and `_lo` on low quality.
    /// Searches `Textures/` subdirectory in `Bundle.main`, then root bundle, then falls back
    /// to a procedurally generated CoreGraphics `UIImage`.
    func loadTexture(named baseName: String, quality: GraphicsQuality) -> UIImage {
        let suffix = (quality == .low) ? "_lo" : "_hi"
        let cacheKey = "\(baseName)\(suffix)"

        lock.lock()
        if let cached = imageCache[cacheKey] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let resolved = loadFromBundle(fileName: cacheKey)
            ?? loadFromBundle(fileName: baseName)
            ?? generateProceduralTexture(named: baseName, size: quality == .low ? 128 : 256)

        lock.lock()
        imageCache[cacheKey] = resolved
        lock.unlock()
        return resolved
    }

    func clearCache(keepingQuality: GraphicsQuality? = nil) {
        lock.lock()
        if let keep = keepingQuality {
            let suffix = (keep == .low) ? "_lo" : "_hi"
            imageCache = imageCache.filter { $0.key.hasSuffix(suffix) }
            themeMaterialCache = themeMaterialCache.filter { $0.key.quality == keep }
        } else {
            imageCache.removeAll()
            themeMaterialCache.removeAll()
        }
        lock.unlock()
    }

    // MARK: - Bundle Loading

    private func configureSampler(
        _ property: SCNMaterialProperty,
        transform: SCNMatrix4,
        anisotropy: CGFloat
    ) {
        property.wrapS = .repeat
        property.wrapT = .repeat
        property.mipFilter = .linear
        property.minificationFilter = .linear
        property.magnificationFilter = .linear
        property.maxAnisotropy = anisotropy
        property.contentsTransform = transform
    }

    private func loadFromBundle(fileName: String) -> UIImage? {
        let extensions = ["jpg", "jpeg", "png"]
        for ext in extensions {
            if let url = Bundle.main.url(forResource: fileName, withExtension: ext, subdirectory: "Textures"),
               let image = UIImage(contentsOfFile: url.path) {
                return image
            }
        }
        for ext in extensions {
            if let url = Bundle.main.url(forResource: fileName, withExtension: ext),
               let image = UIImage(contentsOfFile: url.path) {
                return image
            }
        }
        return nil
    }

    // MARK: - Procedural CoreGraphics Fallback Textures

    private func generateProceduralTexture(named name: String, size: Int) -> UIImage {
        switch name {
        case "wood_light":
            return renderWood(size: size, base: (228, 198, 154), grain: (192, 152, 102), seed: 11)
        case "wood_dark":
            return renderWood(size: size, base: (126, 78, 44), grain: (78, 45, 24), seed: 23)
        case "walnut_frame":
            return renderWood(size: size, base: (88, 52, 30), grain: (48, 26, 14), seed: 37)
        case "marble_white":
            return renderMarble(size: size, base: (242, 240, 236), vein: (178, 182, 188), seed: 41)
        case "marble_black":
            return renderMarble(size: size, base: (36, 39, 45), vein: (128, 132, 142), seed: 53)
        case "marble_green":
            return renderMarble(size: size, base: (24, 92, 62), vein: (146, 188, 154), seed: 67)
        case "stone_light":
            return renderStone(size: size, base: (196, 186, 168), variance: 28, seed: 71)
        case "stone_dark":
            return renderStone(size: size, base: (88, 86, 82), variance: 26, seed: 83)
        case "obsidian":
            return renderMarble(size: size, base: (18, 20, 28), vein: (44, 52, 72), seed: 97)
        case "gold_brushed":
            return renderBrushedMetal(size: size, base: (234, 194, 88), streak: 24, seed: 101)
        case "silver_brushed":
            return renderBrushedMetal(size: size, base: (224, 228, 234), streak: 20, seed: 109)
        case "glass_noise":
            return renderStone(size: size, base: (235, 242, 248), variance: 14, seed: 113)
        case "wood_normal":
            return renderNormalMap(size: size, style: .wood, seed: 127)
        case "marble_normal":
            return renderNormalMap(size: size, style: .marble, seed: 131)
        case "stone_normal":
            return renderNormalMap(size: size, style: .stone, seed: 137)
        case "metal_normal":
            return renderNormalMap(size: size, style: .metal, seed: 139)
        case "wood_rough":
            return renderRoughnessMap(size: size, base: 110, variance: 36, horizontal: true, seed: 149)
        case "marble_rough":
            return renderRoughnessMap(size: size, base: 52, variance: 28, horizontal: false, seed: 151)
        case "stone_rough":
            return renderRoughnessMap(size: size, base: 196, variance: 44, horizontal: false, seed: 157)
        case "metal_rough":
            return renderRoughnessMap(size: size, base: 68, variance: 30, horizontal: true, seed: 163)
        case "env_studio":
            return renderEnvironmentMap(width: size * 2, height: size, dark: false)
        case "env_dark":
            return renderEnvironmentMap(width: size * 2, height: size, dark: true)
        default:
            return renderStone(size: size, base: (180, 180, 180), variance: 18, seed: 173)
        }
    }

    private enum NormalStyle {
        case wood, marble, stone, metal
    }

    private func makeBitmapImage(width: Int, height: Int, fill: (Int, Int) -> (UInt8, UInt8, UInt8, UInt8)) -> UIImage {
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let (r, g, b, a) = fill(x, y)
                let idx = (y * width + x) * 4
                pixels[idx] = r
                pixels[idx + 1] = g
                pixels[idx + 2] = b
                pixels[idx + 3] = a
            }
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ), let cgImage = ctx.makeImage() else {
            return UIImage()
        }
        return UIImage(cgImage: cgImage)
    }

    private func hashNoise(_ x: Int, _ y: Int, seed: Int) -> Float {
        var n = x &* 374761393 &+ y &* 668265263 &+ seed &* 1442695041
        n = (n ^ (n >> 13)) &* 1274126177
        n = n ^ (n >> 16)
        return Float(n & 0x7fff) / 32767.0
    }

    private func smoothNoise(_ fx: Float, _ fy: Float, period: Int, seed: Int) -> Float {
        let x0 = Int(floor(fx))
        let y0 = Int(floor(fy))
        let tx = fx - Float(x0)
        let ty = fy - Float(y0)
        let sx = tx * tx * (3.0 - 2.0 * tx)
        let sy = ty * ty * (3.0 - 2.0 * ty)

        let px0 = ((x0 % period) + period) % period
        let py0 = ((y0 % period) + period) % period
        let px1 = (px0 + 1) % period
        let py1 = (py0 + 1) % period

        let n00 = hashNoise(px0, py0, seed: seed)
        let n10 = hashNoise(px1, py0, seed: seed)
        let n01 = hashNoise(px0, py1, seed: seed)
        let n11 = hashNoise(px1, py1, seed: seed)

        let nx0 = n00 + (n10 - n00) * sx
        let nx1 = n01 + (n11 - n01) * sx
        return nx0 + (nx1 - nx0) * sy
    }

    private func fbm(_ u: Float, _ v: Float, octaves: Int, basePeriod: Int, seed: Int) -> Float {
        var sum: Float = 0
        var amp: Float = 0.5
        var freq: Float = Float(basePeriod)
        var norm: Float = 0
        for o in 0..<octaves {
            let period = max(2, Int(freq))
            sum += amp * smoothNoise(u * freq, v * freq, period: period, seed: seed + o * 19)
            norm += amp
            amp *= 0.5
            freq *= 2.0
        }
        return norm > 0 ? sum / norm : 0.5
    }

    private func clampByte(_ value: Float) -> UInt8 {
        guard value.isFinite else { return 0 }
        return UInt8(max(0.0, min(255.0, value)))
    }

    private func renderWood(
        size: Int,
        base: (Float, Float, Float),
        grain: (Float, Float, Float),
        seed: Int
    ) -> UIImage {
        let inv = 1.0 / Float(size)
        return makeBitmapImage(width: size, height: size) { x, y in
            let u = Float(x) * inv
            let v = Float(y) * inv
            let warp = fbm(u, v, octaves: 3, basePeriod: 4, seed: seed)
            let ring = 0.5 + 0.5 * sin((v * 14.0 + warp * 4.5) * Float.pi * 2.0)
            let fiber = fbm(u * 1.0, v * 4.0, octaves: 2, basePeriod: 8, seed: seed + 7)
            let t = min(1.0, max(0.0, ring * 0.72 + fiber * 0.28))
            let r = base.0 + (grain.0 - base.0) * t
            let g = base.1 + (grain.1 - base.1) * t
            let b = base.2 + (grain.2 - base.2) * t
            return (clampByte(r), clampByte(g), clampByte(b), 255)
        }
    }

    private func renderMarble(
        size: Int,
        base: (Float, Float, Float),
        vein: (Float, Float, Float),
        seed: Int
    ) -> UIImage {
        let inv = 1.0 / Float(size)
        return makeBitmapImage(width: size, height: size) { x, y in
            let u = Float(x) * inv
            let v = Float(y) * inv
            let turb = fbm(u, v, octaves: 4, basePeriod: 4, seed: seed)
            let wave = abs(sin((u * 2.5 + v * 1.8 + turb * 3.4) * Float.pi))
            let veinStrength = pow(1.0 - wave, 5.0)
            let mottle = (turb - 0.5) * 16.0
            let r = base.0 + (vein.0 - base.0) * veinStrength + mottle
            let g = base.1 + (vein.1 - base.1) * veinStrength + mottle
            let b = base.2 + (vein.2 - base.2) * veinStrength + mottle
            return (clampByte(r), clampByte(g), clampByte(b), 255)
        }
    }

    private func renderStone(
        size: Int,
        base: (Float, Float, Float),
        variance: Float,
        seed: Int
    ) -> UIImage {
        let inv = 1.0 / Float(size)
        return makeBitmapImage(width: size, height: size) { x, y in
            let u = Float(x) * inv
            let v = Float(y) * inv
            let n = fbm(u, v, octaves: 4, basePeriod: 6, seed: seed)
            let speck = hashNoise(x, y, seed: seed + 31)
            let delta = ((n - 0.5) * 1.6 + (speck - 0.5) * 0.45) * variance
            return (clampByte(base.0 + delta), clampByte(base.1 + delta), clampByte(base.2 + delta), 255)
        }
    }

    private func renderBrushedMetal(
        size: Int,
        base: (Float, Float, Float),
        streak: Float,
        seed: Int
    ) -> UIImage {
        let inv = 1.0 / Float(size)
        return makeBitmapImage(width: size, height: size) { x, y in
            let u = Float(x) * inv
            let v = Float(y) * inv
            let brush = smoothNoise(u * 4.0, v * Float(size) * 0.45, period: max(4, size / 2), seed: seed)
            let sheen = sin((u + v * 0.35) * Float.pi * 2.0) * 0.35
            let delta = (brush - 0.5 + sheen) * streak
            return (clampByte(base.0 + delta), clampByte(base.1 + delta), clampByte(base.2 + delta), 255)
        }
    }

    private func renderNormalMap(size: Int, style: NormalStyle, seed: Int) -> UIImage {
        let inv = 1.0 / Float(size)
        func heightAt(_ u: Float, _ v: Float) -> Float {
            switch style {
            case .wood:
                let w = fbm(u, v, octaves: 3, basePeriod: 4, seed: seed)
                return sin((v * 14.0 + w * 4.0) * Float.pi * 2.0) * 0.5
            case .marble:
                let t = fbm(u, v, octaves: 3, basePeriod: 4, seed: seed)
                return abs(sin((u * 2.5 + v * 1.8 + t * 3.0) * Float.pi)) * 0.4
            case .stone:
                return fbm(u, v, octaves: 4, basePeriod: 8, seed: seed) * 1.2
            case .metal:
                return smoothNoise(u * 4.0, v * 48.0, period: 48, seed: seed) * 0.35
            }
        }

        let eps = inv * 1.5
        return makeBitmapImage(width: size, height: size) { x, y in
            let u = Float(x) * inv
            let v = Float(y) * inv
            let hL = heightAt(u - eps, v)
            let hR = heightAt(u + eps, v)
            let hD = heightAt(u, v - eps)
            let hU = heightAt(u, v + eps)
            var nx = (hL - hR) * 1.8
            var ny = (hD - hU) * 1.8
            var nz: Float = 1.0
            let len = sqrt(nx * nx + ny * ny + nz * nz)
            nx /= len
            ny /= len
            nz /= len
            return (
                clampByte((nx * 0.5 + 0.5) * 255.0),
                clampByte((ny * 0.5 + 0.5) * 255.0),
                clampByte((nz * 0.5 + 0.5) * 255.0),
                255
            )
        }
    }

    private func renderRoughnessMap(
        size: Int,
        base: Float,
        variance: Float,
        horizontal: Bool,
        seed: Int
    ) -> UIImage {
        let inv = 1.0 / Float(size)
        return makeBitmapImage(width: size, height: size) { x, y in
            let u = Float(x) * inv
            let v = Float(y) * inv
            let n = horizontal
                ? fbm(u * 0.5, v * 3.0, octaves: 3, basePeriod: 6, seed: seed)
                : fbm(u, v, octaves: 3, basePeriod: 6, seed: seed)
            let val = clampByte(base + (n - 0.5) * variance * 2.0)
            return (val, val, val, 255)
        }
    }

    private func renderEnvironmentMap(width: Int, height: Int, dark: Bool) -> UIImage {
        let invW = 1.0 / Float(width)
        let invH = 1.0 / Float(height)
        return makeBitmapImage(width: width, height: height) { x, y in
            let u = Float(x) * invW
            let v = Float(y) * invH // 0 = zenith, 0.5 = horizon, 1 = nadir

            var r: Float
            var g: Float
            var b: Float

            if dark {
                // Moody twilight studio with focused specular overhead softbox strips
                if v < 0.5 {
                    let t = v / 0.5
                    r = 38 + 22 * (1.0 - t)
                    g = 46 + 26 * (1.0 - t)
                    b = 68 + 34 * (1.0 - t)
                } else {
                    let t = (v - 0.5) / 0.5
                    r = 26 * (1.0 - t * 0.7)
                    g = 30 * (1.0 - t * 0.7)
                    b = 42 * (1.0 - t * 0.7)
                }
                // Warm overhead key softbox
                let box1 = exp(-pow((u - 0.22) * 8.0, 2.0) - pow((v - 0.18) * 9.0, 2.0))
                // Cool rim strip light
                let box2 = exp(-pow((u - 0.72) * 7.0, 2.0) - pow((v - 0.26) * 10.0, 2.0))
                r += box1 * 210 + box2 * 135
                g += box1 * 195 + box2 * 165
                b += box1 * 165 + box2 * 220
            } else {
                // Bright balanced photography studio with overhead softboxes and warm horizon
                if v < 0.5 {
                    let t = v / 0.5
                    r = 165 + 45 * (1.0 - t)
                    g = 168 + 44 * (1.0 - t)
                    b = 176 + 42 * (1.0 - t)
                } else {
                    let t = (v - 0.5) / 0.5
                    r = 110 * (1.0 - t * 0.65)
                    g = 104 * (1.0 - t * 0.65)
                    b = 98 * (1.0 - t * 0.65)
                }
                let softbox1 = exp(-pow((u - 0.25) * 5.5, 2.0) - pow((v - 0.18) * 7.5, 2.0))
                let softbox2 = exp(-pow((u - 0.76) * 5.0, 2.0) - pow((v - 0.24) * 8.0, 2.0))
                r += softbox1 * 90 + softbox2 * 70
                g += softbox1 * 88 + softbox2 * 74
                b += softbox1 * 82 + softbox2 * 82
            }

            return (clampByte(r), clampByte(g), clampByte(b), 255)
        }
    }
}
