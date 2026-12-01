import XCTest
@testable import ChessCore

final class DataValidationTests: XCTestCase {
    private var dataDirURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // ChessCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // ChessCore
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // VanChess
            .appendingPathComponent("VanChess/Resources/Data")
    }

    // MARK: - featured_openings.json

    private struct FeaturedOpeningsFile: Decodable {
        let openings: [FeaturedOpening]
    }

    private struct FeaturedOpening: Decodable {
        let id: String
        let name: String
        let eco: String
        let family: String
        let description: String
        let ideas: [String]
        let moves: [String]
        let explanations: [String]
        let variations: [FeaturedVariation]
    }

    private struct FeaturedVariation: Decodable {
        let name: String
        let moves: [String]
    }

    func testFeaturedOpeningsData() throws {
        let url = dataDirURL.appendingPathComponent("featured_openings.json")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("featured_openings.json not present at \(url.path)")
        }

        let data = try Data(contentsOf: url)
        let file = try JSONDecoder().decode(FeaturedOpeningsFile.self, from: data)
        XCTAssertFalse(file.openings.isEmpty)

        for opening in file.openings {
            XCTAssertFalse(opening.id.isEmpty)
            XCTAssertFalse(opening.name.isEmpty)
            XCTAssertFalse(opening.moves.isEmpty, "Opening \(opening.id) has no moves")
            XCTAssertEqual(
                opening.explanations.count,
                opening.moves.count,
                "Opening \(opening.id) explanations count must match moves count"
            )

            var game = ChessGame()
            for (idx, san) in opening.moves.enumerated() {
                XCTAssertNoThrow(
                    try game.makeSAN(san),
                    "Opening \(opening.id) move #\(idx + 1) '\(san)' is illegal"
                )
            }

            for variation in opening.variations {
                var vGame = ChessGame()
                for (idx, san) in variation.moves.enumerated() {
                    XCTAssertNoThrow(
                        try vGame.makeSAN(san),
                        "Opening \(opening.id) variation '\(variation.name)' move #\(idx + 1) '\(san)' is illegal"
                    )
                }
            }
        }
    }

    // MARK: - puzzles.json

    private struct PuzzlesFile: Decodable {
        let source: String
        let license: String
        let puzzles: [PuzzleEntry]
    }

    private struct PuzzleEntry: Decodable {
        let id: String
        let fen: String
        let moves: [String]
        let rating: Int
        let themes: [String]
        let category: String
        let explanation: String
    }

    func testPuzzlesData() throws {
        let url = dataDirURL.appendingPathComponent("puzzles.json")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("puzzles.json not present at \(url.path)")
        }

        let validCategories: Set<String> = [
            "mateIn1", "mateIn2", "mateIn3", "fork", "pin", "skewer",
            "discoveredAttack", "endgame", "opening", "beginner"
        ]

        let data = try Data(contentsOf: url)
        let file = try JSONDecoder().decode(PuzzlesFile.self, from: data)
        XCTAssertFalse(file.puzzles.isEmpty)

        for puzzle in file.puzzles {
            XCTAssertFalse(puzzle.id.isEmpty)
            XCTAssertTrue(
                validCategories.contains(puzzle.category),
                "Puzzle \(puzzle.id) has unknown category '\(puzzle.category)'"
            )
            XCTAssertGreaterThanOrEqual(puzzle.moves.count, 2, "Puzzle \(puzzle.id) must have setup + solution moves")

            var pos = try Position(fen: puzzle.fen)
            for (idx, uci) in puzzle.moves.enumerated() {
                let move = try XCTUnwrap(Move(uci: uci), "Puzzle \(puzzle.id) invalid UCI '\(uci)'")
                XCTAssertTrue(
                    pos.isLegal(move),
                    "Puzzle \(puzzle.id) move #\(idx) '\(uci)' illegal in FEN \(pos.fen)"
                )
                pos = pos.applying(move)
            }
        }
    }

    // MARK: - lessons.json

    private struct LessonsFile: Decodable {
        let lessons: [LessonEntry]
    }

    private struct LessonEntry: Decodable {
        let id: String
        let title: String
        let category: String
        let summary: String
        let steps: [LessonStep]
    }

    private struct LessonStep: Decodable {
        let text: String
        let fen: String
        let highlights: [String]
        let task: LessonTask?
    }

    private struct LessonTask: Decodable {
        let prompt: String
        let solution: [String]
    }

    func testLessonsData() throws {
        let url = dataDirURL.appendingPathComponent("lessons.json")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("lessons.json not present at \(url.path)")
        }

        let data = try Data(contentsOf: url)
        let file = try JSONDecoder().decode(LessonsFile.self, from: data)
        XCTAssertFalse(file.lessons.isEmpty)

        for lesson in file.lessons {
            XCTAssertFalse(lesson.id.isEmpty)
            XCTAssertFalse(lesson.steps.isEmpty, "Lesson \(lesson.id) has no steps")

            for (idx, step) in lesson.steps.enumerated() {
                let pos = try Position(fen: step.fen)
                for sqName in step.highlights {
                    XCTAssertNotNil(
                        Square(sqName),
                        "Lesson \(lesson.id) step \(idx) has invalid highlight square '\(sqName)'"
                    )
                }
                if let task = step.task {
                    XCTAssertFalse(task.solution.isEmpty, "Lesson \(lesson.id) step \(idx) task has empty solution")
                    for uci in task.solution {
                        let move = try XCTUnwrap(
                            Move(uci: uci),
                            "Lesson \(lesson.id) step \(idx) invalid UCI solution '\(uci)'"
                        )
                        XCTAssertTrue(
                            pos.isLegal(move),
                            "Lesson \(lesson.id) step \(idx) solution '\(uci)' illegal in FEN \(step.fen)"
                        )
                    }
                }
            }
        }
    }

    // MARK: - eco.tsv

    func testEcoTSVData() throws {
        let url = dataDirURL.appendingPathComponent("eco.tsv")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("eco.tsv not present at \(url.path)")
        }

        let text = try String(contentsOf: url, encoding: .utf8)
        let book = OpeningBook(tsv: text)
        XCTAssertGreaterThan(book.count, 100, "Expected substantial ECO opening book")

        // Verify common opening identifications
        let italian = book.identify(sanMoves: ["e4", "e5", "Nf3", "Nc6", "Bc4"])
        XCTAssertNotNil(italian)
        let sicilian = book.identify(sanMoves: ["e4", "c5"])
        XCTAssertNotNil(sicilian)
    }
}
