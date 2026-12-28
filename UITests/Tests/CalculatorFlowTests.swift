import XCTest

@MainActor
final class CalculatorFlowTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-locus.setupComplete", "<true/>"]
        app.launch()
        XCTAssertTrue(app.buttons["key-1"].waitForExistence(timeout: 20), "the app opens on the calculator")
        selectMode("standard")
    }

    private func selectMode(_ mode: String) {
        app.buttons["mode-button"].tap()
        let option = app.buttons["mode-\(mode)"]
        XCTAssertTrue(option.waitForExistence(timeout: 5), "the \(mode) calculator mode is available")
        option.tap()
    }

    private func tap(_ keys: String) {
        let names: [Character: String] = ["+": "plus", "-": "minus", "*": "times", "/": "divide",
                                          "=": "equals", ",": "decimal", "%": "percent"]
        for character in keys {
            app.buttons["key-\(names[character] ?? String(character))"].tap()
        }
    }

    private var display: String { app.staticTexts["display-primary"].label }
    private var back: XCUIElement { app.buttons["return-to-calculator"] }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testStartsOnCalculator() {
        launch()
        app.buttons["key-clear"].tap()
        XCTAssertFalse(back.exists)
        capture("01-calculatrice")
    }

    func testOtherCalculationsStayInCalculator() {
        launch()
        for (keys, expected) in [("2+2=", "4"), ("1+2=", "3"), ("11+1=", "12"), ("1*1=", "1"),
                                 ("2-1+1=", "2"), ("3-2=+1=", "2")] {
            app.buttons["key-clear"].tap()
            tap(keys)
            XCTAssertEqual(display, expected, keys)
        }
        XCTAssertFalse(back.waitForExistence(timeout: 2), "no other calculation reveals Locus")
    }

    func testOnePlusOneRevealsLocusAndReturningKeepsItsState() {
        launch()
        app.buttons["key-clear"].tap()
        tap("1+1=")
        XCTAssertEqual(display, "2")
        XCTAssertTrue(back.waitForExistence(timeout: 15), "1 + 1 = opens Locus")
        sleep(4)
        capture("05-locus")

        let search = app.textFields["Search places"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("Nantes")
        app.buttons["Done"].tap()
        back.tap()

        XCTAssertTrue(app.buttons["key-1"].waitForExistence(timeout: 5))
        XCTAssertFalse(back.waitForExistence(timeout: 1))
        XCTAssertEqual(display, "0", "the calculator is blank on return")
        capture("06-retour")

        tap("1+1=")
        XCTAssertTrue(back.waitForExistence(timeout: 15))
        XCTAssertEqual(app.textFields["Search places"].value as? String, "Nantes", "Locus kept its state")
    }

    func testEveryMode() {
        launch()
        app.buttons["key-clear"].tap()
        tap("7*6=")
        XCTAssertEqual(display, "42")
        capture("02-resultat")

        selectMode("scientifique")
        app.buttons["key-clear"].tap()
        tap("9")
        app.buttons["key-sqrt"].tap()
        XCTAssertEqual(app.staticTexts["display-secondary"].label, "3")
        capture("03-scientifique")

        selectMode("convertir")
        XCTAssertTrue(app.staticTexts["convert-output"].waitForExistence(timeout: 5))
        capture("04-convertir")

        selectMode("notes")
        app.buttons["new-note"].tap()
        let editor = app.textViews["note-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("loyer = 800\nloyer x 12 =")
        XCTAssertTrue(app.staticTexts["9\u{202F}600"].waitForExistence(timeout: 5))
        capture("07-note")
        app.buttons["OK"].tap()

        selectMode("standard")
        app.buttons["history-button"].tap()
        let entry = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "7 × 6")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        capture("08-historique")
        app.buttons["Fermer"].tap()
    }

    func testLandscapeShowsScientificKeys() {
        launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["key-sin"].waitForExistence(timeout: 5))
        sleep(1)
        capture("09-paysage")
        XCUIDevice.shared.orientation = .portrait
    }
}
