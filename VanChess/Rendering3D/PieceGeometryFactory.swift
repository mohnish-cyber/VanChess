//
//  PieceGeometryFactory.swift
//  Van Chess
//
//  Original procedural Staunton 3D chess piece geometry generator.
//  Builds surface-of-revolution (lathe) meshes with smooth normals, crease
//  preservation, UVs, caps, Rook crenellations, Bishop diagonal mitre slit,
//  Queen coronet spheres, King cross, and sculpted chamfered SCNShape Knight.
//  Geometries are cached by (PieceKind, GraphicsQuality) and shared across nodes.
//

import SceneKit
import UIKit
import simd
import ChessCore

final class PieceGeometryFactory {
    static let shared = PieceGeometryFactory()

    struct ProfilePoint {
        let r: Float
        let y: Float
    }

    struct PiecePart {
        let geometry: SCNGeometry
        let position: SCNVector3
        let eulerAngles: SCNVector3
        let scale: SCNVector3

        init(
            geometry: SCNGeometry,
            position: SCNVector3 = SCNVector3(0, 0, 0),
            eulerAngles: SCNVector3 = SCNVector3(0, 0, 0),
            scale: SCNVector3 = SCNVector3(1, 1, 1)
        ) {
            self.geometry = geometry
            self.position = position
            self.eulerAngles = eulerAngles
            self.scale = scale
        }
    }

    struct PieceBlueprint {
        let parts: [PiecePart]
    }

    private struct BaseCacheKey: Hashable {
        let kind: PieceKind
        let quality: GraphicsQuality
    }

    private struct ColoredCacheKey: Hashable {
        let kind: PieceKind
        let color: PieceColor
        let quality: GraphicsQuality
    }

    private var baseCache: [BaseCacheKey: PieceBlueprint] = [:]
    private var coloredCache: [ColoredCacheKey: PieceBlueprint] = [:]
    private let lock = NSLock()

    private init() {}

    // MARK: - Public API

    /// Radial segment count per quality preset.
    static func radialSegments(for quality: GraphicsQuality) -> Int {
        switch quality {
        case .low: return 16
        case .medium: return 28
        case .ultra: return 48
        }
    }

    /// Returns a cached base blueprint keyed by (PieceKind, GraphicsQuality).
    func baseBlueprint(for kind: PieceKind, quality: GraphicsQuality) -> PieceBlueprint {
        let key = BaseCacheKey(kind: kind, quality: quality)
        lock.lock()
        if let cached = baseCache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let built = buildBlueprint(for: kind, quality: quality)
        lock.lock()
        baseCache[key] = built
        lock.unlock()
        return built
    }

    /// Returns a cached color-specific blueprint sharing GPU vertex buffers with the base geometry,
    /// with `material` assigned so all pieces of the same (kind, color, quality) share SCNGeometry instances.
    func sharedBlueprint(
        for kind: PieceKind,
        color: PieceColor,
        quality: GraphicsQuality,
        material: SCNMaterial
    ) -> PieceBlueprint {
        let key = ColoredCacheKey(kind: kind, color: color, quality: quality)
        lock.lock()
        if let existing = coloredCache[key] {
            lock.unlock()
            for part in existing.parts {
                if part.geometry.firstMaterial !== material {
                    part.geometry.materials = [material]
                }
            }
            return existing
        }
        lock.unlock()

        let base = baseBlueprint(for: kind, quality: quality)
        let coloredParts = base.parts.map { part -> PiecePart in
            let copyGeo = (part.geometry.copy() as? SCNGeometry) ?? part.geometry
            copyGeo.materials = [material]
            return PiecePart(
                geometry: copyGeo,
                position: part.position,
                eulerAngles: part.eulerAngles,
                scale: part.scale
            )
        }
        let blueprint = PieceBlueprint(parts: coloredParts)
        lock.lock()
        coloredCache[key] = blueprint
        lock.unlock()
        return blueprint
    }

    /// Creates a piece container SCNNode using shared cached geometries for the given piece and quality.
    func makePieceNode(
        piece: Piece,
        quality: GraphicsQuality,
        material: SCNMaterial
    ) -> SCNNode {
        let container = SCNNode()
        let blueprint = sharedBlueprint(
            for: piece.kind,
            color: piece.color,
            quality: quality,
            material: material
        )
        populate(container: container, with: blueprint)
        return container
    }

    /// Rebuilds the child mesh nodes inside `container` using shared cached geometries.
    func applySharedBlueprint(
        to container: SCNNode,
        piece: Piece,
        quality: GraphicsQuality,
        material: SCNMaterial
    ) {
        let blueprint = sharedBlueprint(
            for: piece.kind,
            color: piece.color,
            quality: quality,
            material: material
        )
        populate(container: container, with: blueprint)
    }

    /// Assigns an isolated material copy (e.g., for selection emissive highlight) without mutating shared geometries.
    func applyIsolatedMaterial(_ material: SCNMaterial, to container: SCNNode) {
        for child in container.childNodes {
            guard let geo = child.geometry,
                  let isolated = geo.copy() as? SCNGeometry else { continue }
            isolated.materials = [material]
            child.geometry = isolated
        }
    }

    /// Updates the shared material for all cached colored blueprints of a given color and quality.
    func updateMaterial(_ material: SCNMaterial, for color: PieceColor, quality: GraphicsQuality) {
        lock.lock()
        let matching = coloredCache.filter { $0.key.color == color && $0.key.quality == quality }
        lock.unlock()
        for (_, blueprint) in matching {
            for part in blueprint.parts {
                part.geometry.materials = [material]
            }
        }
    }

