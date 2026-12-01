//
//  ServicesAndContentTests.swift
//  VanChessTests
//

import XCTest
import ChessCore
@testable import VanChess

@MainActor
final class ServicesAndContentTests: XCTestCase {
    private var tempDir: URL!

    override func setUp() async throws {
        try await super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("VanChessServices-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        if let dir = tempDir {
            try? FileManager.default.removeItem(at: dir)
        }
        try await super.tearDown()
    }

    func testSettingsStoreDefaultsAndReset() {
        let store = SettingsStore()
        store.themeID = "emerald_royal"
        store.showCoordinates = false
        store.soundEnabled = false
        store.highContrast = true

        store.resetDefaults()
        XCTAssertEqual(store.themeID, "classic_wood")
        XCTAssertTrue(store.showCoordinates)
        XCTAssertTrue(store.soundEnabled)
        XCTAssertFalse(store.highContrast)
        XCTAssertEqual(store.graphicsQuality, GraphicsQuality.recommendedForDevice)
    }

    func testMatchHistoryPGNImportAndExport() throws {
        let persistence = PersistenceService(baseDirectory: tempDir)
        let store = MatchHistoryStore(persistence: persistence)

        let pgn = """
        [Event "Test Match"]
        [White "Kasparov"]
        [Black "Deep Blue"]
        [Result "1-0"]

        1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 1-0
        """
        let imported = try store.importPGN(pgn)
        XCTAssertEqual(imported.count, 1)
        XCTAssertEqual(store.matches.count, 1)
        XCTAssertEqual(imported[0].whiteName, "Kasparov")
        XCTAssertEqual(imported[0].uciMoves, ["e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6"])

        let exported = store.exportPGN(for: imported[0])
        XCTAssertTrue(exported.contains("e4"))
        XCTAssertTrue(exported.contains("Bb5"))
    }

    func testPuzzleAndTrainingStoresPersist() {
        let persistence = PersistenceService(baseDirectory: tempDir)
        let puzzleStore = PuzzleProgressStore(persistence: persistence)
        let sample = PuzzleItem(
            id: "test_p1",
            fen: Position.startFEN,
            moves: ["e2e4", "e7e5"],
            rating: 1400,
            themes: ["mateIn1"],
            category: "mateIn1",
            explanation: "Sample"
        )
        let initialRating = puzzleStore.rating
        puzzleStore.recordResult(puzzle: sample, solved: true, usedHint: false, isDaily: true)
        XCTAssertGreaterThan(puzzleStore.rating, initialRating)
        XCTAssertTrue(puzzleStore.isSolved("test_p1"))
        XCTAssertTrue(puzzleStore.isDailyCompleted())

        let reloaded = PuzzleProgressStore(persistence: persistence)
        XCTAssertEqual(reloaded.rating, puzzleStore.rating)
        XCTAssertTrue(reloaded.isSolved("test_p1"))

        let training = TrainingProgressStore(persistence: persistence)
        training.markStepCompleted(lessonID: "pawn", stepIndex: 0, totalSteps: 2)
        XCTAssertFalse(training.isLessonCompleted("pawn"))
        training.markStepCompleted(lessonID: "pawn", stepIndex: 1, totalSteps: 2)
        XCTAssertTrue(training.isLessonCompleted("pawn"))
    }

    func testContentLibraryLoadsBundledResources() {
        let library = ContentLibrary(bundle: .main)
        XCTAssertGreaterThan(library.openingBook.count, 0, "Expected ECO opening book entries from Data/eco.tsv")
        XCTAssertEqual(library.featuredOpenings.count, 14, "Expected 14 featured openings in Data/featured_openings.json")
        XCTAssertGreaterThan(library.puzzles.count, 0, "Expected puzzles in Data/puzzles.json")
        XCTAssertGreaterThan(library.lessons.count, 0, "Expected lessons in Data/lessons.json")
    }

    func testThemesAndDifficultiesCount() {
        XCTAssertEqual(BoardTheme.all.count, 10)
        XCTAssertEqual(EngineDifficulty.all.count, 10)
        XCTAssertEqual(BoardTheme.theme(id: "nonexistent_id").id, "classic_wood")
    }
}
