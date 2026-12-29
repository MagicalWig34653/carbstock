import XCTest

/// Review pictures of the main views with sample data, written as PNG files. Run by the CI job "Review pictures"
/// (workflow_dispatch); skipped unless `TEST_RUNNER_CARBSTOCK_SHOTS` names an output folder.
final class ReviewPicturesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testReviewPictures() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let folder = environment["CARBSTOCK_SHOTS"] else { throw XCTSkip("CARBSTOCK_SHOTS is not set") }
        let look = environment["CARBSTOCK_LOOK"] == "dark" ? "dark" : "light"
        XCUIDevice.shared.appearance = look == "dark" ? .dark : .light

        let app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory", "-CarbStockSampleData",
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        func shot(_ name: String) throws {
            // Let push, sheet and tab animations settle.
            Thread.sleep(forTimeInterval: 1.5)
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder)
                .appendingPathComponent("\(name)-\(look).png"))
        }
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
        for _ in 0..<4 where !(batch.exists && batch.isHittable) { app.swipeUp() }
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

    /// Every shape on the shelf, then the whole way of the two colours: suggestion from the flavour, picking, saving,
    /// opening again. The pictures are the ones to check.
    func testPackColours() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let folder = environment["CARBSTOCK_SHOTS"] else { throw XCTSkip("CARBSTOCK_SHOTS is not set") }
        let look = environment["CARBSTOCK_LOOK"] == "dark" ? "dark" : "light"
        XCUIDevice.shared.appearance = look == "dark" ? .dark : .light

        let app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory", "-CarbStockSampleData", "-CarbStockSamplePacks",
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        func shot(_ name: String) throws {
            Thread.sleep(forTimeInterval: 1.5)
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder)
                .appendingPathComponent("\(name)-\(look).png"))
        }
        func appears(_ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 30), "Missing: \(element)")
        }
        func reach(_ element: XCUIElement) {
            for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
            appears(element)
        }
        func row(_ title: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        }
        func says(_ title: String, _ value: String) {
            let element = row(title)
            reach(element)
            let text = "\(element.label) \(element.value as? String ?? "")"
            XCTAssertTrue(text.contains(value), "\(title): \(text)")
        }
        /// Picks a named colour and leaves the picker.
        func pick(_ title: String, _ colour: String, picture: String? = nil) throws {
            reach(row(title))
            row(title).tap()
            appears(app.navigationBars[title])
            let swatch = app.buttons[colour].firstMatch
            reach(swatch)
            swatch.tap()
            XCTAssertTrue(swatch.isSelected, "\(colour) is not selected")
            if let picture {
                app.swipeDown()
                try shot(picture)
            }
            app.navigationBars[title].buttons.firstMatch.tap()
        }

        appears(app.staticTexts["Kurbel Gel 25"].firstMatch)
        try shot("10-packs-inventory")
        for (index, name) in ["Kurbel Gel 25", "Anstieg Mix", "Riegel Salz", "Fruit Jelly", "Eigene Mischung"].enumerated() {
            let product = app.staticTexts[name].firstMatch
            reach(product)
            product.tap()
            appears(app.buttons["Bearbeiten"])
            try shot("11-pack-\(index + 1)")
            app.navigationBars.buttons.firstMatch.tap()
        }

        app.terminate()
        app.launch()
        appears(app.buttons["Produkt anlegen"].firstMatch)
        app.buttons["Produkt anlegen"].firstMatch.tap()
        appears(app.navigationBars["Produkt anlegen"])
        func type(_ field: XCUIElement, _ text: String) {
            reach(field)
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
        for _ in 0..<6 where !(row("Packungsfarbe").exists && row("Packungsfarbe").isHittable) { app.swipeDown() }
        says("Packungsfarbe", "Kirsche")
        says("Geschmacksfarbe", "Kirsche")
        try shot("12-colour-suggested")
        try pick("Packungsfarbe", "Schwarz", picture: "13-colour-picker")
        try pick("Geschmacksfarbe", "Mango")
        says("Packungsfarbe", "Schwarz")
        says("Geschmacksfarbe", "Mango")
        try shot("14-colour-chosen")
        app.navigationBars["Produkt anlegen"].buttons["Sichern"].tap()

        let saved = app.staticTexts["Testgel"].firstMatch
        reach(saved)
        saved.tap()
        appears(app.buttons["Bearbeiten"])
        try shot("15-colour-saved")
        app.buttons["Bearbeiten"].tap()
        says("Packungsfarbe", "Schwarz")
        says("Geschmacksfarbe", "Mango")
    }
}
