import XCTest

/// Booking sheet at quantity 1, light and dark: the minus key of the stepper is visible but recognisably disabled.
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

    private func check(dark: Bool) throws {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory", "-CarbStockSampleData"]
        app.launch()
        app.staticTexts["Energy Gel 100"].firstMatch.tap()
        let batch = app.buttons.matching(NSPredicate(format: "label CONTAINS 'von '")).firstMatch
        for _ in 0..<4 where !batch.isHittable { app.swipeUp() }
        batch.tap()
        XCTAssertTrue(app.navigationBars["Buchen"].waitForExistence(timeout: 5))
        let minus = app.steppers.firstMatch.buttons.element(boundBy: 0)
        let plus = app.steppers.firstMatch.buttons.element(boundBy: 1)
        XCTAssertTrue(plus.waitForExistence(timeout: 5))

        XCTAssertFalse(minus.isEnabled)
        attach(app, "60-minus-1-menge-1", dark: dark)
        let off = try ink(of: minus)
        let enabledPlus = try ink(of: plus)

        plus.tap()
        XCTAssertTrue(minus.isEnabled)
        attach(app, "60-minus-2-menge-2", dark: dark)
        let on = try ink(of: minus)

        XCTAssertGreaterThan(on.contrast, 0.4, "Measurement is off: enabled minus has no glyph (\(on.contrast))")
        XCTAssertGreaterThan(off.contrast, 0.2, "Disabled minus cannot be seen (\(off.contrast), enabled \(on.contrast))")
        XCTAssertLessThan(off.contrast, enabledPlus.contrast - 0.2,
                          "Disabled minus looks enabled (\(off.contrast), plus \(enabledPlus.contrast))")
    }

    func testMinusAtOneIsVisibleButDisabledLight() throws { try check(dark: false) }
    func testMinusAtOneIsVisibleButDisabledDark() throws { try check(dark: true) }
}
