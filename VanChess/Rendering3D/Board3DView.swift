//
//  Board3DView.swift
//  Van Chess
//
//  SwiftUI UIViewRepresentable wrapping the interactive 3D SceneKit chessboard.
//

import SwiftUI
import SceneKit

final class ChessSCNView: SCNView {
    var onLayoutChange: ((CGSize) -> Void)?
    private var lastBoundsSize: CGSize = .zero

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastBoundsSize {
            lastBoundsSize = bounds.size
            onLayoutChange?(bounds.size)
        }
    }
}

struct Board3DView: UIViewRepresentable {
    let model: BoardViewModel

    init(model: BoardViewModel) {
        self.model = model
    }

    func makeCoordinator() -> ChessSceneController {
        ChessSceneController()
    }

    func makeUIView(context: Context) -> ChessSCNView {
        let view = ChessSCNView(frame: .zero, options: nil)
        let controller = context.coordinator
        view.onLayoutChange = { [weak controller] size in
            controller?.handleLayoutChange(size: size)
        }
        controller.attach(to: view)
        controller.bind(to: model)
        return view
    }

    func updateUIView(_ uiView: ChessSCNView, context: Context) {
        context.coordinator.bind(to: model)
        context.coordinator.handleLayoutChange(size: uiView.bounds.size)
    }

    static func dismantleUIView(_ uiView: ChessSCNView, coordinator: ChessSceneController) {
        coordinator.pauseRendering()
        uiView.scene = nil
    }
}
