import XCTest
@testable import ChessCore

final class ClockAndAnalysisTests: XCTestCase {

    // MARK: - TimeControl & ChessClock

    func testTimeControlPresetsAndCustom() {
        XCTAssertEqual(TimeControl.presets.count, 9)
        XCTAssertEqual(TimeControl.bullet1.initialSeconds, 60)
        XCTAssertEqual(TimeControl.bullet1.category, "Bullet")
        XCTAssertEqual(TimeControl.bullet1.displayName, "1+0")

        XCTAssertEqual(TimeControl.bullet2.initialSeconds, 120)
        XCTAssertEqual(TimeControl.bullet2.category, "Bullet")

        XCTAssertEqual(TimeControl.blitz3.initialSeconds, 180)
        XCTAssertEqual(TimeControl.blitz3.category, "Blitz")

        XCTAssertEqual(TimeControl.blitz5.initialSeconds, 300)
        XCTAssertEqual(TimeControl.blitz5.category, "Blitz")

        XCTAssertEqual(TimeControl.rapid10.initialSeconds, 600)
        XCTAssertEqual(TimeControl.rapid10.category, "Rapid")

        XCTAssertEqual(TimeControl.rapid15.initialSeconds, 900)
        XCTAssertEqual(TimeControl.rapid15.category, "Rapid")

        XCTAssertEqual(TimeControl.classical30.initialSeconds, 1800)
        XCTAssertEqual(TimeControl.classical30.category, "Classical")

        XCTAssertEqual(TimeControl.classical60.initialSeconds, 3600)
        XCTAssertEqual(TimeControl.classical60.category, "Classical")

        XCTAssertTrue(TimeControl.unlimited.isUnlimited)
        XCTAssertEqual(TimeControl.unlimited.displayName, "Unlimited")
        XCTAssertEqual(TimeControl.unlimited.category, "Unlimited")

        let custom = TimeControl(initialSeconds: 180, incrementSeconds: 2)
        XCTAssertEqual(custom.displayName, "3+2")
        XCTAssertEqual(custom.category, "Blitz")
        XCTAssertFalse(custom.isUnlimited)
    }

    func testChessClockIncrementPauseFlagAndSync() throws {
        let tc = TimeControl(initialSeconds: 60, incrementSeconds: 2)
        var clock = ChessClock(timeControl: tc)

        XCTAssertNil(clock.activeColor)
        XCTAssertFalse(clock.isPaused)
        XCTAssertEqual(clock.remaining(.white, now: 100), 60, accuracy: 0.001)
        XCTAssertEqual(clock.remaining(.black, now: 100), 60, accuracy: 0.001)

        // White starts at t=100, thinks for 5s, presses at t=105 -> 60 - 5 + 2 = 57s
        clock.start(.white, now: 100)
        XCTAssertEqual(clock.activeColor, .white)
        XCTAssertEqual(clock.remaining(.white, now: 103), 57, accuracy: 0.001)
        XCTAssertEqual(clock.remaining(.black, now: 103), 60, accuracy: 0.001)

        clock.press(now: 105)
        XCTAssertEqual(clock.activeColor, .black)
        XCTAssertEqual(clock.remaining(.white, now: 105), 57, accuracy: 0.001)
        XCTAssertEqual(clock.remaining(.black, now: 105), 60, accuracy: 0.001)

        // Black thinks 10s (t=105..115), then clock is paused for 30s (t=115..145)
        clock.pause(now: 115)
        XCTAssertTrue(clock.isPaused)
        XCTAssertEqual(clock.remaining(.black, now: 145), 50, accuracy: 0.001)
        XCTAssertNil(clock.flagged(now: 145))

        // Resume at t=145, wait 50s -> black flags at t=195!
        clock.resume(now: 145)
        XCTAssertFalse(clock.isPaused)
        XCTAssertEqual(clock.remaining(.black, now: 194), 1, accuracy: 0.001)
        XCTAssertNil(clock.flagged(now: 194))
        XCTAssertEqual(clock.remaining(.black, now: 195), 0, accuracy: 0.001)
        XCTAssertEqual(clock.flagged(now: 195), .black)

        // Pressing after flagging should NOT resurrect the flagged player with increment
        clock.press(now: 196)
        XCTAssertEqual(clock.remaining(.black, now: 196), 0, accuracy: 0.001)

        // Online sync via setRemaining
        clock.setRemaining(white: 42.5, black: 38.25)
        clock.start(.white, now: 200)
        XCTAssertEqual(clock.remaining(.white, now: 200), 42.5, accuracy: 0.001)
        XCTAssertEqual(clock.remaining(.black, now: 200), 38.25, accuracy: 0.001)

        // Codable roundtrip (including unlimited clock!)
        let unlimitedClock = ChessClock(timeControl: .unlimited)
        XCTAssertEqual(unlimitedClock.remaining(.white, now: 9999), .infinity)
        XCTAssertNil(unlimitedClock.flagged(now: 9999))
        let encoded = try JSONEncoder().encode(unlimitedClock)
        let decoded = try JSONDecoder().decode(ChessClock.self, from: encoded)
        XCTAssertEqual(decoded, unlimitedClock)
    }

