import XCTest

/// iPhone-first flows, run against the built-in fixture data (see `TestFixture` in the app).
final class SCD_Class_Helper_UI_Tests: XCTestCase {
    var app: XCUIApplication!

    @MainActor
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITesting"]
        app.launch()
    }

    // MARK: Helpers

    @MainActor
    private func tab(_ name: String) -> XCUIElement { app.tabBars.buttons[name] }

    @MainActor
    private func navBar(_ title: String) -> XCUIElement { app.navigationBars[title] }

    @MainActor
    private func expectNavBar(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(navBar(title).waitForExistence(timeout: 20), "Expected navigation bar “\(title)”.\n\(app.debugDescription)", file: file, line: line)
    }

    @MainActor
    private func openDance(_ name: String) {
        tab("Dances").tap()
        expectNavBar("Dances")
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "No row for \(name)\n\(app.debugDescription)")
        row.tap()
    }

    @MainActor
    private func openTestClass() {
        tab("My Lists").tap()
        expectNavBar("My Lists")
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Test Class")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "No Test Class row\n\(app.debugDescription)")
        row.tap()
        expectNavBar("Test Class")
    }

    /// Scrolls the list until the row is on screen.
    @MainActor
    private func summaryRow(_ name: String) -> XCUIElement {
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        var swipes = 0
        while !row.isHittable && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        return row
    }

    // MARK: Launch

    @MainActor
    func testLaunchShowsAllTabs() {
        for name in ["My Lists", "Books", "Dances", "Public Lists", "Settings"] {
            XCTAssertTrue(tab(name).waitForExistence(timeout: 30), "Missing tab \(name)\n\(app.debugDescription)")
        }
    }

    // MARK: Dances

    @MainActor
    func testDanceListShowsFixtureDances() {
        tab("Dances").tap()
        expectNavBar("Dances")
        for name in ["Alpha Reel", "Beta Strathspey", "Gamma Jig", "Delta Waltz"] {
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.waitForExistence(timeout: 20), "Missing \(name)")
        }
    }

    @MainActor
    func testOpeningDanceShowsTypeInTitle() {
        openDance("Alpha Reel")
        expectNavBar("Alpha Reel (R)")
    }

    @MainActor
    func testSteppingMovesThroughDancesAndBackReturnsToList() {
        openDance("Alpha Reel")
        expectNavBar("Alpha Reel (R)")
        let next = app.buttons["Next Dance"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        next.tap()
        expectNavBar("The Beta Strathspey (S)")
        next.tap()
        // The list is alphabetical, so Delta follows Beta; uncommon types are spelled out.
        expectNavBar("Delta Waltz (Waltz)")
        app.buttons["Previous Dance"].tap()
        expectNavBar("The Beta Strathspey (S)")
        // Back goes to the list, not to the dance first opened or the root.
        navBar("The Beta Strathspey (S)").buttons.firstMatch.tap()
        expectNavBar("Dances")
    }

    // MARK: Lists and summaries

    @MainActor
    func testListShowsSummariesSection() {
        openTestClass()
        XCTAssertTrue(app.staticTexts["Summaries"].waitForExistence(timeout: 10), app.debugDescription)
        for row in ["Cribs", "Diagrams", "Intensity", "Books Needed"] {
            XCTAssertTrue(summaryRow(row).exists, "Missing summary row \(row)\n\(app.debugDescription)")
        }
    }

    @MainActor
    func testCribSummaryIncludesNonDanceItemsInOrder() {
        openTestClass()
        summaryRow("Cribs").tap()
        expectNavBar("Cribs")
        for text in ["Warm Up", "Tea Break", "Thank the pianist", "Pas de Basque"] {
            XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 20), "Missing “\(text)” in cribs summary\n\(app.debugDescription)")
        }
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Alpha Reel")).firstMatch.exists)
        XCTAssertTrue(app.buttons["Share"].exists || app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "share")).firstMatch.exists, "No share button")
    }

    @MainActor
    func testIntensitySummaryListsWholeDancePercentages() {
        openTestClass()
        summaryRow("Intensity").tap()
        expectNavBar("Intensity")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "70")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "45")).firstMatch.exists)
    }

    @MainActor
    func testDiagramSummaryLoadsImagesAndKeepsBreaks() {
        openTestClass()
        summaryRow("Diagrams").tap()
        expectNavBar("Diagrams")
        XCTAssertTrue(app.images.firstMatch.waitForExistence(timeout: 30), "No diagram image\n\(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["Tea Break"].exists)
        XCTAssertEqual(app.activityIndicators.matching(NSPredicate(format: "label != ''")).count, 0)
    }

    // MARK: Dance page diagram

    @MainActor
    func testDancePageShowsDiagramNotSpinner() {
        openDance("Alpha Reel")
        expectNavBar("Alpha Reel (R)")
        XCTAssertTrue(app.images.matching(NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", "diagram", "diagram")).firstMatch.waitForExistence(timeout: 20)
                      || app.staticTexts["Diagram"].waitForExistence(timeout: 5), "Diagram section missing\n\(app.debugDescription)")
        let spinner = app.activityIndicators.firstMatch
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: spinner)
        waitForExpectations(timeout: 20)
    }
}