    /// Releases cached colored blueprints if memory pressure or quality changes occur.
    func clearCache(keepingQuality: GraphicsQuality? = nil) {
        lock.lock()
        if let keep = keepingQuality {
            baseCache = baseCache.filter { $0.key.quality == keep }
            coloredCache = coloredCache.filter { $0.key.quality == keep }
        } else {
            baseCache.removeAll()
            coloredCache.removeAll()
        }
        lock.unlock()
    }

    private func populate(container: SCNNode, with blueprint: PieceBlueprint) {
        for child in container.childNodes where child.name == "piece_mesh" {
            child.removeFromParentNode()
        }
        for part in blueprint.parts {
            let meshNode = SCNNode(geometry: part.geometry)
            meshNode.name = "piece_mesh"
            meshNode.position = part.position
            meshNode.eulerAngles = part.eulerAngles
            meshNode.scale = part.scale
            meshNode.castsShadow = true
            container.addChildNode(meshNode)
        }
    }

    // MARK: - Blueprint Builders

    private func buildBlueprint(for kind: PieceKind, quality: GraphicsQuality) -> PieceBlueprint {
        let segments = Self.radialSegments(for: quality)
        switch kind {
        case .pawn:
            return PieceBlueprint(parts: [PiecePart(geometry: buildPawnGeometry(segments: segments))])
        case .rook:
            return PieceBlueprint(parts: [PiecePart(geometry: buildRookGeometry(segments: segments))])
        case .bishop:
            return PieceBlueprint(parts: [PiecePart(geometry: buildBishopGeometry(segments: segments))])
        case .queen:
            return PieceBlueprint(parts: [PiecePart(geometry: buildQueenGeometry(segments: segments, quality: quality))])
        case .king:
            return PieceBlueprint(parts: [PiecePart(geometry: buildKingGeometry(segments: segments))])
        case .knight:
            return buildKnightBlueprint(segments: segments, quality: quality)
        }
    }

    // MARK: - 1. Pawn (Height ~0.95, Base Radius 0.29)

    private func buildPawnGeometry(segments: Int) -> SCNGeometry {
        let profile: [ProfilePoint] = [
            ProfilePoint(r: 0.285, y: 0.000),
            ProfilePoint(r: 0.295, y: 0.025),
            ProfilePoint(r: 0.290, y: 0.055),
            ProfilePoint(r: 0.270, y: 0.080),
            ProfilePoint(r: 0.258, y: 0.105),
            ProfilePoint(r: 0.268, y: 0.132),
            ProfilePoint(r: 0.242, y: 0.165),
            ProfilePoint(r: 0.205, y: 0.200),
            ProfilePoint(r: 0.172, y: 0.245),
            ProfilePoint(r: 0.148, y: 0.310),
            ProfilePoint(r: 0.128, y: 0.395),
            ProfilePoint(r: 0.112, y: 0.485),
            ProfilePoint(r: 0.104, y: 0.555),
            // Neck collar
            ProfilePoint(r: 0.142, y: 0.585),
            ProfilePoint(r: 0.156, y: 0.608),
            ProfilePoint(r: 0.146, y: 0.628),
            ProfilePoint(r: 0.108, y: 0.648),
            // Spherical Staunton head (center ~0.79, radius ~0.155)
            ProfilePoint(r: 0.122, y: 0.675),
            ProfilePoint(r: 0.146, y: 0.715),
            ProfilePoint(r: 0.158, y: 0.765),
            ProfilePoint(r: 0.156, y: 0.815),
            ProfilePoint(r: 0.138, y: 0.865),
            ProfilePoint(r: 0.105, y: 0.905),
            ProfilePoint(r: 0.058, y: 0.935),
            ProfilePoint(r: 0.008, y: 0.948)
        ]

        var builder = MeshBuilder()
        builder.addLathe(profile: profile, radialSegments: segments, capBottom: true, capTop: true)
        return builder.makeGeometry()
    }

    // MARK: - 2. Rook (Height ~1.15, Base Radius 0.33, 6 Crenellations)

    private func buildRookGeometry(segments: Int) -> SCNGeometry {
        let profile: [ProfilePoint] = [
            ProfilePoint(r: 0.325, y: 0.000),
            ProfilePoint(r: 0.335, y: 0.028),
            ProfilePoint(r: 0.330, y: 0.062),
            ProfilePoint(r: 0.305, y: 0.090),
            ProfilePoint(r: 0.285, y: 0.118),
            ProfilePoint(r: 0.295, y: 0.148),
            ProfilePoint(r: 0.265, y: 0.185),
            ProfilePoint(r: 0.228, y: 0.230),
            // Tapered tower shaft
            ProfilePoint(r: 0.202, y: 0.320),
            ProfilePoint(r: 0.186, y: 0.450),
            ProfilePoint(r: 0.175, y: 0.590),
            ProfilePoint(r: 0.168, y: 0.720),
            // Upper collar & turret flare
            ProfilePoint(r: 0.195, y: 0.760),
            ProfilePoint(r: 0.212, y: 0.785),
            ProfilePoint(r: 0.200, y: 0.810),
            ProfilePoint(r: 0.238, y: 0.855),
            ProfilePoint(r: 0.258, y: 0.895),
            ProfilePoint(r: 0.262, y: 0.995),
            // Parapet rim & recessed inner turret well
            ProfilePoint(r: 0.246, y: 1.005),
            ProfilePoint(r: 0.178, y: 1.005),
            ProfilePoint(r: 0.172, y: 0.905),
            ProfilePoint(r: 0.010, y: 0.905)
        ]

        var builder = MeshBuilder()
        builder.addLathe(profile: profile, radialSegments: segments, capBottom: true, capTop: true)

        // Add 6 sculpted merlons (crenellations) evenly around the turret parapet
        let merlonCount = 6
        let ringRadius: Float = 0.218
        let merlonWidth: Float = 0.115
        let merlonHeight: Float = 0.148
        let merlonDepth: Float = 0.078
        let merlonCenterY: Float = 1.000 + merlonHeight * 0.47

        for i in 0..<merlonCount {
            let angle = Float(i) * (2.0 * Float.pi / Float(merlonCount))
            let cx = ringRadius * cos(angle)
            let cz = ringRadius * sin(angle)
            // Rotate box so its depth axis points radially outward
            builder.addBox(
                center: SCNVector3(cx, merlonCenterY, cz),
                size: SCNVector3(merlonDepth, merlonHeight, merlonWidth),
                rotationY: -angle
            )
        }

        return builder.makeGeometry()
    }

