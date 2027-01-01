import XCTest

/// Browsing the shared catalog through the real UI with an invented list instead of CloudKit (`CarbStockCatalogList`):
/// brand, product, flavour; search; taking an entry into the form and saving; an unreachable catalog. Light and dark.
final class CatalogBrowseUITests: XCTestCase {
    private let list = [
        "Acme Sport|Power Gel|Peach|gel|piece|1|40|||4006381333931||navy|#18a999",
        "Acme Sport|Power Gel|Cola|gel|piece|1|40||75||",
        "Acme Sport|Recovery Shake|Vanilla|recovery|gram|50|20|||5901234123457|25",
        "Nord Fuel|Salt Capsules||supplement|piece|1|0|500|||",
    ].joined(separator: ";")

    /// Many entries with long names: four brands, five products each, eight flavours.
    private let manyEntries = ["Acme Sport Nutrition International", "Nord Fuel", "Alpine Endurance Laboratories", "Peak"]
        .flatMap { brand in
            ["Isotonic Power Gel with Electrolytes", "Recovery Protein Shake Professional", "Salt Capsules", "Energy Bar Oat and Fruit",
             "Hydro Carbohydrate Drink Mix"].flatMap { product in
                ["Peach", "Cola", "Vanilla", "Strawberry and Banana", "Lemon Lime", "Chocolate Hazelnut Cream", "Neutral", "Apple"]
                    .map { "\(brand)|\(product)|\($0)|gel|piece|1|40||75||" }
            }
        }.joined(separator: ";")

    private let hold = Hold()
    private let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() { continueAfterFailure = false }

