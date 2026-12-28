import XCTest

/// Products without carbohydrates over the real UI, with the stubbed catalog (no network): a salt capsule, a bicarbonate
/// capsule and a gel without electrolytes are created, carry their marks and can be contributed. Light and dark.
final class SodiumUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.appearance = .dark }

    private func check(dark: Bool) throws {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launchEnvironment["CarbStockCatalog"] = "down"
        app.launchEnvironment["CarbStockCatalogAccount"] = "available"
        app.launchEnvironment["CarbStockCatalogSubmit"] = "ok"
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 30))

        func shot(_ name: String) {
            Thread.sleep(forTimeInterval: 1.5)
            let picture = app.screenshot()
            let attachment = XCTAttachment(screenshot: picture)
            attachment.name = "\(name)-\(dark ? "dark" : "light")"
            attachment.lifetime = .keepAlways
            add(attachment)
            if let folder = ProcessInfo.processInfo.environment["CARBSTOCK_SHOTS"] {
                try? picture.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(attachment.name!).png"))
            }
        }
        func text(_ part: String) -> XCUIElement {
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
        }
        func reach(_ element: XCUIElement) {
            for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
            XCTAssertTrue(element.waitForExistence(timeout: 10), "Missing: \(element)")
        }
        func type(_ identifier: String, _ value: String) {
            let field = app.textFields[identifier]
            reach(field)
            field.tap()
            field.typeText(value)
            app.buttons["keyboardDone"].firstMatch.tap()
        }
        func toggle(_ title: String) {
            let element = app.switches[title].firstMatch
            reach(element)
            element.switches.firstMatch.tap()
        }
        func openForm() {
            let add = app.buttons["Produkt anlegen"].firstMatch
            XCTAssertTrue(add.waitForExistence(timeout: 10))
            add.tap()
            XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 10))
        }
        func pickSupplement() {
            let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kategorie'")).firstMatch
            reach(picker)
            picker.tap()
            app.buttons["Nahrungsergänzung"].firstMatch.tap()
        }
        /// Saves, contributes from the offer and closes the sheet.
        func saveAndContribute(_ expected: [String], picture: String?) {
            app.navigationBars["Produkt anlegen"].buttons["Sichern"].tap()
            let contribute = app.buttons["contributeToCatalog"]
            XCTAssertTrue(contribute.waitForExistence(timeout: 15), "No offer to contribute")
            contribute.tap()
            let confirm = app.alerts.buttons["Beitragen"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
            for part in expected { XCTAssertTrue(text(part).exists, "Confirmation without \(part)") }
            if let picture { shot(picture) }
            confirm.tap()
            XCTAssertTrue(text("Dein Beitrag wird geprüft").waitForExistence(timeout: 30))
            app.buttons["Fertig"].tap()
        }

        // Salt capsule: 0 g carbohydrates only with sodium.
        openForm()
        type("productBarcode", "4006381333931")
        type("Name", "Salzkapsel")
        pickSupplement()
        type("Carbs je Stück (g)", "0")
        // Without sodium the form says what is missing.
        reach(text("0 g geht nur mit Natrium"))
        shot("59-capsule-missing-sodium")
        // Slow drags with a hold: a flick at the top would close the sheet.
        for _ in 0..<8 where !(app.textFields["Natrium je Stück (mg)"].isHittable
                               && app.textFields["Natrium je Stück (mg)"].frame.minY > 160) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.45))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.65)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        type("Natrium je Stück (mg)", "215")
        shot("60-capsule-form")
        type("Menge (Stück)", "30")
        saveAndContribute(["0 g Kohlenhydrate je Stück", "215 mg Natrium"], picture: "61-capsule-contribute")

        // Bicarbonate.
        openForm()
        type("productBarcode", "3830081921591")
        type("Name", "Natronkapsel")
        pickSupplement()
        type("Carbs je Stück (g)", "0")
        type("Natrium je Stück (mg)", "270")
        toggle("Natriumbikarbonat (Bicarb)")
        type("Menge (Stück)", "20")
        saveAndContribute(["270 mg Natrium", "Natriumbikarbonat (Bicarb)"], picture: nil)

        // Gel without electrolytes, with caffeine: 0 mg is a value.
        openForm()
        type("productBarcode", "4012345678901")
        type("Name", "Testgel ohne Salz")
        toggle("Mit Koffein")
        type("Carbs je Stück (g)", "40")
        type("Natrium je Stück (mg)", "0")
        type("Menge (Stück)", "6")
        saveAndContribute(["40 g Kohlenhydrate je Stück", "0 mg Natrium"], picture: nil)

        XCTAssertTrue(app.staticTexts["Salzkapsel"].waitForExistence(timeout: 10))
        XCTAssertTrue(text("6.450 mg Natrium").exists, "List shows no sodium for the capsule")
        XCTAssertTrue(text("mit Bicarb").exists)
        XCTAssertTrue(text("ohne Elektrolyte").exists)
        shot("62-inventory-marks")

        for (index, name) in ["Salzkapsel", "Natronkapsel", "Testgel ohne Salz"].enumerated() {
            app.staticTexts[name].firstMatch.tap()
            XCTAssertTrue(app.buttons["Bearbeiten"].waitForExistence(timeout: 10))
            shot("63-detail-\(index + 1)")
            if index == 0 {
                reach(text("215 mg"))
                shot("64-detail-values")
            }
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    func testProductsWithoutCarbohydratesLight() throws { try check(dark: false) }
    func testProductsWithoutCarbohydratesDark() throws { try check(dark: true) }
}
