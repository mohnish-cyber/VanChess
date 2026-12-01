//
//  ChessSceneController.swift
//  Van Chess
//
//  Manages the interactive 3D SceneKit chess scene: beveled board, coordinate
//  labels, lighting rig, quality presets, spherical orbit camera, touch
//  gestures, visual highlights, parabolic piece animations, captured trays,
//  and authoritative reconciliation with BoardViewModel.
//

import SceneKit
import UIKit
import QuartzCore
import Combine
import simd
import ChessCore

final class ChessSceneController: NSObject, UIGestureRecognizerDelegate {
    let scene = SCNScene()

    private weak var scnView: SCNView?
    private weak var boundModel: BoardViewModel?
    private var cancellables: Set<AnyCancellable> = []
    private var lifecycleCancellables: Set<AnyCancellable> = []

    // Scene graph roots
    private let boardRootNode = SCNNode()
    private let squaresRootNode = SCNNode()
    private let frameRootNode = SCNNode()
    private let coordinatesRootNode = SCNNode()
    private let piecesRootNode = SCNNode()
    private let capturedRootNode = SCNNode()
    private let highlightsRootNode = SCNNode()
    private var tableNode = SCNNode()

    // Lights
    private let ambientLightNode = SCNNode()
    private let keyLightNode = SCNNode()
    private let fillLightNode = SCNNode()
    private let rimLightNode = SCNNode()

    // Camera hierarchy: target -> orbit (Y) -> pitch (-X) -> camera (Z = distance)
    private let cameraTargetNode = SCNNode()
    private let cameraOrbitNode = SCNNode()
    private let cameraPitchNode = SCNNode()
    private let cameraNode = SCNNode()

    // Camera state
    private let defaultElevation: Float = 50.0 * Float.pi / 180.0
    private let minElevation: Float = 15.0 * Float.pi / 180.0
    private let maxElevation: Float = 88.0 * Float.pi / 180.0
    private let defaultDistance: Float = 13.8
    private let minDistance: Float = 6.2
    private let maxDistance: Float = 21.0

    private var currentAzimuth: Float = 0.0
    private var currentElevation: Float = 50.0 * Float.pi / 180.0
    private var currentDistance: Float = 13.8
    private var isCinematicActive = false

    // Board & piece node tracking
    private var squareNodes: [Square: SCNNode] = [:]
    private var frameRailNodes: [SCNNode] = []
    private var frameAccentNodes: [SCNNode] = []
    private var pieceNodes: [Square: SCNNode] = [:]
    private var pieceRecords: [Square: Piece] = [:]
    private var capturedWhiteNodes: [SCNNode] = []
    private var capturedBlackNodes: [SCNNode] = []

    // Current theme & quality
    private var currentTheme: Theme3D = .classicWood
    private var currentQuality: GraphicsQuality = .medium
    private var currentMaterials: MaterialLibrary.ThemeMaterials

    // Selection & animation tracking
    private var highlightedSelectedSquare: Square?
    private var toppledKingSquare: Square?
    private var isAnimatingMove = false
    private var animationGeneration: Int = 0

    // Piece drag state
    private var draggedSquare: Square?
    private var draggedNode: SCNNode?
    private var lastPanPoint: CGPoint = .zero
    private var pinchStartDistance: Float = 13.8

    // Highlight container sub-nodes
    private let lastMoveHighlightNode = SCNNode()
    private let selectedHighlightNode = SCNNode()
    private let legalMovesHighlightNode = SCNNode()
    private let checkHighlightNode = SCNNode()
    private let hintHighlightNode = SCNNode()

    override init() {
        self.currentMaterials = MaterialLibrary.shared.materials(for: .classicWood, quality: .medium)
        super.init()
        buildSceneGraph()
        setupLifecycleObservers()
    }

    deinit {
        cancellables.removeAll()
        lifecycleCancellables.removeAll()
    }

    // MARK: - View Attachment & Binding

    func attach(to view: SCNView) {
        self.scnView = view
        view.scene = scene
        view.pointOfView = cameraNode
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.isJitteringEnabled = false
        view.backgroundColor = currentTheme.backgroundColor.uiColor

        installGestures(on: view)
        applyQuality(currentQuality)
        applyTheme(currentTheme, quality: currentQuality)
        handleLayoutChange(size: view.bounds.size)
    }

    func handleLayoutChange(size: CGSize) {
        guard size.width > 1, size.height > 1, let camera = cameraNode.camera else { return }
        if size.width < size.height {
            camera.projectionDirection = .horizontal
            camera.fieldOfView = 43.0
        } else {
            camera.projectionDirection = .vertical
            camera.fieldOfView = 39.0
        }
    }

