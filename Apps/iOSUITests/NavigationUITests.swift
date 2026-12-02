import XCTest

/// Walks every top-level screen, asserts it rendered, and attaches a screenshot.
/// Screenshots are exported from the .xcresult bundle by scripts/screenshots.sh.
final class NavigationUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-UITestMode", "1"]
        app.launch()
    }

    private func snap(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let att = XCTAttachment(screenshot: shot)
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }

    func testTodayTab() {
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 10),
                      "Today nav bar did not appear")
        snap("01-today")
    }

    func testHistoryTab() {
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 10),
                      "History nav bar did not appear")
        snap("02-history")
    }

    func testExercisesTabListsSeedExercises() {
        app.tabBars.buttons["Exercises"].tap()
        XCTAssertTrue(app.navigationBars["Exercises"].waitForExistence(timeout: 10),
                      "Exercises nav bar did not appear")
        // The seed library must actually render rows
        XCTAssertTrue(app.staticTexts["Bench Press"].waitForExistence(timeout: 10),
                      "Seed exercise 'Bench Press' not listed")
        XCTAssertTrue(app.staticTexts["Deadlift"].exists, "Seed exercise 'Deadlift' not listed")
        snap("03-exercises")
    }

    func testExerciseSearchFilters() {
        app.tabBars.buttons["Exercises"].tap()
        XCTAssertTrue(app.navigationBars["Exercises"].waitForExistence(timeout: 10))
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Search field missing")
        field.tap()
        field.typeText("dead")
        XCTAssertTrue(app.staticTexts["Deadlift"].waitForExistence(timeout: 5),
                      "Search for 'dead' did not surface Deadlift")
        XCTAssertFalse(app.staticTexts["Bench Press"].exists,
                       "Search did not filter out Bench Press")
        snap("04-exercise-search")
    }

    func testSettingsTabShowsControls() {
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10),
                      "Settings nav bar did not appear")
        snap("05-settings")
        // Segmented pickers hide their label, so assert on the segment values
        // and the other rows that must be present.
        XCTAssertTrue(app.buttons["LB"].waitForExistence(timeout: 5)
                      || app.staticTexts["Weight Units"].exists,
                      "Units control missing")
        XCTAssertTrue(app.staticTexts["AWS Bedrock"].exists,
                      "Bedrock credentials section missing")
    }

    func testAllTabsReachable() {
        for tab in ["Today", "History", "Exercises", "Settings"] {
            app.tabBars.buttons[tab].tap()
            XCTAssertTrue(app.navigationBars[tab].waitForExistence(timeout: 10),
                          "\(tab) tab failed to open")
        }
    }
}
