import XCTest

/// Review pictures of the main views with sample data, written as PNG files. Run by the CI job "Review pictures"
/// (workflow_dispatch); skipped unless `TEST_RUNNER_CARBSTOCK_SHOTS` names an output folder.
final class ReviewPicturesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testReviewPictures() throws {
        guard Pictures.folder != nil else { throw XCTSkip("CARBSTOCK_SHOTS is not set") }

        let app = XCUIApplication()
        app.launchArguments = Pictures.arguments + ["-CarbStockSampleData",
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        func shot(_ name: String) throws { try Pictures.take(app, name) }
        func appears(_ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 30), "Missing: \(element)")
        }

        let product = app.staticTexts["Kurbel Gel 25"].firstMatch
        appears(product)
        try shot("01-inventory")

        product.tap()
        let batch = app.buttons.matching(NSPredicate(format: "label CONTAINS 'von '")).firstMatch
        appears(app.buttons["Bearbeiten"])
        try shot("02-product")
        // The batches sit below the fold, and a lazy list only builds them once scrolled to.
        for _ in 0..<4 {
            if batch.exists && batch.isHittable { break }
            app.swipeUp()
        }
        batch.tap()
        appears(app.navigationBars["Buchen"])
        try shot("03-booking")
        app.navigationBars["Buchen"].buttons["Abbrechen"].tap()

        for (tab, title, name) in [("Zuerst", "Verbrauch zuerst", "04-use-first"), ("Bedarf", "Bedarf", "05-demand"),
                                   ("Einkauf", "Einkauf", "06-shopping"), ("Training", "Training", "07-training")] {
            app.tabBars.buttons[tab].tap()
            appears(app.navigationBars[title])
            try shot(name)
        }

        // The inventory tab still shows the product; relaunch to start from the list again.
        app.terminate()
        app.launch()
        appears(product)
        app.buttons["Produkt anlegen"].firstMatch.tap()
        appears(app.navigationBars["Produkt anlegen"])
        try shot("08-new-product")
        app.navigationBars["Produkt anlegen"].buttons["Abbrechen"].tap()
        app.buttons["Einstellungen"].tap()
        appears(app.navigationBars["Einstellungen"])
        try shot("09-settings")
    }

    // MARK: Packs and their colours. The pictures are the ones to check.

    private func launchWithPacks() throws -> XCUIApplication {
        guard Pictures.folder != nil else { throw XCTSkip("CARBSTOCK_SHOTS is not set") }
        let app = XCUIApplication()
        app.launchArguments = Pictures.arguments + ["-CarbStockSampleData", "-CarbStockSamplePacks",
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        return app
    }

    private func appears(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 30), "Missing: \(element)")
    }

    private func reach(_ element: XCUIElement, _ app: XCUIApplication) {
        app.scroll(to: element)
        appears(element)
    }

    /// Every shape on the shelf and in its product, a chosen colour next to a near date, and an own colour.
    func testPackShapes() throws {
        let app = try launchWithPacks()
        appears(app.staticTexts["Kurbel Gel 25"].firstMatch)
        try Pictures.take(app, "10-packs-inventory")
        for (index, name) in ["Kurbel Gel 25", "Anstieg Mix", "Riegel Salz", "Fruit Jelly", "Eigene Mischung"].enumerated() {
            let product = app.staticTexts[name].firstMatch
            reach(product, app)
            product.tap()
            appears(app.buttons["Bearbeiten"])
            try Pictures.take(app, "11-pack-\(index + 1)")
            app.navigationBars.buttons.firstMatch.tap()
        }

        // A chosen colour keeps its full strength next to a near best-before date.
        app.tabBars.buttons["Zuerst"].tap()
        appears(app.staticTexts["Kurbel Gel 25"].firstMatch)
        try Pictures.take(app, "16-use-first-colours")
        app.tabBars.buttons["Bestand"].tap()

        // An own colour: the picker marks it, below the last row of the palette.
        let own = app.staticTexts["Eigene Mischung"].firstMatch
        reach(own, app)
        own.tap()
        appears(app.buttons["Bearbeiten"])
        app.buttons["Bearbeiten"].tap()
        let packColour = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Packungsfarbe'")).firstMatch
        reach(packColour, app)
        packColour.tap()
        appears(app.navigationBars["Packungsfarbe"])
        reach(app.staticTexts["Eigene Farbe"], app)
        app.swipeUp()
        try Pictures.take(app, "17-colour-own")
    }

    /// The whole way of the two colours: suggestion from the flavour, picking, saving, opening again.
    func testPackColours() throws {
        let app = try launchWithPacks()
        func row(_ title: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        }
        func says(_ title: String, _ value: String) {
            let element = row(title)
            reach(element, app)
            let text = "\(element.label) \(element.value as? String ?? "")"
            XCTAssertTrue(text.contains(value), "\(title): \(text)")
        }
        /// Picks a named colour and leaves the picker.
        func pick(_ title: String, _ colour: String, picture: String? = nil) throws {
            reach(row(title), app)
            row(title).tap()
            appears(app.navigationBars[title])
            let swatch = app.buttons[colour].firstMatch
            reach(swatch, app)
            swatch.tap()
            XCTAssertTrue(swatch.isSelected, "\(colour) is not selected")
            if let picture {
                app.swipeDown()
                try Pictures.take(app, picture)
            }
            app.navigationBars[title].buttons.firstMatch.tap()
        }

        appears(app.buttons["Produkt anlegen"].firstMatch)
        app.buttons["Produkt anlegen"].firstMatch.tap()
        appears(app.navigationBars["Produkt anlegen"])
        func type(_ field: XCUIElement, _ text: String) {
            reach(field, app)
            field.tap()
            field.typeText(text)
            app.buttons["keyboardDone"].firstMatch.tap()
        }
        type(app.textFields["Name"], "Testgel")
        type(app.textFields["Geschmack"], "Kirsche")
        type(app.textFields["z. B. 25"], "25")
        // With stock, so the saved pack shows its colours and not the empty silhouette.
        type(app.textFields["Menge (Stück)"], "3")
        // Back up to the colour rows.
        for _ in 0..<6 {
            if row("Packungsfarbe").exists && row("Packungsfarbe").isHittable { break }
            app.swipeDown()
        }
        says("Packungsfarbe", "Kirsche")
        says("Geschmacksfarbe", "Kirsche")
        try Pictures.take(app, "12-colour-suggested")
        try pick("Packungsfarbe", "Schwarz", picture: "13-colour-picker")
        try pick("Geschmacksfarbe", "Mango")
        says("Packungsfarbe", "Schwarz")
        says("Geschmacksfarbe", "Mango")
        try Pictures.take(app, "14-colour-chosen")
        app.navigationBars["Produkt anlegen"].buttons["Sichern"].tap()

        let saved = app.staticTexts["Testgel"].firstMatch
        reach(saved, app)
        saved.tap()
        appears(app.buttons["Bearbeiten"])
        try Pictures.take(app, "15-colour-saved")
        app.buttons["Bearbeiten"].tap()
        says("Packungsfarbe", "Schwarz")
        says("Geschmacksfarbe", "Mango")
    }

    /// A product without stock, and large text on the shelf, the colour rows and the palette.
    func testPackSoldOutAndLargeText() throws {
        let app = try launchWithPacks()
        func type(_ field: XCUIElement, _ text: String) {
            reach(field, app)
            field.tap()
            field.typeText(text)
            app.buttons["keyboardDone"].firstMatch.tap()
        }
        func row(_ title: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        }

        // Without stock a product leaves the empty silhouette.
        appears(app.buttons["Produkt anlegen"].firstMatch)
        app.buttons["Produkt anlegen"].firstMatch.tap()
        appears(app.navigationBars["Produkt anlegen"])
        type(app.textFields["Name"], "Leergel")
        type(app.textFields["z. B. 25"], "25")
        app.navigationBars["Produkt anlegen"].buttons["Sichern"].tap()
        reach(app.staticTexts["Leergel"].firstMatch, app)
        try Pictures.take(app, "18-sold-out")

        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        let first = app.staticTexts["Anstieg Mix"].firstMatch
        appears(first)
        try Pictures.take(app, "19-large-text-inventory")
        reach(first, app)
        first.tap()
        appears(app.buttons["Bearbeiten"])
        app.buttons["Bearbeiten"].tap()
        app.scroll(to: row("Geschmacksfarbe"), swipes: 12)
        appears(row("Geschmacksfarbe"))
        try Pictures.take(app, "20-large-text-colour-rows")
        row("Geschmacksfarbe").tap()
        appears(app.navigationBars["Geschmacksfarbe"])
        try Pictures.take(app, "21-large-text-palette")
    }
}