    func bind(to model: BoardViewModel) {
        guard boundModel !== model else { return }
        cancellables.removeAll()
        boundModel = model

        currentQuality = model.graphicsQuality
        currentTheme = Theme3D.theme(for: model.themeID)
        currentMaterials = MaterialLibrary.shared.materials(for: currentTheme, quality: currentQuality)

        applyQuality(currentQuality)
        applyTheme(currentTheme, quality: currentQuality)
        coordinatesRootNode.isHidden = !model.showCoordinates

        // Set initial camera orientation immediately (no animation)
        currentAzimuth = defaultAzimuth(for: model.orientation)
        currentElevation = defaultElevation
        currentDistance = defaultDistance
        applyCameraTransform(animated: false)

        // Initial board population & highlights
        reconcileBoard(with: model.position, clearCaptures: true)
        updateAllHighlights(from: model)

        // Observe theme changes
        model.$themeID
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] themeID in
                guard let self = self else { return }
                let newTheme = Theme3D.theme(for: themeID)
                self.currentTheme = newTheme
                self.applyTheme(newTheme, quality: self.currentQuality)
                if let m = self.boundModel {
                    self.updateAllHighlights(from: m)
                }
            }
            .store(in: &cancellables)

        // Observe graphics quality changes
        model.$graphicsQuality
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] quality in
                guard let self = self else { return }
                self.currentQuality = quality
                self.applyQuality(quality)
                self.applyTheme(self.currentTheme, quality: quality)
                if let m = self.boundModel {
                    self.reconcileBoard(with: m.position, clearCaptures: false)
                    self.rebuildCapturedTrayMeshes()
                    self.updateSelectedPieceEffect(selectedSquare: m.selectedSquare)
                }
            }
            .store(in: &cancellables)

        // Observe coordinates toggle
        model.$showCoordinates
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] show in
                self?.coordinatesRootNode.isHidden = !show
            }
            .store(in: &cancellables)

        // Observe orientation changes for auto-camera
        model.$orientation
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] orientation in
                guard let self = self, let m = self.boundModel, m.autoCamera else { return }
                self.stopCinematic()
                let targetAzimuth = self.defaultAzimuth(for: orientation)
                self.currentAzimuth = self.shortestAngleTarget(from: self.currentAzimuth, to: targetAzimuth)
                self.applyCameraTransform(animated: true, duration: 0.55)
            }
            .store(in: &cancellables)

        // Observe position directly (fallback reconciliation when updated without a BoardEvent)
        model.$position
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] pos in
                DispatchQueue.main.async { [weak self] in
                    guard let self = self, !self.isAnimatingMove else { return }
                    if !self.matchesDisplayedPosition(pos) {
                        self.toppledKingSquare = nil
                        self.reconcileBoard(with: pos, clearCaptures: false)
                        if let m = self.boundModel {
                            self.updateSelectedPieceEffect(selectedSquare: m.selectedSquare)
                        }
                    }
                }
            }
            .store(in: &cancellables)

        // Observe highlight states
        model.$selectedSquare
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] selected in
                guard let self = self else { return }
                self.updateSelectedPieceEffect(selectedSquare: selected)
                self.updateSelectedSquareHighlight(selected)
            }
            .store(in: &cancellables)

        Publishers.CombineLatest3(model.$legalTargets, model.$captureTargets, model.$showLegalMoves)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] legal, captures, show in
                self?.updateLegalMoveHighlights(legalTargets: legal, captureTargets: captures, visible: show)
            }
            .store(in: &cancellables)

        model.$lastMove
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] move in
                self?.updateLastMoveHighlight(move)
            }
            .store(in: &cancellables)

        model.$checkSquare
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] sq in
                self?.updateCheckHighlight(sq)
            }
            .store(in: &cancellables)

        model.$hintMove
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hint in
                self?.updateHintHighlight(hint)
            }
            .store(in: &cancellables)

        // Observe animation events
        model.events
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                self?.handleBoardEvent(event)
            }
            .store(in: &cancellables)

        // Observe camera commands
        model.cameraCommands
            .receive(on: DispatchQueue.main)
            .sink { [weak self] command in
                self?.handleCameraCommand(command)
            }
            .store(in: &cancellables)
    }

    // MARK: - Scene Construction

    private func buildSceneGraph() {
        scene.rootNode.addChildNode(boardRootNode)
        boardRootNode.addChildNode(squaresRootNode)
        boardRootNode.addChildNode(frameRootNode)
        boardRootNode.addChildNode(coordinatesRootNode)
        boardRootNode.addChildNode(piecesRootNode)
        boardRootNode.addChildNode(capturedRootNode)
        boardRootNode.addChildNode(highlightsRootNode)

        highlightsRootNode.addChildNode(lastMoveHighlightNode)
        highlightsRootNode.addChildNode(selectedHighlightNode)
        highlightsRootNode.addChildNode(legalMovesHighlightNode)
        highlightsRootNode.addChildNode(checkHighlightNode)
        highlightsRootNode.addChildNode(hintHighlightNode)

        buildCameraRig()
        buildLights()
        buildBoardSquares()
        buildBoardFrame()
        buildCoordinateLabels()
        rebuildTableSurface(for: currentQuality)
    }

    private func buildCameraRig() {
        let camera = SCNCamera()
        camera.fieldOfView = 39.0
        camera.zNear = 0.2
        camera.zFar = 80.0
        camera.wantsExposureAdaptation = false
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0, currentDistance)

        cameraPitchNode.eulerAngles = SCNVector3(-currentElevation, 0, 0)
        cameraOrbitNode.eulerAngles = SCNVector3(0, currentAzimuth, 0)
        cameraTargetNode.position = SCNVector3(0, 0, 0)

        cameraPitchNode.addChildNode(cameraNode)
        cameraOrbitNode.addChildNode(cameraPitchNode)
        cameraTargetNode.addChildNode(cameraOrbitNode)
        scene.rootNode.addChildNode(cameraTargetNode)
    }

    private func buildLights() {
        let ambient = SCNLight()
        ambient.type = .ambient
        ambientLightNode.light = ambient
        scene.rootNode.addChildNode(ambientLightNode)

        let key = SCNLight()
        key.type = .directional
        key.castsShadow = true
        key.shadowMode = .forward
        key.orthographicScale = 6.8
        key.zNear = 1.0
        key.zFar = 30.0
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
    }

    private func buildBoardSquares() {
        let lightBox = SCNBox(width: 1.0, height: 0.14, length: 1.0, chamferRadius: 0.012)
        let darkBox = SCNBox(width: 1.0, height: 0.14, length: 1.0, chamferRadius: 0.012)
        lightBox.materials = [currentMaterials.lightSquare]
        darkBox.materials = [currentMaterials.darkSquare]

        for sq in Square.all {
            let geo = sq.isLight ? lightBox : darkBox
            let node = SCNNode(geometry: geo)
            node.name = "square_\(sq.index)"
            let pos = worldPosition(for: sq)
            node.position = SCNVector3(pos.x, -0.07, pos.z)
            // Subtle deterministic 180-deg flip breaks wood/marble tiling uniformity while keeping grain direction natural
            if ((sq.file * 3 + sq.rank * 5) & 1) == 1 {
                node.eulerAngles.y = Float.pi
            }
            node.castsShadow = false
            squaresRootNode.addChildNode(node)
            squareNodes[sq] = node
        }
    }

    private func buildBoardFrame() {
        // Solid backing base underneath the 8x8 playing field (prevents light leaks under glass squares)
        let backing = SCNBox(width: 8.16, height: 0.22, length: 8.16, chamferRadius: 0.01)
        backing.materials = [currentMaterials.frame]
        let backingNode = SCNNode(geometry: backing)
        backingNode.position = SCNVector3(0, -0.23, 0)
        backingNode.castsShadow = true
        frameRootNode.addChildNode(backingNode)
        frameRailNodes.append(backingNode)

        // 4 beveled outer frame rails around the 8.08 inner opening (outer span = 9.16)
        let railHeight: CGFloat = 0.34
        let railWidth: CGFloat = 0.54
        let longLength: CGFloat = 9.16
        let shortLength: CGFloat = 8.08
        let chamfer: CGFloat = 0.045
        let railY: Float = -Float(railHeight) * 0.5

        let northSouthGeo = SCNBox(width: longLength, height: railHeight, length: railWidth, chamferRadius: chamfer)
        northSouthGeo.materials = [currentMaterials.frame]

        let eastWestGeo = SCNBox(width: railWidth, height: railHeight, length: shortLength, chamferRadius: chamfer)
        eastWestGeo.materials = [currentMaterials.frame]

        let northRail = SCNNode(geometry: northSouthGeo)
        northRail.position = SCNVector3(0, railY, -4.31)
        northRail.castsShadow = true

        let southRail = SCNNode(geometry: northSouthGeo)
        southRail.position = SCNVector3(0, railY, 4.31)
        southRail.castsShadow = true

        let westRail = SCNNode(geometry: eastWestGeo)
        westRail.position = SCNVector3(-4.31, railY, 0)
        westRail.castsShadow = true

        let eastRail = SCNNode(geometry: eastWestGeo)
        eastRail.position = SCNVector3(4.31, railY, 0)
        eastRail.castsShadow = true

        for rail in [northRail, southRail, westRail, eastRail] {
            frameRootNode.addChildNode(rail)
            frameRailNodes.append(rail)
        }

        // Thin inlay accent trim lining the 8.0 playing field border
        let trimHeight: CGFloat = 0.025
        let trimThickness: CGFloat = 0.045
        let trimY: Float = -0.006

        let trimNSGeo = SCNBox(width: 8.10, height: trimHeight, length: trimThickness, chamferRadius: 0.005)
        trimNSGeo.materials = [currentMaterials.frameAccent]
        let trimEWGeo = SCNBox(width: trimThickness, height: trimHeight, length: 8.10, chamferRadius: 0.005)
        trimEWGeo.materials = [currentMaterials.frameAccent]

        let trimPositions: [(SCNGeometry, SCNVector3)] = [
            (trimNSGeo, SCNVector3(0, trimY, -4.025)),
            (trimNSGeo, SCNVector3(0, trimY, 4.025)),
            (trimEWGeo, SCNVector3(-4.025, trimY, 0)),
            (trimEWGeo, SCNVector3(4.025, trimY, 0))
        ]
        for (geo, pos) in trimPositions {
            let node = SCNNode(geometry: geo)
            node.position = pos
            node.castsShadow = false
            frameRootNode.addChildNode(node)
            frameAccentNodes.append(node)
        }
    }

    private func buildCoordinateLabels() {
        for child in coordinatesRootNode.childNodes {
            child.removeFromParentNode()
        }

        let files = ["a", "b", "c", "d", "e", "f", "g", "h"]
        let ranks = ["1", "2", "3", "4", "5", "6", "7", "8"]
        let labelSize: CGFloat = 0.32
        let labelY: Float = 0.004

        func makeLabelNode(text: String, position: SCNVector3, rotationY: Float) -> SCNNode {
            let plane = SCNPlane(width: labelSize, height: labelSize)
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            mat.diffuse.contents = MaterialLibrary.shared.makeCoordinateImage(
                text: text,
                color: currentTheme.coordinateTextColor
            )
            mat.writesToDepthBuffer = false
            mat.isDoubleSided = false
            plane.materials = [mat]

            let node = SCNNode(geometry: plane)
            node.position = position
            // Lay flat on frame top (+Y normal) and rotate for reader orientation
            node.eulerAngles = SCNVector3(-Float.pi / 2.0, rotationY, 0)
            node.castsShadow = false
            return node
        }

        // File labels a-h on south (White side) and north (Black side)
        for (idx, letter) in files.enumerated() {
            let x = Float(idx) - 3.5
            coordinatesRootNode.addChildNode(makeLabelNode(
                text: letter,
                position: SCNVector3(x, labelY, 4.30),
                rotationY: 0
            ))
            coordinatesRootNode.addChildNode(makeLabelNode(
                text: letter,
                position: SCNVector3(x, labelY, -4.30),
                rotationY: Float.pi
            ))
        }

        // Rank labels 1-8 on west (White side) and east (Black side)
        for (idx, digit) in ranks.enumerated() {
            let z = 3.5 - Float(idx)
            coordinatesRootNode.addChildNode(makeLabelNode(
                text: digit,
                position: SCNVector3(-4.30, labelY, z),
                rotationY: 0
            ))
            coordinatesRootNode.addChildNode(makeLabelNode(
                text: digit,
                position: SCNVector3(4.30, labelY, z),
                rotationY: Float.pi
            ))
        }
    }

    private func rebuildTableSurface(for quality: GraphicsQuality) {
        tableNode.removeFromParentNode()
        if quality == .ultra {
            let floor = SCNFloor()
            floor.reflectivity = currentTheme.atmosphere.floorReflectivity
            floor.reflectionFalloffStart = 0.0
            floor.reflectionFalloffEnd = 6.5
            floor.reflectionResolutionScaleFactor = 0.5
            floor.materials = [currentMaterials.table]
            let node = SCNNode(geometry: floor)
            node.position = SCNVector3(0, -0.34, 0)
            node.castsShadow = false
            tableNode = node
        } else {
            let slab = SCNBox(width: 48.0, height: 0.20, length: 48.0, chamferRadius: 0)
            slab.materials = [currentMaterials.table]
            let node = SCNNode(geometry: slab)
            node.position = SCNVector3(0, -0.44, 0)
            node.castsShadow = false
            tableNode = node
        }
        scene.rootNode.addChildNode(tableNode)
    }

    // MARK: - Theme & Quality Application

    private func applyQuality(_ quality: GraphicsQuality) {
        if let view = scnView {
            view.preferredFramesPerSecond = quality.preferredFPS
            switch quality {
            case .low:
                view.antialiasingMode = .none
            case .medium:
                view.antialiasingMode = .multisampling2X
            case .ultra:
                view.antialiasingMode = .multisampling4X
            }
        }

        if let keyLight = keyLightNode.light {
            switch quality {
            case .low:
                keyLight.shadowMapSize = CGSize(width: 1024, height: 1024)
                keyLight.shadowSampleCount = 1
                keyLight.shadowRadius = 1.5
            case .medium:
                keyLight.shadowMapSize = CGSize(width: 2048, height: 2048)
                keyLight.shadowSampleCount = 8
                keyLight.shadowRadius = 3.0
            case .ultra:
                keyLight.shadowMapSize = CGSize(width: 4096, height: 4096)
                keyLight.shadowSampleCount = 16
                keyLight.shadowRadius = 4.5
            }
        }

        if let camera = cameraNode.camera {
            switch quality {
            case .low, .medium:
                camera.wantsHDR = false
                camera.bloomIntensity = 0.0
                camera.screenSpaceAmbientOcclusionIntensity = 0.0
                camera.contrast = 0.0
                camera.saturation = 1.0
                camera.exposureOffset = 0.0
            case .ultra:
                camera.wantsHDR = true
                camera.wantsExposureAdaptation = false
                camera.bloomIntensity = currentTheme.atmosphere.bloomIntensity
                camera.bloomThreshold = currentTheme.atmosphere.bloomThreshold
                camera.bloomBlurRadius = currentTheme.atmosphere.bloomBlurRadius
                camera.exposureOffset = currentTheme.atmosphere.exposureOffset
                camera.contrast = currentTheme.atmosphere.contrast
                camera.saturation = currentTheme.atmosphere.saturation
                camera.screenSpaceAmbientOcclusionIntensity = 0.55
                camera.screenSpaceAmbientOcclusionRadius = 0.45
                camera.screenSpaceAmbientOcclusionBias = 0.04
                camera.screenSpaceAmbientOcclusionDepthThreshold = 0.25
                camera.screenSpaceAmbientOcclusionNormalThreshold = 0.35
            }
        }

        rebuildTableSurface(for: quality)
    }

    private func applyTheme(_ theme: Theme3D, quality: GraphicsQuality) {
        let mats = MaterialLibrary.shared.materials(for: theme, quality: quality)
        currentMaterials = mats

        // Environment map & background
        scene.background.contents = theme.backgroundColor.uiColor
        scene.lightingEnvironment.contents = mats.environmentImage
        scene.lightingEnvironment.intensity = theme.environmentIntensity
        scnView?.backgroundColor = theme.backgroundColor.uiColor

        // Lights
        let rig = theme.lighting
        if let ambient = ambientLightNode.light {
            ambient.color = rig.ambientColor.uiColor
            ambient.intensity = rig.ambientIntensity
        }
        if let key = keyLightNode.light {
            key.color = rig.keyColor.uiColor
            key.intensity = rig.keyIntensity
            key.shadowColor = UIColor(white: 0, alpha: rig.keyShadowOpacity)
            keyLightNode.position = SCNVector3(rig.keyPosition.x, rig.keyPosition.y, rig.keyPosition.z)
            keyLightNode.look(at: SCNVector3(0, 0, 0))
        }
        if let fill = fillLightNode.light {
            fill.color = rig.fillColor.uiColor
            fill.intensity = rig.fillIntensity
            fillLightNode.position = SCNVector3(rig.fillPosition.x, rig.fillPosition.y, rig.fillPosition.z)
            fillLightNode.look(at: SCNVector3(0, 0, 0))
        }
        if let rim = rimLightNode.light {
            rim.color = rig.rimColor.uiColor
            rim.intensity = rig.rimIntensity
            rimLightNode.position = SCNVector3(rig.rimPosition.x, rig.rimPosition.y, rig.rimPosition.z)
            rimLightNode.look(at: SCNVector3(0, 0, 0))
        }

        // Ultra HDR atmosphere
        if quality == .ultra, let camera = cameraNode.camera {
            camera.bloomIntensity = theme.atmosphere.bloomIntensity
            camera.bloomThreshold = theme.atmosphere.bloomThreshold
            camera.bloomBlurRadius = theme.atmosphere.bloomBlurRadius
            camera.exposureOffset = theme.atmosphere.exposureOffset
            camera.contrast = theme.atmosphere.contrast
            camera.saturation = theme.atmosphere.saturation
        }

        // Update board squares (shared light/dark boxes)
        for (sq, node) in squareNodes {
            node.geometry?.materials = [sq.isLight ? mats.lightSquare : mats.darkSquare]
        }

        // Update frame rails & inlay accent
        for rail in frameRailNodes {
            rail.geometry?.materials = [mats.frame]
        }
        for accent in frameAccentNodes {
            accent.geometry?.materials = [mats.frameAccent]
        }

        // Update table & floor reflectivity
        tableNode.geometry?.materials = [mats.table]
        if let floor = tableNode.geometry as? SCNFloor {
            floor.reflectivity = theme.atmosphere.floorReflectivity
        }

        // Refresh coordinate label colors
        buildCoordinateLabels()

        // Update shared piece materials
        PieceGeometryFactory.shared.updateMaterial(mats.whitePiece, for: .white, quality: quality)
        PieceGeometryFactory.shared.updateMaterial(mats.blackPiece, for: .black, quality: quality)

        // Ensure all active piece nodes and captured tray nodes reflect the new materials
        for (sq, piece) in pieceRecords {
            if let node = pieceNodes[sq] {
                let mat = piece.color == .white ? mats.whitePiece : mats.blackPiece
                PieceGeometryFactory.shared.applySharedBlueprint(
                    to: node,
                    piece: piece,
                    quality: quality,
                    material: mat
                )
            }
        }
        rebuildCapturedTrayMeshes()

        if let sel = highlightedSelectedSquare {
            highlightedSelectedSquare = nil
            updateSelectedPieceEffect(selectedSquare: sel)
        }
    }

    // MARK: - Board Position Reconciliation

    func worldPosition(for square: Square) -> SCNVector3 {
        SCNVector3(Float(square.file) - 3.5, 0.0, 3.5 - Float(square.rank))
    }

    private func square(atWorldPoint point: SCNVector3) -> Square? {
        let file = Int(floor(point.x + 4.0))
        let rank = Int(floor(4.0 - point.z))
        guard (0..<8).contains(file), (0..<8).contains(rank) else { return nil }
        return Square(file: file, rank: rank)
    }

    private func matchesDisplayedPosition(_ position: Position) -> Bool {
        for sq in Square.all {
            if pieceRecords[sq] != position[sq] {
                return false
            }
        }
        return true
    }

    private func reconcileBoard(with position: Position, clearCaptures: Bool) {
        if clearCaptures {
            clearCapturedTrays()
        }

        for sq in Square.all {
            let expected = position[sq]
            let existingPiece = pieceRecords[sq]
            let existingNode = pieceNodes[sq]

            if let piece = expected {
                if let node = existingNode, existingPiece == piece {
                    // Preserve checkmated toppled king posture until reset
                    if toppledKingSquare != sq {
                        node.removeAllActions()
                        node.position = worldPosition(for: sq)
                        node.eulerAngles = SCNVector3(0, defaultYaw(for: piece), 0)
                        node.scale = SCNVector3(1, 1, 1)
                        node.opacity = 1.0
                    }
                    let mat = piece.color == .white ? currentMaterials.whitePiece : currentMaterials.blackPiece
                    PieceGeometryFactory.shared.applySharedBlueprint(
                        to: node,
                        piece: piece,
                        quality: currentQuality,
                        material: mat
                    )
                } else {
                    existingNode?.removeFromParentNode()
                    let newNode = createPieceNode(piece: piece, at: sq)
                    piecesRootNode.addChildNode(newNode)
                    pieceNodes[sq] = newNode
                    pieceRecords[sq] = piece
                }
            } else {
                existingNode?.removeFromParentNode()
                pieceNodes[sq] = nil
                pieceRecords[sq] = nil
            }
        }
    }

    private func createPieceNode(piece: Piece, at square: Square) -> SCNNode {
        let mat = piece.color == .white ? currentMaterials.whitePiece : currentMaterials.blackPiece
        let node = PieceGeometryFactory.shared.makePieceNode(
            piece: piece,
            quality: currentQuality,
            material: mat
        )
        node.name = "piece_\(square.index)"
        node.position = worldPosition(for: square)
        node.eulerAngles = SCNVector3(0, defaultYaw(for: piece), 0)
        return node
    }

    private func defaultYaw(for piece: Piece) -> Float {
        // White knights/bishops face -Z (toward rank 8); Black pieces rotate 180 deg to face +Z
        piece.color == .white ? 0.0 : Float.pi
    }

    // MARK: - Board Events & Animations

    private func handleBoardEvent(_ event: BoardEvent) {
        switch event {
        case .reset(let position):
            animationGeneration &+= 1
            isAnimatingMove = false
            toppledKingSquare = nil
            stopCinematic()
            clearSelectionVisualState()
            reconcileBoard(with: position, clearCaptures: true)
            if let m = boundModel {
                updateAllHighlights(from: m)
            }

        case .moveApplied(let details, let resulting):
            toppledKingSquare = nil
            animateMove(details: details, resulting: resulting)

        case .illegalAttempt(let square):
            animateIllegalShake(at: square)

        case .checkmate(let kingSquare, _):
            toppledKingSquare = kingSquare
            animateCheckmateTopple(at: kingSquare)
            if let m = boundModel, m.autoCamera {
                handleCameraCommand(.cinematic(kingSquare))
            }
        }
    }

    private func moveDuration() -> TimeInterval {
        let speed = boundModel?.animationSpeed ?? 1.0
        guard speed > 0.001 else { return 0.0 }
        return 0.34 / max(0.25, speed)
    }

    private func animateMove(details: MoveDetails, resulting: Position) {
        let duration = moveDuration()
        animationGeneration &+= 1
        let gen = animationGeneration

        clearSelectionVisualState()

        if duration <= 0.001 {
            isAnimatingMove = false
            if let captured = details.captured {
                addCapturedPieceToTray(captured, animatedFrom: nil)
            }
            reconcileBoard(with: resulting, clearCaptures: false)
            return
        }

        // Ensure starting piece exists at details.move.from; if scene diverged, reconcile cleanly
        guard let movingNode = pieceNodes[details.move.from] else {
            isAnimatingMove = false
            reconcileBoard(with: resulting, clearCaptures: false)
            return
        }

        isAnimatingMove = true
        movingNode.removeAllActions()

        // 1. Handle captured piece (supports both standard capture & en passant via capturedSquare)
        if let capturedPiece = details.captured {
            let capSq = details.capturedSquare ?? details.move.to
            if let capNode = pieceNodes[capSq] {
                pieceNodes[capSq] = nil
                pieceRecords[capSq] = nil
                animateCapturedPieceToTray(node: capNode, piece: capturedPiece, duration: duration)
            } else {
                addCapturedPieceToTray(capturedPiece, animatedFrom: nil)
            }
        }

        // 2. Update tracking maps for moving piece
        pieceNodes[details.move.from] = nil
        pieceRecords[details.move.from] = nil
        let finalKind = details.promotion ?? details.piece.kind
        let finalPiece = Piece(finalKind, details.piece.color)
        pieceNodes[details.move.to] = movingNode
        pieceRecords[details.move.to] = finalPiece
        movingNode.name = "piece_\(details.move.to.index)"

        // 3. Parabolic glide (higher arc for Knight)
        let startPos = movingNode.position
        let endPos = worldPosition(for: details.move.to)
        let arcHeight: Float = details.piece.kind == .knight ? 1.15 : 0.34
        let glide = makeParabolicAction(from: startPos, to: endPos, arcHeight: arcHeight, duration: duration)

        // 4. Castling rook animation
        if details.isCastling,
           let rookFrom = details.rookFrom,
           let rookTo = details.rookTo,
           let rookNode = pieceNodes[rookFrom] {
            let rookPiece = Piece(.rook, details.piece.color)
            pieceNodes[rookFrom] = nil
            pieceRecords[rookFrom] = nil
            pieceNodes[rookTo] = rookNode
            pieceRecords[rookTo] = rookPiece
            rookNode.name = "piece_\(rookTo.index)"
            rookNode.removeAllActions()
            let rookGlide = makeParabolicAction(
                from: rookNode.position,
                to: worldPosition(for: rookTo),
                arcHeight: 0.52,
                duration: duration * 1.08
            )
            rookNode.runAction(rookGlide, forKey: "castle_rook")
        }

        // 5. Run main move action and handle promotion swap + final reconciliation
        let completion = SCNAction.run { [weak self] _ in
            DispatchQueue.main.async {
                guard let self = self, self.animationGeneration == gen else { return }
                self.isAnimatingMove = false
                let authoritative = self.boundModel?.position ?? resulting
                self.reconcileBoard(with: authoritative, clearCaptures: false)
                if details.promotion != nil, let promotedNode = self.pieceNodes[details.move.to] {
                    let popUp = SCNAction.scale(to: 1.16, duration: 0.10)
                    popUp.timingMode = .easeOut
                    let popDown = SCNAction.scale(to: 1.0, duration: 0.12)
                    popDown.timingMode = .easeIn
                    promotedNode.runAction(SCNAction.sequence([popUp, popDown]), forKey: "promotion_pop")
                }
                if let m = self.boundModel {
                    self.updateSelectedPieceEffect(selectedSquare: m.selectedSquare)
                }
            }
        }

        movingNode.runAction(SCNAction.sequence([glide, completion]), forKey: "move_piece")
    }

    private func makeParabolicAction(
        from start: SCNVector3,
        to end: SCNVector3,
        arcHeight: Float,
        duration: TimeInterval
    ) -> SCNAction {
        let safeDuration = max(0.02, duration)
        return SCNAction.customAction(duration: safeDuration) { node, elapsedTime in
            let rawT = min(max(Float(elapsedTime) / Float(safeDuration), 0.0), 1.0)
            // Smoothstep easing for natural acceleration and landing
            let t = rawT * rawT * (3.0 - 2.0 * rawT)
            let x = start.x + (end.x - start.x) * t
            let z = start.z + (end.z - start.z) * t
            let baseY = start.y + (end.y - start.y) * t
            let lift = 4.0 * arcHeight * rawT * (1.0 - rawT)
            node.position = SCNVector3(x, baseY + lift, z)
        }
    }

    private func animateIllegalShake(at square: Square) {
        guard let node = pieceNodes[square] else { return }
        let baseX = worldPosition(for: square).x
        let y = node.position.y
        let z = worldPosition(for: square).z
        let shake = SCNAction.sequence([
            SCNAction.move(to: SCNVector3(baseX - 0.11, y, z), duration: 0.045),
            SCNAction.move(to: SCNVector3(baseX + 0.11, y, z), duration: 0.055),
            SCNAction.move(to: SCNVector3(baseX - 0.07, y, z), duration: 0.050),
            SCNAction.move(to: SCNVector3(baseX + 0.05, y, z), duration: 0.045),
            SCNAction.move(to: SCNVector3(baseX, y, z), duration: 0.045)
        ])
        node.runAction(shake, forKey: "illegal_shake")
    }

    private func animateCheckmateTopple(at kingSquare: Square) {
        guard let kingNode = pieceNodes[kingSquare] else { return }
        let duration = max(0.38, moveDuration() * 1.45)
        let pos = worldPosition(for: kingSquare)
        let tipDirection: Float = kingSquare.file < 4 ? 1.0 : -1.0

        let tilt = SCNAction.rotateTo(
            x: 0.15,
            y: CGFloat(kingNode.eulerAngles.y),
            z: CGFloat(tipDirection * 1.44),
            duration: duration,
            usesShortestUnitArc: true
        )
        tilt.timingMode = .easeIn

        let settle = SCNAction.move(
            to: SCNVector3(pos.x - tipDirection * 0.16, 0.24, pos.z),
            duration: duration
        )
        settle.timingMode = .easeIn

        kingNode.runAction(SCNAction.group([tilt, settle]), forKey: "checkmate_topple")
    }

    // MARK: - Captured Piece Trays

    private func capturedTraySlotPosition(for capturedPiece: Piece, index: Int) -> SCNVector3 {
        // White pieces captured by Black sit neatly on the right (+X);
        // Black pieces captured by White sit neatly on the left (-X).
        let isCapturedWhite = capturedPiece.color == .white
        let col = index / 8
        let row = index % 8
        let xSign: Float = isCapturedWhite ? 1.0 : -1.0
        let x = xSign * (5.25 + Float(col) * 0.72)
        let z = isCapturedWhite ? (-3.15 + Float(row) * 0.90) : (3.15 - Float(row) * 0.90)
        return SCNVector3(x, -0.34, z)
    }

    private func animateCapturedPieceToTray(node: SCNNode, piece: Piece, duration: TimeInterval) {
        node.removeAllActions()
        node.name = "captured_\(piece.color.rawValue)_\(piece.kind.rawValue)"
        node.removeFromParentNode()
        capturedRootNode.addChildNode(node)

        let trayIndex: Int
        if piece.color == .white {
            trayIndex = capturedWhiteNodes.count
            capturedWhiteNodes.append(node)
        } else {
            trayIndex = capturedBlackNodes.count
            capturedBlackNodes.append(node)
        }

        let targetPos = capturedTraySlotPosition(for: piece, index: trayIndex)
        let tipAction = SCNAction.rotateBy(x: 0, y: 0, z: piece.color == .white ? -0.55 : 0.55, duration: duration * 0.35)
        let fadeOut = SCNAction.fadeOpacity(to: 0.20, duration: duration * 0.35)
        let phase1 = SCNAction.group([tipAction, fadeOut])

        let placeInTray = SCNAction.run { n in
            n.position = targetPos
            n.eulerAngles = SCNVector3(0, piece.color == .white ? 0 : Float.pi, 0)
            n.scale = SCNVector3(0.76, 0.76, 0.76)
        }
        let fadeIn = SCNAction.fadeOpacity(to: 1.0, duration: duration * 0.45)

        node.runAction(SCNAction.sequence([phase1, placeInTray, fadeIn]), forKey: "capture_tray")
    }

    private func addCapturedPieceToTray(_ piece: Piece, animatedFrom: SCNVector3?) {
        let mat = piece.color == .white ? currentMaterials.whitePiece : currentMaterials.blackPiece
        let node = PieceGeometryFactory.shared.makePieceNode(
            piece: piece,
            quality: currentQuality,
            material: mat
        )
        node.name = "captured_\(piece.color.rawValue)_\(piece.kind.rawValue)"
        let trayIndex: Int
        if piece.color == .white {
            trayIndex = capturedWhiteNodes.count
            capturedWhiteNodes.append(node)
        } else {
            trayIndex = capturedBlackNodes.count
            capturedBlackNodes.append(node)
        }
        node.position = capturedTraySlotPosition(for: piece, index: trayIndex)
        node.eulerAngles = SCNVector3(0, defaultYaw(for: piece), 0)
        node.scale = SCNVector3(0.76, 0.76, 0.76)
        capturedRootNode.addChildNode(node)
    }

    private func clearCapturedTrays() {
        for node in capturedWhiteNodes { node.removeFromParentNode() }
        for node in capturedBlackNodes { node.removeFromParentNode() }
        capturedWhiteNodes.removeAll()
        capturedBlackNodes.removeAll()
    }

    private func rebuildCapturedTrayMeshes() {
        let allCaptured = capturedWhiteNodes + capturedBlackNodes
        for node in allCaptured {
            guard let name = node.name else { continue }
            let comps = name.split(separator: "_")
            guard comps.count == 3,
                  let color = PieceColor(rawValue: String(comps[1])),
                  let kind = PieceKind(rawValue: String(comps[2])) else { continue }
            let piece = Piece(kind, color)
            let mat = color == .white ? currentMaterials.whitePiece : currentMaterials.blackPiece
            PieceGeometryFactory.shared.applySharedBlueprint(
                to: node,
                piece: piece,
                quality: currentQuality,
                material: mat
            )
        }
    }

    // MARK: - Visual Highlights

    private func updateAllHighlights(from model: BoardViewModel) {
        updateSelectedPieceEffect(selectedSquare: model.selectedSquare)
        updateSelectedSquareHighlight(model.selectedSquare)
        updateLegalMoveHighlights(
            legalTargets: model.legalTargets,
            captureTargets: model.captureTargets,
            visible: model.showLegalMoves
        )
        updateLastMoveHighlight(model.lastMove)
        updateCheckHighlight(model.checkSquare)
        updateHintHighlight(model.hintMove)
    }

    private func clearSelectionVisualState() {
        if let prevSq = highlightedSelectedSquare {
            restorePieceFromSelection(at: prevSq)
            highlightedSelectedSquare = nil
        }
    }

    private func restorePieceFromSelection(at square: Square) {
        guard let node = pieceNodes[square], let piece = pieceRecords[square] else { return }
        node.removeAction(forKey: "selected_hover")
        let baseMat = piece.color == .white ? currentMaterials.whitePiece : currentMaterials.blackPiece
        PieceGeometryFactory.shared.applySharedBlueprint(
            to: node,
            piece: piece,
            quality: currentQuality,
            material: baseMat
        )
        if !isAnimatingMove && draggedSquare != square && toppledKingSquare != square {
            let drop = SCNAction.move(to: worldPosition(for: square), duration: 0.14)
            drop.timingMode = .easeOut
            node.runAction(drop, forKey: "selected_drop")
        }
    }

    private func updateSelectedPieceEffect(selectedSquare: Square?) {
        if let prev = highlightedSelectedSquare, prev != selectedSquare {
            restorePieceFromSelection(at: prev)
        }
        highlightedSelectedSquare = selectedSquare

        guard let sq = selectedSquare,
              let node = pieceNodes[sq],
              let piece = pieceRecords[sq],
              !isAnimatingMove else { return }

        // Clone material with subtle emissive glow on an isolated geometry copy
        let baseMat = piece.color == .white ? currentMaterials.whitePiece : currentMaterials.blackPiece
        if let glowMat = baseMat.copy() as? SCNMaterial {
            let c = currentTheme.selectedColor
            glowMat.emission.contents = UIColor(red: c.r * 0.36, green: c.g * 0.36, blue: c.b * 0.36, alpha: 1.0)
            PieceGeometryFactory.shared.applyIsolatedMaterial(glowMat, to: node)
        }

        // Gentle lift & hover bob
        if draggedSquare != sq {
            node.removeAction(forKey: "selected_drop")
            let base = worldPosition(for: sq)
            let lift = SCNAction.move(to: SCNVector3(base.x, 0.26, base.z), duration: 0.15)
            lift.timingMode = .easeOut
            let bobUp = SCNAction.move(to: SCNVector3(base.x, 0.32, base.z), duration: 0.75)
            bobUp.timingMode = .easeInEaseOut
            let bobDown = SCNAction.move(to: SCNVector3(base.x, 0.24, base.z), duration: 0.75)
            bobDown.timingMode = .easeInEaseOut
            let hover = SCNAction.repeatForever(SCNAction.sequence([bobUp, bobDown]))
            node.runAction(SCNAction.sequence([lift, hover]), forKey: "selected_hover")
        }
    }

    private func updateSelectedSquareHighlight(_ square: Square?) {
        for child in selectedHighlightNode.childNodes { child.removeFromParentNode() }
        guard let sq = square else { return }

        let mat = MaterialLibrary.shared.makeHighlightMaterial(
            color: currentTheme.selectedColor,
            emissionBoost: 0.90,
            opacity: 0.75
        )
        let pad = SCNBox(width: 0.94, height: 0.012, length: 0.94, chamferRadius: 0.004)
        pad.materials = [mat]
        let pos = worldPosition(for: sq)
        let node = SCNNode(geometry: pad)
        node.position = SCNVector3(pos.x, 0.007, pos.z)
        node.castsShadow = false
        selectedHighlightNode.addChildNode(node)
    }

    private func updateLegalMoveHighlights(
        legalTargets: Set<Square>,
        captureTargets: Set<Square>,
        visible: Bool
    ) {
        for child in legalMovesHighlightNode.childNodes { child.removeFromParentNode() }
        guard visible else { return }

        let quietSquares = legalTargets.subtracting(captureTargets)
        if !quietSquares.isEmpty {
            let dotGeo = SCNCylinder(radius: 0.15, height: 0.022)
            dotGeo.radialSegmentCount = currentQuality == .low ? 16 : 28
            dotGeo.materials = [MaterialLibrary.shared.makeHighlightMaterial(
                color: currentTheme.legalDotColor,
                emissionBoost: 0.85,
                opacity: 0.86
            )]

            for sq in quietSquares {
                let pos = worldPosition(for: sq)
                let dotNode = SCNNode(geometry: dotGeo)
                dotNode.position = SCNVector3(pos.x, 0.015, pos.z)
                dotNode.castsShadow = false
                legalMovesHighlightNode.addChildNode(dotNode)
            }
        }

        if !captureTargets.isEmpty {
            let ringGeo = SCNTorus(ringRadius: 0.41, pipeRadius: 0.044)
            ringGeo.ringSegmentCount = currentQuality == .low ? 20 : 36
            ringGeo.pipeSegmentCount = currentQuality == .low ? 8 : 14
            ringGeo.materials = [MaterialLibrary.shared.makeHighlightMaterial(
                color: currentTheme.captureRingColor,
                emissionBoost: 0.95,
                opacity: 0.90
            )]

            for sq in captureTargets {
                let pos = worldPosition(for: sq)
                let ringNode = SCNNode(geometry: ringGeo)
                ringNode.position = SCNVector3(pos.x, 0.028, pos.z)
                ringNode.castsShadow = false
                legalMovesHighlightNode.addChildNode(ringNode)
            }
        }
    }

    private func updateLastMoveHighlight(_ move: Move?) {
        for child in lastMoveHighlightNode.childNodes { child.removeFromParentNode() }
        guard let move = move else { return }

        let pad = SCNBox(width: 0.96, height: 0.008, length: 0.96, chamferRadius: 0.002)
        pad.materials = [MaterialLibrary.shared.makeHighlightMaterial(
            color: currentTheme.lastMoveColor,
            emissionBoost: 0.55,
            opacity: currentTheme.lastMoveColor.a
        )]

        for sq in [move.from, move.to] {
            let pos = worldPosition(for: sq)
            let node = SCNNode(geometry: pad)
            node.position = SCNVector3(pos.x, 0.004, pos.z)
            node.castsShadow = false
            lastMoveHighlightNode.addChildNode(node)
        }
    }

    private func updateCheckHighlight(_ checkSquare: Square?) {
        for child in checkHighlightNode.childNodes { child.removeFromParentNode() }
        guard let sq = checkSquare else { return }

        let pos = worldPosition(for: sq)
        let disc = SCNCylinder(radius: 0.46, height: 0.014)
        disc.radialSegmentCount = currentQuality == .low ? 20 : 36
        disc.materials = [MaterialLibrary.shared.makeHighlightMaterial(
            color: currentTheme.checkColor,
            emissionBoost: 1.0,
            opacity: 0.72
        )]
        let discNode = SCNNode(geometry: disc)
        discNode.position = SCNVector3(pos.x, 0.010, pos.z)
        discNode.castsShadow = false

        let ring = SCNTorus(ringRadius: 0.45, pipeRadius: 0.048)
        ring.ringSegmentCount = currentQuality == .low ? 20 : 36
        ring.pipeSegmentCount = currentQuality == .low ? 8 : 14
        ring.materials = [MaterialLibrary.shared.makeHighlightMaterial(
            color: currentTheme.checkColor,
            emissionBoost: 1.0,
            opacity: 0.94
        )]
        let ringNode = SCNNode(geometry: ring)
        ringNode.position = SCNVector3(pos.x, 0.032, pos.z)
        ringNode.castsShadow = false

        let pulseUp = SCNAction.group([
            SCNAction.fadeOpacity(to: 1.0, duration: 0.55),
            SCNAction.scale(to: 1.08, duration: 0.55)
        ])
        pulseUp.timingMode = .easeInEaseOut
        let pulseDown = SCNAction.group([
            SCNAction.fadeOpacity(to: 0.42, duration: 0.55),
            SCNAction.scale(to: 0.96, duration: 0.55)
        ])
        pulseDown.timingMode = .easeInEaseOut
        let pulse = SCNAction.repeatForever(SCNAction.sequence([pulseUp, pulseDown]))

        discNode.runAction(pulse)
        ringNode.runAction(pulse)

        checkHighlightNode.addChildNode(discNode)
        checkHighlightNode.addChildNode(ringNode)
    }

    private func updateHintHighlight(_ hint: Move?) {
        for child in hintHighlightNode.childNodes { child.removeFromParentNode() }
        guard let hint = hint else { return }

        let fromPos = worldPosition(for: hint.from)
        let toPos = worldPosition(for: hint.to)
        let dx = toPos.x - fromPos.x
        let dz = toPos.z - fromPos.z
        let dist = sqrt(dx * dx + dz * dz)
        guard dist > 0.05 else { return }

        let mat = MaterialLibrary.shared.makeHighlightMaterial(
            color: currentTheme.hintColor,
            emissionBoost: 0.95,
            opacity: 0.88
        )

        // Glowing rings on from and to squares
        let ringGeo = SCNTorus(ringRadius: 0.42, pipeRadius: 0.036)
        ringGeo.ringSegmentCount = currentQuality == .low ? 18 : 32
        ringGeo.materials = [mat]

        for pos in [fromPos, toPos] {
            let rNode = SCNNode(geometry: ringGeo)
            rNode.position = SCNVector3(pos.x, 0.026, pos.z)
            rNode.castsShadow = false
            hintHighlightNode.addChildNode(rNode)
        }

        // 3D Arrow from -> to
        let headLength: Float = min(0.42, dist * 0.42)
        let shaftLength = max(0.05, dist - headLength - 0.16)
        let yaw = atan2(dx, dz) // angle from +Z toward +X

        let arrowContainer = SCNNode()
        arrowContainer.position = SCNVector3(fromPos.x, 0.075, fromPos.z)
        arrowContainer.eulerAngles = SCNVector3(0, yaw, 0)

        let shaft = SCNBox(width: 0.14, height: 0.032, length: CGFloat(shaftLength), chamferRadius: 0.01)
        shaft.materials = [mat]
        let shaftNode = SCNNode(geometry: shaft)
        shaftNode.position = SCNVector3(0, 0, 0.16 + shaftLength * 0.5)
        shaftNode.castsShadow = false
        arrowContainer.addChildNode(shaftNode)

        // Arrowhead cone pointing along +Z
        let cone = SCNCone(topRadius: 0.0, bottomRadius: 0.21, height: CGFloat(headLength))
        cone.radialSegmentCount = 12
        cone.materials = [mat]
        let headNode = SCNNode(geometry: cone)
        headNode.position = SCNVector3(0, 0, dist - headLength * 0.5)
        headNode.eulerAngles = SCNVector3(Float.pi / 2.0, 0, 0)
        headNode.scale = SCNVector3(1.0, 1.0, 0.22)
        headNode.castsShadow = false
        arrowContainer.addChildNode(headNode)

        let breatheUp = SCNAction.fadeOpacity(to: 0.96, duration: 0.65)
        let breatheDown = SCNAction.fadeOpacity(to: 0.58, duration: 0.65)
        arrowContainer.runAction(SCNAction.repeatForever(SCNAction.sequence([breatheUp, breatheDown])))

        hintHighlightNode.addChildNode(arrowContainer)
    }

    // MARK: - Camera Controls & Commands

    private func defaultAzimuth(for orientation: PieceColor) -> Float {
        orientation == .white ? 0.0 : Float.pi
    }

    private func shortestAngleTarget(from current: Float, to target: Float) -> Float {
        let twoPi = 2.0 * Float.pi
        var delta = (target - current).truncatingRemainder(dividingBy: twoPi)
        if delta > Float.pi { delta -= twoPi }
        if delta < -Float.pi { delta += twoPi }
        return current + delta
    }

    private func applyCameraTransform(animated: Bool, duration: CFTimeInterval = 0.42, target: SCNVector3? = nil) {
        currentElevation = min(maxElevation, max(minElevation, currentElevation))
        currentDistance = min(maxDistance, max(minDistance, currentDistance))

        let applyBlock = {
            if let t = target {
                self.cameraTargetNode.position = t
            }
            self.cameraOrbitNode.eulerAngles = SCNVector3(0, self.currentAzimuth, 0)
            self.cameraPitchNode.eulerAngles = SCNVector3(-self.currentElevation, 0, 0)
            self.cameraNode.position = SCNVector3(0, 0, self.currentDistance)
        }

        if animated {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = duration
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            applyBlock()
            SCNTransaction.commit()
        } else {
            SCNTransaction.begin()
            SCNTransaction.disableActions = true
            applyBlock()
            SCNTransaction.commit()
        }
    }

    private func stopCinematic() {
        guard isCinematicActive else { return }
        isCinematicActive = false
        cameraOrbitNode.removeAction(forKey: "cinematic_orbit")
        // Sync tracked azimuth to current presentation angle to avoid jump
        currentAzimuth = cameraOrbitNode.presentation.eulerAngles.y
        cameraOrbitNode.eulerAngles.y = currentAzimuth
    }

    private func handleCameraCommand(_ command: CameraCommand) {
        switch command {
        case .reset:
            stopCinematic()
            let orient = boundModel?.orientation ?? .white
            let targetAz = defaultAzimuth(for: orient)
            currentAzimuth = shortestAngleTarget(from: currentAzimuth, to: targetAz)
            currentElevation = defaultElevation
            currentDistance = defaultDistance
            applyCameraTransform(animated: true, duration: 0.50, target: SCNVector3(0, 0, 0))

        case .topDown:
            stopCinematic()
            let orient = boundModel?.orientation ?? .white
            let targetAz = defaultAzimuth(for: orient)
            currentAzimuth = shortestAngleTarget(from: currentAzimuth, to: targetAz)
            currentElevation = maxElevation
            currentDistance = 14.5
            applyCameraTransform(animated: true, duration: 0.50, target: SCNVector3(0, 0, 0))

        case .rotateLeft:
            stopCinematic()
            currentAzimuth -= Float.pi / 4.0
            applyCameraTransform(animated: true, duration: 0.35)

        case .rotateRight:
            stopCinematic()
            currentAzimuth += Float.pi / 4.0
            applyCameraTransform(animated: true, duration: 0.35)

        case .zoomIn:
            currentDistance = max(minDistance, currentDistance - 2.0)
            applyCameraTransform(animated: true, duration: 0.30)

        case .zoomOut:
            currentDistance = min(maxDistance, currentDistance + 2.0)
            applyCameraTransform(animated: true, duration: 0.30)

        case .cinematic(let square):
            stopCinematic()
            isCinematicActive = true
            let focus = worldPosition(for: square)
            let targetPos = SCNVector3(focus.x, 0.55, focus.z)
            currentElevation = 30.0 * Float.pi / 180.0
            currentDistance = 7.2
            applyCameraTransform(animated: true, duration: 1.1, target: targetPos)

            let orbit = SCNAction.repeatForever(
                SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2.0, z: 0, duration: 22.0)
            )
            cameraOrbitNode.runAction(orbit, forKey: "cinematic_orbit")
        }
    }

    // MARK: - Gestures & Hit Testing

    private func installGestures(on view: SCNView) {
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.delegate = self
        view.addGestureRecognizer(tap)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        view.addGestureRecognizer(pan)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        view.addGestureRecognizer(pinch)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        false
    }

    private func hitSquare(at location: CGPoint, in view: SCNView) -> Square? {
        let hits = view.hitTest(location, options: [
            .searchMode: SCNHitTestSearchMode.all.rawValue,
            .ignoreHiddenNodes: true
        ])

        for hit in hits {
            var current: SCNNode? = hit.node
            while let node = current {
                if let name = node.name {
                    if name.hasPrefix("piece_"),
                       let idx = Int(name.dropFirst("piece_".count)),
                       (0..<64).contains(idx) {
                        return Square(index: idx)
                    }
                    if name.hasPrefix("square_"),
                       let idx = Int(name.dropFirst("square_".count)),
                       (0..<64).contains(idx) {
                        return Square(index: idx)
                    }
                }
                current = node.parent
            }
        }
        return nil
    }

    private func boardPlaneIntersection(at location: CGPoint, planeY: Float, in view: SCNView) -> SCNVector3? {
        let near = view.unprojectPoint(SCNVector3(Float(location.x), Float(location.y), 0.0))
        let far = view.unprojectPoint(SCNVector3(Float(location.x), Float(location.y), 1.0))
        let dy = far.y - near.y
        guard abs(dy) > 1e-5 else { return nil }
        let t = (planeY - near.y) / dy
        guard t >= 0.0 else { return nil }
        return SCNVector3(
            near.x + (far.x - near.x) * t,
            planeY,
            near.z + (far.z - near.z) * t
        )
    }

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended,
              let view = scnView,
              let model = boundModel else { return }

        stopCinematic()
        guard model.interactionEnabled else { return }

        let loc = recognizer.location(in: view)
        if let sq = hitSquare(at: loc, in: view) {
            model.onSquareTapped?(sq)
        }
    }

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        guard let view = scnView else { return }
        let loc = recognizer.location(in: view)

        switch recognizer.state {
        case .began:
            stopCinematic()
            lastPanPoint = loc
            draggedSquare = nil
            draggedNode = nil

            // Allow dragging own movable piece if onMoveAttempt is wired; empty area/other touches orbit camera
            if let model = boundModel,
               model.interactionEnabled,
               model.onMoveAttempt != nil,
               !isAnimatingMove,
               let sq = hitSquare(at: loc, in: view),
               let piece = model.position[sq],
               piece.color == model.position.sideToMove,
               !model.position.legalMoves(from: sq).isEmpty,
               let pNode = pieceNodes[sq] {
                draggedSquare = sq
                draggedNode = pNode
                pNode.removeAction(forKey: "selected_hover")
                pNode.removeAction(forKey: "selected_drop")
                if model.selectedSquare != sq {
                    model.onSquareTapped?(sq)
                }
                if let hitPt = boardPlaneIntersection(at: loc, planeY: 0.42, in: view) {
                    pNode.position = hitPt
                }
            }

        case .changed:
            if let pNode = draggedNode {
                if let hitPt = boardPlaneIntersection(at: loc, planeY: 0.42, in: view) {
                    let clampedX = min(4.3, max(-4.3, hitPt.x))
                    let clampedZ = min(4.3, max(-4.3, hitPt.z))
                    pNode.position = SCNVector3(clampedX, 0.42, clampedZ)
                }
            } else {
                let dx = Float(loc.x - lastPanPoint.x)
                let dy = Float(loc.y - lastPanPoint.y)
                lastPanPoint = loc

                let sens = Float(boundModel?.cameraSensitivity ?? 1.0)
                currentAzimuth -= dx * 0.0068 * sens
                currentElevation = min(maxElevation, max(minElevation, currentElevation + dy * 0.0058 * sens))
                applyCameraTransform(animated: false)
            }

        case .ended, .cancelled, .failed:
            if let fromSq = draggedSquare, let pNode = draggedNode {
                draggedSquare = nil
                draggedNode = nil

                let dropPoint = boardPlaneIntersection(at: loc, planeY: 0.0, in: view)
                let targetSq = dropPoint.flatMap { square(atWorldPoint: $0) }

                if recognizer.state == .ended,
                   let toSq = targetSq,
                   toSq != fromSq,
                   let model = boundModel {
                    // Reset piece back to origin before move attempt so parabolic animation starts cleanly
                    pNode.position = worldPosition(for: fromSq)
                    model.onMoveAttempt?(fromSq, toSq)
                } else {
                    // Snap piece back to its square cleanly
                    let restPos = worldPosition(for: fromSq)
                    let snap = SCNAction.move(to: restPos, duration: 0.14)
                    snap.timingMode = .easeOut
                    pNode.runAction(snap, forKey: "drag_snap")
                }
            }

        default:
            break
        }
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        switch recognizer.state {
        case .began:
            stopCinematic()
            pinchStartDistance = currentDistance
        case .changed:
            let scale = max(0.25, Float(recognizer.scale))
            let sens = Float(boundModel?.cameraSensitivity ?? 1.0)
            // Dampen or amplify pinch response smoothly around 1.0
            let adjustedScale = pow(scale, 0.75 + 0.25 * sens)
            currentDistance = min(maxDistance, max(minDistance, pinchStartDistance / adjustedScale))
            applyCameraTransform(animated: false)
        default:
            break
        }
    }

    // MARK: - Background / Foreground Lifecycle

    private func setupLifecycleObservers() {
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.pauseRendering()
            }
            .store(in: &lifecycleCancellables)

        NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.resumeRendering()
            }
            .store(in: &lifecycleCancellables)
    }

    func pauseRendering() {
        scene.isPaused = true
        scnView?.isPlaying = false
    }

    func resumeRendering() {
        scene.isPaused = false
        scnView?.isPlaying = true
    }
}
