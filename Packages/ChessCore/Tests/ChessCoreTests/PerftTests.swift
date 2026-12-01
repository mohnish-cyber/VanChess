import XCTest
@testable import ChessCore

final class PerftTests: XCTestCase {
    private struct PerftFile: Decodable {
        let description: String
        let positions: [PerftEntry]
    }

    private struct PerftEntry: Decodable {
        let name: String
        let fen: String
        let quick: [String: Int]
        let deep: [String: Int]
    }

    private func loadVectors() throws -> PerftFile {
        // Packages/ChessCore/Tests/ChessCoreTests/PerftTests.swift -> repo root
        let fileURL = URL(fileURLWithPath: #filePath)
        let repoRoot = fileURL
            .deletingLastPathComponent() // ChessCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // ChessCore
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // VanChess
        let perftURL = repoRoot.appendingPathComponent("docs/test-vectors/perft.json")
        let data = try Data(contentsOf: perftURL)
        return try JSONDecoder().decode(PerftFile.self, from: data)
    }

    func testPerftZero() {
        XCTAssertEqual(Position.start.perft(0), 1)
    }

    func testPerftQuickVectors() throws {
        let vectors = try loadVectors()
        XCTAssertFalse(vectors.positions.isEmpty)

        for entry in vectors.positions {
            let pos = try Position(fen: entry.fen)
            let sortedDepths = entry.quick.keys.compactMap(Int.init).sorted()
            for depth in sortedDepths {
                let expected = entry.quick[String(depth)]!
                let actual = pos.perft(depth)
                XCTAssertEqual(
                    actual,
                    expected,
                    "Perft quick mismatch for '\(entry.name)' at depth \(depth) (FEN: \(entry.fen))"
                )
            }
        }
    }

    func testPerftDeepVectors() throws {
        guard ProcessInfo.processInfo.environment["CHESSCORE_DEEP_PERFT"] == "1" else {
            throw XCTSkip("Set CHESSCORE_DEEP_PERFT=1 to run deep perft vectors")
        }

        let vectors = try loadVectors()
        var totalNodes = 0
        let overallStart = Date()

        for entry in vectors.positions {
            let pos = try Position(fen: entry.fen)
            let sortedDepths = entry.deep.keys.compactMap(Int.init).sorted()
            for depth in sortedDepths {
                let expected = entry.deep[String(depth)]!
                let start = Date()
                let actual = pos.perft(depth)
                let elapsed = Date().timeIntervalSince(start)
                totalNodes += actual
                print(String(format: "[PERFT DEEP] %-24s depth=%d nodes=%d (%.3fs)", (entry.name as NSString).utf8String!, depth, actual, elapsed))
                XCTAssertEqual(
                    actual,
                    expected,
                    "Perft deep mismatch for '\(entry.name)' at depth \(depth) (FEN: \(entry.fen))"
                )
            }
        }

        let totalElapsed = Date().timeIntervalSince(overallStart)
        let nps = totalElapsed > 0 ? Double(totalNodes) / totalElapsed : 0
        print(String(format: "[PERFT DEEP] TOTAL nodes=%d in %.3fs (%.1fM nodes/s)", totalNodes, totalElapsed, nps / 1_000_000.0))
    }
}
