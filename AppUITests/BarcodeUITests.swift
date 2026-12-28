import XCTest

/// Barcode E2E über die echte Oberfläche, mit Handeingabe (der Simulator hat keine Kamera): unbekannter Code → Formular,
/// Nachschlagen auf Knopfdruck, Übernehmen erst nach Bestätigung, bekannter Code → Produkt, doppelter Code → Hinweis.
/// Die Antwort von Open Food Facts kommt aus der Fixture, es gibt keinen Netzwerkzugriff. Hell und dunkel.
/// Geprüft wird auch das Verschwinden: Meldungen, Ladezustand, Vorschlag und Hinweis gehen wieder weg.
final class BarcodeUITests: XCTestCase {
    private let code = "3830081921591"
    /// Open Food Facts antwortet erst, wenn der Test es freigibt: Der Ladezustand steht so lange wie nötig, auch unter Last.
    private let hold = Hold()

    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.appearance = .dark }

    private func launch(dark: Bool, status: Int) throws -> XCUIApplication {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory", XCUIApplication.fastTransitions]
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packages/CarbStockCore/Tests/CarbStockCoreTests/Fixtures/off-3830081921591.json")
        app.launchEnvironment["CarbStockLookupStatus"] = "\(status)"
        app.launchEnvironment["CarbStockLookupBody"] = status == 200 ? try String(contentsOf: fixture, encoding: .utf8) : #"{"status":0}"#
        app.launchEnvironment["CarbStockLookupHeld"] = "1"
        app.launchEnvironment["CarbStockHold"] = hold.path
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 25))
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

    private func scrollToTop(_ element: XCUIElement, _ app: XCUIApplication) {
        var swipes = 0
        // Unter der Navigationsleiste gilt ein Element schon als treffbar: bis darunter holen.
        while !(element.exists && element.isHittable && element.frame.minY > 160) && swipes < 8 { app.swipeDown(); swipes += 1 }
    }

    private func type(_ text: String, into field: XCUIElement, app: XCUIApplication) throws {
        reveal(field, app)
        // Ganz unten am Rand (Home-Indikator) nimmt das Feld den Tipp nicht an: weiter hochholen, Tipp bis zum Fokus wiederholen.
        var lift = 0
        while field.frame.maxY > 760 && lift < 4 { app.swipeUp(velocity: .slow); lift += 1 }
        var taps = 0
        repeat { field.tap(); taps += 1 } while !(field.value(forKey: "hasKeyboardFocus") as? Bool ?? false) && taps < 4
        field.typeText(text)
        try XCTSkipUnless(app.keyboards.element.waitForExistence(timeout: 5), "Hardware-Tastatur verbunden, keine Bildschirmtastatur")
        let done = app.buttons["keyboardDone"]
        if done.waitForExistence(timeout: 3) { done.tap() }
    }

    private func text(_ app: XCUIApplication, containing part: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    /// Feld über den Platzhalter finden, auch wenn schon ein Wert darin steht.
    private func field(_ placeholder: String, _ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == %@", placeholder)).firstMatch
    }

    /// Zeile „Barcode“ im Produktdetail (nur Anzeige; die Beschriftung enthält den Wert).
    private func barcodeRow(_ app: XCUIApplication, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Barcode' AND label CONTAINS %@", value)).firstMatch
    }

    private func editBarcode(_ app: XCUIApplication, delete: Int, add: String) {
        app.buttons["Bearbeiten"].tap()
        let field = app.textFields["productBarcode"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Bearbeiten öffnet nicht")
        retype(field, delete: delete, add: add, app: app)
        app.navigationBars["Produkt bearbeiten"].buttons["Sichern"].tap()
    }

    private func gone(_ element: XCUIElement, timeout: TimeInterval = 3) -> Bool {
        element.waitForNonExistence(timeout: timeout)
    }

    /// Ändert ein gefülltes Feld: ans Ende tippen, `delete` Zeichen löschen, `text` schreiben.
    private func retype(_ field: XCUIElement, delete: Int, add text: String, app: XCUIApplication) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: delete) + text)
        let done = app.buttons["keyboardDone"]
        if done.waitForExistence(timeout: 3) { done.tap() }
    }

    private func loading(_ app: XCUIApplication) -> XCUIElement { text(app, containing: "Frage Katalog und Open Food Facts") }

    private func suggestionHeader(_ app: XCUIApplication) -> XCUIElement { text(app, containing: "noch nicht übernommen") }

    private func isEmpty(_ field: XCUIElement) -> Bool {
        // Ein leeres Feld meldet "" oder den Platzhalter.
        let value = field.value as? String ?? ""
        return value.isEmpty || value == field.placeholderValue
    }

    private func openScanner(_ app: XCUIApplication) {
        app.buttons["Barcode scannen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Barcode scannen"].waitForExistence(timeout: 5), "Scan-Ansicht öffnet nicht")
    }

    // MARK: Gesamter Ablauf

    private func checkFlow(dark: Bool) throws {
        let app = try launch(dark: dark, status: 200)
        shot(app, "40-barcode-0-leer", dark: dark)

        // Handeingabe mit falscher Prüfziffer: Meldung, nichts passiert.
        openScanner(app)
        XCTAssertTrue(text(app, containing: "von Hand").waitForExistence(timeout: 5), "Hinweis ohne Kamera fehlt")
        try type("3830081921592", into: app.textFields["barcodeInput"], app: app)
        app.buttons["Suchen"].tap()
        XCTAssertTrue(text(app, containing: "Prüfziffer").waitForExistence(timeout: 5), "Prüfziffer-Meldung fehlt")
        shot(app, "40-barcode-1-pruefziffer", dark: dark)

        // Nummer korrigieren: Die Meldung ist sofort weg.
        retype(app.textFields["barcodeInput"], delete: 1, add: "1", app: app)
        XCTAssertTrue(gone(text(app, containing: "Prüfziffer")), "Prüfziffer-Meldung bleibt nach der Korrektur")
        XCTAssertEqual(app.textFields["barcodeInput"].value as? String, code)
        shot(app, "40-barcode-1b-korrigiert", dark: dark)

        // Unbekannter Code: Formular mit vorbelegter Nummer.
        app.buttons["Suchen"].tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5), "Unbekannter Code führt nicht ins Formular")
        XCTAssertEqual(app.textFields["productBarcode"].value as? String, code)
        XCTAssertFalse(app.staticTexts["NRGY Unit Gel"].exists, "Ohne Knopfdruck wird nicht nachgeschlagen")
        shot(app, "40-barcode-2-formular-vorbelegt", dark: dark)

        // Nachschlagen: Ladezustand, dann Vorschlag. Noch ist nichts übernommen.
        let lookup = app.buttons["Im Katalog und bei Open Food Facts nachschlagen"]
        lookup.tap()
        XCTAssertTrue(loading(app).waitForExistence(timeout: 8), "Ladezustand fehlt")
        shot(app, "40-barcode-3-laedt", dark: dark)
        hold.release()
        XCTAssertTrue(app.staticTexts["NRGY Unit Gel"].waitForExistence(timeout: 25), "Vorschlag fehlt")
        XCTAssertTrue(gone(loading(app)), "Ladezustand bleibt neben dem Vorschlag")
        XCTAssertFalse(app.buttons["Sichern"].isEnabled, "Werte vor der Bestätigung übernommen")
        let apply = app.buttons["Vorschlag übernehmen"]
        let discard = app.buttons["Verwerfen"]
        reveal(discard, app)
        shot(app, "40-barcode-4-vorschlag", dark: dark)
        // Vor der Bestätigung steht nichts in den Feldern.
        let name = app.textFields["Name"]
        let brand = app.textFields["Marke"]
        let carbs = field("z. B. 25", app)
        reveal(name, app)
        XCTAssertTrue(isEmpty(name), "Name vor der Bestätigung übernommen: \(String(describing: name.value))")
        scrollToTop(apply, app)
        app.settled() // Liste ausrollen lassen, sonst hält der Tipp nur das Scrollen an.

        // Verwerfen: Vorschlag weg, Felder unverändert.
        discard.tap()
        XCTAssertTrue(gone(apply), "Vorschlag bleibt nach „Verwerfen“")
        XCTAssertFalse(suggestionHeader(app).exists)
        XCTAssertFalse(discard.exists)
        XCTAssertFalse(text(app, containing: "Vorschlag übernommen").exists)
        scrollToTop(lookup, app)
        XCTAssertTrue(isEmpty(name), "„Verwerfen“ hat den Namen geändert")
        XCTAssertTrue(isEmpty(brand), "„Verwerfen“ hat die Marke geändert")
        XCTAssertEqual(app.textFields["productBarcode"].value as? String, code)
        XCTAssertFalse(app.buttons["Sichern"].isEnabled)
        shot(app, "40-barcode-4b-verworfen", dark: dark)
        reveal(carbs, app)
        XCTAssertTrue(isEmpty(carbs), "„Verwerfen“ hat die Kohlenhydrate geändert")
        shot(app, "40-barcode-4c-verworfen-werte", dark: dark)

        // Noch einmal nachschlagen und übernehmen: Vorschlag weg, Werte in den Feldern.
        scrollToTop(lookup, app)
        app.settled()
        lookup.tap()
        XCTAssertTrue(loading(app).waitForExistence(timeout: 8), "Ladezustand fehlt beim zweiten Abruf")
        hold.release()
        XCTAssertTrue(suggestionHeader(app).waitForExistence(timeout: 25), "Second suggestion is missing")
        reveal(apply, app)
        XCTAssertTrue(apply.exists, "Second suggestion has no button")
        XCTAssertTrue(gone(loading(app)))
        reveal(apply, app)
        app.settled()
        apply.tap()
        // The feedback sits in the barcode section, which may be scrolled out of the lazy list.
        let feedback = text(app, containing: "Vorschlag übernommen")
        var swipes = 0
        while !feedback.waitForExistence(timeout: 2) && swipes < 4 { app.swipeDown(); swipes += 1 }
        XCTAssertTrue(feedback.exists, "Feedback after applying is missing")
        XCTAssertTrue(gone(apply), "Vorschlag bleibt nach dem Übernehmen")
        XCTAssertFalse(suggestionHeader(app).exists)
        XCTAssertFalse(discard.exists)
        XCTAssertTrue(app.buttons["Sichern"].isEnabled)
        reveal(name, app)
        XCTAssertEqual(name.value as? String, "NRGY Unit Gel")
        XCTAssertEqual(brand.value as? String, "Nduranz")
        shot(app, "40-barcode-5-uebernommen", dark: dark)
        reveal(carbs, app)
        XCTAssertEqual(carbs.value as? String, "45")
        shot(app, "40-barcode-6-werte", dark: dark)
        app.buttons["Sichern"].tap()
        XCTAssertTrue(app.staticTexts["NRGY Unit Gel"].waitForExistence(timeout: 5), "Produkt fehlt im Bestand")

        // Bekannter Code: direkt zum Produkt.
        openScanner(app)
        try type(code, into: app.textFields["barcodeInput"], app: app)
        shot(app, "40-barcode-7-bekannt-eingeben", dark: dark)
        app.buttons["Suchen"].tap()
        XCTAssertTrue(app.navigationBars["NRGY Unit Gel"].waitForExistence(timeout: 5), "Bekannter Code führt nicht zum Produkt")
        XCTAssertTrue(barcodeRow(app, code).exists, "Barcode fehlt im Detail")
        shot(app, "40-barcode-8-bekannt-produkt", dark: dark)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Zweites Produkt: Im Formular erscheint beim selben Code ein Hinweis, Sichern bleibt möglich.
        app.buttons["Produkt anlegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        try type(code, into: app.textFields["productBarcode"], app: app)
        XCTAssertTrue(text(app, containing: "steht schon an").waitForExistence(timeout: 5), "Hinweis im Formular fehlt")
        shot(app, "40-barcode-9-doppelt-formular", dark: dark)
        retype(app.textFields["productBarcode"], delete: 1, add: "", app: app)
        XCTAssertTrue(gone(text(app, containing: "steht schon an")), "Hinweis bleibt nach der Codeänderung")
        shot(app, "40-barcode-9b-hinweis-weg", dark: dark)
        retype(app.textFields["productBarcode"], delete: 0, add: "1", app: app)
        XCTAssertTrue(text(app, containing: "steht schon an").waitForExistence(timeout: 5), "Hinweis kommt nicht zurück")
        try type("Zweites Gel", into: app.textFields["Name"], app: app)
        try type("20", into: app.textFields["z. B. 25"], app: app)
        XCTAssertTrue(app.buttons["Sichern"].isEnabled, "Doppelter Code darf nicht sperren")
        app.buttons["Sichern"].tap()
        XCTAssertTrue(app.staticTexts["Zweites Gel"].waitForExistence(timeout: 5))

        // Doppelter Code beim Scannen: Hinweis und Auswahl.
        openScanner(app)
        try type(code, into: app.textFields["barcodeInput"], app: app)
        app.buttons["Suchen"].tap()
        XCTAssertTrue(text(app, containing: "an 2 Produkten").waitForExistence(timeout: 5), "Auswahl bei doppeltem Code fehlt")
        shot(app, "40-barcode-10-doppelt-auswahl", dark: dark)
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Zweites Gel'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Zweites Gel"].waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "auch bei").waitForExistence(timeout: 5), "Hinweis im Detail fehlt")
        shot(app, "40-barcode-11-doppelt-detail", dark: dark)

        // Barcode am vorhandenen Produkt entfernen und wieder setzen: beides über „Bearbeiten“.
        editBarcode(app, delete: 13, add: "")
        XCTAssertTrue(barcodeRow(app, "Keiner").waitForExistence(timeout: 5), "Barcode nicht entfernt")
        XCTAssertFalse(text(app, containing: "auch bei").exists)
        editBarcode(app, delete: 0, add: "4006381333931")
        XCTAssertTrue(barcodeRow(app, "4006381333931").waitForExistence(timeout: 5), "Neuer Barcode fehlt im Detail")
        shot(app, "40-barcode-12-detail-geaendert", dark: dark)
    }

    func testBarcodeFlowLight() throws { try checkFlow(dark: false) }
    func testBarcodeFlowDark() throws { try checkFlow(dark: true) }

    // MARK: Nicht gefunden und Dienst nicht erreichbar

    private func openFormWithCode(_ app: XCUIApplication) throws -> XCUIElement {
        app.buttons["Produkt anlegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        let lookup = app.buttons["Im Katalog und bei Open Food Facts nachschlagen"]
        XCTAssertTrue(lookup.waitForExistence(timeout: 5))
        XCTAssertFalse(lookup.isEnabled, "Ohne gültigen Barcode kein Abruf")
        try type(code, into: app.textFields["productBarcode"], app: app)
        XCTAssertTrue(lookup.isEnabled)
        return lookup
    }

    private func checkLookupFailure(dark: Bool, status: Int, message: String, shotName: String) throws {
        let app = try launch(dark: dark, status: status)
        let lookup = try openFormWithCode(app)
        let failure = text(app, containing: message)
        XCTAssertFalse(failure.exists)
        shot(app, "\(shotName)-0-vorher", dark: dark)

        lookup.tap()
        XCTAssertTrue(loading(app).waitForExistence(timeout: 8), "Ladezustand fehlt")
        XCTAssertFalse(failure.exists)
        shot(app, "\(shotName)-1-laedt", dark: dark)
        hold.release()
        XCTAssertTrue(failure.waitForExistence(timeout: 25), "Meldung „\(message)“ fehlt")
        XCTAssertTrue(gone(loading(app)), "Ladezustand bleibt neben der Meldung")
        XCTAssertFalse(app.buttons["Vorschlag übernehmen"].exists)
        shot(app, "\(shotName)-2-meldung", dark: dark)

        // Dasselbe noch einmal, „nichts Neues“: Laden erscheint, die Meldung kommt wieder, kein hängender Kreis.
        XCTAssertTrue(lookup.isEnabled)
        lookup.tap()
        XCTAssertTrue(loading(app).waitForExistence(timeout: 8), "Ladezustand fehlt beim zweiten Abruf")
        XCTAssertFalse(failure.exists, "Alte Meldung bleibt während des zweiten Abrufs")
        shot(app, "\(shotName)-3-erneut-laedt", dark: dark)
        hold.release()
        XCTAssertTrue(failure.waitForExistence(timeout: 25), "Meldung kommt beim zweiten Abruf nicht wieder")
        XCTAssertTrue(gone(loading(app)), "Ladekreis hängt nach dem zweiten Abruf")
        XCTAssertTrue(lookup.isEnabled)
        shot(app, "\(shotName)-4-erneut-meldung", dark: dark)

        // Codeänderung: Die Meldung gilt nicht mehr.
        retype(app.textFields["productBarcode"], delete: 1, add: "", app: app)
        XCTAssertTrue(gone(failure), "Meldung bleibt nach der Codeänderung")
        XCTAssertFalse(loading(app).exists)
        XCTAssertFalse(lookup.isEnabled)
        shot(app, "\(shotName)-5-code-geaendert", dark: dark)

        // Von Hand weiter.
        retype(app.textFields["productBarcode"], delete: 0, add: "1", app: app)
        try type("Handgel", into: app.textFields["Name"], app: app)
        try type("30", into: app.textFields["z. B. 25"], app: app)
        app.buttons["Sichern"].tap()
        XCTAssertTrue(app.staticTexts["Handgel"].waitForExistence(timeout: 5))
    }

    func testLookupNotFoundLight() throws { try checkLookupFailure(dark: false, status: 404, message: "Nicht gefunden", shotName: "41-nicht-gefunden") }
    func testLookupNotFoundDark() throws { try checkLookupFailure(dark: true, status: 404, message: "Nicht gefunden", shotName: "41-nicht-gefunden") }
    func testLookupUnavailableLight() throws { try checkLookupFailure(dark: false, status: 503, message: "nicht erreichbar", shotName: "42-nicht-erreichbar") }
    func testLookupUnavailableDark() throws { try checkLookupFailure(dark: true, status: 503, message: "nicht erreichbar", shotName: "42-nicht-erreichbar") }

    // MARK: Abbruch durch Codeänderung

    private func checkLookupCancelled(dark: Bool) throws {
        let app = try launch(dark: dark, status: 200)
        let lookup = try openFormWithCode(app)
        shot(app, "43-abbruch-0-vorher", dark: dark)
        lookup.tap()
        XCTAssertTrue(loading(app).waitForExistence(timeout: 8), "Ladezustand fehlt")
        shot(app, "43-abbruch-1-laedt", dark: dark)

        retype(app.textFields["productBarcode"], delete: code.count, add: "4006381333931", app: app)
        XCTAssertTrue(gone(loading(app)), "Ladezustand bleibt nach der Codeänderung")
        XCTAssertFalse(hold.answered(1, timeout: 0), "Zu spät geprüft: die Antwort ist schon da")
        XCTAssertTrue(lookup.isEnabled)
        shot(app, "43-abbruch-2-geaendert", dark: dark)

        // Jetzt kommt die alte Antwort an: weder Vorschlag noch Meldung, sie ist verfallen.
        hold.release()
        XCTAssertTrue(hold.answered(1), "Die alte Antwort kommt nie an, die Prüfung danach sagt nichts")
        Thread.sleep(forTimeInterval: 1) // Nothing may appear, so there is nothing to wait for.
        XCTAssertFalse(loading(app).exists)
        XCTAssertFalse(suggestionHeader(app).exists, "Verspätete Antwort erscheint als Vorschlag")
        XCTAssertFalse(app.buttons["Vorschlag übernehmen"].exists)
        XCTAssertFalse(app.staticTexts["NRGY Unit Gel"].exists)
        XCTAssertFalse(text(app, containing: "Nicht gefunden").exists)
        XCTAssertFalse(text(app, containing: "nicht erreichbar").exists)
        XCTAssertEqual(app.textFields["productBarcode"].value as? String, "4006381333931")
        XCTAssertTrue(isEmpty(app.textFields["Name"]))
        shot(app, "43-abbruch-3-nach-ablauf", dark: dark)
    }

    func testLookupCancelledLight() throws { try checkLookupCancelled(dark: false) }
    func testLookupCancelledDark() throws { try checkLookupCancelled(dark: true) }
}
