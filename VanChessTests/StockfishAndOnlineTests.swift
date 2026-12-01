//
//  StockfishAndOnlineTests.swift
//  VanChessTests
//

import XCTest
import ChessCore
import VanChessOnline
@testable import VanChess

@MainActor
final class StockfishAndOnlineTests: XCTestCase {
    func testStockfishProducesLegalOpeningMove() async throws {
        try await StockfishEngine.shared.start()
        await StockfishEngine.shared.newGame()

        let result = try await StockfishEngine.shared.bestMove(
            fen: Position.startFEN,
            difficulty: EngineDifficulty.level(1),
            thinkTimeMs: 150
        )
        guard let best = result.bestMove else {
            XCTFail("Stockfish returned nil bestMove from starting position")
            return
        }
        XCTAssertTrue(Position.start.isLegal(best), "Stockfish move \(best.uci) must be legal")
    }

    func testOnlineServiceHandlesUnconfiguredStateCleanly() {
        let service = OnlineService(config: nil)
        XCTAssertFalse(service.isConfigured)
        XCTAssertFalse(service.isSignedIn)
        XCTAssertNil(service.profile)
    }

    func testOnlineGameReconciliation() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("VanChessOnlineTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let env = AppEnvironment(
            persistence: PersistenceService(baseDirectory: tempDir),
            settings: SettingsStore(),
            online: OnlineService(config: nil)
        )
        let whiteID = UUID()
        let blackID = UUID()
        let gameID = UUID()

        let onlineGame = OnlineGame(
            id: gameID,
            roomCode: "ABC123",
            isPrivate: true,
            status: .active,
            whiteID: whiteID,
            blackID: blackID,
            whiteName: "Magnus",
            blackName: "Hikaru",
            whiteRating: 2800,
            blackRating: 2780,
            initialSeconds: 300,
            incrementSeconds: 2,
            fen: "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2",
            moves: ["e2e4", "e7e5"],
            ply: 2,
            whiteMsLeft: 295_000,
            blackMsLeft: 298_000,
            turnStartedAt: Date(),
            serverNow: Date(),
            result: nil,
            endReason: nil,
            drawOfferBy: nil,
            rematchOfferBy: nil,
            rematchGameID: nil,
            whiteRatingDelta: nil,
            blackRatingDelta: nil,
            createdAt: Date(),
            updatedAt: Date()
        )

        let config = GameLaunchConfig(
            mode: .online,
            playerColor: .white,
            timeControl: .blitz5,
            initialBoardMode: .mode2D,
            whitePlayerName: "Magnus",
            blackPlayerName: "Hikaru",
            onlineGame: onlineGame
        )
        let controller = GameController(config: config, env: env)
        controller.reconcile(onlineGame: onlineGame, isInitial: true)

        XCTAssertEqual(controller.game.moves.count, 2)
        XCTAssertEqual(controller.board.position[Square("e4")!], Piece(.pawn, .white))
        XCTAssertEqual(controller.board.position[Square("e5")!], Piece(.pawn, .black))
        XCTAssertFalse(controller.hintsAllowed)
        XCTAssertFalse(controller.evaluationAllowed)

        var updated = onlineGame
        updated.moves = ["e2e4", "e7e5", "g1f3"]
        updated.ply = 3
        controller.reconcile(onlineGame: updated, isInitial: false)
        XCTAssertEqual(controller.game.moves.count, 3)
        XCTAssertEqual(controller.board.position[Square("f3")!], Piece(.knight, .white))

        controller.cleanup()
    }
}