    // MARK: - MoveQuality & EngineScore

    func testMoveQualityThresholdsAndSymbols() {
        XCTAssertEqual(MoveQuality.classify(centipawnLoss: -15), .best)
        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 0), .best)
        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 10), .best)
        XCTAssertEqual(MoveQuality.best.symbol, "")

        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 11), .excellent)
        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 30), .excellent)
        XCTAssertEqual(MoveQuality.excellent.symbol, "!")

        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 31), .good)
        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 60), .good)
        XCTAssertEqual(MoveQuality.good.symbol, "")

        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 61), .inaccuracy)
        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 120), .inaccuracy)
        XCTAssertEqual(MoveQuality.inaccuracy.symbol, "?!")

        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 121), .mistake)
        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 250), .mistake)
        XCTAssertEqual(MoveQuality.mistake.symbol, "?")

        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 251), .blunder)
        XCTAssertEqual(MoveQuality.classify(centipawnLoss: 900), .blunder)
        XCTAssertEqual(MoveQuality.blunder.symbol, "??")
    }

    func testEngineScoreNormalizationAndWinProbability() {
        let equal = EngineScore(centipawns: 0)
        XCTAssertEqual(equal.normalizedCentipawns, 0)
        XCTAssertEqual(equal.whiteWinProbability, 0.5, accuracy: 1e-9)

        let plus400 = EngineScore(centipawns: 400)
        XCTAssertEqual(plus400.normalizedCentipawns, 400)
        XCTAssertEqual(plus400.whiteWinProbability, 1.0 / 1.1, accuracy: 1e-6)

        let minus400 = EngineScore(centipawns: -400)
        XCTAssertEqual(minus400.whiteWinProbability, 1.0 / 11.0, accuracy: 1e-6)

        let mateIn1 = EngineScore(mateIn: 1)
        let mateIn3 = EngineScore(mateIn: 3)
        let matedIn2 = EngineScore(mateIn: -2)
        XCTAssertGreaterThan(mateIn1.normalizedCentipawns, mateIn3.normalizedCentipawns)
        XCTAssertGreaterThan(mateIn3.normalizedCentipawns, 9000)
        XCTAssertLessThan(matedIn2.normalizedCentipawns, -9000)
        XCTAssertGreaterThan(mateIn1.whiteWinProbability, 0.999)
        XCTAssertLessThan(matedIn2.whiteWinProbability, 0.001)
    }

    // MARK: - OpeningBook

    func testOpeningBookParsingAndLongestPrefix() {
        let sampleTSV = """
        eco\tname\tpgn
        B00\tKing's Pawn Game\t1. e4
        C20\tKing's Pawn Game\t1. e4 e5
        C40\tKing's Knight Opening\t1. e4 e5 2. Nf3
        C50\tItalian Game\t1. e4 e5 2. Nf3 Nc6 3. Bc4
        C50\tItalian Game: Giuoco Piano\t1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5
        C60\tRuy Lopez\t1. e4 e5 2. Nf3 Nc6 3. Bb5
        B20\tSicilian Defense\t1. e4 c5
        """

        let book = OpeningBook(tsv: sampleTSV)
        XCTAssertEqual(book.count, 7)

        XCTAssertNil(book.identify(sanMoves: []))
        XCTAssertNil(book.identify(sanMoves: ["d4"]))

        let sicilian = book.identify(sanMoves: ["e4", "c5", "Nf3", "d6"])
        XCTAssertEqual(sicilian?.eco, "B20")
        XCTAssertEqual(sicilian?.name, "Sicilian Defense")

        let italian = book.identify(sanMoves: ["e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6"])
        XCTAssertEqual(italian?.eco, "C50")
        XCTAssertEqual(italian?.name, "Italian Game")

        let giuoco = book.identify(sanMoves: ["e4", "e5", "Nf3", "Nc6", "Bc4", "Bc5", "c3"])
        XCTAssertEqual(giuoco?.eco, "C50")
        XCTAssertEqual(giuoco?.name, "Italian Game: Giuoco Piano")
        XCTAssertEqual(giuoco?.moves, ["e4", "e5", "Nf3", "Nc6", "Bc4", "Bc5"])

        // Check / annotation tolerance in identify
        let ruy = book.identify(sanMoves: ["e4", "e5", "Nf3", "Nc6", "Bb5!"])
        XCTAssertEqual(ruy?.eco, "C60")
        XCTAssertEqual(ruy?.name, "Ruy Lopez")
    }
}
