import XCTest

/// Gemeinsamer Katalog über die echte Oberfläche, mit nachgestellter Datenbank statt CloudKit (`CarbStockCatalog`,
/// `CarbStockCatalogSubmit`) und der Open-Food-Facts-Fixture: kein Netzwerkzugriff. Hell und dunkel.
/// 1. Treffer im Katalog: Vorschlag aus dem Katalog, Open Food Facts wird nicht gefragt.
/// 2. Katalog fällt aus: Vorschlag von Open Food Facts. Danach „Zum Katalog beitragen“ erst nach Bestätigung,
///    mit Abbrechen, ohne iCloud-Konto, Fehlschlag und Erfolg.
final class CatalogUITests: XCTestCase {
    private let code = "3830081921591"

    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.appearance = .dark }

    private func launch(dark: Bool, catalog: String, submit: String = "ok") throws -> XCUIApplication {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        // Lange Wartezeiten: Unter Last dauert ein Accessibility-Snapshot über 10 s, der Ladezustand muss so lange stehen.
        app.launchArguments = ["-CarbStockInMemory"]
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packages/CarbStockCore/Tests/CarbStockCoreTests/Fixtures/off-3830081921591.json")
        app.launchEnvironment["CarbStockLookupStatus"] = "200"
        app.launchEnvironment["CarbStockLookupBody"] = try String(contentsOf: fixture, encoding: .utf8)
        app.launchEnvironment["CarbStockLookupDelayMs"] = "8000"
        app.launchEnvironment["CarbStockCatalogDelayMs"] = "8000"
        app.launchEnvironment["CarbStockCatalog"] = catalog
        app.launchEnvironment["CarbStockCatalogSubmit"] = submit
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 15))
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String, dark: Bool) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "\(name)-\(dark ? "dunkel" : "hell")"
        a.lifetime = .keepAlways
        add(a)
    }

    private func reveal(_ element: XCUIElement, _ app: XCUIApplication) {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < 8 { app.swipeUp(); swipes += 1 }
    }

    private func type(_ text: String, into field: XCUIElement, app: XCUIApplication) throws {
        reveal(field, app)
        field.tap()
        field.typeText(text)
        try XCTSkipUnless(app.keyboards.element.waitForExistence(timeout: 5), "Hardware-Tastatur verbunden, keine Bildschirmtastatur")
        let done = app.buttons["keyboardDone"]
        if done.waitForExistence(timeout: 3) { done.tap() }
    }

    private func text(_ app: XCUIApplication, containing part: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func field(_ placeholder: String, _ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == %@", placeholder)).firstMatch
    }

    /// Tippt, bis `effect` erscheint (höchstens dreimal): Unter Last landet ein Tipp sonst mitten in einer Bewegung der Liste.
    private func tap(_ button: XCUIElement, until effect: XCUIElement, timeout: TimeInterval) -> Bool {
        for _ in 0..<3 {
            // Ist der Knopf schon weg, hat der letzte Tipp gewirkt: nur weiter warten.
            if button.exists { button.tap() }
            if effect.waitForExistence(timeout: timeout) { return true }
        }
        return false
    }

    /// Formular mit Barcode, dann nachschlagen und auf den Vorschlag warten.
    private func lookUp(_ app: XCUIApplication, expect name: String) throws {
        app.buttons["Produkt anlegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        try type(code, into: app.textFields["productBarcode"], app: app)
        let lookup = app.buttons["Im Katalog und bei Open Food Facts nachschlagen"]
        XCTAssertTrue(lookup.isEnabled)
        XCTAssertTrue(tap(lookup, until: text(app, containing: "Frage Katalog und Open Food Facts"), timeout: 7), "Ladezustand fehlt")
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 30), "Vorschlag „\(name)“ fehlt")
    }

    /// Vorschlag übernehmen, Werte prüfen und sichern.
    private func applyAndSave(_ app: XCUIApplication, name: String, carbs: String, dark: Bool, shotName: String) {
        let apply = app.buttons["Vorschlag übernehmen"]
        reveal(apply, app)
        Thread.sleep(forTimeInterval: 1) // Liste ausrollen lassen, sonst hält der Tipp nur das Scrollen an.
        XCTAssertTrue(tap(apply, until: text(app, containing: "Vorschlag übernommen"), timeout: 5), "Übernehmen wirkt nicht")
        let nameField = field("Name (Pflicht)", app)
        reveal(nameField, app)
        XCTAssertEqual(nameField.value as? String, name)
        let carbsField = field("z. B. 25", app)
        reveal(carbsField, app)
        XCTAssertEqual(carbsField.value as? String, carbs)
        shot(app, shotName, dark: dark)
        app.buttons["Sichern"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5), "Produkt fehlt im Bestand")
    }

    // MARK: Treffer im Katalog

    private func checkCatalogHit(dark: Bool) throws {
        let app = try launch(dark: dark, catalog: "Energiegel Zitrone|Nduranz|60|40|3")
        try lookUp(app, expect: "Energiegel Zitrone")
        XCTAssertFalse(app.staticTexts["NRGY Unit Gel"].exists, "Trotz Katalogtreffer Open Food Facts gefragt")
        let footer = text(app, containing: "Aus dem gemeinsamen Katalog")
        reveal(footer, app)
        XCTAssertTrue(footer.exists, "Herkunft „Katalog“ fehlt am Vorschlag")
        XCTAssertFalse(text(app, containing: "openfoodfacts.org, ODbL").exists)
        shot(app, "50-katalog-1-vorschlag", dark: dark)
        applyAndSave(app, name: "Energiegel Zitrone", carbs: "40", dark: dark, shotName: "50-katalog-2-uebernommen")
    }

    func testCatalogHitLight() throws { try checkCatalogHit(dark: false) }
    func testCatalogHitDark() throws { try checkCatalogHit(dark: true) }

    // MARK: Ausfall, dann beitragen

    private func checkFallbackAndContribute(dark: Bool) throws {
        let app = try launch(dark: dark, catalog: "down", submit: "noaccount,fail,ok")
        try lookUp(app, expect: "NRGY Unit Gel")
        XCTAssertFalse(text(app, containing: "nicht erreichbar").exists, "Ausfall gemeldet, obwohl Open Food Facts antwortet")
        let footer = text(app, containing: "openfoodfacts.org, ODbL")
        reveal(footer, app)
        XCTAssertTrue(footer.exists, "Herkunft „Open Food Facts“ fehlt am Vorschlag")
        XCTAssertFalse(text(app, containing: "Aus dem gemeinsamen Katalog").exists)
        shot(app, "51-ausfall-1-open-food-facts", dark: dark)
        app.swipeUp()
        shot(app, "51-ausfall-1b-herkunft", dark: dark)
        app.swipeDown() // zurück, sonst ist die Zeile „Vorschlag übernommen“ oben aus der Liste geladen
        applyAndSave(app, name: "NRGY Unit Gel", carbs: "45", dark: dark, shotName: "51-ausfall-2-uebernommen")

        // Produktdetail: Abschnitt „Gemeinsamer Katalog“.
        app.staticTexts["NRGY Unit Gel"].tap()
        XCTAssertTrue(app.navigationBars["NRGY Unit Gel"].waitForExistence(timeout: 5))
        let contribute = app.buttons["contributeToCatalog"]
        reveal(contribute, app)
        XCTAssertTrue(contribute.isEnabled, "„Zum Katalog beitragen“ gesperrt")
        shot(app, "52-beitragen-0-detail", dark: dark)

        let confirm = app.alerts.buttons["Beitragen"]
        let thanks = text(app, containing: "Dein Beitrag wird geprüft")
        let noAccount = text(app, containing: "bei iCloud angemeldet")
        let failed = text(app, containing: "nicht geklappt")

        // Ohne Bestätigung geht nichts hinaus: Abbrechen.
        contribute.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Bestätigung fehlt")
        XCTAssertTrue(text(app, containing: "erst nach Prüfung für andere sichtbar").exists, "Hinweis auf Prüfung fehlt")
        XCTAssertTrue(text(app, containing: "Nie Bestände, Preise oder Training").exists)
        shot(app, "52-beitragen-1-bestaetigung", dark: dark)
        app.alerts.buttons["Abbrechen"].tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        XCTAssertFalse(thanks.exists || noAccount.exists || failed.exists, "Nach Abbrechen erscheint eine Meldung")

        // Erster Versuch: kein iCloud-Konto.
        contribute.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(noAccount.waitForExistence(timeout: 5), "Hinweis ohne iCloud-Konto fehlt")
        reveal(noAccount, app)
        shot(app, "52-beitragen-2-ohne-icloud", dark: dark)

        // Zweiter Versuch: Senden schlägt fehl, die alte Meldung ist weg.
        contribute.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(failed.waitForExistence(timeout: 5), "Fehlermeldung fehlt")
        XCTAssertFalse(noAccount.exists, "Alte Meldung bleibt stehen")
        shot(app, "52-beitragen-3-fehler", dark: dark)

        // Dritter Versuch: gesendet.
        contribute.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(thanks.waitForExistence(timeout: 5), "Dank nach dem Senden fehlt")
        XCTAssertFalse(failed.exists, "Fehlermeldung bleibt nach dem Erfolg")
        shot(app, "52-beitragen-4-gesendet", dark: dark)
    }

    func testFallbackAndContributeLight() throws { try checkFallbackAndContribute(dark: false) }
    func testFallbackAndContributeDark() throws { try checkFallbackAndContribute(dark: true) }
}
