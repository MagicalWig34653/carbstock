import XCTest

/// Gemeinsamer Katalog über die echte Oberfläche, mit nachgestellter Datenbank statt CloudKit (`CarbStockCatalog`,
/// `CarbStockCatalogAccount`, `CarbStockCatalogSubmit`) und der Open-Food-Facts-Fixture: kein Netzwerkzugriff. Hell und dunkel.
/// 1. Treffer im Katalog (Eintrag eines Stück-Produkts): Herkunft und „von N bestätigt“ vor den Knöpfen, Werte je Stück,
///    Rückmeldung mit den übernommenen Werten, Angebot zum Beitragen nach dem Sichern.
/// 2. Katalog fällt aus: Vorschlag von Open Food Facts. Beitragen nach dem Anlegen: Bestätigung mit Werten, Abbrechen, Senden
///    läuft, Fehler, gesendet; danach zeigt das Produktdetail den eigenen Beitrag statt des Knopfs. Barcode geändert: Hinweis
///    mit altem Barcode, Bestätigung und Dank sagen, dass der alte Beitrag zurückgezogen wird. Vermerken fehlgeschlagen: Hinweis.
/// 3. Konto vorab geprüft: Prüfung läuft, ohne iCloud (Hinweis statt Knopf, „Erneut prüfen“), eingeschränkt,
///    vorübergehend nicht bereit, nicht prüfbar.
/// 4. Abruf-Zustände: lädt, nicht gefunden, beide nicht erreichbar, nur Open Food Facts nicht erreichbar.
final class CatalogUITests: XCTestCase {
    private let code = "2000000000015"
    /// Zurückgehaltene Antworten: Lade-, Sende- und Prüfzustand stehen, bis der Test sie freigibt, auch unter Last.
    private let hold = Hold()
    private enum Held: String { case lookup = "CarbStockCatalogHeld", submit = "CarbStockCatalogSubmitHeld", account = "CarbStockCatalogAccountHeld" }

    override func setUp() { continueAfterFailure = false }