    private func start(dark: Bool, list: String, held: Bool = false, arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(dark: dark) + arguments
        app.launchEnvironment["CarbStockCatalog"] = ""
        app.launchEnvironment["CarbStockCatalogList"] = list
        if held {
            app.launchEnvironment["CarbStockHold"] = hold.path
            app.launchEnvironment["CarbStockCatalogHeld"] = "1"
        }
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 15))
        return app
    }

    /// Through the product form.
    private func openBrowser(dark: Bool, list: String, held: Bool = false) -> XCUIApplication {
        let app = start(dark: dark, list: list, held: held)
        app.buttons["Produkt anlegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        let browse = app.buttons["formBrowseCatalog"]
        reveal(browse, app, swipes: 4)
        shot(app, "92-katalog-vorher", dark: dark)
        browse.tap()
        XCTAssertTrue(app.navigationBars["Katalog"].waitForExistence(timeout: 10))
        return app
    }

    /// From the inventory screen, the way somebody looks for the catalog.
    private func openFromInventory(_ app: XCUIApplication) {
        let browse = app.buttons["browseCatalog"]
        XCTAssertTrue(browse.waitForExistence(timeout: 5), "The inventory offers no catalog")
        browse.tap()
        XCTAssertTrue(app.navigationBars["Katalog"].waitForExistence(timeout: 10))
    }

    /// Right after picking, without any scrolling: the button that takes the suggestion over is on the screen.
    private func takeButtonInSight(_ app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 10))
        let take = app.buttons["Vorschlag übernehmen"]
        XCTAssertTrue(poll(5) { take.exists && take.isHittable && take.frame.maxY < app.frame.maxY - 20 },
                      "The button to take the suggestion over is not in sight after picking")
        _ = app.settled()
        return take
    }

    private func shot(_ app: XCUIApplication, _ name: String, dark: Bool) {
        let picture = app.settled()
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = "\(name)-\(dark ? "dunkel" : "hell")"
        attachment.lifetime = .keepAlways
        add(attachment)
        if let folder = ProcessInfo.processInfo.environment["CARBSTOCK_SHOTS"] {
            try? picture.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(attachment.name!).png"))
        }
    }

    private func reveal(_ element: XCUIElement, _ app: XCUIApplication, swipes: Int) {
        app.scroll(to: element, swipes: swipes)
    }

    private func row(_ app: XCUIApplication, _ part: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func checkBrowseAndTakeOver(dark: Bool) {
        let app = openBrowser(dark: dark, list: list)
        XCTAssertTrue(row(app, "Acme Sport").waitForExistence(timeout: 10))
        XCTAssertTrue(row(app, "Nord Fuel").exists)
        shot(app, "90-katalog-1-marken", dark: dark)

        let search = app.searchFields["Marke, Produkt oder Geschmack"] // the inventory behind the sheet has one too
        search.tap()
        search.typeText("shake")
        XCTAssertTrue(row(app, "Recovery Shake · Vanilla").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "Nord Fuel").exists)
        shot(app, "90-katalog-2-suche", dark: dark)
        search.buttons.firstMatch.tap() // clear the field
        app.typeText("zzz")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "zzz")).firstMatch.waitForExistence(timeout: 5))
        search.buttons.firstMatch.tap()
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Abbrechen", "Cancel", "close", "Close"])).firstMatch
        if cancel.exists { cancel.tap() }

        XCTAssertTrue(row(app, "Acme Sport").waitForExistence(timeout: 5))
        row(app, "Acme Sport").tap()
        XCTAssertTrue(row(app, "Power Gel").waitForExistence(timeout: 5))
        shot(app, "90-katalog-3-produkte", dark: dark)
        row(app, "Power Gel").tap()
        XCTAssertTrue(row(app, "Peach").waitForExistence(timeout: 5))
        shot(app, "90-katalog-4-geschmack", dark: dark)
        row(app, "Peach").tap()

        let take = takeButtonInSight(app)
        shot(app, "90-katalog-5-nach-auswahl", dark: dark)
        take.tap()
        let feedback = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Vorschlag übernommen: „Power Gel“")).firstMatch
        let name = app.textFields["Name"]
        for _ in 0..<6 {
            if name.exists && name.isHittable && name.frame.minY > 160 { break }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.45))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.65)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(feedback.waitForExistence(timeout: 5), "No confirmation after taking over")
        XCTAssertEqual(name.value as? String, "Power Gel")
        XCTAssertEqual(app.textFields["productBarcode"].value as? String, "4006381333931")
        shot(app, "90-katalog-6-uebernommen", dark: dark)
        // The colours of the entry stand in the form, on the drawn pack and in both rows.
        let flavorColour = app.buttons["Geschmacksfarbe"]
        for _ in 0..<6 where !(flavorColour.exists && flavorColour.isHittable && flavorColour.frame.maxY < app.frame.height - 120) {
            app.swipeUp()
        }
        XCTAssertEqual(app.buttons["Packungsfarbe"].value as? String, "Dunkelblau")
        XCTAssertEqual(flavorColour.value as? String, "Eigene Farbe")
        shot(app, "93-katalog-farben", dark: dark)
        app.buttons["Sichern"].tap()
        XCTAssertTrue(app.staticTexts["Power Gel"].firstMatch.waitForExistence(timeout: 10), "Product was not saved")
    }

    private func checkUnreachable(dark: Bool) {
        let app = openBrowser(dark: dark, list: "down")
        XCTAssertTrue(app.staticTexts["Katalog nicht erreichbar"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Erneut versuchen"].exists)
        shot(app, "91-katalog-fehler", dark: dark)
    }

    /// The same trap the browse button had: a sheet on the form section closed the whole form.
    func testScannerOpensOverTheForm() {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments()
        app.launch()
        app.buttons["Produkt anlegen"].firstMatch.tap()
        app.buttons["Mit der Kamera scannen"].tap()
        XCTAssertTrue(app.navigationBars["Barcode scannen"].waitForExistence(timeout: 8), "Scanner does not open")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(app.navigationBars["Barcode scannen"].exists, "Scanner closed again")
    }

    private func checkLoading(dark: Bool) {
        let app = openBrowser(dark: dark, list: list, held: true)
        let placeholders = app.descendants(matching: .any)["catalogSkeleton"]
        XCTAssertTrue(placeholders.waitForExistence(timeout: 5), "No placeholders while loading")
        shot(app, "92-katalog-laedt", dark: dark)
        hold.release()
        XCTAssertTrue(row(app, "Acme Sport").waitForExistence(timeout: 30))
        XCTAssertFalse(placeholders.exists)
        shot(app, "92-katalog-geladen", dark: dark)
    }

    // The placeholders also go when nothing comes of the loading: not reachable, nothing there, closed before the answer.

    func testPlaceholdersGoWhenUnreachable() {
        let app = openBrowser(dark: false, list: "down", held: true)
        let placeholders = app.descendants(matching: .any)["catalogSkeleton"]
        let unreachable = app.staticTexts["Katalog nicht erreichbar"]
        XCTAssertTrue(placeholders.waitForExistence(timeout: 5))
        hold.release()
        XCTAssertTrue(unreachable.waitForExistence(timeout: 30))
        XCTAssertFalse(placeholders.exists)
        // Trying again: they come back for as long as that takes, then go again.
        app.buttons["Erneut versuchen"].tap()
        XCTAssertTrue(placeholders.waitForExistence(timeout: 5))
        hold.release()
        XCTAssertTrue(unreachable.waitForExistence(timeout: 30))
        XCTAssertFalse(placeholders.exists)
    }

    func testPlaceholdersGoWhenNothingIsThere() {
        let app = openBrowser(dark: false, list: "", held: true)
        let placeholders = app.descendants(matching: .any)["catalogSkeleton"]
        XCTAssertTrue(placeholders.waitForExistence(timeout: 5))
        hold.release()
        XCTAssertTrue(app.staticTexts["Der Katalog ist noch leer"].waitForExistence(timeout: 30))
        XCTAssertFalse(placeholders.exists)
    }

    func testPlaceholdersGoWhenClosedWhileLoading() {
        let app = openBrowser(dark: false, list: list, held: true)
        let placeholders = app.descendants(matching: .any)["catalogSkeleton"]
        XCTAssertTrue(placeholders.waitForExistence(timeout: 5))
        app.navigationBars["Katalog"].buttons["Schließen"].tap()
        XCTAssertTrue(app.navigationBars["Katalog"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(placeholders.exists)
        // Opened again it loads afresh. Two answers: the abandoned request holds the first place.
        app.buttons["formBrowseCatalog"].tap()
        XCTAssertTrue(placeholders.waitForExistence(timeout: 5))
        hold.release(2)
        XCTAssertTrue(row(app, "Acme Sport").waitForExistence(timeout: 30))
        XCTAssertFalse(placeholders.exists)
    }

    private func checkEmpty(dark: Bool) {
        let app = openBrowser(dark: dark, list: "")
        XCTAssertTrue(app.staticTexts["Der Katalog ist noch leer"].waitForExistence(timeout: 10))
        shot(app, "91-katalog-leer", dark: dark)
        app.buttons["Von Hand eintragen"].tap()
        XCTAssertTrue(app.navigationBars["Katalog"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].exists)
    }

    private func checkFromInventory(dark: Bool) {
        let app = start(dark: dark, list: list)
        shot(app, "93-bestand-1-leer", dark: dark)
        openFromInventory(app)
        row(app, "Acme Sport").tap()
        row(app, "Power Gel").tap()
        row(app, "Cola").tap()
        let take = takeButtonInSight(app)
        shot(app, "93-bestand-2-nach-auswahl", dark: dark)
        take.tap()
        let save = app.buttons["Sichern"]
        XCTAssertTrue(poll(5) { save.isEnabled })
        save.tap()
        XCTAssertTrue(app.staticTexts["Power Gel"].firstMatch.waitForExistence(timeout: 10), "Product was not saved")
        XCTAssertTrue(app.buttons["browseCatalog"].waitForExistence(timeout: 5), "No catalog entry beside products")
        shot(app, "93-bestand-3-mit-produkt", dark: dark)
        // The amount of the entry is visible on the product that was taken over.
        app.staticTexts["Power Gel"].firstMatch.tap()
        let amount = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "75 mg je Stück")).firstMatch
        app.scroll(to: amount)
        XCTAssertTrue(amount.waitForExistence(timeout: 5), "The product does not show the caffeine amount")
        shot(app, "93-bestand-4-koffein", dark: dark)
    }

    /// An empty catalog opened from the inventory leads on to the form.
    func testByHandFromInventory() {
        let app = start(dark: false, list: "")
        openFromInventory(app)
        app.buttons["Von Hand eintragen"].tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 10))
    }

    private func heading(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", title)).firstMatch
    }

    private func checkManyEntries(dark: Bool, largest: Bool) {
        let app = start(dark: dark, list: manyEntries, arguments: largest ? largeText : [])
        let name = largest ? "95-groesste-schrift" : "94-viele"
        if largest { shot(app, "\(name)-0-bestand", dark: dark) }
        let browse = app.buttons["browseCatalog"]
        reveal(browse, app, swipes: 4)
        if largest { shot(app, "\(name)-0b-bestand-gescrollt", dark: dark) }
        openFromInventory(app)
        XCTAssertTrue(row(app, "Acme Sport").waitForExistence(timeout: 10))
        shot(app, "\(name)-1-marken", dark: dark)
        row(app, "Acme Sport").tap()
        XCTAssertTrue(app.navigationBars["Acme Sport Nutrition International"].waitForExistence(timeout: 5))
        XCTAssertTrue(heading(app, "Acme Sport Nutrition International: Produkte").exists, "The brand name is only in the bar")
        shot(app, "\(name)-2-produkte", dark: dark)
        reveal(row(app, "Isotonic Power Gel"), app, swipes: 8)
        row(app, "Isotonic Power Gel").tap()
        XCTAssertTrue(app.navigationBars["Isotonic Power Gel with Electrolytes"].waitForExistence(timeout: 5))
        XCTAssertTrue(heading(app, "Isotonic Power Gel with Electrolytes: Geschmack wählen").exists, "The product name is only in the bar")
        shot(app, "\(name)-3-geschmack", dark: dark)
        reveal(row(app, "Peach"), app, swipes: 12)
        row(app, "Peach").tap()
        _ = takeButtonInSight(app)
        shot(app, "\(name)-4-nach-auswahl", dark: dark)
    }

    /// An entry of a later category is not offered as a gel, and a long name is readable in full on the product.
    private func checkUnknownCategoryAndLongName(dark: Bool) {
        let long = "Isotonic Power Gel with Electrolytes and Extra Salt"
        let app = start(dark: dark, list: "Acme Sport|New Chews||chews-of-a-later-version|piece|1|||||;"
            + "Nord Fuel|\(long)|Strawberry and Banana|gel|piece|1|40||75||")
        openFromInventory(app)
        row(app, "Acme Sport").tap()
        row(app, "New Chews").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Andere Kategorie'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "New Chews").label.contains("Gel"), row(app, "New Chews").label)
        shot(app, "96-unbekannt-1-liste", dark: dark)
        row(app, "New Chews").tap()
        _ = takeButtonInSight(app)
        let hint = app.staticTexts["Unbekannt, bitte selbst wählen"]
        app.scroll(to: hint)
        XCTAssertTrue(hint.exists, "The suggestion does not say that the category is unknown")
        shot(app, "96-unbekannt-2-vorschlag", dark: dark)
        // Taken over, nothing is chosen for the person: saving waits for the category.
        app.buttons["Vorschlag übernehmen"].tap()
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kategorie'")).firstMatch
        app.scroll(to: picker)
        XCTAssertTrue((picker.label + (picker.value as? String ?? "")).contains("Bitte wählen"), picker.label)
        XCTAssertFalse(app.buttons["Sichern"].isEnabled, "Saved as a gel without anybody choosing it")
        shot(app, "96-unbekannt-3-uebernommen", dark: dark)
        picker.tap()
        app.buttons["Riegel"].firstMatch.tap()
        XCTAssertFalse((picker.label + (picker.value as? String ?? "")).contains("Bitte wählen"), picker.label)
        app.buttons["Abbrechen"].firstMatch.tap()
        if app.buttons["Verwerfen"].waitForExistence(timeout: 2) { app.buttons["Verwerfen"].firstMatch.tap() }

        openFromInventory(app)
        row(app, "Nord Fuel").tap()
        row(app, long).tap()
        row(app, "Strawberry and Banana").tap()
        takeButtonInSight(app).tap()
        let save = app.buttons["Sichern"]
        XCTAssertTrue(poll(5) { save.isEnabled })
        save.tap()
        let entry = app.staticTexts[long].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "Product was not saved")
        entry.tap()
        let name = app.staticTexts["detailName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), "The product shows its name only in the bar")
        XCTAssertTrue(name.label.contains(long) && name.label.contains("Strawberry and Banana"), name.label)
        shot(app, "97-langer-name", dark: dark)
    }

    /// A drink has no caffeine switch, but its amount stands in the form and on the product.
    private func checkCaffeineDrink(dark: Bool) {
        let app = start(dark: dark, list: "Acme Sport|Wake Drink|Cola|drink|piece|1|40||80||")
        openFromInventory(app)
        row(app, "Acme Sport").tap()
        row(app, "Wake Drink").tap()
        row(app, "Cola").tap()
        takeButtonInSight(app).tap()
        let field = app.textFields["Koffein je Portion (mg)"]
        app.scroll(to: field)
        XCTAssertEqual(field.value as? String, "80", "The amount of the drink is not in the form")
        XCTAssertFalse(app.switches["Mit Koffein"].exists)
        shot(app, "98-getraenk-1-formular", dark: dark)
        let save = app.buttons["Sichern"]
        XCTAssertTrue(poll(5) { save.isEnabled })
        save.tap()
        app.staticTexts["Wake Drink"].firstMatch.tap()
        let amount = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "80 mg je Stück")).firstMatch
        app.scroll(to: amount)
        XCTAssertTrue(amount.waitForExistence(timeout: 5), "The product of a drink does not show its caffeine")
        shot(app, "98-getraenk-2-produkt", dark: dark)
    }

    /// At the largest type the label and the amount of the caffeine field are both readable.
    private func checkCaffeineFieldLargestText(dark: Bool) {
        let app = start(dark: dark, list: "Acme Sport|Power Gel|Cola|gel|piece|1|40||75||", arguments: largeText)
        let browse = app.buttons["browseCatalog"]
        reveal(browse, app, swipes: 4)
        openFromInventory(app)
        row(app, "Acme Sport").tap()
        reveal(row(app, "Power Gel"), app, swipes: 6)
        row(app, "Power Gel").tap()
        reveal(row(app, "Cola"), app, swipes: 6)
        row(app, "Cola").tap()
        takeButtonInSight(app).tap()
        let field = app.textFields["Koffein je Portion (mg)"]
        app.scroll(to: field, swipes: 20)
        XCTAssertTrue(field.exists && field.isHittable)
        XCTAssertGreaterThan(field.frame.width, app.frame.width * 0.6, "The amount has no line of its own")
        shot(app, "99-koffein-groesste-schrift", dark: dark)
    }

    func testCaffeineDrinkLight() { checkCaffeineDrink(dark: false) }
    func testCaffeineDrinkDark() { checkCaffeineDrink(dark: true) }
    func testCaffeineFieldLargestTextLight() { checkCaffeineFieldLargestText(dark: false) }
    func testCaffeineFieldLargestTextDark() { checkCaffeineFieldLargestText(dark: true) }
    func testUnknownCategoryAndLongNameLight() { checkUnknownCategoryAndLongName(dark: false) }
    func testUnknownCategoryAndLongNameDark() { checkUnknownCategoryAndLongName(dark: true) }
    func testEmptyLight() { checkEmpty(dark: false) }
    func testEmptyDark() { checkEmpty(dark: true) }
    func testFromInventoryLight() { checkFromInventory(dark: false) }
    func testFromInventoryDark() { checkFromInventory(dark: true) }
    func testManyEntriesLight() { checkManyEntries(dark: false, largest: false) }
    func testManyEntriesDark() { checkManyEntries(dark: true, largest: false) }
    func testLargestTextLight() { checkManyEntries(dark: false, largest: true) }
    func testLargestTextDark() { checkManyEntries(dark: true, largest: true) }
    func testLoadingLight() { checkLoading(dark: false) }
    func testLoadingDark() { checkLoading(dark: true) }
    func testBrowseAndTakeOverLight() { checkBrowseAndTakeOver(dark: false) }
    func testBrowseAndTakeOverDark() { checkBrowseAndTakeOver(dark: true) }
    func testUnreachableLight() { checkUnreachable(dark: false) }
    func testUnreachableDark() { checkUnreachable(dark: true) }
}