    // MARK: - 3. Bishop (Height ~1.45, Base Radius 0.33, Diagonal Mitre Slit)

    private func buildBishopGeometry(segments: Int) -> SCNGeometry {
        let profile: [ProfilePoint] = [
            ProfilePoint(r: 0.325, y: 0.000),
            ProfilePoint(r: 0.335, y: 0.030),
            ProfilePoint(r: 0.328, y: 0.068),
            ProfilePoint(r: 0.302, y: 0.098),
            ProfilePoint(r: 0.285, y: 0.128),
            ProfilePoint(r: 0.296, y: 0.158),
            ProfilePoint(r: 0.264, y: 0.195),
            ProfilePoint(r: 0.222, y: 0.242),
            // Graceful waisted column
            ProfilePoint(r: 0.184, y: 0.335),
            ProfilePoint(r: 0.156, y: 0.465),
            ProfilePoint(r: 0.138, y: 0.605),
            ProfilePoint(r: 0.126, y: 0.725),
            // Twin Staunton collar rings
            ProfilePoint(r: 0.178, y: 0.758),
            ProfilePoint(r: 0.194, y: 0.782),
            ProfilePoint(r: 0.180, y: 0.805),
            ProfilePoint(r: 0.145, y: 0.822),
            ProfilePoint(r: 0.168, y: 0.844),
            ProfilePoint(r: 0.150, y: 0.865),
            // Ovoid pointed Staunton mitre head (subdivided finely for crisp diagonal slit)
            ProfilePoint(r: 0.164, y: 0.905),
            ProfilePoint(r: 0.196, y: 0.955),
            ProfilePoint(r: 0.212, y: 1.010),
            ProfilePoint(r: 0.214, y: 1.065),
            ProfilePoint(r: 0.204, y: 1.120),
            ProfilePoint(r: 0.182, y: 1.175),
            ProfilePoint(r: 0.150, y: 1.228),
            ProfilePoint(r: 0.108, y: 1.275),
            ProfilePoint(r: 0.062, y: 1.318),
            ProfilePoint(r: 0.036, y: 1.342),
            // Top finial orb
            ProfilePoint(r: 0.056, y: 1.368),
            ProfilePoint(r: 0.062, y: 1.396),
            ProfilePoint(r: 0.052, y: 1.424),
            ProfilePoint(r: 0.028, y: 1.442),
            ProfilePoint(r: 0.006, y: 1.450)
        ]

        var builder = MeshBuilder()
        // Carve a realistic diagonal mitre slit on the front-right side of the mitre head
        let mitreDeform: (Float, Float, Float) -> SCNVector3 = { r, y, theta in
            let x = r * cos(theta)
            let z = r * sin(theta)
            if y > 0.96 && y < 1.29 && x > -0.02 {
                // Diagonal plane passing through mitre at ~42 degrees
                let planeDist = abs((y - 1.115) - 0.88 * (x - 0.04))
                let slitHalfWidth: Float = 0.032
                if planeDist < slitHalfWidth && z > -0.06 {
                    let depthFactor = cos((planeDist / slitHalfWidth) * (Float.pi * 0.5))
                    let frontMask = min(max((x + 0.02) / 0.16, 0.0), 1.0)
                    let radialScale = 1.0 - 0.44 * depthFactor * frontMask
                    return SCNVector3(x * radialScale, y, z * radialScale)
                }
            }
            return SCNVector3(x, y, z)
        }

        builder.addLathe(
            profile: profile,
            radialSegments: segments,
            capBottom: true,
            capTop: true,
            deform: mitreDeform
        )
        return builder.makeGeometry()
    }

    // MARK: - 4. Queen (Height ~1.68, Base Radius 0.36, Coronet Spheres + Finial)

