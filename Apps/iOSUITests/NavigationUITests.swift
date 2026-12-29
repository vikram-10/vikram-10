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

    func testExercisesTabListsLibrary() {
        app.tabBars.buttons["Exercises"].tap()
        XCTAssertTrue(app.navigationBars["Exercises"].waitForExistence(timeout: 10),
                      "Exercises nav bar did not appear")
        // The bundled catalogue is alphabetical; assert rows actually render
        // rather than naming one exercise, which couples the test to data.
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 10),
                      "exercise list rendered no rows")
        XCTAssertGreaterThan(app.cells.count, 5, "expected a populated library")
        snap("03-exercises")
    }

    func testExerciseSearchFilters() {
        app.tabBars.buttons["Exercises"].tap()
        XCTAssertTrue(app.navigationBars["Exercises"].waitForExistence(timeout: 10))
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Search field missing")
        field.tap()
        field.typeText("barbell deadlift")
        XCTAssertTrue(app.staticTexts["Barbell Deadlift"].waitForExistence(timeout: 5),
                      "Search did not surface Barbell Deadlift")
        XCTAssertFalse(app.staticTexts["Ab Roller"].exists,
                       "Search did not filter the list")
        snap("04-exercise-search")
    }

    func testProgressTab() {
        app.tabBars.buttons["Progress"].tap()
        XCTAssertTrue(app.navigationBars["Progress"].waitForExistence(timeout: 10),
                      "Progress nav bar did not appear")
        snap("06-progress")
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
        // Settings is longer than one screen now; scroll to reach the AI section.
        var found = app.staticTexts["AI"].exists
        var attempts = 0
        while !found && attempts < 5 {
            app.swipeUp()
            found = app.staticTexts["AI"].exists
            attempts += 1
        }
        XCTAssertTrue(found, "AI provider section missing")
        XCTAssertTrue(app.buttons["Test Connection"].exists,
                      "connection test missing — users need a way to verify their key")
    }

    func testMakeARoutineFromATemplate() {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Make a routine'")).firstMatch.tap()
        let template = app.buttons["Push Day"]
        XCTAssertTrue(template.waitForExistence(timeout: 10), "Templates missing")
        template.tap()
        XCTAssertTrue(app.staticTexts["Bench Press"].waitForExistence(timeout: 10), "Template has no exercises")
        snap("07-routine-editor")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Push Day"].waitForExistence(timeout: 10), "Routine missing from Today")
        snap("08-today-routines")
    }

    func testAllTabsReachable() {
        for tab in ["Today", "History", "Progress", "Exercises", "Settings"] {
            app.tabBars.buttons[tab].tap()
            XCTAssertTrue(app.navigationBars[tab].waitForExistence(timeout: 10),
                          "\(tab) tab failed to open")
        }
    }
}
