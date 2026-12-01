//
//  GameControllerTests.swift
//  VanChessTests
//

import XCTest
import ChessCore
@testable import VanChess

@MainActor
final class GameControllerTests: XCTestCase {
    private var tempDir: URL!
    private var env: AppEnvironment!

    override func setUp() async throws {
        try await super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("VanChessTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let persistence = PersistenceService(baseDirectory: tempDir)
        let settings = SettingsStore()
        settings.soundEnabled = false
        settings.musicEnabled = false
        settings.hapticsEnabled = false
        settings.autoRotate = false
        env = AppEnvironment(
            persistence: persistence,
            settings: settings,
            content: ContentLibrary(bundle: .main),
            online: OnlineService(config: nil)
        )
    }

    override func tearDown() async throws {
        env.matchHistory.resetAll()
        env.statistics.resetAll()
        if let dir = tempDir {
            try? FileManager.default.removeItem(at: dir)
        }
        try await super.tearDown()
    }

    func testLocalTapToMoveAndUndoConfirmation() {
        let config = GameLaunchConfig(
            mode: .localPassAndPlay,
            timeControl: .unlimited,
            initialBoardMode: .mode2D,
            whitePlayerName: "Alice",
            blackPlayerName: "Bob"
        )
        let controller = GameController(config: config, env: env)
        controller.start()

        let e2 = Square("e2")!
        let e4 = Square("e4")!
        controller.handleSquareTap(e2)
        XCTAssertEqual(controller.board.selectedSquare, e2)
        XCTAssertTrue(controller.board.legalTargets.contains(e4))

        controller.handleSquareTap(e4)
        XCTAssertEqual(controller.game.moves.count, 1)
        XCTAssertEqual(controller.game.moves.first?.san, "e4")
        XCTAssertEqual(controller.board.position[e4], Piece(.pawn, .white))
        XCTAssertNil(controller.board.position[e2])

        // Local mode requires mutual confirmation before undo
        controller.requestUndo()
        XCTAssertTrue(controller.pendingUndoConfirmation)
        XCTAssertEqual(controller.game.moves.count, 1)

        controller.confirmLocalUndo()
        XCTAssertFalse(controller.pendingUndoConfirmation)
        XCTAssertEqual(controller.game.moves.count, 0)
        XCTAssertEqual(controller.board.position[e2], Piece(.pawn, .white))

        // Redo brings e4 back
        XCTAssertTrue(controller.canRedo)
        controller.redo()
        XCTAssertEqual(controller.game.moves.count, 1)
        XCTAssertEqual(controller.board.position[e4], Piece(.pawn, .white))

        controller.cleanup()
    }

    func testFoolsMateEndsGameAndRecordsHistoryAndStats() {
        let config = GameLaunchConfig(
            mode: .localPassAndPlay,
            timeControl: .rapid10,
            initialBoardMode: .mode2D,
            whitePlayerName: "White",
            blackPlayerName: "Black"
        )
        let controller = GameController(config: config, env: env)
        controller.start()

        controller.handleMoveAttempt(from: Square("f2")!, to: Square("f3")!)
        controller.handleMoveAttempt(from: Square("e7")!, to: Square("e5")!)
        controller.handleMoveAttempt(from: Square("g2")!, to: Square("g4")!)
        controller.handleMoveAttempt(from: Square("d8")!, to: Square("h4")!)

        XCTAssertNotNil(controller.outcome)
        XCTAssertEqual(controller.outcome?.result, .blackWins)
        XCTAssertEqual(controller.outcome?.reason, .checkmate)
        XCTAssertEqual(env.matchHistory.matches.count, 1)
        XCTAssertEqual(env.statistics.stats.totalGames, 1)
        XCTAssertEqual(env.statistics.stats.localGames, 1)
        XCTAssertNil(env.matchHistory.ongoingGame)

        controller.cleanup()
    }

    func testAutosaveAndRestoreOngoingGame() {
        let config = GameLaunchConfig(
            mode: .localPassAndPlay,
            timeControl: .blitz5,
            initialBoardMode: .mode2D,
            whitePlayerName: "Player 1",
            blackPlayerName: "Player 2"
        )
        let controller = GameController(config: config, env: env)
        controller.start()
        controller.handleMoveAttempt(from: Square("d2")!, to: Square("d4")!)
        controller.handleMoveAttempt(from: Square("d7")!, to: Square("d5")!)
        controller.pauseForBackground()
        controller.cleanup()

        guard let saved = env.matchHistory.ongoingGame else {
            XCTFail("Expected ongoing game to be autosaved")
            return
        }
        XCTAssertEqual(saved.uciMoves, ["d2d4", "d7d5"])

        let resumeConfig = GameLaunchConfig(
            mode: saved.mode,
            playerColor: saved.playerColor,
            timeControl: saved.timeControl,
            initialBoardMode: saved.boardMode,
            whitePlayerName: saved.whiteName,
            blackPlayerName: saved.blackName,
            savedOngoing: saved
        )
        let resumed = GameController(config: resumeConfig, env: env)
        XCTAssertEqual(resumed.game.moves.count, 2)
        XCTAssertEqual(resumed.board.position[Square("d4")!], Piece(.pawn, .white))
        XCTAssertEqual(resumed.board.position[Square("d5")!], Piece(.pawn, .black))
        resumed.cleanup()
    }

    func testPawnPromotionFlow() {
        let saved = SavedOngoingGame(
            id: UUID(),
            updatedAt: Date(),
            mode: .localPassAndPlay,
            playerColor: .white,
            difficultyLevel: 1,
            aiThinkTimeMs: nil,
            timeControl: .unlimited,
            whiteName: "W",
            blackName: "B",
            startFEN: "4k3/P7/8/8/8/8/8/4K3 w - - 0 1",
            uciMoves: [],
            whiteRemainingSeconds: 0,
            blackRemainingSeconds: 0,
            elapsedSeconds: 0,
            openingName: nil,
            boardMode: .mode2D
        )
        let config = GameLaunchConfig(
            mode: .localPassAndPlay,
            timeControl: .unlimited,
            initialBoardMode: .mode2D,
            savedOngoing: saved
        )
        let controller = GameController(config: config, env: env)
        controller.start()

        controller.handleMoveAttempt(from: Square("a7")!, to: Square("a8")!)
        XCTAssertNotNil(controller.pendingPromotion)
        XCTAssertEqual(controller.pendingPromotion?.to, Square("a8")!)

        controller.selectPromotion(.queen)
        XCTAssertNil(controller.pendingPromotion)
        XCTAssertEqual(controller.board.position[Square("a8")!], Piece(.queen, .white))
        controller.cleanup()
    }

    func testChessClockCountdownPauseAndFlag() {
        var clock = ChessClock(timeControl: .bullet1)
        clock.start(.white, now: 100.0)
        XCTAssertEqual(clock.remaining(.white, now: 110.0), 50.0, accuracy: 0.01)

        clock.pause(now: 110.0)
        XCTAssertTrue(clock.isPaused)
        XCTAssertEqual(clock.remaining(.white, now: 150.0), 50.0, accuracy: 0.01)

        clock.resume(now: 150.0)
        XCTAssertFalse(clock.isPaused)
        XCTAssertEqual(clock.flagged(now: 210.0), .white)
    }
}