    private func launch(dark: Bool, catalog: String, account: String = "available", submit: String = "ok",
                        status: Int = 200, held: [Held] = [.lookup], remember: String = "") throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(dark: dark)
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packages/CarbStockCore/Tests/CarbStockCoreTests/Fixtures/off-2000000000015.json")
        app.launchEnvironment["CarbStockLookupStatus"] = "\(status)"
        app.launchEnvironment["CarbStockLookupBody"] = status == 200 ? try String(contentsOf: fixture, encoding: .utf8) : ""
        app.launchEnvironment["CarbStockHold"] = hold.path
        for answer in held { app.launchEnvironment[answer.rawValue] = "1" }
        app.launchEnvironment["CarbStockCatalog"] = catalog
        app.launchEnvironment["CarbStockCatalogAccount"] = account
        app.launchEnvironment["CarbStockCatalogSubmit"] = submit
        app.launchEnvironment["CarbStockCatalogRemember"] = remember
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 15))
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String, dark: Bool) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "\(name)-\(dark ? "dunkel" : "hell")"
        a.lifetime = .keepAlways
        add(a)
        if let folder = ProcessInfo.processInfo.environment["CARBSTOCK_SHOTS"] {
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(a.name!).png"))
        }
    }

    private func reveal(_ element: XCUIElement, _ app: XCUIApplication) {
        app.scroll(to: element)
    }

    /// Im Produktdetail liegt die Tab-Leiste über dem Listenende: einmal weiter schieben, damit der Abschnitt frei steht.
    private func clearTabBar(_ app: XCUIApplication) {
        app.swipeUp()
        app.settled()
    }

    /// Im Formular (Sheet) nach oben, bis `element` frei steht. Langsame Züge mit Halten am Ende: Ein schneller Wisch ganz
    /// oben schließt das Sheet samt Eingaben (so endeten frühere Läufe unter Last auf „Bestand“); ein gehaltener Zug federt zurück.
    private func sheetUp(_ app: XCUIApplication, until element: XCUIElement) {
        for _ in 0..<8 {
            if element.exists && element.isHittable && element.frame.minY > 160 { break }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.45))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.6)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        app.settled()
    }

    // Swipes only until the row is in view: in the product detail a pull at the top closes it (zoom transition).
    private func scrollBack(to element: XCUIElement, _ app: XCUIApplication) {
        var swipes = 0
        while !(element.exists && element.isHittable && element.frame.minY > 130) && swipes < 6 { app.swipeDown(); swipes += 1 }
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

    private func loading(_ app: XCUIApplication) -> XCUIElement { text(app, containing: "Frage Katalog und Open Food Facts") }

    /// Formular mit Barcode öffnen und nachschlagen; wartet auf den Ladezustand.
    private func startLookup(_ app: XCUIApplication) throws {
        app.buttons["Produkt anlegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        try type(code, into: app.textFields["productBarcode"], app: app)
        let lookup = app.buttons["Im Katalog und bei Open Food Facts nachschlagen"]
        XCTAssertTrue(lookup.isEnabled)
        XCTAssertTrue(tap(lookup, until: loading(app), timeout: 7), "Ladezustand fehlt")
    }

    private func lookUp(_ app: XCUIApplication, expect name: String) throws {
        try startLookup(app)
        hold.release()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 30), "Vorschlag „\(name)“ fehlt")
    }

    /// Vorschlag übernehmen; die Rückmeldung nennt die Werte. Bild oben im Formular, dann Felder prüfen und sichern.
    private func apply(_ app: XCUIApplication, name: String, carbs: String, dark: Bool, shotName: String?,
                       chooseCategory: Bool = false) {
        let apply = app.buttons["Vorschlag übernehmen"]
        reveal(apply, app)
        app.settled() // Liste ausrollen lassen, sonst hält der Tipp nur das Scrollen an.
        let feedback = text(app, containing: "Vorschlag übernommen: „\(name)“")
        for _ in 0..<3 where apply.exists && apply.isHittable {
            apply.tap()
            _ = apply.waitForNonExistence(timeout: 1)
        }
        // The feedback sits above the fold once the suggestion has collapsed.
        sheetUp(app, until: feedback)
        XCTAssertTrue(feedback.waitForExistence(timeout: 5), "Übernehmen wirkt nicht")
        XCTAssertTrue(feedback.label.contains("\(carbs) g Kohlenhydrate"), "Rückmeldung ohne Kohlenhydrate: \(feedback.label)")
        let form = app.navigationBars["Produkt anlegen"]
        if let shotName {
            sheetUp(app, until: app.textFields["productBarcode"])
            shot(app, shotName, dark: dark)
        }
        let nameField = app.textFields["Name"]
        sheetUp(app, until: nameField)
        XCTAssertTrue(form.exists, "Formular hat sich geschlossen")
        XCTAssertEqual(nameField.value as? String, name)
        let carbsField = field("z. B. 25", app)
        reveal(carbsField, app)
        XCTAssertEqual(carbsField.value as? String, carbs)
        // The stubbed entry names no category: saving waits until the person has chosen one.
        if chooseCategory {
            let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kategorie'")).firstMatch
            sheetUp(app, until: picker)
            XCTAssertTrue((picker.label + (picker.value as? String ?? "")).contains("Bitte wählen"), picker.label)
            picker.tap()
            app.buttons["Gel"].firstMatch.tap()
        }
    }

    private func offer(_ app: XCUIApplication) -> XCUIElement { text(app, containing: "Magst du die Produktdaten") }

    private func footer(_ app: XCUIApplication) -> XCUIElement { text(app, containing: "Freiwillig und nur auf Knopfdruck") }

    // MARK: 1. Treffer im Katalog (Stück-Produkt)

    private func checkCatalogHit(dark: Bool) throws {
        let app = try launch(dark: dark, catalog: "Energiegel Zitrone|Nabenwerk|piece|1|40|3|Zitrone")
        try lookUp(app, expect: "Energiegel Zitrone")
        XCTAssertFalse(app.staticTexts["NVLT Unit Gel"].exists, "Trotz Katalogtreffer Open Food Facts gefragt")
        XCTAssertTrue(text(app, containing: "Vorschlag aus dem gemeinsamen Katalog").exists, "Herkunft fehlt in der Überschrift")
        XCTAssertTrue(app.staticTexts["40 g je Stück"].exists, "Kohlenhydrate nicht je Stück")
        XCTAssertFalse(text(app, containing: "(1 g)").exists, "Stück als Gramm-Portion angezeigt")
        let confirmed = text(app, containing: "Von 3 Personen bestätigt")
        reveal(confirmed, app)
        XCTAssertTrue(confirmed.isHittable, "„von N bestätigt“ fehlt")
        shot(app, "50-katalog-1-vorschlag-stueck", dark: dark)
        // With the flavour row the button can start below the fold of the lazy list.
        reveal(app.buttons["Vorschlag übernehmen"], app)
        XCTAssertTrue(app.buttons["Vorschlag übernehmen"].isHittable, "„Vorschlag übernehmen“ fehlt")
        apply(app, name: "Energiegel Zitrone", carbs: "40", dark: dark, shotName: "50-katalog-2-uebernommen",
              chooseCategory: true)

        // Nach dem Sichern: Angebot zum Beitragen, freiwillig.
        app.buttons["Sichern"].tap()
        XCTAssertTrue(offer(app).waitForExistence(timeout: 10), "Angebot nach dem Anlegen fehlt")
        XCTAssertTrue(text(app, containing: "„Energiegel Zitrone“ ist gesichert").exists)
        XCTAssertTrue(app.buttons["contributeToCatalog"].waitForExistence(timeout: 10))
        shot(app, "53-angebot-nach-anlegen", dark: dark)
        // The flavour is part of what a contribution sends; cancelling sends nothing.
        app.buttons["contributeToCatalog"].tap()
        XCTAssertTrue(app.alerts.buttons["Beitragen"].waitForExistence(timeout: 5), "Confirmation is missing")
        XCTAssertTrue(app.alerts.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Geschmack „Zitrone“"))
            .firstMatch.exists, "Flavour is missing in the confirmation")
        shot(app, "54-beitrag-mit-geschmack", dark: dark)
        app.alerts.buttons["Abbrechen"].tap()
        app.buttons["Fertig"].tap()
        XCTAssertTrue(app.staticTexts["Energiegel Zitrone"].waitForExistence(timeout: 5), "Produkt fehlt im Bestand")
    }

    func testCatalogHitLight() throws { try checkCatalogHit(dark: false) }
    func testCatalogHitDark() throws { try checkCatalogHit(dark: true) }

    // MARK: 2. Ausfall, dann beitragen

    private func checkFallbackAndContribute(dark: Bool) throws {
        let app = try launch(dark: dark, catalog: "down", submit: "fail,ok", held: [.lookup, .submit])
        try lookUp(app, expect: "NVLT Unit Gel")
        XCTAssertFalse(text(app, containing: "nicht erreichbar").exists, "Ausfall gemeldet, obwohl Open Food Facts antwortet")
        XCTAssertTrue(text(app, containing: "Vorschlag von Open Food Facts").exists, "Herkunft fehlt in der Überschrift")
        XCTAssertFalse(text(app, containing: "Vorschlag aus dem gemeinsamen Katalog").exists)
        reveal(app.buttons["Vorschlag übernehmen"], app)
        shot(app, "51-ausfall-1-open-food-facts", dark: dark)
        apply(app, name: "NVLT Unit Gel", carbs: "45", dark: dark, shotName: "51-ausfall-2-uebernommen")
        app.buttons["Sichern"].tap()
        XCTAssertTrue(offer(app).waitForExistence(timeout: 10), "Angebot nach dem Anlegen fehlt")

        let contribute = app.buttons["contributeToCatalog"]
        let confirm = app.alerts.buttons["Beitragen"]
        let sending = text(app, containing: "Wird gesendet")
        let thanks = text(app, containing: "Dein Beitrag wird geprüft")
        let failed = text(app, containing: "nicht geklappt")

        // Bestätigung nennt die Werte; Abbrechen sendet nichts.
        contribute.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Bestätigung fehlt")
        for part in ["Barcode \(code)", "„NVLT Unit Gel“", "45 g Kohlenhydrate je Stück", "Kategorie „Gel“", "Ohne Koffein", "Nummer statt deines Namens",
                     "Nie Bestände, Preise oder Training", "erst nach Prüfung"] {
            XCTAssertTrue(text(app, containing: part).exists, "Bestätigung ohne „\(part)“")
        }
        XCTAssertFalse(text(app, containing: "umkehrbar").exists)
        shot(app, "52-beitragen-1-bestaetigung", dark: dark)
        app.alerts.buttons["Abbrechen"].tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        XCTAssertFalse(sending.exists || thanks.exists || failed.exists, "Nach Abbrechen erscheint eine Meldung")

        // Erster Versuch: Senden läuft, dann Fehler.
        contribute.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(sending.waitForExistence(timeout: 9), "„Wird gesendet …“ fehlt")
        XCTAssertFalse(contribute.exists, "Knopf während des Sendens")
        shot(app, "52-beitragen-2-senden", dark: dark)
        hold.release()
        XCTAssertTrue(failed.waitForExistence(timeout: 25), "Fehlermeldung fehlt")
        XCTAssertTrue(contribute.exists, "Nach dem Fehler kein neuer Versuch möglich")
        shot(app, "52-beitragen-3-fehler", dark: dark)

        // Zweiter Versuch: gesendet.
        contribute.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        hold.release()
        XCTAssertTrue(thanks.waitForExistence(timeout: 30), "Dank nach dem Senden fehlt")
        XCTAssertFalse(failed.exists, "Fehlermeldung bleibt nach dem Erfolg")
        XCTAssertFalse(contribute.exists)
        XCTAssertFalse(offer(app).exists, "Frage „Magst du …“ steht noch über dem Dank")
        XCTAssertFalse(footer(app).exists, "Fußzeile „Freiwillig …“ ohne Knopf")
        shot(app, "52-beitragen-4-gesendet", dark: dark)
        app.buttons["Fertig"].tap()

        // Später im Produktdetail (neu geöffnet): Der eigene Beitrag steht da, kein erneutes Angebot.
        XCTAssertTrue(app.staticTexts["NVLT Unit Gel"].waitForExistence(timeout: 5), "Produkt fehlt im Bestand")
        app.staticTexts["NVLT Unit Gel"].tap()
        XCTAssertTrue(app.navigationBars["NVLT Unit Gel"].waitForExistence(timeout: 5))
        let contributed = text(app, containing: "Du hast dieses Produkt am")
        reveal(contributed, app)
        XCTAssertTrue(contributed.waitForExistence(timeout: 5), "Detail zeigt den eigenen Beitrag nicht")
        XCTAssertTrue(contributed.label.contains("geprüft"), contributed.label)
        XCTAssertFalse(contribute.exists, "Beitragen nach dem Beitrag erneut angeboten")
        XCTAssertFalse(footer(app).exists, "Fußzeile „Freiwillig …“ ohne Knopf")
        clearTabBar(app)
        shot(app, "52-beitragen-5-detail-spaeter", dark: dark)

        // Danach den Barcode ändern (der einzige beigetragene Wert, der im Detail änderbar ist): Das Detail nennt den alten
        // Barcode und sagt, dass ein neuer Beitrag den alten ersetzt.
        app.buttons["Bearbeiten"].tap()
        let barcodeField = app.textFields["productBarcode"]
        XCTAssertTrue(barcodeField.waitForExistence(timeout: 5), "Bearbeiten öffnet nicht")
        barcodeField.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        barcodeField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: code.count) + "4006381333931")
        app.navigationBars["Produkt bearbeiten"].buttons["Sichern"].tap()
        let changed = text(app, containing: "Seitdem hast du den Barcode geändert")
        reveal(changed, app)
        XCTAssertTrue(changed.waitForExistence(timeout: 10), "Hinweis auf den geänderten Barcode fehlt")
        XCTAssertTrue(changed.label.hasPrefix("Am ") && changed.label.contains("mit dem Barcode \(code) beigetragen"), changed.label)
        XCTAssertTrue(changed.label.contains("Ein neuer Beitrag ersetzt den alten"), changed.label)
        XCTAssertTrue(contribute.waitForExistence(timeout: 10), "Knopf für die geänderten Werte fehlt")
        XCTAssertEqual(contribute.label, "Geänderte Werte beitragen")
        XCTAssertFalse(contributed.exists, "Alter Beitrag steht weiter als aktuell da")
        XCTAssertTrue(footer(app).exists, "Fußzeile beim Knopf fehlt")
        // Geänderten Barcode, Hinweis, Knopf und Fußzeile zusammen ins Bild: von oben in kleinen Schritten ohne Schwung
        // hochschieben, bis die Fußzeile über der Tab-Leiste steht.
        let newRow = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Barcode' AND label CONTAINS '4006381333931'")).firstMatch
        scrollBack(to: newRow, app)
        let bar = app.navigationBars.firstMatch
        let tabs = app.tabBars.firstMatch
        for _ in 0..<8 where footer(app).frame.maxY >= tabs.frame.minY {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.63)) // Lücke zwischen den Abschnitten, kein Schalter
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.59)),
                       withVelocity: .slow, thenHoldForDuration: 0.3) // Halten: kein Nachlaufen der Liste
            app.settled()
        }
        XCTAssertTrue(tabs.exists, "Tab-Leiste nicht gefunden")
        XCTAssertLessThan(footer(app).frame.maxY, tabs.frame.minY, "Fußzeile unter der Tab-Leiste")
        XCTAssertGreaterThanOrEqual(newRow.frame.minY, bar.frame.maxY, "Neuer Barcode unter der Leiste")
        shot(app, "52-beitragen-6-geaendert", dark: dark)

        // Beitragen ersetzt den alten: Die Bestätigung sagt es vorher, der Dank danach (Abnahme R4 B1).
        contribute.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Bestätigung fehlt")
        XCTAssertTrue(text(app, containing: "Barcode 4006381333931").exists, "Bestätigung ohne neuen Barcode")
        XCTAssertTrue(text(app, containing: "Dein alter Beitrag mit dem Barcode \(code) wird dabei zurückgezogen").exists,
                      "Bestätigung sagt nicht, dass der alte Beitrag zurückgezogen wird")
        shot(app, "52-beitragen-7-bestaetigung-ersetzt", dark: dark)
        confirm.tap()
        hold.release()
        let replaced = text(app, containing: "Deinen alten Beitrag mit dem Barcode \(code) hat CarbStock zurückgezogen")
        XCTAssertTrue(replaced.waitForExistence(timeout: 30), "Dank nennt den zurückgezogenen Beitrag nicht")
        XCTAssertTrue(replaced.label.hasPrefix("Danke."), replaced.label)
        XCTAssertFalse(contribute.exists, "Knopf nach dem Senden")
        XCTAssertFalse(footer(app).exists, "Fußzeile „Freiwillig …“ ohne Knopf")
        XCTAssertLessThan(replaced.frame.maxY, tabs.frame.minY, "Dank unter der Tab-Leiste")
        XCTAssertGreaterThanOrEqual(newRow.frame.minY, bar.frame.maxY, "Neuer Barcode unter der Leiste")
        shot(app, "52-beitragen-8-ersetzt", dark: dark)
    }

    func testFallbackAndContributeLight() throws { try checkFallbackAndContribute(dark: false) }
    func testFallbackAndContributeDark() throws { try checkFallbackAndContribute(dark: true) }

    // MARK: 2b. Gesendet, aber am Produkt nicht vermerkt (Abnahme R4 B2)

    private func checkNotRemembered(dark: Bool) throws {
        let app = try launch(dark: dark, catalog: "Energiegel Zitrone|Nabenwerk|piece|1|40|3", remember: "fail")
        try lookUp(app, expect: "Energiegel Zitrone")
        apply(app, name: "Energiegel Zitrone", carbs: "40", dark: dark, shotName: nil, chooseCategory: true)
        app.buttons["Sichern"].tap()
        XCTAssertTrue(offer(app).waitForExistence(timeout: 10), "Angebot nach dem Anlegen fehlt")
        app.buttons["contributeToCatalog"].tap()
        let confirm = app.alerts.buttons["Beitragen"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Bestätigung fehlt")
        confirm.tap()
        let thanks = text(app, containing: "Dein Beitrag wird geprüft")
        XCTAssertTrue(thanks.waitForExistence(timeout: 30), "Dank nach dem Senden fehlt")
        let warning = text(app, containing: "Gesendet, aber am Produkt nicht vermerkt")
        XCTAssertTrue(warning.waitForExistence(timeout: 5), "Hinweis fehlt, obwohl das Vermerken fehlschlug")
        reveal(warning, app)
        XCTAssertTrue(warning.label.contains("später noch einmal an"), warning.label)
        XCTAssertTrue(warning.isHittable, "Hinweis nicht sichtbar")
        XCTAssertFalse(footer(app).exists, "Fußzeile „Freiwillig …“ ohne Knopf")
        shot(app, "52-beitragen-9-nicht-vermerkt", dark: dark)

        // Was der Hinweis verspricht: Das Detail bietet das Beitragen später noch einmal an.
        app.buttons["Fertig"].tap()
        XCTAssertTrue(app.staticTexts["Energiegel Zitrone"].waitForExistence(timeout: 5), "Produkt fehlt im Bestand")
        app.staticTexts["Energiegel Zitrone"].tap()
        XCTAssertTrue(app.navigationBars["Energiegel Zitrone"].waitForExistence(timeout: 5))
        let contribute = app.buttons["contributeToCatalog"]
        reveal(contribute, app)
        XCTAssertTrue(contribute.waitForExistence(timeout: 10), "Detail bietet das Beitragen nicht erneut an")
        XCTAssertEqual(contribute.label, "Zum Katalog beitragen")
        XCTAssertFalse(text(app, containing: "Du hast dieses Produkt am").exists)
    }

    func testNotRememberedLight() throws { try checkNotRemembered(dark: false) }
    func testNotRememberedDark() throws { try checkNotRemembered(dark: true) }

    // MARK: 3. Konto vorab geprüft

    /// Produkt mit Barcode anlegen (Vorschlag von Open Food Facts) und das Detail öffnen. Die erste Kontoprüfung gehört zum
    /// Sichern: Ist Beitragen nicht möglich, kommt kein Angebot, sondern der Bestand.
    private func productDetail(_ app: XCUIApplication, dark: Bool) throws {
        try startLookupWithoutLoadingCheck(app)
        XCTAssertTrue(app.staticTexts["NVLT Unit Gel"].waitForExistence(timeout: 30), "Vorschlag fehlt")
        apply(app, name: "NVLT Unit Gel", carbs: "45", dark: dark, shotName: nil)
        app.buttons["Sichern"].tap()
        // Die Kontoprüfung beim Sichern kann dauern (Test mit Wartezeit): erst weiter, wenn das Formular zu ist.
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForNonExistence(timeout: 30), "Formular bleibt offen")
        XCTAssertTrue(app.staticTexts["NVLT Unit Gel"].waitForExistence(timeout: 10), "Produkt fehlt im Bestand")
        XCTAssertFalse(offer(app).exists, "Angebot trotz fehlendem iCloud")
        app.staticTexts["NVLT Unit Gel"].tap()
        XCTAssertTrue(app.navigationBars["NVLT Unit Gel"].waitForExistence(timeout: 5))
    }

    private func checkNoAccount(dark: Bool) throws {
        let app = try launch(dark: dark, catalog: "", account: "noaccount,noaccount,available", held: [])
        try productDetail(app, dark: dark)
        let hint = text(app, containing: "braucht CarbStock iCloud")
        reveal(hint, app)
        XCTAssertTrue(hint.waitForExistence(timeout: 5), "Hinweis ohne iCloud fehlt vor dem Tippen")
        XCTAssertTrue(hint.label.contains("Einstellungen") && hint.label.contains("CarbStock einschalten"), hint.label)
        XCTAssertFalse(app.buttons["contributeToCatalog"].exists, "Knopf trotz fehlendem iCloud")
        let again = app.buttons["Erneut prüfen"]
        reveal(again, app)
        clearTabBar(app)
        shot(app, "54-1-ohne-icloud", dark: dark)
        // Nach der Anmeldung: erneut prüfen, der Knopf erscheint.
        XCTAssertTrue(tap(again, until: app.buttons["contributeToCatalog"], timeout: 5), "Knopf nach erneuter Prüfung fehlt")
        XCTAssertFalse(hint.exists)
        clearTabBar(app)
        shot(app, "54-2-nach-anmeldung", dark: dark)
    }

    func testNoAccountLight() throws { try checkNoAccount(dark: false) }
    func testNoAccountDark() throws { try checkNoAccount(dark: true) }

    private func checkRestricted(dark: Bool) throws {
        let app = try launch(dark: dark, catalog: "", account: "restricted", held: [])
        try productDetail(app, dark: dark)
        let hint = text(app, containing: "iCloud eingeschränkt")
        reveal(hint, app)
        XCTAssertTrue(hint.waitForExistence(timeout: 5), "Hinweis bei eingeschränktem Konto fehlt")
        XCTAssertTrue(hint.label.contains("Bildschirmzeit") && hint.label.contains("abrufen geht trotzdem"), hint.label)
        XCTAssertFalse(text(app, containing: "angemeldet sein").exists, "Eingeschränktes Konto als „nicht angemeldet“ behandelt")
        XCTAssertFalse(app.buttons["contributeToCatalog"].exists)
        clearTabBar(app)
        shot(app, "54-3-eingeschraenkt", dark: dark)
    }

    func testRestrictedLight() throws { try checkRestricted(dark: false) }
    func testRestrictedDark() throws { try checkRestricted(dark: true) }

    /// Kontoprüfung beim Öffnen (hier zurückgehalten), iCloud vorübergehend nicht bereit, danach „Erneut prüfen“: nicht prüfbar.
    private func checkAccountStates(dark: Bool) throws {
        let app = try launch(dark: dark, catalog: "", account: "temporarilyunavailable,temporarilyunavailable,unknown",
                             held: [.account])
        hold.release() // The check while saving.
        try productDetail(app, dark: dark)
        let checking = text(app, containing: "Prüfe iCloud")
        reveal(checking, app)
        XCTAssertTrue(checking.waitForExistence(timeout: 5), "„Prüfe iCloud …“ fehlt beim Öffnen")
        XCTAssertFalse(app.buttons["contributeToCatalog"].exists, "Knopf während der Prüfung")
        clearTabBar(app)
        shot(app, "54-0-pruefe-icloud", dark: dark)
        hold.release()

        let notReady = text(app, containing: "iCloud ist gerade nicht bereit")
        XCTAssertTrue(notReady.waitForExistence(timeout: 30), "Hinweis „nicht bereit“ fehlt")
        XCTAssertTrue(notReady.label.contains("Passwort"), notReady.label)
        XCTAssertFalse(app.buttons["contributeToCatalog"].exists)
        let again = app.buttons["Erneut prüfen"]
        reveal(again, app)
        clearTabBar(app)
        shot(app, "54-4-icloud-nicht-bereit", dark: dark)

        XCTAssertTrue(tap(again, until: checking, timeout: 5), "Erneut prüfen zeigt keine Prüfung")
        hold.release()
        let unknown = text(app, containing: "lässt sich gerade nicht prüfen")
        XCTAssertTrue(unknown.waitForExistence(timeout: 30), "Hinweis „nicht prüfbar“ fehlt")
        XCTAssertTrue(app.buttons["Erneut prüfen"].exists, "Nach „nicht prüfbar“ kein neuer Versuch")
        XCTAssertFalse(app.buttons["contributeToCatalog"].exists)
        clearTabBar(app)
        shot(app, "54-5-nicht-pruefbar", dark: dark)
    }

    func testAccountStatesLight() throws { try checkAccountStates(dark: false) }
    func testAccountStatesDark() throws { try checkAccountStates(dark: true) }

    // MARK: 4. Abruf-Zustände

    private func checkLookupStates(dark: Bool) throws {
        // Katalog ohne Eintrag, Open Food Facts kennt den Code nicht.
        var app = try launch(dark: dark, catalog: "", status: 404)
        try startLookup(app)
        shot(app, "55-1-laedt", dark: dark)
        hold.release()
        let notFound = text(app, containing: "Nicht gefunden")
        XCTAssertTrue(notFound.waitForExistence(timeout: 30), "„Nicht gefunden“ fehlt")
        shot(app, "55-2-nicht-gefunden", dark: dark)
        app.terminate()

        // Katalog und Open Food Facts weg.
        app = try launch(dark: dark, catalog: "down", status: 503, held: [])
        try startLookupWithoutLoadingCheck(app)
        let both = text(app, containing: "Katalog und Open Food Facts sind gerade nicht erreichbar")
        XCTAssertTrue(both.waitForExistence(timeout: 20), "Meldung „beide nicht erreichbar“ fehlt")
        shot(app, "55-3-beide-nicht-erreichbar", dark: dark)
        app.terminate()

        // Katalog antwortet ohne Eintrag, nur Open Food Facts weg.
        app = try launch(dark: dark, catalog: "", status: 503, held: [])
        try startLookupWithoutLoadingCheck(app)
        let onlyOFF = text(app, containing: "Nicht im Katalog, und Open Food Facts ist gerade nicht erreichbar")
        XCTAssertTrue(onlyOFF.waitForExistence(timeout: 20), "Meldung „nur Open Food Facts nicht erreichbar“ fehlt")
        XCTAssertFalse(text(app, containing: "Katalog und Open Food Facts sind").exists)
        shot(app, "55-4-nur-open-food-facts-nicht-erreichbar", dark: dark)
    }

    /// Ohne Wartezeit ist der Ladezustand zu kurz für eine Prüfung; hier zählt nur die Meldung danach.
    private func startLookupWithoutLoadingCheck(_ app: XCUIApplication) throws {
        app.buttons["Produkt anlegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        try type(code, into: app.textFields["productBarcode"], app: app)
        app.buttons["Im Katalog und bei Open Food Facts nachschlagen"].tap()
    }

    func testLookupStatesLight() throws { try checkLookupStates(dark: false) }
    func testLookupStatesDark() throws { try checkLookupStates(dark: true) }
}
