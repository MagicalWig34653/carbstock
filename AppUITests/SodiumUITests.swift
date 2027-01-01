import XCTest

/// Products without carbohydrates over the real UI, with the stubbed catalog (no network): a salt capsule, a bicarbonate
/// capsule and a gel without electrolytes are created, carry their marks and can be contributed. Light and dark.
final class SodiumUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private enum Product { case saltCapsule, bicarbonateAndGel, caffeineSupplement }

    private func check(_ product: Product, dark: Bool) throws {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(dark: dark) + ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launchEnvironment["CarbStockCatalog"] = "down"
        app.launchEnvironment["CarbStockCatalogAccount"] = "available"
        app.launchEnvironment["CarbStockCatalogSubmit"] = "ok"
        // The second test starts with the salt capsule in stock: the first one shows how it is entered.
        if product == .bicarbonateAndGel { app.launchArguments.append("-CarbStockSampleCapsule") }
        app.launch()
        let start = product == .bicarbonateAndGel ? "Salzkapsel" : "Noch kein Vorrat"
        XCTAssertTrue(app.staticTexts[start].waitForExistence(timeout: 30))

        func shot(_ name: String) {
            let picture = app.settled()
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
            app.scroll(to: element)
            XCTAssertTrue(element.waitForExistence(timeout: 10), "Missing: \(element)")
        }
        func type(_ identifier: String, _ value: String) {
            let field = app.textFields[identifier]
            reach(field)
            // At the value on the right: the middle of the row is the label.
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap()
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

        func details(_ names: [String], from first: Int) {
            for (index, name) in names.enumerated() {
                app.staticTexts[name].firstMatch.tap()
                XCTAssertTrue(app.buttons["Bearbeiten"].waitForExistence(timeout: 10))
                shot("63-detail-\(first + index)")
                if name == "Salzkapsel" {
                    reach(text("215 mg"))
                    shot("64-detail-values")
                }
                app.navigationBars.buttons.firstMatch.tap()
            }
        }

        switch product {
        case .saltCapsule:
            // Salt capsule: 0 g carbohydrates only with sodium.
            openForm()
            type("productBarcode", "4006381333931")
            type("Name", "Salzkapsel")
            pickSupplement()
            type("Carbs je Stück (g)", "0")
            type("Natrium (mg)", "215")
            shot("60-capsule-form")
            type("Menge (Stück)", "30")
            saveAndContribute(["0 g Kohlenhydrate je Stück", "215 mg Natrium"], picture: "61-capsule-contribute")

            XCTAssertTrue(app.staticTexts["Salzkapsel"].waitForExistence(timeout: 10))
            XCTAssertTrue(text("6.450 mg Natrium").exists, "List shows no sodium for the capsule")
            shot("62-inventory-marks-1")
            details(["Salzkapsel"], from: 1)

            app.tabBars.buttons["Einkauf"].tap()
            let choice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Produkt'")).firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 10))
            choice.tap()
            app.buttons.matching(NSPredicate(format: "label CONTAINS 'Salzkapsel'")).firstMatch.tap()
            XCTAssertTrue(text("215 mg je Stück").waitForExistence(timeout: 5))
            type("Menge (Stück)", "30")
            shot("67-offer-capsule")
            reach(text("weder am Bedarf"))
            shot("68-verdict-capsule")
            app.tabBars.buttons["Bestand"].tap()

            // Without sodium, 0 g is not enough: the form says what is missing.
            openForm()
            type("Name", "Ohne Angabe")
            type("Carbs je Stück (g)", "0")
            reach(text("0 g geht nur mit Natrium"))
            XCTAssertFalse(app.navigationBars["Produkt anlegen"].buttons["Sichern"].isEnabled)
            shot("59-capsule-missing-sodium")
        case .bicarbonateAndGel:
            // Bicarbonate.
            openForm()
            type("productBarcode", "3830081921591")
            type("Name", "Natronkapsel")
            pickSupplement()
            type("Carbs je Stück (g)", "0")
            type("Natrium (mg)", "270")
            toggle("Natriumbikarbonat (Bicarb)")
            type("Menge (Stück)", "20")
            saveAndContribute(["270 mg Natrium", "Natriumbikarbonat (Bicarb)"], picture: nil)

            // Gel without electrolytes, with caffeine and bicarbonate: 0 mg is a value, and three marks on one pack.
            openForm()
            type("productBarcode", "4012345678901")
            type("Name", "Testgel ohne Salz")
            toggle("Mit Koffein")
            type("Koffein je Portion (mg)", "75")
            shot("75-caffeine-form")
            type("Carbs je Stück (g)", "40")
            type("Natrium (mg)", "0")
            toggle("Natriumbikarbonat (Bicarb)")
            type("Menge (Stück)", "6")
            saveAndContribute(["40 g Kohlenhydrate je Stück", "0 mg Natrium", "75 mg Koffein je Stück"], picture: "76-caffeine-contribute")

            XCTAssertTrue(app.staticTexts["Testgel ohne Salz"].waitForExistence(timeout: 10))
            XCTAssertTrue(text("mit Bicarb").exists)
            XCTAssertTrue(text("ohne Elektrolyte").exists)
            shot("62-inventory-marks-2")
            details(["Natronkapsel", "Testgel ohne Salz"], from: 2)

            // Only products without carbohydrates shown: the header names their sodium.
            app.buttons["Nahrungsergänzung"].firstMatch.tap()
            XCTAssertTrue(text("11.850").waitForExistence(timeout: 5), "Header shows no sodium")
            shot("65-inventory-supplements")
            app.buttons["Alle"].firstMatch.tap()

            app.tabBars.buttons["Zuerst"].tap()
            XCTAssertTrue(text("ohne Elektrolyte · mit Bicarb").waitForExistence(timeout: 10), "Marks without words")
            shot("66-use-first")
                case .caffeineSupplement:
            // Contributed without a caffeine amount, added later: the offer says exactly what was missing.
            openForm()
            type("productBarcode", "5901234123457")
            type("Name", "Testgel mit Koffein")
            toggle("Mit Koffein")
            type("Carbs je Stück (g)", "25")
            type("Menge (Stück)", "4")
            saveAndContribute(["Kategorie „Gel“", "Koffein: keine Angabe"], picture: nil)
            app.staticTexts["Testgel mit Koffein"].firstMatch.tap()
            app.buttons["Bearbeiten"].tap()
            type("Koffein je Portion (mg)", "80")
            shot("77-caffeine-field")
            app.navigationBars["Produkt bearbeiten"].buttons["Sichern"].tap()
            reach(text("80 mg je Stück"))
            shot("78-caffeine-detail")
            let supplement = app.buttons["contributeToCatalog"]
            reach(text("damals noch ohne Angabe zum Koffein"))
            reach(supplement)
            app.swipeUp() // clear of the tab bar
            shot("79-supplement-offer")
            supplement.tap()
            XCTAssertTrue(app.alerts.buttons["Beitragen"].waitForExistence(timeout: 5))
            for part in ["Kategorie „Gel“", "80 mg Koffein je Stück"] { XCTAssertTrue(text(part).exists, "Confirmation without \(part)") }
            shot("80-supplement-confirm")
            app.alerts.buttons["Abbrechen"].tap()

            // A gel entered at the purchase takes its amount there too.
            app.tabBars.buttons["Einkauf"].tap()
            XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
            toggle("Mit Koffein")
            type("Koffein je Portion (mg)", "60")
            XCTAssertEqual(app.textFields["Koffein je Portion (mg)"].value as? String, "60")
            shot("81-purchase-caffeine")
        }
    }

    func testSaltCapsuleLight() throws { try check(.saltCapsule, dark: false) }
    func testSaltCapsuleDark() throws { try check(.saltCapsule, dark: true) }
    func testBicarbonateAndGelLight() throws { try check(.bicarbonateAndGel, dark: false) }
    func testBicarbonateAndGelDark() throws { try check(.bicarbonateAndGel, dark: true) }
    func testCaffeineSupplementLight() throws { try check(.caffeineSupplement, dark: false) }
    func testCaffeineSupplementDark() throws { try check(.caffeineSupplement, dark: true) }
}