    private func buildQueenGeometry(segments: Int, quality: GraphicsQuality) -> SCNGeometry {
        let profile: [ProfilePoint] = [
            ProfilePoint(r: 0.352, y: 0.000),
            ProfilePoint(r: 0.365, y: 0.032),
            ProfilePoint(r: 0.358, y: 0.074),
            ProfilePoint(r: 0.330, y: 0.106),
            ProfilePoint(r: 0.310, y: 0.138),
            ProfilePoint(r: 0.322, y: 0.172),
            ProfilePoint(r: 0.288, y: 0.215),
            ProfilePoint(r: 0.245, y: 0.268),
            // Tall slender waisted shaft
            ProfilePoint(r: 0.204, y: 0.375),
            ProfilePoint(r: 0.172, y: 0.525),
            ProfilePoint(r: 0.150, y: 0.700),
            ProfilePoint(r: 0.138, y: 0.875),
            ProfilePoint(r: 0.134, y: 0.985),
            // Prominent Staunton double collar
            ProfilePoint(r: 0.198, y: 1.022),
            ProfilePoint(r: 0.222, y: 1.048),
            ProfilePoint(r: 0.204, y: 1.076),
            ProfilePoint(r: 0.160, y: 1.096),
            ProfilePoint(r: 0.184, y: 1.120),
            ProfilePoint(r: 0.165, y: 1.145),
            // Flared royal coronet cup
            ProfilePoint(r: 0.182, y: 1.210),
            ProfilePoint(r: 0.214, y: 1.295),
            ProfilePoint(r: 0.246, y: 1.385),
            ProfilePoint(r: 0.262, y: 1.445),
            ProfilePoint(r: 0.248, y: 1.462),
            ProfilePoint(r: 0.218, y: 1.440),
            // Domed crown cushion
            ProfilePoint(r: 0.192, y: 1.478),
            ProfilePoint(r: 0.145, y: 1.522),
            ProfilePoint(r: 0.078, y: 1.552),
            ProfilePoint(r: 0.036, y: 1.565),
            // Central finial collar & orb
            ProfilePoint(r: 0.068, y: 1.595),
            ProfilePoint(r: 0.076, y: 1.630),
            ProfilePoint(r: 0.062, y: 1.662),
            ProfilePoint(r: 0.028, y: 1.678),
            ProfilePoint(r: 0.006, y: 1.685)
        ]

        var builder = MeshBuilder()
        builder.addLathe(profile: profile, radialSegments: segments, capBottom: true, capTop: true)

        // Add 8 royal coronet pearls/points arranged around the crown rim
        let pearlCount = 8
        let pearlRingRadius: Float = 0.248
        let pearlY: Float = 1.474
        let pearlRadius: Float = 0.044
        let sphereDetail: Int
        switch quality {
        case .low: sphereDetail = 6
        case .medium: sphereDetail = 10
        case .ultra: sphereDetail = 14
        }

        for i in 0..<pearlCount {
            let angle = Float(i) * (2.0 * Float.pi / Float(pearlCount))
            let px = pearlRingRadius * cos(angle)
            let pz = pearlRingRadius * sin(angle)
            builder.addSphere(
                center: SCNVector3(px, pearlY, pz),
                radius: pearlRadius,
                latSegments: sphereDetail,
                lonSegments: sphereDetail
            )
        }

        return builder.makeGeometry()
    }

    // MARK: - 5. King (Height ~1.90, Base Radius 0.38, Staunton Cross)

    private func buildKingGeometry(segments: Int) -> SCNGeometry {
        let profile: [ProfilePoint] = [
            ProfilePoint(r: 0.372, y: 0.000),
            ProfilePoint(r: 0.385, y: 0.036),
            ProfilePoint(r: 0.378, y: 0.080),
            ProfilePoint(r: 0.348, y: 0.115),
            ProfilePoint(r: 0.326, y: 0.148),
            ProfilePoint(r: 0.340, y: 0.186),
            ProfilePoint(r: 0.304, y: 0.232),
            ProfilePoint(r: 0.260, y: 0.288),
            // Noble tall tapered column
            ProfilePoint(r: 0.218, y: 0.400),
            ProfilePoint(r: 0.186, y: 0.565),
            ProfilePoint(r: 0.164, y: 0.760),
            ProfilePoint(r: 0.150, y: 0.950),
            ProfilePoint(r: 0.146, y: 1.075),
            // Imperial double collar
            ProfilePoint(r: 0.216, y: 1.112),
            ProfilePoint(r: 0.240, y: 1.142),
            ProfilePoint(r: 0.222, y: 1.172),
            ProfilePoint(r: 0.175, y: 1.196),
            ProfilePoint(r: 0.200, y: 1.224),
            ProfilePoint(r: 0.182, y: 1.250),
            // Imperial flared crown
            ProfilePoint(r: 0.198, y: 1.325),
            ProfilePoint(r: 0.232, y: 1.425),
            ProfilePoint(r: 0.266, y: 1.520),
            ProfilePoint(r: 0.258, y: 1.562),
            // Domed crown cap
            ProfilePoint(r: 0.218, y: 1.600),
            ProfilePoint(r: 0.155, y: 1.628),
            ProfilePoint(r: 0.075, y: 1.645),
            // Cross pedestal orb
            ProfilePoint(r: 0.054, y: 1.662),
            ProfilePoint(r: 0.068, y: 1.688),
            ProfilePoint(r: 0.048, y: 1.712),
            ProfilePoint(r: 0.010, y: 1.720)
        ]

        var builder = MeshBuilder()
        builder.addLathe(profile: profile, radialSegments: segments, capBottom: true, capTop: true)

        // Sculpted 3D Staunton Cross atop the King's crown (total height ~1.90)
        // Vertical post
        builder.addBox(
            center: SCNVector3(0, 1.800, 0),
            size: SCNVector3(0.064, 0.200, 0.056),
            rotationY: 0
        )
        // Horizontal crossbar
        builder.addBox(
            center: SCNVector3(0, 1.824, 0),
            size: SCNVector3(0.188, 0.058, 0.054),
            rotationY: 0
        )
        // Subtle flared cross caps on top & sides for authentic Staunton silhouette
        builder.addBox(
            center: SCNVector3(0, 1.894, 0),
            size: SCNVector3(0.078, 0.024, 0.064),
            rotationY: 0
        )
        builder.addBox(
            center: SCNVector3(-0.092, 1.824, 0),
            size: SCNVector3(0.024, 0.072, 0.062),
            rotationY: 0
        )
        builder.addBox(
            center: SCNVector3(0.092, 1.824, 0),
            size: SCNVector3(0.024, 0.072, 0.062),
            rotationY: 0
        )

        return builder.makeGeometry()
    }

    // MARK: - 6. Knight (Height ~1.32, Turned Pedestal + Chamfered SCNShape Horse Head + Accents)

