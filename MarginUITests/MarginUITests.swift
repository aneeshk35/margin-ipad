import XCTest

final class MarginUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ args: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo"] + args
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name; a.lifetime = .keepAlways
        add(a)
    }

    func testSpokenHighlightAndNoteReachTheNotesPanel() {
        let app = launch("-open", "-say", "highlight this|note that this could be my thesis|make that evidence")
        XCTAssertTrue(app.textViews["page"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Main point highlighted"].waitForExistence(timeout: 15))
        shot(app, "1-spoken-highlight")
        XCTAssertTrue(app.staticTexts["Changed to evidence"].waitForExistence(timeout: 20))
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["Change undone"].waitForExistence(timeout: 5), "undoing a colour must keep the mark")
        app.buttons["Notes"].tap()
        XCTAssertTrue(app.staticTexts["This could be my thesis"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Main point"].exists)
        shot(app, "2-notes")
    }

    func testHighlightButtonAndUndo() {
        let app = launch("-open")
        XCTAssertTrue(app.textViews["page"].waitForExistence(timeout: 15))
        app.buttons["Highlight"].tap()
        XCTAssertTrue(app.staticTexts["Main point highlighted"].waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["Mark removed"].waitForExistence(timeout: 5))
    }

    func testPlayAdvancesAndPauses() {
        let app = launch("-open")
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 15))
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        let bar = app.progressIndicators.firstMatch
        let before = bar.value as? String
        let moved = expectation(for: NSPredicate { _, _ in (bar.value as? String) != before }, evaluatedWith: nil)
        // The voice alone can take 25 seconds to load on a slow cloud Mac.
        wait(for: [moved], timeout: 60)
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
    }

    func testPasteText() {
        let app = launch()
        shotLibrary(app)
        addReading(app).tap()
        #if targetEnvironment(macCatalyst)
        app.menuItems["Paste text"].tap()
        #else
        app.buttons["Paste text"].tap()
        #endif
        let body = app.textViews.firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.tap()
        body.typeText("Bells came first. Then came the clock.")
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.textViews["page"].waitForExistence(timeout: 10))
    }

    private func shotLibrary(_ app: XCUIApplication) {
        XCTAssertTrue(addReading(app).waitForExistence(timeout: 15))
        shot(app, "0-library")
    }

    /// A menu in a Mac toolbar counts as a pop-up button.
    private func addReading(_ app: XCUIApplication) -> XCUIElement {
        #if targetEnvironment(macCatalyst)
        app.popUpButtons["Add reading"]
        #else
        app.buttons["Add reading"]
        #endif
    }

    func testDarkLandscape() {
        #if !targetEnvironment(macCatalyst)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif
        let app = launch("-open", "-annotated", "-notes", "-dark")
        XCTAssertTrue(app.textViews["page"].waitForExistence(timeout: 15))
        // On a Mac the app itself has no frame, only its window does.
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.width, window.height, "should be landscape")
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2) // let the rotation finish
        shot(app, "5-dark-landscape")
    }

    func testAnnotatedScreens() {
        let app = launch("-open", "-annotated", "-notes")
        XCTAssertTrue(app.textViews["page"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Good support for my second paragraph"].waitForExistence(timeout: 5))
        let note = app.staticTexts["Good support for my second paragraph"]
        XCTAssertLessThanOrEqual(app.textViews["page"].frame.maxX, note.frame.minX, "notes must not cover the page")
        shot(app, "3-annotated")
        app.buttons["Text and voice"].tap()
        XCTAssertTrue(app.staticTexts["Things you can say"].waitForExistence(timeout: 5) || app.switches["Serif font"].exists)
        shot(app, "4-settings")
    }
}
