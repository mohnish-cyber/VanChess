//
//  GameplayView.swift
//  Van Chess
//

import SwiftUI
import ChessCore
import VanChessOnline

struct GameplayView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var controller: GameController
    @State private var isFullScreen: Bool = false
    @State private var showEvalBar: Bool = true
    @State private var showResignConfirm: Bool = false
    @State private var showGameOverOverlay: Bool = false
    @State private var showQuickSettings: Bool = false

    init(config: GameLaunchConfig, env: AppEnvironment) {
        _controller = StateObject(wrappedValue: GameController(config: config, env: env))
    }

    private var theme: BoardTheme {
        BoardTheme.theme(id: controller.board.themeID)
    }

    private var topColor: PieceColor {
        controller.board.orientation.opposite
    }

    private var bottomColor: PieceColor {
        controller.board.orientation
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height

            ZStack {
                // Theme ambient backdrop
                LinearGradient(
                    colors: theme.background.isEmpty
                        ? [Color(red: 0.06, green: 0.07, blue: 0.09), Color(red: 0.10, green: 0.11, blue: 0.14)]
                        : theme.background,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                if isFullScreen {
                    fullScreenLayout
                } else if isLandscape {
                    landscapeLayout(size: geo.size)
                } else {
                    portraitLayout(size: geo.size)
                }

                if let promotion = controller.pendingPromotion {
                    PromotionPickerOverlay(
                        promotion: promotion,
                        theme: theme,
                        pieceStyle: env.settings.pieceStyle,
                        onSelect: { kind in controller.selectPromotion(kind) },
                        onCancel: { controller.cancelPromotion() }
                    )
                    .transition(.opacity)
                }

                if showGameOverOverlay, let outcome = controller.outcome {
                    GameOverOverlayView(
                        outcome: outcome,
                        whiteName: controller.whitePlayerName,
                        blackName: controller.blackPlayerName,
                        isOnline: controller.isOnlineMode,
                        ratingDeltaText: onlineRatingDeltaText(),
                        incomingRematchOffer: controller.incomingRematchOffer,
                        outgoingRematchOffer: controller.outgoingRematchOffer,
                        canAnalyze: controller.lastSavedMatch != nil,
                        onAnalyze: {
                            if let match = controller.lastSavedMatch {
                                showGameOverOverlay = false
                                router.push(.gameAnalysis(match))
                            }
                        },
                        onPlayAgain: {
                            showGameOverOverlay = false
                            if controller.isOnlineMode {
                                controller.requestOnlineRematch()
                            } else {
                                controller.restartGame()
                            }
                        },
                        onAcceptRematch: {
                            showGameOverOverlay = false
                            controller.respondOnlineRematch(accept: true)
                        },
                        onDismiss: {
                            showGameOverOverlay = false
                        },
                        onExit: {
                            showGameOverOverlay = false
                            router.popToRoot()
                        }
                    )
                    .transition(.opacity)
                }
            }
        }
        .navigationBarBackButtonHidden(isFullScreen)
        .navigationTitle(isFullScreen ? "" : controller.config.mode.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isFullScreen {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    boardModeToggleButton
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            isFullScreen = true
                        }
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    }
                    .accessibilityLabel("Full Screen")

                    Button {
                        showQuickSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Board Settings")
                }
            }
        }
        .onAppear {
            controller.start()
        }
        .onDisappear {
            controller.cleanup()
        }
        .onChange(of: scenePhase) { newPhase in
            switch newPhase {
            case .active:
                controller.resumeFromBackground()
            case .background, .inactive:
                controller.pauseForBackground()
            @unknown default:
                break
            }
        }
        .onChange(of: controller.outcome) { newOutcome in
            if newOutcome != nil && !controller.isReplayMode {
                showGameOverOverlay = true
            }
        }
        .onChange(of: controller.rematchLaunchedGame) { newGame in
            guard let rematch = newGame else { return }
            let color: PieceColor
            if let uid = env.online.currentUserID, rematch.color(of: uid) == "black" {
                color = .black
            } else {
                color = .white
            }
            let tc = GameController.makeTimeControl(
                initialSeconds: rematch.initialSeconds,
                incrementSeconds: rematch.incrementSeconds
            )
            let nextConfig = GameLaunchConfig(
                mode: .online,
                playerColor: color,
                timeControl: tc,
                initialBoardMode: controller.boardMode,
                whitePlayerName: rematch.whiteName ?? "White",
                blackPlayerName: rematch.blackName ?? "Black",
                onlineGame: rematch
            )
            router.replaceTop(with: .gameplay(nextConfig))
        }
        .alert("Resign Game?", isPresented: $showResignConfirm) {
            Button("Resign", role: .destructive) {
                controller.resign()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Are you sure you want to resign this match?")
        }
        .alert("Mutual Undo Request", isPresented: $controller.pendingUndoConfirmation) {
            Button("Confirm Undo") {
                controller.confirmLocalUndo()
            }
            Button("Decline", role: .cancel) {
                controller.cancelLocalUndo()
            }
        } message: {
            Text("Both players must agree to take back the last move in Local Pass & Play.")
        }
        .sheet(isPresented: $showQuickSettings) {
            quickSettingsSheet
        }
    }

    // MARK: - Layouts

    private var fullScreenLayout: some View {
        ZStack(alignment: .topTrailing) {
            boardContainer
                .padding(16)

            HStack(spacing: 10) {
                if controller.boardMode == .mode3D {
                    CameraControlsBar { cmd in
                        controller.sendCameraCommand(cmd)
                    }
                }
                boardModeToggleButton
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(VCPalette.cardSurface(for: colorScheme)))

                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        isFullScreen = false
                    }
                } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.headline)
                        .padding(10)
                        .background(Circle().fill(VCPalette.cardSurface(for: colorScheme)))
                }
                .buttonStyle(.plain)
            }
            .padding(18)
        }
    }

    private func landscapeLayout(size: CGSize) -> some View {
        HStack(spacing: 18) {
            VStack(spacing: 10) {
                onlineStatusBanners

                HStack(spacing: 10) {
                    if controller.evaluationAllowed && showEvalBar {
                        EvaluationBarView(
                            score: controller.evaluation,
                            orientation: controller.board.orientation
                        )
                    }
                    boardContainer
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if controller.boardMode == .mode3D {
                    CameraControlsBar { cmd in
                        controller.sendCameraCommand(cmd)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Right side panel
            VStack(spacing: 12) {
                playerBanner(for: topColor)

                openingAndStatusStrip

                MoveHistoryPanel(
                    moves: controller.game.moves,
                    viewingPly: controller.viewingPly,
                    onSelectPly: { controller.jumpToPly($0) },
                    onJumpStart: { controller.jumpToStart() },
                    onStepBack: { controller.stepBackward() },
                    onStepForward: { controller.stepForward() },
                    onJumpLatest: { controller.jumpToLatest() }
                )
                .vcCard(cornerRadius: 16, padding: 10, highContrast: env.settings.highContrast)
                .frame(maxHeight: .infinity)

                actionControlsGrid

                playerBanner(for: bottomColor)
            }
            .frame(width: min(370, max(300, size.width * 0.30)))
        }
        .padding(16)
    }

    private func portraitLayout(size: CGSize) -> some View {
        VStack(spacing: 12) {
            onlineStatusBanners
            playerBanner(for: topColor)

            HStack(spacing: 10) {
                if controller.evaluationAllowed && showEvalBar {
                    EvaluationBarView(
                        score: controller.evaluation,
                        orientation: controller.board.orientation
                    )
                }
                boardContainer
            }
            .frame(maxHeight: size.height * 0.56)

            if controller.boardMode == .mode3D {
                CameraControlsBar { cmd in
                    controller.sendCameraCommand(cmd)
                }
            }

            playerBanner(for: bottomColor)
            openingAndStatusStrip

            HStack(spacing: 12) {
                MoveHistoryPanel(
                    moves: controller.game.moves,
                    viewingPly: controller.viewingPly,
                    onSelectPly: { controller.jumpToPly($0) },
                    onJumpStart: { controller.jumpToStart() },
                    onStepBack: { controller.stepBackward() },
                    onStepForward: { controller.stepForward() },
                    onJumpLatest: { controller.jumpToLatest() }
                )
                .vcCard(cornerRadius: 14, padding: 8, highContrast: env.settings.highContrast)

                actionControlsGrid
                    .frame(width: 220)
            }
            .frame(maxHeight: 200)
        }
        .padding(14)
    }

    // MARK: - Subviews

    @ViewBuilder
    private var boardContainer: some View {
        ZStack {
            if controller.boardMode == .mode3D {
                Board3DView(model: controller.board)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(theme.accent.opacity(0.45), lineWidth: 1.5)
                    )
                    .shadow(color: Color.black.opacity(0.42), radius: 16, x: 0, y: 8)
            } else {
                Board2DView(
                    model: controller.board,
                    pieceStyle: env.settings.pieceStyle,
                    highContrast: env.settings.highContrast
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var boardModeToggleButton: some View {
        Button {
            controller.toggleBoardMode()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: controller.boardMode == .mode3D ? "cube.fill" : "square.grid.2x2.fill")
                Text(controller.boardMode.shortLabel)
                    .font(.caption.weight(.bold))
            }
            .foregroundColor(VCPalette.gold)
        }
        .accessibilityIdentifier("gameplay_toggle_board_mode")
    }

    private func playerBanner(for color: PieceColor) -> some View {
        let name = (color == .white) ? controller.whitePlayerName : controller.blackPlayerName
        let rating = (color == .white) ? controller.whiteRatingText : controller.blackRatingText
        let remaining = (color == .white) ? controller.whiteTimeRemaining : controller.blackTimeRemaining
        let isTurn = controller.outcome == nil && controller.displayedPosition.sideToMove == color && controller.isLiveView
        let isThinking = controller.config.mode == .vsComputer && color != controller.config.playerColor && controller.isAIThinking
        let captured = (color == .white) ? controller.game.capturedByWhite : controller.game.capturedByBlack
        let balance = controller.displayedPosition.materialBalance()
        let advantage = (color == .white) ? max(0, balance) : max(0, -balance)

        return PlayerClockBanner(
            name: name,
            color: color,
            ratingText: rating,
            timeRemaining: remaining,
            isUnlimited: controller.clock.timeControl.isUnlimited,
            isActiveTurn: isTurn,
            isThinking: isThinking,
            capturedPieces: captured,
            materialAdvantage: advantage
        )
    }

    @ViewBuilder
    private var openingAndStatusStrip: some View {
        if let opening = controller.currentOpening {
            HStack(spacing: 8) {
                VCBadge(text: opening.eco, color: VCPalette.gold)
                Text(opening.name)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(VCPalette.primaryText(for: colorScheme))
                    .lineLimit(1)
                Spacer()
                if !controller.isLiveView {
                    Button("Live") {
                        controller.jumpToLatest()
                    }
                    .font(.caption.weight(.bold))
                    .foregroundColor(VCPalette.gold)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(VCPalette.cardSurface(for: colorScheme))
            )
        } else if let banner = controller.statusBanner {
            Text(banner)
                .font(.caption.weight(.semibold))
                .foregroundColor(VCPalette.gold)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(VCPalette.cardSurface(for: colorScheme))
                )
        }
    }

    @ViewBuilder
    private var onlineStatusBanners: some View {
        if controller.isOnlineMode {
            VStack(spacing: 6) {
                if !controller.onlineConnected {
                    HStack(spacing: 8) {
                        ProgressView().tint(.white).scaleEffect(0.8)
                        Text("Reconnecting to online match...")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 10).fill(VCPalette.crimson))
                } else if !controller.opponentPresent && controller.outcome == nil {
                    HStack(spacing: 8) {
                        Image(systemName: "wifi.exclamationmark")
                            .foregroundColor(VCPalette.amber)
                        Text("Opponent appears offline — waiting for reconnection")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 10).fill(VCPalette.cardSurface(for: colorScheme)))
                }

                if controller.incomingDrawOffer && controller.outcome == nil {
                    HStack(spacing: 10) {
                        Text("Opponent offered a draw")
                            .font(.caption.weight(.bold))
                        Spacer()
                        Button("Accept") { controller.respondOnlineDraw(accept: true) }
                            .font(.caption.weight(.bold))
                            .foregroundColor(VCPalette.emerald)
                        Button("Decline") { controller.respondOnlineDraw(accept: false) }
                            .font(.caption.weight(.bold))
                            .foregroundColor(VCPalette.crimson)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(VCPalette.cardSurface(for: colorScheme)))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(VCPalette.gold, lineWidth: 1.2))
                }

                if controller.canClaimOnlineTimeout {
                    Button {
                        controller.claimOnlineTimeout()
                    } label: {
                        Label("Opponent Flagged — Claim Victory", systemImage: "clock.badge.exclamationmark")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(VCPrimaryButtonStyle(accent: VCPalette.emerald))
                }

                if let err = controller.onlineError {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(VCPalette.crimson)
                        .padding(.horizontal, 10)
                }
            }
        }
    }

    private var actionControlsGrid: some View {
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return LazyVGrid(columns: cols, spacing: 8) {
            if !controller.isOnlineMode && !controller.isReplayMode {
                controlTile("Undo", icon: "arrow.uturn.backward", disabled: !controller.canUndo) {
                    controller.requestUndo()
                }
                controlTile("Redo", icon: "arrow.uturn.forward", disabled: !controller.canRedo) {
                    controller.redo()
                }
            }

            if controller.hintsAllowed {
                controlTile(
                    controller.isHintLoading ? "Thinking" : "Hint",
                    icon: "lightbulb.fill",
                    disabled: controller.outcome != nil || controller.isAIThinking || controller.isHintLoading
                ) {
                    controller.requestHint()
                }
            }

            controlTile("Flip", icon: "arrow.up.arrow.down") {
                controller.flipBoard()
            }

            if !controller.isReplayMode && controller.outcome == nil {
                controlTile(
                    controller.canClaimOfflineDraw ? "Claim Draw" : (controller.outgoingDrawOffer ? "Draw Sent" : "Draw"),
                    icon: "equal.circle.fill",
                    disabled: controller.outgoingDrawOffer
                ) {
                    controller.offerOrAgreeDraw()
                }

                controlTile("Resign", icon: "flag.fill", isDestructive: true) {
                    showResignConfirm = true
                }
            }

            if controller.outcome != nil {
                controlTile("Result", icon: "crown.fill") {
                    showGameOverOverlay = true
                }
                if let saved = controller.lastSavedMatch {
                    controlTile("Analyze", icon: "waveform.path.ecg") {
                        router.push(.gameAnalysis(saved))
                    }
                }
            } else if controller.isReplayMode, let replay = controller.config.replayMatch {
                controlTile("Analyze", icon: "waveform.path.ecg") {
                    router.push(.gameAnalysis(replay))
                }
            }
        }
    }

    private func controlTile(
        _ title: String,
        icon: String,
        disabled: Bool = false,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundColor(isDestructive ? VCPalette.crimson : VCPalette.primaryText(for: colorScheme))
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(VCPalette.cardSurface(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(isDestructive ? VCPalette.crimson.opacity(0.4) : VCPalette.border(for: colorScheme), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.38 : 1.0)
    }

    private var quickSettingsSheet: some View {
        NavigationStack {
            Form {
                Section("Board Display") {
                    Picker("Board Mode", selection: $controller.boardMode) {
                        ForEach(BoardViewMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle("Show Legal Moves", isOn: $env.settings.showLegalMoves)
                    Toggle("Show Coordinates", isOn: $env.settings.showCoordinates)
                    if controller.evaluationAllowed {
                        Toggle("Show Evaluation Bar", isOn: $showEvalBar)
                    }
                    Toggle("Sound Effects", isOn: $env.settings.soundEnabled)
                }

                Section("Theme") {
                    Picker("Board Theme", selection: $env.settings.themeID) {
                        ForEach(BoardTheme.all) { t in
                            Text(t.name).tag(t.id)
                        }
                    }
                }

                if !controller.isOnlineMode && !controller.isReplayMode {
                    Section("Match") {
                        Button("Restart Match", role: .destructive) {
                            showQuickSettings = false
                            controller.restartGame()
                        }
                    }
                }
            }
            .navigationTitle("Quick Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showQuickSettings = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func onlineRatingDeltaText() -> String? {
        guard let online = controller.onlineGame else { return nil }
        let delta = controller.localUserColor == .white ? online.whiteRatingDelta : online.blackRatingDelta
        guard let d = delta else { return nil }
        return d >= 0 ? "+\(d)" : "\(d)"
    }
}
