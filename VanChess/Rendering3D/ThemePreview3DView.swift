//
//  ThemePreview3DView.swift
//  Van Chess
//
//  Compact, non-interactive auto-rotating 3D diorama previewing a theme's
//  board squares, beveled frame, lighting, and Staunton King, Queen, Knight,
//  and Pawn pieces.
//

import SwiftUI
import SceneKit
import Combine
import ChessCore

struct ThemePreview3DView: UIViewRepresentable {
    let themeID: String
    let quality: GraphicsQuality

    init(themeID: String, quality: GraphicsQuality) {
        self.themeID = themeID
        self.quality = quality
    }

    func makeCoordinator() -> ThemePreviewCoordinator {
        ThemePreviewCoordinator()
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: nil)
        view.isUserInteractionEnabled = false
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.isJitteringEnabled = false
        context.coordinator.attach(to: view, themeID: themeID, quality: quality)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.update(themeID: themeID, quality: quality)
    }

    static func dismantleUIView(_ uiView: SCNView, coordinator: ThemePreviewCoordinator) {
        coordinator.pause()
        uiView.scene = nil
    }
}

final class ThemePreviewCoordinator {
    private let scene = SCNScene()
    private weak var scnView: SCNView?

    private let turntableNode = SCNNode()
    private let squaresNode = SCNNode()
    private let frameNode = SCNNode()
    private let piecesNode = SCNNode()

    private let ambientLightNode = SCNNode()
    private let keyLightNode = SCNNode()
    private let fillLightNode = SCNNode()
    private let rimLightNode = SCNNode()
    private let cameraNode = SCNNode()

    private var lightSquareNodes: [SCNNode] = []
    private var darkSquareNodes: [SCNNode] = []
    private var frameRailNodes: [SCNNode] = []
    private var frameAccentNodes: [SCNNode] = []
    private var pieceEntries: [(piece: Piece, node: SCNNode)] = []

    private var currentThemeID: String = ""
    private var currentQuality: GraphicsQuality = .low
    private var lifecycleCancellables: Set<AnyCancellable> = []

    init() {
        buildScene()
        setupLifecycle()
    }

    deinit {
        lifecycleCancellables.removeAll()
    }

    func attach(to view: SCNView, themeID: String, quality: GraphicsQuality) {
        self.scnView = view
        view.scene = scene
        view.pointOfView = cameraNode
        view.preferredFramesPerSecond = 30
        update(themeID: themeID, quality: quality, force: true)
    }

