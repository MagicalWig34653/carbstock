import XCTest

/// Booking sheet and put-back sheet at quantity 1, light and dark: the minus key is visible but recognisably disabled.
/// Checked on the real pixels of both keys. Screenshots at 1 and 2 are the upload evidence.
final class DisabledMinusUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.appearance = .dark }

    private func attach(_ app: XCUIApplication, _ name: String, dark: Bool) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "\(name)-\(dark ? "dunkel" : "hell")"
        a.lifetime = .keepAlways
        add(a)
    }

    private func launch(dark: Bool, arguments: [String] = []) -> XCUIApplication {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory", XCUIApplication.fastTransitions, "-CarbStockSampleData"] + arguments
        app.launch()
        return app
    }

    private func openBooking(_ app: XCUIApplication) {
        app.staticTexts["Kurbel Gel 25"].firstMatch.tap()
        let batch = app.buttons.matching(NSPredicate(format: "label CONTAINS 'von '")).firstMatch
        for _ in 0..<4 where !batch.isHittable { app.swipeUp() }
        batch.tap()
        XCTAssertTrue(app.navigationBars["Buchen"].waitForExistence(timeout: 5))
    }

    private func openPutBack(_ app: XCUIApplication) {
        app.tabBars.buttons["Training"].tap()
        app.buttons["Packlisten"].tap()
        app.buttons["Packliste anlegen"].firstMatch.tap()
        app.buttons["Anlegen"].tap()
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Entwurf'")).firstMatch.tap()
        app.buttons["Als gepackt abhaken"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Gepackt, Haken entfernen"].firstMatch.waitForExistence(timeout: 5))
        app.cells.containing(.button, identifier: "Gepackt, Haken entfernen").firstMatch.swipeLeft()
        app.buttons["Zurücklegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Rest zurücklegen"].waitForExistence(timeout: 5))
    }

    private func checkMinus(_ app: XCUIApplication, _ name: String, dark: Bool) throws {
        let minus = app.steppers.firstMatch.buttons.element(boundBy: 0)
        let plus = app.steppers.firstMatch.buttons.element(boundBy: 1)
        XCTAssertTrue(plus.waitForExistence(timeout: 5))

        XCTAssertFalse(minus.isEnabled, app.steppers.firstMatch.debugDescription)
        attach(app, "\(name)-1-menge-1", dark: dark)
        let off = try ink(of: minus)
        let enabledPlus = try ink(of: plus)

        plus.tap()
        XCTAssertTrue(minus.isEnabled)
        attach(app, "\(name)-2-menge-2", dark: dark)
        let on = try ink(of: minus)

        XCTAssertGreaterThan(on.contrast, 0.4, "Measurement is off: enabled minus has no glyph (\(on.contrast))")
        XCTAssertGreaterThan(off.contrast, 0.2, "Disabled minus cannot be seen (\(off.contrast), enabled \(on.contrast))")
        XCTAssertLessThan(off.contrast, enabledPlus.contrast - 0.2,
                          "Disabled minus looks enabled (\(off.contrast), plus \(enabledPlus.contrast))")
    }

    private func checkBooking(dark: Bool, _ name: String = "60-minus", arguments: [String] = []) throws {
        let app = launch(dark: dark, arguments: arguments)
        openBooking(app)
        try checkMinus(app, name, dark: dark)
    }

    private func checkPutBack(dark: Bool) throws {
        let app = launch(dark: dark)
        openPutBack(app)
        try checkMinus(app, "61-put-back-minus", dark: dark)
    }

    func testMinusAtOneIsVisibleButDisabledLight() throws { try checkBooking(dark: false) }
    func testMinusAtOneIsVisibleButDisabledDark() throws { try checkBooking(dark: true) }
    func testPutBackMinusAtOneIsVisibleButDisabledLight() throws { try checkPutBack(dark: false) }
    func testPutBackMinusAtOneIsVisibleButDisabledDark() throws { try checkPutBack(dark: true) }
    /// The drawn minus has a fixed place in the row: it has to stay inside the key at large text sizes.
    func testMinusAtOneStaysInTheKeyAtLargeText() throws {
        try checkBooking(dark: false, "62-large-text-minus", arguments:
            ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
    }
}
