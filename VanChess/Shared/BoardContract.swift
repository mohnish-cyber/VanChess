//
//  BoardContract.swift
//  Van Chess
//
//  Shared contract between the game layer (GameController / views) and the
//  2D (`Board2DView`) and 3D (`Board3DView`) board renderers.
//  Both renderers observe a `BoardViewModel`, draw `position` plus highlights,
//  animate `events`, and report user interaction through the callbacks.
//

import Foundation
import Combine
import ChessCore

/// Rendering quality presets. Used by the 3D renderer (polygon counts, texture
/// resolution, shadows, antialiasing, FPS target) and by settings.
enum GraphicsQuality: String, CaseIterable, Codable, Identifiable {
    case low, medium, ultra

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .ultra: return "Ultra"
        }
    }

    var detail: String {
        switch self {
        case .low: return "Reduced polygons, 512px textures, simple shadows, 30 FPS"
        case .medium: return "Balanced textures and lighting, soft shadows, up to 60 FPS"
        case .ultra: return "High-res textures, reflections, detailed shadows, 60 FPS"
        }
    }

    var preferredFPS: Int {
        switch self {
        case .low: return 30
        case .medium, .ultra: return 60
        }
    }

    /// A sensible default for the current device, decided from physical memory.
    /// iPad 8th gen (3 GB) -> medium; < 3 GB -> low; >= 4 GB -> ultra.
    static var recommendedForDevice: GraphicsQuality {
        let gb = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        if gb < 2.8 { return .low }
        if gb < 3.8 { return .medium }
        return .ultra
    }
}

/// Visual events the renderers animate. The model's `position` is always the
/// source of truth; after animating an event, a renderer must end up showing
/// exactly `position` (re-sync if anything diverged).
enum BoardEvent {
    /// A legal move was applied. `details` describes captures, castling, en passant
    /// and promotion. `resulting` is the position after the move.
    case moveApplied(MoveDetails, resulting: Position)
    /// Position replaced without animation (new game, undo/redo, load, replay jump).
    case reset(Position)
    /// Checkmate delivered; `kingSquare` is the mated king. Renderers may play
    /// an optional cinematic (3D) or an emphasis animation (2D).
    case checkmate(kingSquare: Square, winner: PieceColor)
    /// The user attempted an illegal move/tap; renderer may shake the piece.
    case illegalAttempt(Square)
}

/// Camera commands issued by gameplay UI buttons (3D renderer handles; 2D ignores
/// all except `.flip`, which the 2D board handles via `orientation`).
enum CameraCommand {
    case reset            // default player-perspective view for `orientation`
    case topDown          // straight overhead
    case rotateLeft       // orbit 45° left
    case rotateRight      // orbit 45° right
    case zoomIn
    case zoomOut
    case cinematic(Square) // slow orbit focused on a square (checkmate cinematic)
}

/// Promotion choice request presented by the game layer UI.
struct PendingPromotion: Equatable {
    let from: Square
    let to: Square
    let color: PieceColor
}

final class BoardViewModel: ObservableObject {
    /// Current position to display (source of truth).
    @Published var position: Position
    /// Side shown at the bottom of the screen (2D) / nearest the camera (3D).
    @Published var orientation: PieceColor = .white
    /// Currently selected square (piece picked up), if any.
    @Published var selectedSquare: Square?
    /// Legal destination squares for the selected piece.
    @Published var legalTargets: Set<Square> = []
    /// Squares of legal targets that are captures (drawn as rings instead of dots).
    @Published var captureTargets: Set<Square> = []
    /// Last move played (highlight from/to squares).
    @Published var lastMove: Move?
    /// Square of a king currently in check (red highlight), if any.
    @Published var checkSquare: Square?
    /// Engine hint to visualise (arrow / glow from -> to).
    @Published var hintMove: Move?
    /// Display options.
    @Published var showLegalMoves: Bool = true
    @Published var showCoordinates: Bool = true
    /// When false the board ignores taps/drags (opponent's turn, AI thinking, replay).
    @Published var interactionEnabled: Bool = true
    /// Theme identifier, see `BoardTheme.all` (Themes/BoardTheme.swift).
    @Published var themeID: String = "classic_wood"
    @Published var graphicsQuality: GraphicsQuality = .medium
    /// Animation speed multiplier: 0.5 (slow) ... 2.0 (fast). 0 disables animation.
    @Published var animationSpeed: Double = 1.0
    /// Camera rotation sensitivity multiplier 0.25 ... 2.0 (3D).
    @Published var cameraSensitivity: Double = 1.0
    /// Automatically orient the camera to `orientation` when it changes (3D).
    @Published var autoCamera: Bool = true

    /// Animation events (moves, resets, checkmate, illegal attempts).
    let events = PassthroughSubject<BoardEvent, Never>()
    /// Camera commands from UI buttons.
    let cameraCommands = PassthroughSubject<CameraCommand, Never>()

    /// Called when the user taps a square (tap-to-select / tap-to-move).
    var onSquareTapped: ((Square) -> Void)?
    /// Called when the user drags a piece from one square and drops it on another.
    var onMoveAttempt: ((Square, Square) -> Void)?

    init(position: Position = .start) {
        self.position = position
    }

    /// Convenience used by renderers.
    func isHighlighted(_ square: Square) -> Bool {
        guard let last = lastMove else { return false }
        return last.from == square || last.to == square
    }
}