    private func buildKnightBlueprint(segments: Int, quality: GraphicsQuality) -> PieceBlueprint {
        // 1. Turned Staunton circular pedestal base
        let pedestalProfile: [ProfilePoint] = [
            ProfilePoint(r: 0.335, y: 0.000),
            ProfilePoint(r: 0.345, y: 0.030),
            ProfilePoint(r: 0.338, y: 0.068),
            ProfilePoint(r: 0.312, y: 0.100),
            ProfilePoint(r: 0.292, y: 0.130),
            ProfilePoint(r: 0.304, y: 0.162),
            ProfilePoint(r: 0.270, y: 0.205),
            ProfilePoint(r: 0.232, y: 0.258),
            ProfilePoint(r: 0.214, y: 0.318),
            ProfilePoint(r: 0.228, y: 0.355),
            ProfilePoint(r: 0.210, y: 0.392),
            ProfilePoint(r: 0.185, y: 0.425),
            ProfilePoint(r: 0.010, y: 0.425)
        ]
        var pedestalBuilder = MeshBuilder()
        pedestalBuilder.addLathe(profile: pedestalProfile, radialSegments: segments, capBottom: true, capTop: true)
        let pedestalGeometry = pedestalBuilder.makeGeometry()

        // 2. Sculpted Staunton horse head via chamfered SCNShape
        let path = UIBezierPath()
        // Drawn in XY (+X = muzzle forward, +Y = up); rotated +90 deg around Y so muzzle faces -Z
        path.move(to: CGPoint(x: 0.16, y: 0.00))
        // Arched chest rising to throat latch
        path.addCurve(
            to: CGPoint(x: 0.13, y: 0.28),
            controlPoint1: CGPoint(x: 0.19, y: 0.10),
            controlPoint2: CGPoint(x: 0.13, y: 0.20)
        )
        // Chin tuck and jaw sweeping out toward muzzle
        path.addCurve(
            to: CGPoint(x: 0.29, y: 0.26),
            controlPoint1: CGPoint(x: 0.18, y: 0.33),
            controlPoint2: CGPoint(x: 0.24, y: 0.24)
        )
        // Rounded lower muzzle and nostril curve
        path.addCurve(
            to: CGPoint(x: 0.35, y: 0.36),
            controlPoint1: CGPoint(x: 0.34, y: 0.28),
            controlPoint2: CGPoint(x: 0.36, y: 0.32)
        )
        // Bridge of nose up to brow ridge
        path.addCurve(
            to: CGPoint(x: 0.17, y: 0.56),
            controlPoint1: CGPoint(x: 0.33, y: 0.43),
            controlPoint2: CGPoint(x: 0.22, y: 0.48)
        )
        // Forehead to front base of ears
        path.addCurve(
            to: CGPoint(x: 0.08, y: 0.72),
            controlPoint1: CGPoint(x: 0.15, y: 0.63),
            controlPoint2: CGPoint(x: 0.11, y: 0.68)
        )
        // Pointed Staunton ear peak
        path.addCurve(
            to: CGPoint(x: 0.02, y: 0.88),
            controlPoint1: CGPoint(x: 0.07, y: 0.79),
            controlPoint2: CGPoint(x: 0.05, y: 0.86)
        )
        // Back of ear down to poll/mane crest
        path.addCurve(
            to: CGPoint(x: -0.06, y: 0.74),
            controlPoint1: CGPoint(x: -0.02, y: 0.85),
            controlPoint2: CGPoint(x: -0.04, y: 0.79)
        )
        // Proudly arched Staunton mane sweeping smoothly down to back of pedestal
        path.addCurve(
            to: CGPoint(x: -0.24, y: 0.52),
            controlPoint1: CGPoint(x: -0.15, y: 0.72),
            controlPoint2: CGPoint(x: -0.22, y: 0.64)
        )
        path.addCurve(
            to: CGPoint(x: -0.25, y: 0.22),
            controlPoint1: CGPoint(x: -0.27, y: 0.40),
            controlPoint2: CGPoint(x: -0.27, y: 0.30)
        )
        path.addCurve(
            to: CGPoint(x: -0.17, y: 0.00),
            controlPoint1: CGPoint(x: -0.23, y: 0.12),
            controlPoint2: CGPoint(x: -0.20, y: 0.04)
        )
        path.close()

        switch quality {
        case .low: path.flatness = 0.06
        case .medium: path.flatness = 0.025
        case .ultra: path.flatness = 0.008
        }

        let headShape = SCNShape(path: path, extrusionDepth: 0.21)
        headShape.chamferRadius = 0.052
        headShape.chamferMode = .both

        let chamferCurve = UIBezierPath()
        chamferCurve.move(to: CGPoint(x: 0.0, y: 0.0))
        chamferCurve.addCurve(
            to: CGPoint(x: 1.0, y: 1.0),
            controlPoint1: CGPoint(x: 0.0, y: 0.65),
            controlPoint2: CGPoint(x: 0.35, y: 1.0)
        )
        headShape.chamferProfile = chamferCurve

        // 3. Sculpted 3D ear & cheek/mane accents so Knight has rich lateral volume from every angle
        var accentBuilder = MeshBuilder()
        let earDetail = quality == .low ? 6 : (quality == .medium ? 10 : 14)

        // Paired cheek fullness spheres blended into head flanks
        accentBuilder.addSphere(
            center: SCNVector3(-0.075, 0.90, -0.05),
            radius: 0.095,
            latSegments: earDetail,
            lonSegments: earDetail
        )
        accentBuilder.addSphere(
            center: SCNVector3(0.075, 0.90, -0.05),
            radius: 0.095,
            latSegments: earDetail,
            lonSegments: earDetail
        )

        // Sculpted twin ears slightly splayed on left/right of poll
        let earProfile: [ProfilePoint] = [
            ProfilePoint(r: 0.044, y: 0.00),
            ProfilePoint(r: 0.036, y: 0.06),
            ProfilePoint(r: 0.022, y: 0.12),
            ProfilePoint(r: 0.005, y: 0.17)
        ]
        var leftEarBuilder = MeshBuilder()
        leftEarBuilder.addLathe(profile: earProfile, radialSegments: max(8, segments / 3), capBottom: true, capTop: true)
        let earGeometry = leftEarBuilder.makeGeometry()

        // Sculpted mane crest notches running down the spine of the neck (+Z side after +90° Y rotation)
        let maneSegments: [(y: Float, z: Float, h: Float, d: Float)] = [
            (1.06, 0.16, 0.09, 0.07),
            (0.95, 0.22, 0.10, 0.075),
            (0.82, 0.25, 0.10, 0.08),
            (0.68, 0.25, 0.10, 0.08),
            (0.55, 0.22, 0.09, 0.075)
        ]
        for seg in maneSegments {
            accentBuilder.addBox(
                center: SCNVector3(0, seg.y, seg.z),
                size: SCNVector3(0.068, seg.h, seg.d),
                rotationY: 0
            )
        }

        let accentsGeometry = accentBuilder.makeGeometry()

        return PieceBlueprint(parts: [
            PiecePart(geometry: pedestalGeometry),
            // Mount head on pedestal (y = 0.405 so it seats solidly into the pedestal collar)
            // Rotating +pi/2 around Y turns +X muzzle to face -Z (forward for White)
            PiecePart(
                geometry: headShape,
                position: SCNVector3(0, 0.405, 0),
                eulerAngles: SCNVector3(0, Float.pi / 2.0, 0)
            ),
            PiecePart(geometry: accentsGeometry),
            PiecePart(
                geometry: earGeometry,
                position: SCNVector3(-0.058, 1.14, -0.02),
                eulerAngles: SCNVector3(-0.14, 0, 0.22)
            ),
            PiecePart(
                geometry: earGeometry,
                position: SCNVector3(0.058, 1.14, -0.02),
                eulerAngles: SCNVector3(-0.14, 0, -0.22)
            )
        ])
    }
}

