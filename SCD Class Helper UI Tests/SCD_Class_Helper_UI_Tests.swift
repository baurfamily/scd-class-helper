import XCTest

/// iPhone-first flows, run against the built-in fixture data (see `TestFixture` in the app).
final class SCD_Class_Helper_UI_Tests: XCTestCase {
    var app: XCUIApplication!

    @MainActor
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITesting", "-onlyMyBooks", "NO"]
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
        for name in ["My Lists", "Dances", "Books", "Public Lists"] {
            XCTAssertTrue(tab(name).waitForExistence(timeout: 30), "Missing tab \(name)\n\(app.debugDescription)")
        }
        XCTAssertFalse(app.tabBars.buttons["More"].exists, "iPhone tabs should fit without a More tab")
        tab("Public Lists").tap()
        XCTAssertTrue(navBar("Public Lists").waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Welcome to Public Lists"].exists, "Returning users should not see the first-run tip")
    }

    @MainActor
    func testFirstRunTeacherChoosesOptInAndLandsOnPublicLists() {
        app.terminate()
        app.launchArguments = ["-UITesting", "-ShowOnboarding"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Welcome!"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Choose one to get started"].exists)
        XCTAssertTrue(app.buttons["What is SCD?"].exists)
        let analytics = app.switches["Share anonymous usage data"]
        XCTAssertTrue(analytics.waitForExistence(timeout: 10))
        XCTAssertEqual(analytics.value as? String, "0")
        XCTAssertTrue(app.buttons["Privacy Policy"].exists || app.links["Privacy Policy"].exists)
        analytics.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        expectation(for: NSPredicate(format: "value == %@", "1"), evaluatedWith: analytics)
        waitForExpectations(timeout: 10)

        app.buttons["userRole.teacher"].tap()
        expectNavBar("How to Use")
        XCTAssertTrue(app.staticTexts["For Teachers"].exists)
        XCTAssertFalse(app.staticTexts["For Dancers"].exists)
        app.buttons["Done"].tap()

