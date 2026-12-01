import XCTest
@testable import ChessCore

final class NotationTests: XCTestCase {

    // MARK: - FEN Roundtrip & Validation

    func testFENRoundtrips() throws {
        let fens = [
            Position.startFEN,
            "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
            "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1",
            "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 12 45",
            "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8"
        ]
        for fen in fens {
            let pos = try Position(fen: fen)
            XCTAssertEqual(pos.fen, fen)
        }
    }

    func testFENValidationRejectsInvalidStrings() {
        let badFENs = [
            "",
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq -",            // missing clocks
            "rnbqkbnr/pppppppp/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",           // 7 ranks
            "rnbqkbnr/ppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",          // 7 files in rank 7
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNX w KQkq - 0 1",         // invalid piece X
            "Pnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1",         // pawn on rank 8
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKKNR w KQkq - 0 1",         // two white kings
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR x KQkq - 0 1",         // invalid side
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkx - 0 1",         // invalid castling
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KK - 0 1",           // duplicate castling
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq e3 0 1",        // wrong ep rank for white
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq e6 0 1",        // wrong ep rank for black
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - -1 1",        // negative halfmove
            "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 0"          // zero fullmove
        ]
        for fen in badFENs {
            XCTAssertThrowsError(try Position(fen: fen), "Expected FENError for: \(fen)") { err in
                if case FENError.invalid = err {
                    // expected
                } else {
                    XCTFail("Expected FENError.invalid, got \(err)")
                }
            }
        }
    }

    // MARK: - SAN Disambiguation & Tolerant Parsing

    func testSANDisambiguationFileRankAndBoth() throws {
        // File disambiguation: two knights on b1 and f3 can both go to d2
        let filePos = try Position(fen: "4k3/8/8/8/8/5N2/8/1N2K3 w - - 0 1")
        XCTAssertEqual(filePos.san(for: Move(uci: "b1d2")!), "Nbd2")
        XCTAssertEqual(filePos.san(for: Move(uci: "f3d2")!), "Nfd2")
        XCTAssertEqual(filePos.move(fromSAN: "Nbd2"), Move(uci: "b1d2"))
        XCTAssertEqual(filePos.move(fromSAN: "Nfd2"), Move(uci: "f3d2"))

        // Rank disambiguation: two rooks on e1 and e5 can both go to e3
        let rankPos = try Position(fen: "7k/8/8/4R3/8/8/8/4R1K1 w - - 0 1")
        XCTAssertEqual(rankPos.san(for: Move(uci: "e1e3")!), "R1e3")
        XCTAssertEqual(rankPos.san(for: Move(uci: "e5e3")!), "R5e3")
        XCTAssertEqual(rankPos.move(fromSAN: "R1e3"), Move(uci: "e1e3"))
        XCTAssertEqual(rankPos.move(fromSAN: "R5e3"), Move(uci: "e5e3"))

        // Full square disambiguation: 3 queens on a1, a5, e5 can all go to e1
        let bothPos = try Position(fen: "8/7k/8/Q3Q3/8/8/8/Q5K1 w - - 0 1")
        XCTAssertEqual(bothPos.san(for: Move(uci: "a5e1")!), "Qa5e1")
        XCTAssertEqual(bothPos.san(for: Move(uci: "a1e1")!), "Q1e1")
        XCTAssertEqual(bothPos.san(for: Move(uci: "e5e1")!), "Qee1")
        XCTAssertEqual(bothPos.move(fromSAN: "Qa5e1"), Move(uci: "a5e1"))

        // Pinned piece does NOT cause disambiguation!
        // White knight on f3 is pinned to king on e1? Wait: white king on e1, white knight on e2, black rook on e8; white knight on b1 -> only b1 can go to d2!
        let pinnedPos = try Position(fen: "4r1k1/8/8/8/8/8/4N3/1N2K3 w - - 0 1")
        XCTAssertEqual(pinnedPos.san(for: Move(uci: "b1d2")!), "Nd2")
    }