// MARK: - Procedural Mesh Builder

private struct MeshBuilder {
    var vertices: [SCNVector3] = []
    var normals: [SCNVector3] = []
    var uvs: [CGPoint] = []
    var indices: [UInt32] = []

    /// Adds a surface of revolution around the Y axis with outward CCW triangles,
    /// smooth vertex normals (preserving sharp creases > ~52°), UVs, and optional caps.
    mutating func addLathe(
        profile: [PieceGeometryFactory.ProfilePoint],
        radialSegments: Int,
        capBottom: Bool,
        capTop: Bool,
        deform: ((Float, Float, Float) -> SCNVector3)? = nil
    ) {
        guard profile.count >= 2, radialSegments >= 3 else { return }

        // Compute arc length along profile for distortion-free V coordinates
        var arcLengths: [Float] = [0]
        var totalArc: Float = 0
        for i in 1..<profile.count {
            let dr = profile[i].r - profile[i - 1].r
            let dy = profile[i].y - profile[i - 1].y
            totalArc += sqrt(dr * dr + dy * dy)
            arcLengths.append(totalArc)
        }
        let invTotalArc: Float = totalArc > 1e-5 ? (1.0 / totalArc) : 1.0

        // Expand profile rings, duplicating rings at sharp corners so normals stay crisp
        struct ExpandedRing {
            let r: Float
            let y: Float
            let v: CGFloat
            let nr: Float
            let ny: Float
            let startsNewStrip: Bool
        }

        func segmentNormal(from a: PieceGeometryFactory.ProfilePoint, to b: PieceGeometryFactory.ProfilePoint) -> (Float, Float) {
            let dr = b.r - a.r
            let dy = b.y - a.y
            let len = sqrt(dr * dr + dy * dy)
            guard len > 1e-6 else { return (1, 0) }
            // Outward radial normal for upward profile
            return (dy / len, -dr / len)
        }

        var rings: [ExpandedRing] = []
        let creaseThreshold: Float = cos(52.0 * Float.pi / 180.0)

        for i in 0..<profile.count {
            let pt = profile[i]
            let vCoord = CGFloat(arcLengths[i] * invTotalArc)

            if i == 0 {
                let n = segmentNormal(from: profile[0], to: profile[1])
                rings.append(ExpandedRing(r: pt.r, y: pt.y, v: vCoord, nr: n.0, ny: n.1, startsNewStrip: true))
            } else if i == profile.count - 1 {
                let n = segmentNormal(from: profile[i - 1], to: profile[i])
                rings.append(ExpandedRing(r: pt.r, y: pt.y, v: vCoord, nr: n.0, ny: n.1, startsNewStrip: false))
            } else {
                let nPrev = segmentNormal(from: profile[i - 1], to: profile[i])
                let nNext = segmentNormal(from: profile[i], to: profile[i + 1])
                let dot = nPrev.0 * nNext.0 + nPrev.1 * nNext.1

                if dot < creaseThreshold {
                    // Sharp crease: finish previous strip with nPrev, begin new strip with nNext
                    rings.append(ExpandedRing(r: pt.r, y: pt.y, v: vCoord, nr: nPrev.0, ny: nPrev.1, startsNewStrip: false))
                    rings.append(ExpandedRing(r: pt.r, y: pt.y, v: vCoord, nr: nNext.0, ny: nNext.1, startsNewStrip: true))
                } else {
                    var nr = nPrev.0 + nNext.0
                    var ny = nPrev.1 + nNext.1
                    let len = sqrt(nr * nr + ny * ny)
                    if len > 1e-6 {
                        nr /= len
                        ny /= len
                    } else {
                        nr = 1
                        ny = 0
                    }
                    rings.append(ExpandedRing(r: pt.r, y: pt.y, v: vCoord, nr: nr, ny: ny, startsNewStrip: false))
                }
            }
        }

        let stride = radialSegments + 1
        let baseVertexIndex = vertices.count
        let startIndexCount = indices.count

        // Emit vertices for each ring
        for ring in rings {
            for j in 0...radialSegments {
                let u = Float(j) / Float(radialSegments)
                let theta = u * 2.0 * Float.pi
                let cosT = cos(theta)
                let sinT = sin(theta)

                let pos: SCNVector3
                if let deform = deform {
                    pos = deform(ring.r, ring.y, theta)
                } else {
                    pos = SCNVector3(ring.r * cosT, ring.y, ring.r * sinT)
                }
                let normal = SCNVector3(ring.nr * cosT, ring.ny, ring.nr * sinT)

                vertices.append(pos)
                normals.append(normal)
                uvs.append(CGPoint(x: CGFloat(u), y: ring.v))
            }
        }

        // Emit CCW outward triangle indices for connected ring pairs
        for rIdx in 0..<(rings.count - 1) {
            if rings[rIdx + 1].startsNewStrip {
                continue
            }
            let row0 = baseVertexIndex + rIdx * stride
            let row1 = baseVertexIndex + (rIdx + 1) * stride

            for j in 0..<radialSegments {
                let i00 = UInt32(row0 + j)
                let i10 = UInt32(row0 + j + 1)
                let i01 = UInt32(row1 + j)
                let i11 = UInt32(row1 + j + 1)

                indices.append(i00)
                indices.append(i01)
                indices.append(i11)

                indices.append(i00)
                indices.append(i11)
                indices.append(i10)
            }
        }

        // If a custom vertex deformation was applied (e.g. Bishop mitre slit),
        // recompute smooth vertex normals for the deformed mesh triangles
        if deform != nil {
            recomputeNormals(
                vertexRange: baseVertexIndex..<vertices.count,
                indexRange: startIndexCount..<indices.count,
                ringCount: rings.count,
                stride: stride
            )
        }

        // Bottom cap (normal pointing -Y)
        if capBottom, let first = profile.first, first.r > 1e-4 {
            let centerIndex = UInt32(vertices.count)
            vertices.append(SCNVector3(0, first.y, 0))
            normals.append(SCNVector3(0, -1, 0))
            uvs.append(CGPoint(x: 0.5, y: 0.5))

            let rimStart = UInt32(vertices.count)
            for j in 0...radialSegments {
                let theta = (Float(j) / Float(radialSegments)) * 2.0 * Float.pi
                let cosT = cos(theta)
                let sinT = sin(theta)
                vertices.append(SCNVector3(first.r * cosT, first.y, first.r * sinT))
                normals.append(SCNVector3(0, -1, 0))
                uvs.append(CGPoint(x: CGFloat(0.5 + 0.5 * cosT), y: CGFloat(0.5 + 0.5 * sinT)))
            }

            for j in 0..<radialSegments {
                indices.append(centerIndex)
                indices.append(rimStart + UInt32(j))
                indices.append(rimStart + UInt32(j + 1))
            }
        }

        // Top cap (normal pointing +Y)
        if capTop, let last = profile.last, last.r > 1e-4 {
            let centerIndex = UInt32(vertices.count)
            vertices.append(SCNVector3(0, last.y, 0))
            normals.append(SCNVector3(0, 1, 0))
            uvs.append(CGPoint(x: 0.5, y: 0.5))

            let rimStart = UInt32(vertices.count)
            for j in 0...radialSegments {
                let theta = (Float(j) / Float(radialSegments)) * 2.0 * Float.pi
                let cosT = cos(theta)
                let sinT = sin(theta)
                vertices.append(SCNVector3(last.r * cosT, last.y, last.r * sinT))
                normals.append(SCNVector3(0, 1, 0))
                uvs.append(CGPoint(x: CGFloat(0.5 + 0.5 * cosT), y: CGFloat(0.5 + 0.5 * sinT)))
            }

            for j in 0..<radialSegments {
                indices.append(centerIndex)
                indices.append(rimStart + UInt32(j + 1))
                indices.append(rimStart + UInt32(j))
            }
        }
    }

