//
//  VanChessUITests.swift
//  VanChessUITests
//

import XCTest

final class VanChessUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testNavigateDashboardAndPlayLocal2DMove() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()

        // Verify main dashboard is visible immediately (splash skipped)
        let localTile = app.buttons["dashboard_local_multiplayer"]
        XCTAssertTrue(localTile.waitForExistence(timeout: 10), "Expected Local Multiplayer tile on dashboard")
        XCTAssertTrue(app.buttons["dashboard_play_computer"].exists)
        XCTAssertTrue(app.buttons["dashboard_settings"].exists)

        // Visit Settings -> About & Licenses -> Back
        app.buttons["dashboard_settings"].tap()
        let aboutBtn = app.buttons["settings_about_licenses"]
        XCTAssertTrue(aboutBtn.waitForExistence(timeout: 5))
        aboutBtn.tap()
        XCTAssertTrue(app.navigationBars["About & Licenses"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Open Local Multiplayer setup
        XCTAssertTrue(localTile.waitForExistence(timeout: 5))
        localTile.tap()

        let mode2D = app.buttons["local_board_mode_2d"]
        XCTAssertTrue(mode2D.waitForExistence(timeout: 5))
        mode2D.tap()

        let startBtn = app.buttons["local_start_match"]
        XCTAssertTrue(startBtn.waitForExistence(timeout: 5))
        startBtn.tap()

        // Make opening move e2 -> e4 on 2D board
        let e2 = app.buttons["square_e2"]
        let e4 = app.buttons["square_e4"]
        XCTAssertTrue(e2.waitForExistence(timeout: 8), "Expected square_e2 on 2D board")
        XCTAssertTrue(e4.waitForExistence(timeout: 5), "Expected square_e4 on 2D board")

        e2.tap()
        e4.tap()

        let predicate = NSPredicate(format: "label CONTAINS[c] %@", "White Pawn")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: e4)
        let result = XCTWaiter.wait(for: [expectation], timeout: 5.0)
        XCTAssertEqual(result, .completed, "Expected e4 square to contain White Pawn after e2->e4 move")
    }
}
