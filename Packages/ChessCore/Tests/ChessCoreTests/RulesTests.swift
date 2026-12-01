import XCTest
@testable import ChessCore

final class RulesTests: XCTestCase {

    // MARK: - Castling

    func testCastlingBothSidesWhiteAndBlack() throws {
        let pos = try Position(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
        let wk = Move(uci: "e1g1")!
        let wq = Move(uci: "e1c1")!

        XCTAssertTrue(pos.isLegal(wk))
        XCTAssertTrue(pos.isLegal(wq))

        let wkDetails = try XCTUnwrap(pos.details(for: wk))
        XCTAssertTrue(wkDetails.isCastling)
        XCTAssertEqual(wkDetails.rookFrom, Square("h1"))
        XCTAssertEqual(wkDetails.rookTo, Square("f1"))
        XCTAssertNil(wkDetails.captured)

        let afterWK = pos.applying(wk)
        XCTAssertEqual(afterWK[Square("g1")!], Piece(.king, .white))
        XCTAssertEqual(afterWK[Square("f1")!], Piece(.rook, .white))
        XCTAssertNil(afterWK[Square("e1")!])
        XCTAssertNil(afterWK[Square("h1")!])
        XCTAssertEqual(afterWK.castling, [.blackKingside, .blackQueenside])

        // Black queenside castle
        let bq = Move(uci: "e8c8")!
        XCTAssertTrue(afterWK.isLegal(bq))
        let bqDetails = try XCTUnwrap(afterWK.details(for: bq))
        XCTAssertTrue(bqDetails.isCastling)
        XCTAssertEqual(bqDetails.rookFrom, Square("a8"))
        XCTAssertEqual(bqDetails.rookTo, Square("d8"))

        let afterBQ = afterWK.applying(bq)
        XCTAssertEqual(afterBQ[Square("c8")!], Piece(.king, .black))
        XCTAssertEqual(afterBQ[Square("d8")!], Piece(.rook, .black))
        XCTAssertNil(afterBQ[Square("e8")!])
        XCTAssertNil(afterBQ[Square("a8")!])
        XCTAssertEqual(afterBQ.castling, [])
    }

    func testCastlingBlockedOutThroughIntoCheck() throws {
        // Out of check (black rook on e8 attacks e1)
        let inCheck = try Position(fen: "4r1k1/8/8/8/8/8/8/R3K2R w KQ - 0 1")
        XCTAssertTrue(inCheck.isInCheck)
        XCTAssertFalse(inCheck.isLegal(Move(uci: "e1g1")!))
        XCTAssertFalse(inCheck.isLegal(Move(uci: "e1c1")!))

        // Through check (black rook on f8 attacks f1, rook on d8 attacks d1)
        let throughCheck = try Position(fen: "3r1rk1/8/8/8/8/8/8/R3K2R w KQ - 0 1")
        XCTAssertFalse(throughCheck.isInCheck)
        XCTAssertFalse(throughCheck.isLegal(Move(uci: "e1g1")!))
        XCTAssertFalse(throughCheck.isLegal(Move(uci: "e1c1")!))

        // Into check (rooks on c8 and g8 attack c1 and g1)
        let intoCheck = try Position(fen: "2r3rk/8/8/8/8/8/8/R3K2R w KQ - 0 1")
        XCTAssertFalse(intoCheck.isLegal(Move(uci: "e1g1")!))
        XCTAssertFalse(intoCheck.isLegal(Move(uci: "e1c1")!))

        // b1 attacked is STILL legal for queenside castling!
        let b1Attacked = try Position(fen: "1r4k1/8/8/8/8/8/8/R3K2R w KQ - 0 1")
        XCTAssertTrue(b1Attacked.isLegal(Move(uci: "e1c1")!))
        XCTAssertTrue(b1Attacked.isLegal(Move(uci: "e1g1")!))

        // b1 occupied blocks queenside castling
        let b1Blocked = try Position(fen: "6k1/8/8/8/8/8/8/RN2K2R w KQ - 0 1")
        XCTAssertFalse(b1Blocked.isLegal(Move(uci: "e1c1")!))
        XCTAssertTrue(b1Blocked.isLegal(Move(uci: "e1g1")!))
    }

    func testCastlingRightsLossOnKingRookMoveAndRookCapture() throws {
        // Moving h1 rook only revokes whiteKingside
        let pos = try Position(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
        let afterRookMove = pos.applying(Move(uci: "h1g1")!)
        XCTAssertEqual(afterRookMove.castling, [.whiteQueenside, .blackKingside, .blackQueenside])

        // Moving king revokes both white rights
        let afterKingMove = pos.applying(Move(uci: "e1e2")!)
        XCTAssertEqual(afterKingMove.castling, [.blackKingside, .blackQueenside])

        // Capturing black's h8 rook revokes blackKingside
        let capPos = try Position(fen: "r3k2r/8/8/8/8/8/1B6/R3K2R w KQkq - 0 1")
        let afterCap = capPos.applying(Move(uci: "b2h8")!)
        XCTAssertEqual(afterCap.castling, [.whiteKingside, .whiteQueenside, .blackQueenside])
    }

    // MARK: - En Passant

    func testEnPassantCaptureAndDetails() throws {
        var game = ChessGame()
        try game.makeSAN("e4")
        XCTAssertEqual(game.position.enPassant, Square("e3"))
        // No black pawn can capture en passant, so repetitionKey must omit ep square
        XCTAssertTrue(game.position.repetitionKey.hasSuffix(" -"))

        try game.makeSAN("a6")
        try game.makeSAN("e5")
        try game.makeSAN("d5")
        XCTAssertEqual(game.position.enPassant, Square("d6"))
        // White pawn on e5 CAN legally capture en passant on d6, so repetitionKey must include d6
        XCTAssertTrue(game.position.repetitionKey.hasSuffix(" d6"))

        let epMove = Move(uci: "e5d6")!
        let details = try XCTUnwrap(game.position.details(for: epMove))
        XCTAssertTrue(details.isEnPassant)
        XCTAssertEqual(details.captured, Piece(.pawn, .black))
        XCTAssertEqual(details.capturedSquare, Square("d5"))

        let played = try game.make(epMove)
        XCTAssertEqual(played.san, "exd6")
        XCTAssertEqual(game.position[Square("d6")!], Piece(.pawn, .white))
        XCTAssertNil(game.position[Square("d5")!])
        XCTAssertNil(game.position[Square("e5")!])
        XCTAssertEqual(game.capturedByWhite, [Piece(.pawn, .black)])
    }

    func testEnPassantIllegalWhenExposingKingHorizontally() throws {
        // White king on a5, white pawn on d5, black pawn just double-pushed c7-c5, black rook on h5.
        // Capturing dxc6 e.p. removes both d5 and c5 pawns, exposing white king to black rook on h5!
        let pos = try Position(fen: "8/8/8/K1pP3r/8/8/8/7k w - c6 0 1")
        XCTAssertFalse(pos.isLegal(Move(uci: "d5c6")!))
        // Because no legal ep capture exists, repetitionKey must NOT contain c6
        XCTAssertTrue(pos.repetitionKey.hasSuffix(" -"))
        // Regular forward push d5d6 IS legal
        XCTAssertTrue(pos.isLegal(Move(uci: "d5d6")!))
    }

    func testEnPassantIllegalWhenDiagonallyPinned() throws {
        // White king on a2, white pawn on d5, black bishop on g8 -> on a2-g8 diagonal!
        // Moving d5xc6 leaves the a2-g8 diagonal open to the black bishop on g8!
        let pos = try Position(fen: "6b1/8/8/2pP4/8/8/K7/7k w - c6 0 1")
        XCTAssertFalse(pos.isLegal(Move(uci: "d5c6")!))
        XCTAssertTrue(pos.repetitionKey.hasSuffix(" -"))
    }

    // MARK: - Promotion

    func testAllFourPromotionsAndCapturePromotions() throws {
        let pos = try Position(fen: "3r3k/4P3/8/8/8/8/8/4K3 w - - 0 1")
        let pawnMoves = pos.legalMoves(from: Square("e7")!)
        // 4 push promotions (e8=Q/R/B/N) + 4 capture promotions (exd8=Q/R/B/N) = 8 moves
        XCTAssertEqual(pawnMoves.count, 8)

        // Cannot move to e8 without promotion
        XCTAssertFalse(pos.isLegal(Move(from: Square("e7")!, to: Square("e8")!, promotion: nil)))

        for kind in [PieceKind.queen, .rook, .bishop, .knight] {
            let push = Move(from: Square("e7")!, to: Square("e8")!, promotion: kind)
            XCTAssertTrue(pos.isLegal(push))
            let next = pos.applying(push)
            XCTAssertEqual(next[Square("e8")!], Piece(kind, .white))

            let cap = Move(from: Square("e7")!, to: Square("d8")!, promotion: kind)
            XCTAssertTrue(pos.isLegal(cap))
            let capDetails = try XCTUnwrap(pos.details(for: cap))
            XCTAssertEqual(capDetails.captured, Piece(.rook, .black))
            XCTAssertEqual(capDetails.promotion, kind)
        }

        XCTAssertEqual(pos.san(for: Move(uci: "e7e8q")!), "e8=Q+")
        XCTAssertEqual(pos.san(for: Move(uci: "e7e8r")!), "e8=R+")
        XCTAssertEqual(pos.san(for: Move(uci: "e7e8b")!), "e8=B")
        XCTAssertEqual(pos.san(for: Move(uci: "e7e8n")!), "e8=N")
        XCTAssertEqual(pos.san(for: Move(uci: "e7d8q")!), "exd8=Q+")
    }

    // MARK: - Checkmates

    func testFoolsMate() throws {
        var game = ChessGame()
        try game.makeSAN("f3")
        try game.makeSAN("e5")
        try game.makeSAN("g4")
        let mate = try game.makeSAN("Qh4")
        XCTAssertEqual(mate.san, "Qh4#")
        XCTAssertTrue(mate.details.givesCheck)
        XCTAssertTrue(mate.details.isCheckmate)
        XCTAssertTrue(game.position.isCheckmate)
        XCTAssertEqual(game.outcome, GameOutcome(result: .blackWins, reason: .checkmate))
        XCTAssertEqual(game.outcome?.winner, .black)
    }

    func testScholarsMate() throws {
        var game = ChessGame()
        for san in ["e4", "e5", "Qh5", "Nc6", "Bc4", "Nf6"] {
            try game.makeSAN(san)
        }
        let mate = try game.makeSAN("Qxf7")
        XCTAssertEqual(mate.san, "Qxf7#")
        XCTAssertEqual(game.outcome, GameOutcome(result: .whiteWins, reason: .checkmate))
        XCTAssertEqual(game.outcome?.winner, .white)
    }

    func testBackRankMate() throws {
        var game = try ChessGame(fen: "6k1/5ppp/8/8/8/8/8/3R2K1 w - - 0 1")
        let mate = try game.makeSAN("Rd8")
        XCTAssertEqual(mate.san, "Rd8#")
        XCTAssertTrue(game.position.isCheckmate)
        XCTAssertEqual(game.outcome, GameOutcome(result: .whiteWins, reason: .checkmate))
    }

    func testSmotheredMate() throws {
        // Classic smothered mate: Black king on h8, rook on g8, pawns on g7 and h7, White knight delivers Nf7#
        var game = try ChessGame(fen: "6rk/6pp/8/6N1/8/8/8/6K1 w - - 0 1")
        let mate = try game.makeSAN("Nf7")
        XCTAssertEqual(mate.san, "Nf7#")
        XCTAssertTrue(game.position.isCheckmate)
        XCTAssertEqual(game.outcome, GameOutcome(result: .whiteWins, reason: .checkmate))
    }

    // MARK: - Stalemate

    func testStalemate() throws {
        var game = try ChessGame(fen: "7k/5K2/8/8/8/8/6Q1/8 w - - 0 1")
        try game.makeSAN("Qg6")
        XCTAssertTrue(game.position.isStalemate)
        XCTAssertFalse(game.position.isInCheck)
        XCTAssertEqual(game.outcome, GameOutcome(result: .draw, reason: .stalemate))
        XCTAssertNil(game.outcome?.winner)
    }

    // MARK: - Insufficient Material

    func testInsufficientMaterialVariants() throws {
        // Dead positions (true)
        XCTAssertTrue(try Position(fen: "8/8/4k3/8/8/4K3/8/8 w - - 0 1").hasInsufficientMaterial) // K v K
        XCTAssertTrue(try Position(fen: "8/8/4k3/8/8/4KB2/8/8 w - - 0 1").hasInsufficientMaterial) // K+B v K
        XCTAssertTrue(try Position(fen: "8/8/4k3/8/8/4KN2/8/8 w - - 0 1").hasInsufficientMaterial) // K+N v K
        // K+B(light) v K+B(light): c1 is dark, f1 is light; c8 is light, f8 is dark -> f1 & c8 both light!
        XCTAssertTrue(try Position(fen: "2b1k3/8/8/8/8/8/8/4KB2 w - - 0 1").hasInsufficientMaterial)
        // Multiple bishops all on light squares
        XCTAssertTrue(try Position(fen: "2b1k3/8/8/8/8/1B6/8/4KB2 w - - 0 1").hasInsufficientMaterial)

        // Sufficient / non-dead positions (false)
        // Opposite-colored bishops: f1 (light) vs f8 (dark)
        XCTAssertFalse(try Position(fen: "4kb2/8/8/8/8/8/8/4KB2 w - - 0 1").hasInsufficientMaterial)
        // Bishop pair on same side
        XCTAssertFalse(try Position(fen: "4k3/8/8/8/8/8/8/2B1KB2 w - - 0 1").hasInsufficientMaterial)
        // K+N v K+N (helpmate possible)
        XCTAssertFalse(try Position(fen: "4kn2/8/8/8/8/8/8/4KN2 w - - 0 1").hasInsufficientMaterial)
        // K+N+N v K (helpmate possible)
        XCTAssertFalse(try Position(fen: "4k3/8/8/8/8/8/8/3NKN2 w - - 0 1").hasInsufficientMaterial)
        // Pawn present
        XCTAssertFalse(try Position(fen: "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1").hasInsufficientMaterial)
        // Rook present
        XCTAssertFalse(try Position(fen: "4k3/8/8/8/8/8/8/R3K3 w - - 0 1").hasInsufficientMaterial)

        // Automatic draw when capturing down to bare kings
        var game = try ChessGame(fen: "4k3/8/8/8/8/8/4r3/4K3 w - - 0 1")
        try game.makeSAN("Kxe2")
        XCTAssertEqual(game.outcome, GameOutcome(result: .draw, reason: .insufficientMaterial))
    }

    // MARK: - Threefold & Fivefold Repetition

    func testThreefoldClaimAndAutomaticFivefold() throws {
        var game = ChessGame()

        func cycleKnights() throws {
            try game.makeSAN("Nf3")
            try game.makeSAN("Nf6")
            try game.makeSAN("Ng1")
            try game.makeSAN("Ng8")
        }

        // Start = 1st occurrence
        XCTAssertFalse(game.canClaimThreefoldRepetition)
        XCTAssertFalse(game.claimDraw())

        // 2nd occurrence
        try cycleKnights()
        XCTAssertFalse(game.canClaimThreefoldRepetition)

        // 3rd occurrence -> claimable, NOT automatic
        try cycleKnights()
        XCTAssertTrue(game.canClaimThreefoldRepetition)
        XCTAssertNil(game.outcome)

        // Test claiming on a copy
        var claimCopy = game
        XCTAssertTrue(claimCopy.claimDraw())
        XCTAssertEqual(claimCopy.outcome, GameOutcome(result: .draw, reason: .threefoldRepetition))

        // Continue original game to 4th occurrence -> still ongoing
        try cycleKnights()
        XCTAssertTrue(game.canClaimThreefoldRepetition)
        XCTAssertNil(game.outcome)

        // 5th occurrence -> automatic fivefold repetition!
        try cycleKnights()
        XCTAssertEqual(game.outcome, GameOutcome(result: .draw, reason: .fivefoldRepetition))
        XCTAssertThrowsError(try game.makeSAN("e4")) { error in
            XCTAssertEqual(error as? ChessGameError, .gameOver)
        }
    }

    func testRepetitionRespectsCastlingRights() throws {
        // Start with rook on h1 and castling right K; move Rh1-g1-h1 -> castling right lost,
        // so that position does NOT equal the starting position!
        var game = try ChessGame(fen: "4k3/8/8/8/8/8/8/4K2R w K - 0 1")
        try game.makeSAN("Rg1")
        try game.makeSAN("Kd8")
        try game.makeSAN("Rh1")
        try game.makeSAN("Ke8") // 1st time WITHOUT castling right
        XCTAssertFalse(game.canClaimThreefoldRepetition)

        try game.makeSAN("Rg1")
        try game.makeSAN("Kd8")
        try game.makeSAN("Rh1")
        try game.makeSAN("Ke8") // 2nd time WITHOUT castling right (NOT 3rd!)
        XCTAssertFalse(game.canClaimThreefoldRepetition)

        try game.makeSAN("Rg1")
        try game.makeSAN("Kd8")
        try game.makeSAN("Rh1")
        try game.makeSAN("Ke8") // 3rd time WITHOUT castling right -> NOW claimable!
        XCTAssertTrue(game.canClaimThreefoldRepetition)
    }

    // MARK: - Fifty-Move & Seventy-Five-Move Rules

    func testFiftyMoveClaimAndSeventyFiveMoveAutomatic() throws {
        var game = try ChessGame(fen: "4k3/8/8/8/8/8/8/R3K3 w - - 99 50")
        XCTAssertFalse(game.canClaimFiftyMoveRule)
        try game.makeSAN("Ra2") // halfmoveClock -> 100
        XCTAssertTrue(game.canClaimFiftyMoveRule)
        XCTAssertNil(game.outcome)

        var claimed = game
        XCTAssertTrue(claimed.claimDraw())
        XCTAssertEqual(claimed.outcome, GameOutcome(result: .draw, reason: .fiftyMoveRule))

        // Seventy-five move rule (halfmoveClock 149 -> 150)
        var game75 = try ChessGame(fen: "4k3/8/8/8/8/8/8/R3K3 w - - 149 75")
        XCTAssertNil(game75.outcome)
        try game75.makeSAN("Ra2") // halfmoveClock -> 150, not checkmate
        XCTAssertEqual(game75.outcome, GameOutcome(result: .draw, reason: .seventyFiveMoveRule))
    }

    func testSeventyFiveMoveRuleDoesNotOverrideCheckmate() throws {
        // Halfmove clock is 149; White delivers back-rank checkmate on the 150th half-move!
        var game = try ChessGame(fen: "6k1/5ppp/8/8/8/8/8/3R2K1 w - - 149 75")
        let mate = try game.makeSAN("Rd8")
        XCTAssertEqual(mate.san, "Rd8#")
        XCTAssertEqual(game.position.halfmoveClock, 150)
        XCTAssertEqual(game.outcome, GameOutcome(result: .whiteWins, reason: .checkmate))
    }

    // MARK: - Timeout vs Insufficient Material, Resignation, Agreement

    func testTimeoutVsInsufficientMaterial() throws {
        // White has bare king, Black has K+Q; Black flags -> draw!
        var g1 = try ChessGame(fen: "4kq2/8/8/8/8/8/8/4K3 b - - 0 1")
        g1.flagFall(.black)
        XCTAssertEqual(g1.outcome, GameOutcome(result: .draw, reason: .timeoutVsInsufficientMaterial))

        // White has K+N, Black has K+Q; Black flags -> draw!
        var g2 = try ChessGame(fen: "4kq2/8/8/8/8/8/8/4KN2 b - - 0 1")
        g2.flagFall(.black)
        XCTAssertEqual(g2.outcome, GameOutcome(result: .draw, reason: .timeoutVsInsufficientMaterial))

        // White has K+B, Black has K+R; Black flags -> draw!
        var g3 = try ChessGame(fen: "4kr2/8/8/8/8/8/8/4KB2 b - - 0 1")
        g3.flagFall(.black)
        XCTAssertEqual(g3.outcome, GameOutcome(result: .draw, reason: .timeoutVsInsufficientMaterial))

        // White has K+P, Black has K+Q; Black flags -> White wins on time!
        var g4 = try ChessGame(fen: "4kq2/8/8/8/8/8/4P3/4K3 b - - 0 1")
        g4.flagFall(.black)
        XCTAssertEqual(g4.outcome, GameOutcome(result: .whiteWins, reason: .timeout))

        // White has K+B+B (opposite colors), Black flags -> White wins on time!
        var g5 = try ChessGame(fen: "4k3/8/8/8/8/8/8/2B1KB2 b - - 0 1")
        g5.flagFall(.black)
        XCTAssertEqual(g5.outcome, GameOutcome(result: .whiteWins, reason: .timeout))

        // White flags when Black has K+Q -> Black wins on time!
        var g6 = try ChessGame(fen: "4kq2/8/8/8/8/8/8/4K3 w - - 0 1")
        g6.flagFall(.white)
        XCTAssertEqual(g6.outcome, GameOutcome(result: .blackWins, reason: .timeout))
    }

    func testResignationAndDrawAgreement() throws {
        var g1 = ChessGame()
        g1.resign(.white)
        XCTAssertEqual(g1.outcome, GameOutcome(result: .blackWins, reason: .resignation))
        XCTAssertEqual(g1.outcome?.winner, .black)

        var g2 = ChessGame()
        g2.resign(.black)
        XCTAssertEqual(g2.outcome, GameOutcome(result: .whiteWins, reason: .resignation))
        XCTAssertEqual(g2.outcome?.winner, .white)

        var g3 = ChessGame()
        g3.agreeDraw()
        XCTAssertEqual(g3.outcome, GameOutcome(result: .draw, reason: .agreement))
        XCTAssertNil(g3.outcome?.winner)

        XCTAssertThrowsError(try g3.makeSAN("e4")) { err in
            XCTAssertEqual(err as? ChessGameError, .gameOver)
        }
    }

    // MARK: - Undo / Redo / Material Balance

    func testUndoRedoAndMaterialBalance() throws {
        var game = ChessGame()
        XCTAssertNil(game.undo())
        XCTAssertNil(game.redo())
        XCTAssertEqual(game.position.materialBalance(), 0)

        try game.makeSAN("e4")
        try game.makeSAN("d5")
        try game.makeSAN("exd5")
        XCTAssertEqual(game.position.materialBalance(), 1)
        XCTAssertEqual(game.capturedByWhite, [Piece(.pawn, .black)])
        XCTAssertTrue(game.capturedByBlack.isEmpty)

        // Undo capture
        let undone = try XCTUnwrap(game.undo())
        XCTAssertEqual(undone.san, "exd5")
        XCTAssertEqual(game.position.materialBalance(), 0)
        XCTAssertTrue(game.capturedByWhite.isEmpty)
        XCTAssertEqual(game.redoStack.count, 1)

        // Redo capture
        let redone = try XCTUnwrap(game.redo())
        XCTAssertEqual(redone.san, "exd5")
        XCTAssertEqual(game.position.materialBalance(), 1)
        XCTAssertEqual(game.capturedByWhite, [Piece(.pawn, .black)])
        XCTAssertTrue(game.redoStack.isEmpty)

        // Undo and branch clears redoStack
        _ = game.undo()
        try game.makeSAN("Nc3")
        XCTAssertTrue(game.redoStack.isEmpty)

        // Undo checkmate clears outcome, redo restores checkmate outcome
        var mateGame = ChessGame()
        try mateGame.makeSAN("f3")
        try mateGame.makeSAN("e5")
        try mateGame.makeSAN("g4")
        try mateGame.makeSAN("Qh4")
        XCTAssertEqual(mateGame.outcome?.reason, .checkmate)

        _ = mateGame.undo()
        XCTAssertNil(mateGame.outcome)
        _ = mateGame.redo()
        XCTAssertEqual(mateGame.outcome, GameOutcome(result: .blackWins, reason: .checkmate))
    }
}