    /// Adds an axis-aligned box rotated around Y, with exact outward normals and UVs.
    mutating func addBox(center: SCNVector3, size: SCNVector3, rotationY: Float) {
        let hx = size.x * 0.5
        let hy = size.y * 0.5
        let hz = size.z * 0.5
        let cosR = cos(rotationY)
        let sinR = sin(rotationY)

        func transformPos(_ x: Float, _ y: Float, _ z: Float) -> SCNVector3 {
            SCNVector3(
                center.x + x * cosR + z * sinR,
                center.y + y,
                center.z - x * sinR + z * cosR
            )
        }

        func transformNormal(_ nx: Float, _ ny: Float, _ nz: Float) -> SCNVector3 {
            SCNVector3(
                nx * cosR + nz * sinR,
                ny,
                -nx * sinR + nz * cosR
            )
        }

        func addQuad(
            _ p0: (Float, Float, Float),
            _ p1: (Float, Float, Float),
            _ p2: (Float, Float, Float),
            _ p3: (Float, Float, Float),
            normal: (Float, Float, Float)
        ) {
            let base = UInt32(vertices.count)
            let n = transformNormal(normal.0, normal.1, normal.2)
            vertices.append(transformPos(p0.0, p0.1, p0.2))
            vertices.append(transformPos(p1.0, p1.1, p1.2))
            vertices.append(transformPos(p2.0, p2.1, p2.2))
            vertices.append(transformPos(p3.0, p3.1, p3.2))

            normals.append(n)
            normals.append(n)
            normals.append(n)
            normals.append(n)

            uvs.append(CGPoint(x: 0, y: 0))
            uvs.append(CGPoint(x: 1, y: 0))
            uvs.append(CGPoint(x: 1, y: 1))
            uvs.append(CGPoint(x: 0, y: 1))

            indices.append(base)
            indices.append(base + 1)
            indices.append(base + 2)

            indices.append(base)
            indices.append(base + 2)
            indices.append(base + 3)
        }

        // +Y top
        addQuad((-hx, hy, hz), (hx, hy, hz), (hx, hy, -hz), (-hx, hy, -hz), normal: (0, 1, 0))
        // -Y bottom
        addQuad((-hx, -hy, -hz), (hx, -hy, -hz), (hx, -hy, hz), (-hx, -hy, hz), normal: (0, -1, 0))
        // +Z front
        addQuad((-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz), normal: (0, 0, 1))
        // -Z back
        addQuad((hx, -hy, -hz), (-hx, -hy, -hz), (-hx, hy, -hz), (hx, hy, -hz), normal: (0, 0, -1))
        // +X right
        addQuad((hx, -hy, hz), (hx, -hy, -hz), (hx, hy, -hz), (hx, hy, hz), normal: (1, 0, 0))
        // -X left
        addQuad((-hx, -hy, -hz), (-hx, -hy, hz), (-hx, hy, hz), (-hx, hy, -hz), normal: (-1, 0, 0))
    }