        expectNavBar("Public Lists")
        XCTAssertTrue(app.staticTexts["Welcome to Public Lists"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "Follow yourself here")
        ).firstMatch.exists)
        XCTAssertTrue(app.buttons["Visit Strathspey"].exists || app.links["Visit Strathspey"].exists)
        app.buttons["Follow Someone"].tap()
        XCTAssertTrue(app.textFields["Username"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testFirstRunDancerGetsDanceTip() {
        app.terminate()
        app.launchArguments = ["-UITesting", "-ShowOnboarding"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Welcome!"].waitForExistence(timeout: 20))
        app.buttons["userRole.dancer"].tap()
        expectNavBar("How to Use")
        XCTAssertTrue(app.staticTexts["For Dancers"].exists)
        XCTAssertFalse(app.staticTexts["For Teachers"].exists)
        app.buttons["Done"].tap()
        expectNavBar("Public Lists")

        XCTAssertTrue(app.staticTexts["Welcome to Public Lists"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Visit Strathspey"].exists)
        app.buttons["Search Dances"].tap()
        expectNavBar("Dances")
    }

    @MainActor
    func testEmptyMyListsOffersPrimaryActions() {
        app.terminate()
        app.launchArguments = ["-UITesting", "-EmptyPersonalData"]
        app.launch()

        XCTAssertTrue(app.buttons["Create a List"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Find a Public List"].exists)
        app.buttons["Create a List"].tap()
        expectNavBar("New List")
        app.buttons["Cancel"].tap()
        app.buttons["Find a Public List"].tap()
        expectNavBar("Public Lists")
    }

    @MainActor
    func testBooksDefaultsToAllWhenActiveCollectionIsEmpty() {
        tab("Books").tap()
        expectNavBar("All Books")
        XCTAssertTrue(app.staticTexts["Test Book One"].waitForExistence(timeout: 20))
    }

    @MainActor
    func testAppRemainsUsableDuringInitialDatabaseDownload() {
        app.terminate()
        app.launchArguments = ["-UITesting", "-SimulateDatabaseDownload", "-onlyMyBooks", "NO"]
        app.launch()

        for name in ["My Lists", "Dances", "Books", "Public Lists"] {
            XCTAssertTrue(tab(name).waitForExistence(timeout: 30), "Missing tab \(name) during download\n\(app.debugDescription)")
        }
        tab("My Lists").tap()
        let localList = listRow("Test Class")
        if localList.waitForExistence(timeout: 3) {
            localList.tap()
        }
        expectNavBar("Test Class")

        tab("Dances").tap()
        XCTAssertTrue(app.staticTexts["Downloading Dance Database"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Approximately 40 MB")).firstMatch.exists)

        tab("My Lists").tap()
        if !navBar("Test Class").exists {
            XCTAssertTrue(listRow("Test Class").waitForExistence(timeout: 10), "Local list should still be available")
            listRow("Test Class").tap()
        }
        let dance = app.staticTexts["Alpha Reel"]
        XCTAssertTrue(dance.waitForExistence(timeout: 10))
        dance.tap()
        XCTAssertTrue(app.staticTexts["Downloading Dance Database"].waitForExistence(timeout: 10))

        tab("Public Lists").tap()
        let listName = app.textFields["List name"]
        XCTAssertTrue(listName.waitForExistence(timeout: 10), "Public-list search should remain available")
        listName.tap()
        listName.typeText("Fixture\n")
        let publicList = listRow("Fixture Public Class")
        XCTAssertTrue(publicList.waitForExistence(timeout: 10), "Public-list search should remain usable during download")
        publicList.tap()
        XCTAssertTrue(app.staticTexts["Alpha Reel"].waitForExistence(timeout: 10), "The selected public list should load")
        app.staticTexts["Alpha Reel"].tap()
        XCTAssertTrue(app.staticTexts["Downloading Dance Database"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testSettingsOpensFromMyListsAndShowsStats() {
        tab("My Lists").tap()
        expectNavBar("My Lists")
        app.buttons["Settings"].tap()
        expectNavBar("About")
        tab("Database").tap()
        expectNavBar("Database")
        XCTAssertTrue(app.staticTexts["Publications"].waitForExistence(timeout: 10), "Missing publication stats\n\(app.debugDescription)")
        tab("Display").tap()
        expectNavBar("Display")
        app.buttons["Cribs"].tap()
        expectNavBar("Cribs")
        app.navigationBars.buttons["Display"].tap()
        app.buttons["Diagrams"].tap()
        expectNavBar("Diagrams")
        app.navigationBars.buttons["Display"].tap()
        expectNavBar("Display")
        let resetButton = app.buttons["Reset defaults"].firstMatch
        XCTAssertTrue(resetButton.waitForExistence(timeout: 10))
        resetButton.tap()
        XCTAssertTrue(app.buttons["userRole.cancel"].exists)
        app.buttons["userRole.teacher"].tap()
        app.buttons["Done"].tap()
        expectNavBar("My Lists")
    }

    @MainActor
    func testPresentationConfigurationStartsFocusedViewAndRevealsDoneAfterTap() {
        openTestClass()

        let present = summaryRow("Present")
        XCTAssertTrue(present.waitForExistence(timeout: 10), "Missing Present action\n\(app.debugDescription)")
        present.tap()
        XCTAssertTrue(app.navigationBars["Present"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Start Presentation"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Destination"].exists)
        app.buttons["Start Presentation"].tap()

        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Alpha Reel")).firstMatch
            .waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Done"].exists, "Done should be hidden until the presentation is tapped")

        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        expectNavBar("Test Class")
        XCTAssertFalse(app.buttons["Done"].exists)
        XCTAssertTrue(app.buttons["Present"].exists)
    }

    @MainActor
    func testPresentationConfigurationCanStartListView() {
        openTestClass()

        summaryRow("Present").tap()
        XCTAssertTrue(app.navigationBars["Present"].waitForExistence(timeout: 10))
        app.buttons["List View"].tap()
        app.buttons["Start Presentation"].tap()

        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Alpha Reel")).firstMatch
            .waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Done"].exists)
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDebugAppResetOnNextLaunchIsOneShot() {
        func openResetToggle() -> XCUIElement {
            tab("My Lists").tap()
            app.buttons["Settings"].tap()
            tab("Database").tap()
            return app.switches["database.resetOnNextLaunch"]
        }

        let reset = openResetToggle()
        XCTAssertTrue(reset.waitForExistence(timeout: 10))
        reset.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        expectation(for: NSPredicate(format: "value == %@", "1"), evaluatedWith: reset)
        waitForExpectations(timeout: 10)

        app.terminate()
        app.launch()

        let consumed = openResetToggle()
        XCTAssertTrue(consumed.waitForExistence(timeout: 10))
        XCTAssertEqual(consumed.value as? String, "0")
    }

    @MainActor
    func testHelpIsAvailableFromAbout() {
        tab("My Lists").tap()
        app.buttons["Settings"].tap()
        expectNavBar("About")
        app.buttons["How to Use"].tap()
        expectNavBar("How to Use")
        XCTAssertTrue(app.staticTexts["For Dancers"].exists)
        XCTAssertTrue(app.staticTexts["For Teachers"].exists)
        app.buttons["Done"].tap()
        expectNavBar("About")
    }

    @MainActor
    func testMyListsToolbarHasFilterAndImportLivesInNewList() {
        tab("My Lists").tap()
        expectNavBar("My Lists")
        XCTAssertFalse(app.buttons["More"].exists, "The export/import menu should be gone")
        XCTAssertTrue(app.buttons["Filter"].exists, "Missing filter button")
        app.buttons["New List"].tap()
        XCTAssertTrue(app.buttons["Import from File…"].waitForExistence(timeout: 10), "Missing import in the New List sheet\n\(app.debugDescription)")
    }

    @MainActor
    func testMyListsSearchMatchesListAndDanceNames() {
        tab("My Lists").tap()
        expectNavBar("My Lists")
        let testClass = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Test Class")).firstMatch
        XCTAssertTrue(testClass.waitForExistence(timeout: 20))
        app.swipeDown()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Pulling down should reveal the search field\n\(app.debugDescription)")
        field.tap()
        field.typeText("Alpha")
        XCTAssertTrue(testClass.waitForExistence(timeout: 10), "A dance in the list should match")
        app.buttons["Clear text"].tap()
        field.typeText("Zzzz")
        XCTAssertTrue(testClass.waitForNonExistence(timeout: 10), "Nothing should match")
    }

    @MainActor
    func testListPageOffersSaveToFile() {
        openTestClass()
        XCTAssertTrue(app.buttons["Save to File"].waitForExistence(timeout: 10), "Missing Save to File button\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons["Add to Calendar"].exists, "Missing calendar export action")
    }

    @MainActor
    func testListItemTypeCanBeChangedBySwipingRight() {
        openTestClass()
        let alpha = listRow("Alpha Reel")
        XCTAssertTrue(alpha.waitForExistence(timeout: 10))
        alpha.swipeRight()
        let changeType = app.buttons["change-list-item-type"]
        XCTAssertTrue(changeType.waitForExistence(timeout: 10))
        changeType.tap()
        app.buttons["change-list-item-type.extra"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Extra: Alpha Reel")).firstMatch.waitForExistence(timeout: 10))

        let warmUp = listRow("Warm Up")
        XCTAssertTrue(warmUp.waitForExistence(timeout: 10))
        warmUp.swipeRight()
        app.buttons["change-list-item-type"].tap()
        app.buttons["change-list-item-type.note"].tap()
        XCTAssertTrue(app.staticTexts["Warm Up"].waitForExistence(timeout: 10))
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
    func testDanceFilterMenuNarrowsResults() {
        tab("Dances").tap()
        expectNavBar("Dances")
        let alpha = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Alpha Reel")).firstMatch
        let beta = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Beta Strathspey")).firstMatch
        XCTAssertTrue(beta.waitForExistence(timeout: 20))

        app.buttons["Filter"].tap()
        app.buttons["Intensity"].tap()
        app.buttons["High (60–75)"].tap()
        XCTAssertTrue(alpha.waitForExistence(timeout: 10), "Alpha is High intensity\n\(app.debugDescription)")
        XCTAssertTrue(beta.waitForNonExistence(timeout: 10), "Beta is Low intensity")

        app.buttons["Filter"].tap()
        app.buttons["Clear Filters"].tap()
        XCTAssertTrue(beta.waitForExistence(timeout: 10), "Clearing the filter should bring Beta back")
    }

    @MainActor
    func testOpeningDanceShowsTypeInTitle() {
        openDance("Alpha Reel")
        expectNavBar("Alpha Reel (R)")
    }

    @MainActor
    func testTeachingNotesRichTextEditorAndSavePerDance() {
        openDance("Alpha Reel")
        let addButton = app.buttons["add-teaching-notes"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 10), "Empty notes should offer a direct add action\n\(app.debugDescription)")
        XCTAssertFalse(app.buttons["teaching-notes-disclosure"].exists, "Empty notes should not be expandable")
        addButton.tap()
        expectNavBar("Alpha Reel (R)")

        let editor = app.textViews["teaching-notes-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "Missing teaching notes editor\n\(app.debugDescription)")
        editor.tap()
        editor.typeText("Remember the cast\nKeep moving")
        for identifier in [
            "teaching-notes-bold",
            "teaching-notes-italic",
            "teaching-notes-headings",
            "teaching-notes-bulleted-list"
        ] {
            XCTAssertTrue(app.buttons[identifier].exists, "Missing rich-text formatting control: \(identifier)")
        }
        app.buttons["teaching-notes-headings"].tap()
        XCTAssertTrue(app.buttons["Heading"].exists, "The editor should offer heading formatting")
        app.buttons["Heading"].tap()
        let liveRendering = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Remember the cast")).firstMatch
        XCTAssertTrue(liveRendering.waitForExistence(timeout: 10), "The editor should render rich text inline")

        navBar("Alpha Reel (R)").buttons.firstMatch.tap()
        let disclosure = app.buttons["teaching-notes-disclosure"]
        XCTAssertTrue(disclosure.waitForExistence(timeout: 10), "Saved notes should become expandable")
        XCTAssertTrue(app.buttons["edit-teaching-notes"].exists, "Saved notes should have an adjacent pencil action")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Remember the cast")).firstMatch.exists, "Collapsed notes should not display inline")
        app.buttons["fullscreen-teaching-notes"].tap()
        expectNavBar("Alpha Reel (R)")
        let fullScreenNotes = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Remember the cast")).firstMatch
        XCTAssertTrue(fullScreenNotes.waitForExistence(timeout: 10), "Full-screen notes should be read-only and rendered")
        let editToolbar = app.buttons["edit-teaching-notes-toolbar"]
        XCTAssertTrue(editToolbar.waitForExistence(timeout: 10), "Full-screen notes should offer Edit in the toolbar")
        XCTAssertLessThan(editToolbar.frame.minX, app.buttons["Previous Dance"].frame.minX, "Edit should appear to the left of dance stepping controls")
        editToolbar.tap()
        XCTAssertTrue(app.textViews["teaching-notes-editor"].waitForExistence(timeout: 10), "Toolbar Edit should navigate to the editor")
        XCTAssertTrue(app.buttons["teaching-notes-done"].waitForExistence(timeout: 10), "Editor should have a Done toolbar button")
        app.buttons["teaching-notes-done"].tap()
        XCTAssertTrue(fullScreenNotes.waitForExistence(timeout: 10), "Done should show full-screen notes")
        app.buttons["edit-teaching-notes-toolbar"].tap()
        XCTAssertTrue(app.textViews["teaching-notes-editor"].waitForExistence(timeout: 10))
        app.navigationBars["Alpha Reel (R)"].buttons.firstMatch.tap()
        XCTAssertTrue(disclosure.waitForExistence(timeout: 10), "Back from full-screen notes should return to dance details")
        XCTAssertTrue(liveRendering.waitForExistence(timeout: 10), "Back from the editor should return with inline notes expanded")
        navBar("Alpha Reel (R)").buttons.firstMatch.tap()
        openDance("Alpha Reel")
        let reopenedNotes = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Remember the cast")).firstMatch
        XCTAssertFalse(reopenedNotes.exists, "Reopened notes should start collapsed")
        app.buttons["teaching-notes-disclosure"].tap()
        XCTAssertTrue(reopenedNotes.waitForExistence(timeout: 10), "Teaching notes should persist when reopening a dance")

        let fullScreenCrib = app.buttons["fullscreen-crib-1"]
        var swipes = 0
        while !fullScreenCrib.isHittable && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(fullScreenCrib.isHittable, "Expected a full-screen crib action\n\(app.debugDescription)")
        fullScreenCrib.tap()
        XCTAssertTrue(app.staticTexts["Crib – RSCDS"].waitForExistence(timeout: 10), "Crib source metadata should remain in the expanded header")
        let cribNotesToggle = app.buttons["crib-teaching-notes-toggle"]
        XCTAssertTrue(cribNotesToggle.waitForExistence(timeout: 10), "Expanded crib should offer teaching notes")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Remember the cast")).firstMatch.exists, "Teaching notes should stay hidden until requested")
        cribNotesToggle.tap()
        let showCrib = app.buttons["Show Crib"]
        XCTAssertTrue(showCrib.waitForExistence(timeout: 10), "The notes view should offer a way to restore the crib")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Remember the cast")).firstMatch.waitForExistence(timeout: 10))
        let cribEditToolbar = app.buttons["edit-teaching-notes-toolbar"]
        XCTAssertTrue(cribEditToolbar.waitForExistence(timeout: 10), "Expanded crib notes should offer Edit in the toolbar")
        XCTAssertLessThan(cribEditToolbar.frame.minX, app.buttons["Previous Dance"].frame.minX, "Edit should appear to the left of dance stepping controls")
        showCrib.tap()
        XCTAssertTrue(app.staticTexts["1–8"].waitForExistence(timeout: 10), "Show Crib should restore the crib")
        cribNotesToggle.tap()
        app.buttons["edit-teaching-notes-toolbar"].tap()
        XCTAssertTrue(app.textViews["teaching-notes-editor"].waitForExistence(timeout: 10), "Crib toolbar Edit should navigate to the editor")
        app.buttons["teaching-notes-done"].tap()
        XCTAssertTrue(fullScreenNotes.waitForExistence(timeout: 10), "Done should leave the user on full-screen teaching notes")
    }

    @MainActor
    func testTeachingNotesCanBeDeletedFromEditorOrRowContextMenu() {
        openDance("Alpha Reel")
        app.buttons["add-teaching-notes"].tap()
        let editor = app.textViews["teaching-notes-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        editor.typeText("Delete me")
        navBar("Alpha Reel (R)").buttons.firstMatch.tap()

        let row = app.buttons["teaching-notes-disclosure"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.press(forDuration: 1)
        let contextDelete = app.buttons["delete-teaching-notes-context"]
        XCTAssertTrue(contextDelete.waitForExistence(timeout: 10), "Long-pressing the notes row should offer delete")
        contextDelete.tap()
        let confirmContextDelete = app.buttons["confirm-delete-teaching-notes-row"]
        XCTAssertTrue(confirmContextDelete.waitForExistence(timeout: 10))
        confirmContextDelete.tap()
        XCTAssertTrue(app.buttons["add-teaching-notes"].waitForExistence(timeout: 10), "Deleting from the row should return to the empty state")

        app.buttons["add-teaching-notes"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        editor.typeText("Delete me again")
        let deleteButton = app.buttons["delete-teaching-notes"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 10), "The editor should expose an explicit delete button")
        deleteButton.tap()
        let confirmEditorDelete = app.buttons["confirm-delete-teaching-notes-editor"]
        XCTAssertTrue(confirmEditorDelete.waitForExistence(timeout: 10))
        confirmEditorDelete.tap()
        XCTAssertTrue(app.textViews["teaching-notes-editor"].waitForNonExistence(timeout: 10), "Deleting should leave the editor")
        XCTAssertTrue(app.buttons["add-teaching-notes"].waitForExistence(timeout: 10), "Deleting from the editor should clear the row")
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
    func testFullScreenCribShowsDanceMetadata() {
        openDance("Alpha Reel")
        let fullScreen = app.buttons["Full Screen"]
        XCTAssertTrue(fullScreen.waitForExistence(timeout: 20), "Missing fullscreen crib button\n\(app.debugDescription)")
        fullScreen.tap()

        let metadata = app.staticTexts["R32 3C 3L (231)"]
        XCTAssertTrue(metadata.waitForExistence(timeout: 10), "Missing dance metadata in fullscreen crib\n\(app.debugDescription)")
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

    // MARK: Subscriptions

    @MainActor
    private func listRow(_ name: String) -> XCUIElement {
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    @MainActor
    func testSubscriptionsTabListsOwnersAndTheirLists() {
        tab("Public Lists").tap()
        expectNavBar("Public Lists")
        app.buttons["Following"].firstMatch.tap()
        expectNavBar("Subscriptions")
        let owner = listRow("Fixture Teacher")
        XCTAssertTrue(owner.waitForExistence(timeout: 20), "Missing owner\n\(app.debugDescription)")
        XCTAssertFalse(listRow("Subscribed Autumn Class").exists, "Owners page shouldn't list the lists")
        owner.tap()
        expectNavBar("Fixture Teacher")
        XCTAssertTrue(listRow("Subscribed Autumn Class").waitForExistence(timeout: 10))
        XCTAssertTrue(listRow("Subscribed Spring Class").exists)
        XCTAssertFalse(listRow("Subscribed Hidden Class").exists, "Dismissed list should not show")
        app.swipeDown()
        XCTAssertTrue(listRow("Subscribed Autumn Class").exists, "Pull to refresh should keep the owner's lists visible")
    }

    @MainActor
    func testSubscribedListsShowInMyListsAndCanBeRemoved() {
        tab("My Lists").tap()
        expectNavBar("My Lists")
        XCTAssertTrue(listRow("Subscribed Autumn Class").waitForExistence(timeout: 20), "Missing list\n\(app.debugDescription)")
        XCTAssertTrue(listRow("Subscribed Spring Class").exists)
        XCTAssertFalse(listRow("Subscribed Hidden Class").exists)

        listRow("Subscribed Spring Class").swipeLeft()
        app.buttons["Delete"].tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: listRow("Subscribed Spring Class"))
        waitForExpectations(timeout: 10)
        XCTAssertTrue(listRow("Subscribed Autumn Class").exists)
    }
}