    func testTolerantSANParsing() throws {
        // Castling 0-0 and 0-0-0 with annotations
        let castlePos = try Position(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
        XCTAssertEqual(castlePos.move(fromSAN: "0-0"), Move(uci: "e1g1"))
        XCTAssertEqual(castlePos.move(fromSAN: "0-0-0!"), Move(uci: "e1c1"))
        XCTAssertEqual(castlePos.move(fromSAN: "O-O+?"), Move(uci: "e1g1"))

        // Promotion without '=' and lowercase after '='
        let promoPos = try Position(fen: "7k/4P3/8/8/8/8/8/4K3 w - - 0 1")
        XCTAssertEqual(promoPos.move(fromSAN: "e8Q"), Move(uci: "e7e8q"))
        XCTAssertEqual(promoPos.move(fromSAN: "e8=q+!"), Move(uci: "e7e8q"))
        XCTAssertEqual(promoPos.move(fromSAN: "e8N?!"), Move(uci: "e7e8n"))

        // En passant with "e.p." suffix
        let epPos = try Position(fen: "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1")
        XCTAssertEqual(epPos.move(fromSAN: "exd6 e.p."), Move(uci: "e5d6"))
        XCTAssertEqual(epPos.move(fromSAN: "exd6!!"), Move(uci: "e5d6"))

        // Invalid SAN returns nil
        XCTAssertNil(Position.start.move(fromSAN: "Ke2"))
        XCTAssertNil(Position.start.move(fromSAN: ""))
        XCTAssertNil(Position.start.move(fromSAN: "Z9"))
    }

    // MARK: - UCI Moves & Square helpers

    func testUCIMovesAndSquares() {
        XCTAssertEqual(Square("a1")?.index, 0)
        XCTAssertEqual(Square("h1")?.index, 7)
        XCTAssertEqual(Square("a8")?.index, 56)
        XCTAssertEqual(Square("h8")?.index, 63)
        XCTAssertFalse(Square("a1")!.isLight)
        XCTAssertTrue(Square("h1")!.isLight)
        XCTAssertTrue(Square("a8")!.isLight)
        XCTAssertFalse(Square("h8")!.isLight)
        XCTAssertNil(Square("i1"))
        XCTAssertNil(Square("a9"))
        XCTAssertNil(Square("e44"))

        let m = Move(uci: "e7e8q")
        XCTAssertEqual(m?.from, Square("e7"))
        XCTAssertEqual(m?.to, Square("e8"))
        XCTAssertEqual(m?.promotion, .queen)
        XCTAssertEqual(m?.uci, "e7e8q")
        XCTAssertEqual(Move(uci: "e7e8Q"), m)
        XCTAssertNil(Move(uci: "e7e8k"))
        XCTAssertNil(Move(uci: "e2"))
    }

    // MARK: - PGN Export & Multi-Game Import

    func testPGNRoundtripAndWrapping() throws {
        var game = ChessGame()
        game.tags["Event"] = "Van \"Chess\" Cup"
        game.tags["Site"] = "Cupertino"
        game.tags["Date"] = "2026.12.01"
        game.tags["Round"] = "1"
        game.tags["White"] = "Alice"
        game.tags["Black"] = "Bob"
        game.tags["ECO"] = "C50"

        // Play the Opera Game (Morphy vs Duke Karl / Count Isouard)
        let operaMoves = [
            "e4", "e5", "Nf3", "d6", "d4", "Bg4", "dxe5", "Bxf3", "Qxf3", "dxe5",
            "Bc4", "Nf6", "Qb3", "Qe7", "Nc3", "c6", "Bg5", "b5", "Nxb5", "cxb5",
            "Bxb5+", "Nbd7", "O-O-O", "Rd8", "Rxd7", "Rxd7", "Rd1", "Qe6", "Bxd7+", "Nxd7",
            "Qb8+", "Nxb8", "Rd8#"
        ]
        for san in operaMoves {
            try game.makeSAN(san)
        }
        XCTAssertEqual(game.outcome, GameOutcome(result: .whiteWins, reason: .checkmate))

        let exported = game.pgn()
        // Verify STR tags and escaped quote
        XCTAssertTrue(exported.contains("[Event \"Van \\\"Chess\\\" Cup\"]"))
        XCTAssertTrue(exported.contains("[ECO \"C50\"]"))
        XCTAssertTrue(exported.contains("[Result \"1-0\"]"))

        // Verify movetext lines are wrapped at <= 80 characters
        let movetextSection = exported.components(separatedBy: "\n\n").last ?? ""
        for line in movetextSection.split(separator: "\n") {
            XCTAssertLessThanOrEqual(line.count, 80, "PGN movetext line exceeded 80 chars: \(line)")
        }

        // Re-import and verify exact roundtrip
        let parsed = try ChessGame.parsePGN(exported)
        XCTAssertEqual(parsed.count, 1)
        let reimported = parsed[0]
        XCTAssertEqual(reimported.tags["Event"], "Van \"Chess\" Cup")
        XCTAssertEqual(reimported.tags["White"], "Alice")
        XCTAssertEqual(reimported.moves.map(\.san), game.moves.map(\.san))
        XCTAssertEqual(reimported.position.fen, game.position.fen)
        XCTAssertEqual(reimported.outcome, GameOutcome(result: .whiteWins, reason: .checkmate))
    }

    func testMultiGamePGNImportWithCommentsVariationsNAGsAndCustomFEN() throws {
        let complexPGN = """
        % PGN escape line should be ignored
        [Event "Annotated Game"]
        [Site "Paris"]
        [Date "1858.??.??"]
        [Round "?"]
        [White "Paul Morphy"]
        [Black "Duke Karl / Count Isouard"]
        [Result "1-0"]

        1.e4 e5 {A classical open game! (with parens inside comment)} 2. Nf3 $1 d6 ; Philidor Defense
        3. d4 Bg4?! (3... exd4 4. Nxd4 (4. Qxd4 Nc6) 4... Nf6) 4. dxe5 Bxf3 5. Qxf3 dxe5
        6. Bc4 Nf6 7. Qb3 Qe7 8. Nc3 c6 9. Bg5 b5?! 10. Nxb5! $14 cxb5 11. Bxb5+ Nbd7
        12. 0-0-0 Rd8 13. Rxd7 Rxd7 14. Rd1 Qe6 15. Bxd7+ Nxd7 16. Qb8+!! Nxb8 17. Rd8# 1-0

        [Event "Custom FEN Endgame"]
        [Site "Online"]
        [Date "2026.12.01"]
        [Round "2"]
        [White "Solver"]
        [Black "Opponent"]
        [SetUp "1"]
        [FEN "6k1/5ppp/8/8/8/8/8/3R2K1 w - - 0 1"]
        [Result "1-0"]

        {Simple back rank finish}
        1. Rd8# 1-0
        """

        let games = try ChessGame.parsePGN(complexPGN)
        XCTAssertEqual(games.count, 2)

        // Game 1
        XCTAssertEqual(games[0].tags["White"], "Paul Morphy")
        XCTAssertEqual(games[0].moves.count, 33)
        XCTAssertEqual(games[0].moves.last?.san, "Rd8#")
        XCTAssertEqual(games[0].outcome, GameOutcome(result: .whiteWins, reason: .checkmate))

        // Game 2 (custom FEN)
        XCTAssertEqual(games[1].startPosition.fen, "6k1/5ppp/8/8/8/8/8/3R2K1 w - - 0 1")
        XCTAssertEqual(games[1].moves.count, 1)
        XCTAssertEqual(games[1].moves[0].san, "Rd8#")
        XCTAssertEqual(games[1].outcome, GameOutcome(result: .whiteWins, reason: .checkmate))

        // Exporting custom-FEN game must emit SetUp and FEN tags
        let exportedCustom = games[1].pgn()
        XCTAssertTrue(exportedCustom.contains("[SetUp \"1\"]"))
        XCTAssertTrue(exportedCustom.contains("[FEN \"6k1/5ppp/8/8/8/8/8/3R2K1 w - - 0 1\"]"))
    }
}