    /// Adds a UV sphere with exact outward normals and CCW triangle winding.
    mutating func addSphere(
        center: SCNVector3,
        radius: Float,
        latSegments: Int,
        lonSegments: Int
    ) {
        let lats = max(4, latSegments)
        let lons = max(6, lonSegments)
        let base = vertices.count
        let stride = lons + 1

        for i in 0...lats {
            let v = Float(i) / Float(lats)
            let phi = v * Float.pi
            let sinPhi = sin(phi)
            let cosPhi = cos(phi)

            for j in 0...lons {
                let u = Float(j) / Float(lons)
                let theta = u * 2.0 * Float.pi
                let nx = sinPhi * cos(theta)
                let ny = cosPhi
                let nz = sinPhi * sin(theta)

                vertices.append(SCNVector3(
                    center.x + radius * nx,
                    center.y + radius * ny,
                    center.z + radius * nz
                ))
                normals.append(SCNVector3(nx, ny, nz))
                uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(1.0 - v)))
            }
        }

        for i in 0..<lats {
            let row0 = base + i * stride
            let row1 = base + (i + 1) * stride
            for j in 0..<lons {
                let i00 = UInt32(row0 + j)
                let i10 = UInt32(row0 + j + 1)
                let i01 = UInt32(row1 + j)
                let i11 = UInt32(row1 + j + 1)

                indices.append(i00)
                indices.append(i10)
                indices.append(i11)

                indices.append(i00)
                indices.append(i11)
                indices.append(i01)
            }
        }
    }

    private mutating func recomputeNormals(
        vertexRange: Range<Int>,
        indexRange: Range<Int>,
        ringCount: Int,
        stride: Int
    ) {
        var accum = [SIMD3<Float>](repeating: SIMD3<Float>(0, 0, 0), count: vertexRange.count)
        let startV = vertexRange.lowerBound

        var idx = indexRange.lowerBound
        while idx + 2 < indexRange.upperBound {
            let a = Int(indices[idx])
            let b = Int(indices[idx + 1])
            let c = Int(indices[idx + 2])
            idx += 3

            guard vertexRange.contains(a), vertexRange.contains(b), vertexRange.contains(c) else { continue }
            let va = SIMD3<Float>(vertices[a].x, vertices[a].y, vertices[a].z)
            let vb = SIMD3<Float>(vertices[b].x, vertices[b].y, vertices[b].z)
            let vc = SIMD3<Float>(vertices[c].x, vertices[c].y, vertices[c].z)
            let faceN = simd_cross(vb - va, vc - va)

            accum[a - startV] += faceN
            accum[b - startV] += faceN
            accum[c - startV] += faceN
        }

        // Stitch wrap-around seam (j = 0 and j = stride - 1) on every ring
        if stride >= 2 {
            for r in 0..<ringCount {
                let firstOffset = r * stride
                let lastOffset = firstOffset + stride - 1
                guard lastOffset < accum.count else { break }
                let combined = accum[firstOffset] + accum[lastOffset]
                accum[firstOffset] = combined
                accum[lastOffset] = combined
            }
        }

        for offset in 0..<vertexRange.count {
            let n = accum[offset]
            let len = simd_length(n)
            if len > 1e-6 {
                let unit = n / len
                normals[startV + offset] = SCNVector3(unit.x, unit.y, unit.z)
            }
        }
    }

    func makeGeometry() -> SCNGeometry {
        let vertexSource = SCNGeometrySource(vertices: vertices)
        let normalSource = SCNGeometrySource(normals: normals)
        let texcoordSource = SCNGeometrySource(textureCoordinates: uvs)

        let indexData = indices.withUnsafeBufferPointer { buffer in
            Data(buffer: buffer)
        }
        let element = SCNGeometryElement(
            data: indexData,
            primitiveType: .triangles,
            primitiveCount: indices.count / 3,
            bytesPerIndex: MemoryLayout<UInt32>.size
        )

        return SCNGeometry(sources: [vertexSource, normalSource, texcoordSource], elements: [element])
    }
}
