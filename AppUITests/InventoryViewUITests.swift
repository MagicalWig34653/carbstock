import XCTest

/// The inventory as tiles or list, grouped, and powder booked in quarter portions and grams.
final class InventoryViewUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private static let german = ["-CarbStockSampleData", "-CarbStockSampleVarieties",
                                 "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]

    private func appears(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 30), "Missing: \(element)")
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func button(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// The three headings of the open filter menu, as the binding draft shows them.
    private func assertMenuHeadings(_ app: XCUIApplication) {
        for title in ["Darstellung", "Gruppieren nach", "Anzeigen"] {
            appears(element(app, title))
        }
        XCTAssertTrue(app.buttons["Liste"].firstMatch.isEnabled, "The menu entries are greyed out")
    }

    private func choose(_ app: XCUIApplication, _ entry: String) {
        app.buttons["Filter"].tap()
        let item = app.buttons[entry].firstMatch
        appears(item)
        item.tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 10), "The menu stays open after \(entry)")
    }

    private func tap(_ app: XCUIApplication, _ element: XCUIElement) {
        app.scroll(to: element)
        appears(element)
        element.tap()
    }

    private func check(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(dark: dark, plainList: false) + Self.german
        app.launch()

        // Start: tiles grouped by kind, a group folds away.
        let gelGroup = element(app, "group.Gel")
        appears(gelGroup)
        appears(element(app, "product.Sprint Gel 45"))
        XCTAssertFalse(app.buttons["Eins abbuchen"].exists, "Tiles have no step buttons")
        gelGroup.tap()
        XCTAssertTrue(element(app, "product.Sprint Gel 45").waitForNonExistence(timeout: 10), "The folded group still shows")
        gelGroup.tap()
        appears(element(app, "product.Sprint Gel 45"))

        // Menu: group by brand (two spellings, one group), then the list.
        choose(app, "Marke")
        appears(element(app, "group.Rennschmiede"))
        XCTAssertFalse(element(app, "group.RENNSCHMIEDE").exists)
        choose(app, "Produkt")
        choose(app, "Liste")

        // Powder: minus takes a quarter portion (52 g / 4).
        let minus = button(app, "Viertelportion abbuchen, 13 Gramm")
        tap(app, minus)
        let amount = element(app, "amount.Anstieg Mix 45")
        XCTAssertTrue(poll(10) { amount.label.contains("1.337 g") }, amount.label)

        // The amount sheet: a whole portion out, 5 g back.
        tap(app, amount)
        appears(app.navigationBars["Menge"])
        button(app, "1 Portion, 52 Gramm abziehen").tap()
        let stock = element(app, "quantityStock")
        XCTAssertTrue(poll(10) { app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1.285 g'")).count > 0 }, stock.label)
        app.segmentedControls.buttons["Dazu"].tap()
        button(app, "5 Gramm dazugeben").tap()
        XCTAssertTrue(poll(10) { app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1.290 g'")).count > 0 }, stock.label)
        app.navigationBars["Menge"].buttons["Schließen"].tap()
        XCTAssertTrue(poll(10) { amount.label.contains("1.290 g") }, amount.label)

        // The choice is kept on the device.
        app.terminate()
        app.launchArguments += ["-CarbStockKeepViewChoice"]
        app.launch()
        appears(element(app, "group.Anstieg Mix 45"))
        appears(app.buttons.matching(NSPredicate(format: "label == 'Eins abbuchen'")).firstMatch)
    }

    func testTilesGroupsAndQuarterPortionsLight() { check(dark: false) }
    func testTilesGroupsAndQuarterPortionsDark() { check(dark: true) }

    /// Pieces from a tile: more than there is stays locked.
    func testPieceAmountFromTileNeverExceedsTheStock() {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(plainList: false) + Self.german
        app.launch()
        let amount = button(app, "Menge ändern, Erdbeere, 3 Stk")
        appears(amount)
        tap(app, amount)
        appears(app.navigationBars["Menge"])
        XCTAssertFalse(button(app, "5 Stück abziehen").isEnabled)
        XCTAssertFalse(button(app, "10 Stück abziehen").isEnabled)
        button(app, "3 Stück abziehen").tap()
        XCTAssertTrue(poll(10) { !button(app, "1 Stück abziehen").isEnabled })
        app.navigationBars["Menge"].buttons["Schließen"].tap()
        appears(button(app, "Menge ändern, Erdbeere, 0 Stk"))
    }

    // MARK: Review pictures, to set beside the draft.

    func testPictures() throws {
        guard Pictures.folder != nil else { throw XCTSkip("CARBSTOCK_SHOTS is not set") }
        let app = XCUIApplication()
        app.launchArguments = Pictures.defaultViewArguments + Self.german + ["-CarbStockSamplePacks"]
        app.launch()
        appears(element(app, "group.Gel"))
        try Pictures.take(app, "30-tiles-by-kind")
        app.buttons["Filter"].tap()
        appears(app.buttons["Nicht gruppieren"])
        assertMenuHeadings(app)
        try Pictures.take(app, "31-filter-menu")
        app.buttons["Liste"].firstMatch.tap()
        choose(app, "Produkt")
        try Pictures.take(app, "32-list-by-product")
        tap(app, element(app, "amount.Anstieg Mix 45"))
        appears(app.navigationBars["Menge"])
        try Pictures.take(app, "33-amount-powder")
        app.navigationBars["Menge"].buttons["Schließen"].tap()
        choose(app, "Kacheln")
        choose(app, "Art")
        tap(app, button(app, "Menge ändern, Erdbeere, 3 Stk"))
        appears(app.navigationBars["Menge"])
        try Pictures.take(app, "34-amount-pieces")

        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        appears(element(app, "group.Gel"))
        try Pictures.take(app, "35-large-text-tiles")
        tap(app, element(app, "amount.Anstieg Mix 45"))
        appears(app.navigationBars["Menge"])
        try Pictures.take(app, "36-large-text-amount")
        app.navigationBars["Menge"].buttons["Schließen"].tap()
        choose(app, "Liste")
        try Pictures.take(app, "37-large-text-list")
    }
}
