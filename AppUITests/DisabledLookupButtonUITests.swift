import XCTest

/// The button "look up in the catalog and at Open Food Facts": active it is printed in ink like the other controls,
/// disabled (no valid barcode, while loading) text and symbol are visibly greyed out, light and dark.
/// Checked on the real pixels of the button, not only on `isEnabled`.
final class DisabledLookupButtonUITests: XCTestCase {
    private let code = "3830081921591"
    /// Never released: the loading state stays for as long as the pixels are measured.
    private let hold = Hold()
    private let title = "Im Katalog und bei Open Food Facts nachschlagen"

    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.appearance = .dark }

    private func openForm(dark: Bool) throws -> (XCUIApplication, XCUIElement) {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory", XCUIApplication.fastTransitions]
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packages/CarbStockCore/Tests/CarbStockCoreTests/Fixtures/off-3830081921591.json")
        app.launchEnvironment["CarbStockLookupStatus"] = "200"
        app.launchEnvironment["CarbStockLookupBody"] = try String(contentsOf: fixture, encoding: .utf8)
        app.launchEnvironment["CarbStockLookupHeld"] = "1"
        app.launchEnvironment["CarbStockHold"] = hold.path
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 25))
        app.buttons["Produkt anlegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        let lookup = app.buttons[title]
        var swipes = 0
        while !(lookup.exists && lookup.isHittable) && swipes < 8 { app.swipeUp(); swipes += 1 }
        return (app, lookup)
    }

    private func typeCode(_ app: XCUIApplication) throws {
        let field = app.textFields["productBarcode"]
        field.tap()
        field.typeText(code)
        try XCTSkipUnless(app.keyboards.element.waitForExistence(timeout: 5), "Hardware-Tastatur verbunden, keine Bildschirmtastatur")
        let done = app.buttons["keyboardDone"]
        if done.waitForExistence(timeout: 3) { done.tap() }
    }

    private func attach(_ element: XCUIElement, _ name: String, dark: Bool) {
        let a = XCTAttachment(screenshot: element.screenshot())
        a.name = "\(name)-\(dark ? "dunkel" : "hell")"
        a.lifetime = .keepAlways
        add(a)
    }

    private func attachScreen(_ app: XCUIApplication, _ name: String, dark: Bool) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "\(name)-\(dark ? "dunkel" : "hell")"
        a.lifetime = .keepAlways
        add(a)
    }

    private func check(dark: Bool) throws {
        let (app, lookup) = try openForm(dark: dark)

        // 1. No valid barcode: disabled and greyed out.
        XCTAssertFalse(lookup.isEnabled)
        attachScreen(app, "50-ausgrauen-1-ohne-code", dark: dark)
        attach(lookup, "50-ausgrauen-1-knopf-ohne-code", dark: dark)
        let off = try ink(of: lookup)

        // 2. With barcode: active, printed in ink.
        try typeCode(app)
        XCTAssertTrue(lookup.isEnabled)
        attachScreen(app, "50-ausgrauen-2-mit-code", dark: dark)
        attach(lookup, "50-ausgrauen-2-knopf-aktiv", dark: dark)
        let on = try ink(of: lookup)

        // 3. While loading: disabled and greyed out again.
        lookup.tap()
        let loading = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Frage Katalog und Open Food Facts")).firstMatch
        XCTAssertTrue(loading.waitForExistence(timeout: 8), "Loading state is missing")
        XCTAssertFalse(lookup.isEnabled)
        attachScreen(app, "50-ausgrauen-3-laedt", dark: dark)
        attach(lookup, "50-ausgrauen-3-knopf-laedt", dark: dark)
        let busy = try ink(of: lookup)

        // The active button is printed in ink: no accent colour, full contrast.
        XCTAssertLessThan(on.saturation, 0.2, "Active button is coloured (\(on.saturation)), should be ink")
        XCTAssertGreaterThan(on.contrast, 0.7, "Active button is not printed in ink (\(on.contrast))")

        for (state, m) in [("without barcode", off), ("while loading", busy)] {
            XCTAssertLessThan(m.saturation, 0.2, "Symbol \(state) still coloured (\(m.saturation))")
            XCTAssertLessThan(m.contrast, on.contrast - 0.1, "Text \(state) not greyed out (\(m.contrast), active \(on.contrast))")
            XCTAssertLessThan(m.contrast, 0.6, "Text \(state) in full ink (\(m.contrast))")
            // But not invisible.
            XCTAssertGreaterThan(m.contrast, 0.1, "Button \(state) cannot be seen (\(m.contrast))")
        }
    }

    func testDisabledLookupButtonIsGreyedLight() throws { try check(dark: false) }
    func testDisabledLookupButtonIsGreyedDark() throws { try check(dark: true) }
}