    func update(themeID: String, quality: GraphicsQuality, force: Bool = false) {
        let effectiveQuality: GraphicsQuality = (quality == .ultra) ? .medium : quality
        guard force || themeID != currentThemeID || effectiveQuality != currentQuality else { return }

        let qualityChanged = force || (effectiveQuality != currentQuality)
        currentThemeID = themeID
        currentQuality = effectiveQuality

        let theme = Theme3D.theme(for: themeID)
        let mats = MaterialLibrary.shared.materials(for: theme, quality: effectiveQuality)

        // Scene background & IBL
        scene.background.contents = theme.backgroundColor.uiColor
        scene.lightingEnvironment.contents = mats.environmentImage
        scene.lightingEnvironment.intensity = theme.environmentIntensity
        scnView?.backgroundColor = theme.backgroundColor.uiColor

        if let view = scnView {
            view.antialiasingMode = effectiveQuality == .low ? .none : .multisampling2X
        }

        // Lights
        let rig = theme.lighting
        ambientLightNode.light?.color = rig.ambientColor.uiColor
        ambientLightNode.light?.intensity = rig.ambientIntensity

        if let key = keyLightNode.light {
            key.color = rig.keyColor.uiColor
            key.intensity = rig.keyIntensity
            key.shadowColor = UIColor(white: 0, alpha: rig.keyShadowOpacity)
            let mapDim: CGFloat = effectiveQuality == .low ? 512 : 1024
            key.shadowMapSize = CGSize(width: mapDim, height: mapDim)
            key.shadowSampleCount = effectiveQuality == .low ? 1 : 6
            key.shadowRadius = effectiveQuality == .low ? 1.5 : 2.5
            keyLightNode.position = SCNVector3(3.5, 6.2, 4.2)
            keyLightNode.look(at: SCNVector3(0, 0.5, 0))
        }

        fillLightNode.light?.color = rig.fillColor.uiColor
        fillLightNode.light?.intensity = rig.fillIntensity
        fillLightNode.position = SCNVector3(-4.5, 4.0, 2.5)
        fillLightNode.look(at: SCNVector3(0, 0.5, 0))

        rimLightNode.light?.color = rig.rimColor.uiColor
        rimLightNode.light?.intensity = rig.rimIntensity
        rimLightNode.position = SCNVector3(-2.0, 4.5, -5.0)
        rimLightNode.look(at: SCNVector3(0, 0.5, 0))

        // Board & frame materials
        for node in lightSquareNodes { node.geometry?.materials = [mats.lightSquare] }
        for node in darkSquareNodes { node.geometry?.materials = [mats.darkSquare] }
        for node in frameRailNodes { node.geometry?.materials = [mats.frame] }
        for node in frameAccentNodes { node.geometry?.materials = [mats.frameAccent] }

        // Piece geometries & materials (isolated per preview so previews don't fight active game board materials)
        if qualityChanged || pieceEntries.isEmpty {
            rebuildPieces(themeMaterials: mats, quality: effectiveQuality)
        } else {
            for entry in pieceEntries {
                let mat = entry.piece.color == .white ? mats.whitePiece : mats.blackPiece
                for child in entry.node.childNodes {
                    child.geometry?.materials = [mat]
                }
            }
        }
    }

    func pause() {
        scene.isPaused = true
        scnView?.isPlaying = false
    }

    func resume() {
        scene.isPaused = false
        scnView?.isPlaying = true
    }

    // MARK: - Scene Construction

    private func buildScene() {
        scene.rootNode.addChildNode(turntableNode)
        turntableNode.addChildNode(squaresNode)
        turntableNode.addChildNode(frameNode)
        turntableNode.addChildNode(piecesNode)

        // Camera framing the 3x3 diorama cleanly
        let camera = SCNCamera()
        camera.fieldOfView = 34.0
        camera.zNear = 0.1
        camera.zFar = 40.0
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0.0, 3.65, 5.25)
        cameraNode.look(at: SCNVector3(0.0, 0.62, 0.0))
        scene.rootNode.addChildNode(cameraNode)

        // Lighting nodes
        let ambient = SCNLight()
        ambient.type = .ambient
        ambientLightNode.light = ambient
        scene.rootNode.addChildNode(ambientLightNode)

        let key = SCNLight()
        key.type = .directional
        key.castsShadow = true
        key.shadowMode = .forward
        key.orthographicScale = 2.6
        key.zNear = 0.5
        key.zFar = 16.0
        key.shadowBias = 0.008
        keyLightNode.light = key
        scene.rootNode.addChildNode(keyLightNode)

        let fill = SCNLight()
        fill.type = .directional
        fill.castsShadow = false
        fillLightNode.light = fill
        scene.rootNode.addChildNode(fillLightNode)

        let rim = SCNLight()
        rim.type = .directional
        rim.castsShadow = false
        rimLightNode.light = rim
        scene.rootNode.addChildNode(rimLightNode)

        // Build 3x3 board corner
        let lightGeo = SCNBox(width: 1.0, height: 0.14, length: 1.0, chamferRadius: 0.012)
        let darkGeo = SCNBox(width: 1.0, height: 0.14, length: 1.0, chamferRadius: 0.012)

        for gx in -1...1 {
            for gz in -1...1 {
                let isLight = ((gx + gz) & 1) == 0
                let node = SCNNode(geometry: isLight ? lightGeo : darkGeo)
                node.position = SCNVector3(Float(gx), -0.07, Float(gz))
                node.castsShadow = false
                squaresNode.addChildNode(node)
                if isLight {
                    lightSquareNodes.append(node)
                } else {
                    darkSquareNodes.append(node)
                }
            }
        }

