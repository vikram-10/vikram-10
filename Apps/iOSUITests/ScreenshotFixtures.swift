import XCTest

/// Populates the app with a realistic training history, then captures every
/// screen. Screenshots with real content surface layout problems that empty
/// states hide.
final class ScreenshotFixtures: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-UITestSeedData", "1"]
        app.launch()
    }

    private func snap(_ name: String) {
        let att = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }

    func testCaptureAllPopulatedScreens() {
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 10))
        snap("p01-today-populated")

        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 10))
        snap("p02-history-populated")

        // Open the newest session
        // The month header is a cell too, so look for a workout.
        let firstCell = app.buttons.matching(NSPredicate(format: "label CONTAINS ' sets · '")).firstMatch
        XCTAssertTrue(firstCell.waitForExistence(timeout: 5), "No workouts in History")
        do {
            firstCell.tap()
            XCTAssertTrue(app.buttons["Add set"].waitForExistence(timeout: 10), "Workout did not open")
            snap("p03-session-detail")
            app.navigationBars.buttons.firstMatch.tap()
        }

        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(app.navigationBars["Progress"].waitForExistence(timeout: 10))
        sleep(1)
        snap("p04-progress-chart")

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        snap("p05-settings-top")
        app.swipeUp()
        snap("p06-settings-bottom")
    }
}