        // Beveled pedestal base & corner frame border
        let backing = SCNBox(width: 3.12, height: 0.22, length: 3.12, chamferRadius: 0.02)
        let backingNode = SCNNode(geometry: backing)
        backingNode.position = SCNVector3(0, -0.22, 0)
        frameNode.addChildNode(backingNode)
        frameRailNodes.append(backingNode)

        let railNS = SCNBox(width: 3.56, height: 0.30, length: 0.26, chamferRadius: 0.04)
        let railEW = SCNBox(width: 0.26, height: 0.30, length: 3.04, chamferRadius: 0.04)
        let railPositions: [(SCNGeometry, SCNVector3)] = [
            (railNS, SCNVector3(0, -0.15, -1.65)),
            (railNS, SCNVector3(0, -0.15, 1.65)),
            (railEW, SCNVector3(-1.65, -0.15, 0)),
            (railEW, SCNVector3(1.65, -0.15, 0))
        ]
        for (geo, pos) in railPositions {
            let rail = SCNNode(geometry: geo)
            rail.position = pos
            frameNode.addChildNode(rail)
            frameRailNodes.append(rail)
        }

        let trimNS = SCNBox(width: 3.08, height: 0.024, length: 0.04, chamferRadius: 0.005)
        let trimEW = SCNBox(width: 0.04, height: 0.024, length: 3.08, chamferRadius: 0.005)
        let trimPositions: [(SCNGeometry, SCNVector3)] = [
            (trimNS, SCNVector3(0, -0.004, -1.52)),
            (trimNS, SCNVector3(0, -0.004, 1.52)),
            (trimEW, SCNVector3(-1.52, -0.004, 0)),
            (trimEW, SCNVector3(1.52, -0.004, 0))
        ]
        for (geo, pos) in trimPositions {
            let trim = SCNNode(geometry: geo)
            trim.position = pos
            frameNode.addChildNode(trim)
            frameAccentNodes.append(trim)
        }

        // Smooth continuous turntable auto-rotation
        turntableNode.eulerAngles.y = -0.35
        let spin = SCNAction.repeatForever(
            SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2.0, z: 0, duration: 18.0)
        )
        turntableNode.runAction(spin, forKey: "preview_spin")
    }

    private func rebuildPieces(themeMaterials: MaterialLibrary.ThemeMaterials, quality: GraphicsQuality) {
        for child in piecesNode.childNodes { child.removeFromParentNode() }
        pieceEntries.removeAll()

        // Showcase King, Queen, Knight, and Pawn across both White and Black materials
        let showcase: [(Piece, SCNVector3, Float)] = [
            (Piece(.king, .white), SCNVector3(-0.92, 0.0, -0.82), 0.0),
            (Piece(.queen, .black), SCNVector3(0.92, 0.0, -0.82), Float.pi),
            (Piece(.knight, .white), SCNVector3(-0.08, 0.0, 0.12), -0.45),
            (Piece(.pawn, .black), SCNVector3(0.88, 0.0, 0.88), Float.pi)
        ]

        for (piece, pos, yaw) in showcase {
            let baseBlueprint = PieceGeometryFactory.shared.baseBlueprint(for: piece.kind, quality: quality)
            let mat = piece.color == .white ? themeMaterials.whitePiece : themeMaterials.blackPiece
            let container = SCNNode()
            container.position = pos
            container.eulerAngles = SCNVector3(0, yaw, 0)

            for part in baseBlueprint.parts {
                let geoCopy = (part.geometry.copy() as? SCNGeometry) ?? part.geometry
                geoCopy.materials = [mat]
                let child = SCNNode(geometry: geoCopy)
                child.position = part.position
                child.eulerAngles = part.eulerAngles
                child.scale = part.scale
                child.castsShadow = true
                container.addChildNode(child)
            }

            piecesNode.addChildNode(container)
            pieceEntries.append((piece: piece, node: container))
        }
    }

    private func setupLifecycle() {
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.pause()
            }
            .store(in: &lifecycleCancellables)

        NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.resume()
            }
            .store(in: &lifecycleCancellables)
    }
}
