import XCTest

/// Barcode E2E über die echte Oberfläche, mit Handeingabe (der Simulator hat keine Kamera): unbekannter Code → Formular,
/// Nachschlagen auf Knopfdruck, Übernehmen erst nach Bestätigung, bekannter Code → Produkt, doppelter Code → Hinweis.
/// Die Antwort von Open Food Facts kommt aus der Fixture, es gibt keinen Netzwerkzugriff. Hell und dunkel.
final class BarcodeUITests: XCTestCase {
    private let code = "3830081921591"

    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.appearance = .dark }

    private func launch(dark: Bool, status: Int, delayMs: Int = 0) throws -> XCUIApplication {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory"]
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packages/CarbStockCore/Tests/CarbStockCoreTests/Fixtures/off-3830081921591.json")
        app.launchEnvironment["CarbStockLookupStatus"] = "\(status)"
        app.launchEnvironment["CarbStockLookupBody"] = status == 200 ? try String(contentsOf: fixture, encoding: .utf8) : #"{"status":0}"#
        app.launchEnvironment["CarbStockLookupDelayMs"] = "\(delayMs)"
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

    private func scrollToTop(_ element: XCUIElement, _ app: XCUIApplication) {
        var swipes = 0
        // Unter der Navigationsleiste gilt ein Element schon als treffbar: bis darunter holen.
        while !(element.exists && element.isHittable && element.frame.minY > 160) && swipes < 8 { app.swipeDown(); swipes += 1 }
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

    /// Feld über den Platzhalter finden, auch wenn schon ein Wert darin steht.
    private func field(_ placeholder: String, _ app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "placeholderValue == %@", placeholder)).firstMatch
    }

    /// Zeile „Barcode“ im Produktdetail (ein Knopf, dessen Beschriftung den Wert enthält).
    private func barcodeRow(_ app: XCUIApplication, _ value: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Barcode' AND label CONTAINS %@", value)).firstMatch
    }

    private func openScanner(_ app: XCUIApplication) {
        app.buttons["Barcode scannen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Barcode scannen"].waitForExistence(timeout: 5), "Scan-Ansicht öffnet nicht")
    }

    // MARK: Gesamter Ablauf

    private func checkFlow(dark: Bool) throws {
        let app = try launch(dark: dark, status: 200, delayMs: 2500)
        shot(app, "40-barcode-0-leer", dark: dark)

        // Handeingabe mit falscher Prüfziffer: Meldung, nichts passiert.
        openScanner(app)
        XCTAssertTrue(text(app, containing: "von Hand").waitForExistence(timeout: 5), "Hinweis ohne Kamera fehlt")
        try type("3830081921592", into: app.textFields["barcodeInput"], app: app)
        app.buttons["Suchen"].tap()
        XCTAssertTrue(text(app, containing: "Prüfziffer").waitForExistence(timeout: 5), "Prüfziffer-Meldung fehlt")
        shot(app, "40-barcode-1-pruefziffer", dark: dark)

        // Unbekannter Code: Formular mit vorbelegter Nummer.
        let input = app.textFields["barcodeInput"]
        input.tap()
        input.typeText(XCUIKeyboardKey.delete.rawValue + "1")
        app.buttons["keyboardDone"].tap()
        app.buttons["Suchen"].tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5), "Unbekannter Code führt nicht ins Formular")
        XCTAssertEqual(app.textFields["productBarcode"].value as? String, code)
        XCTAssertFalse(app.staticTexts["NRGY Unit Gel"].exists, "Ohne Knopfdruck wird nicht nachgeschlagen")
        shot(app, "40-barcode-2-formular-vorbelegt", dark: dark)

        // Nachschlagen: Ladezustand, dann Vorschlag. Noch ist nichts übernommen.
        app.buttons["Bei Open Food Facts nachschlagen"].tap()
        XCTAssertTrue(text(app, containing: "Frage Open Food Facts").waitForExistence(timeout: 2), "Ladezustand fehlt")
        shot(app, "40-barcode-3-laedt", dark: dark)
        XCTAssertTrue(app.staticTexts["NRGY Unit Gel"].waitForExistence(timeout: 10), "Vorschlag fehlt")
        XCTAssertFalse(app.buttons["Sichern"].isEnabled, "Werte vor der Bestätigung übernommen")
        let apply = app.buttons["Vorschlag übernehmen"]
        reveal(apply, app)
        shot(app, "40-barcode-4-vorschlag", dark: dark)
        // Vor der Bestätigung steht nichts in den Feldern.
        let name = field("Name (Pflicht)", app)
        reveal(name, app)
        // Ein leeres Feld meldet "" oder den Platzhalter.
        XCTAssertTrue(["", "Name (Pflicht)"].contains(name.value as? String ?? ""), "Name vor der Bestätigung übernommen: \(String(describing: name.value))")
        scrollToTop(apply, app)
        Thread.sleep(forTimeInterval: 1) // Liste ausrollen lassen, sonst hält der Tipp nur das Scrollen an.

        apply.tap()
        XCTAssertTrue(text(app, containing: "Vorschlag übernommen").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Sichern"].isEnabled)
        reveal(name, app)
        XCTAssertEqual(name.value as? String, "NRGY Unit Gel")
        XCTAssertEqual(field("Marke (optional)", app).value as? String, "Nduranz")
        shot(app, "40-barcode-5-uebernommen", dark: dark)
        let carbs = field("z. B. 25", app)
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
        try type("Zweites Gel", into: app.textFields["Name (Pflicht)"], app: app)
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

        // Barcode am vorhandenen Produkt entfernen und wieder setzen.
        barcodeRow(app, "3830081921591").tap()
        XCTAssertTrue(app.navigationBars["Barcode scannen"].waitForExistence(timeout: 5))
        let remove = app.buttons["Barcode entfernen"]
        reveal(remove, app)
        remove.tap()
        XCTAssertTrue(barcodeRow(app, "Keiner").waitForExistence(timeout: 5), "Barcode nicht entfernt")
        XCTAssertFalse(text(app, containing: "auch bei").exists)
        barcodeRow(app, "Keiner").tap()
        try type("4006381333931", into: app.textFields["barcodeInput"], app: app)
        app.buttons["Übernehmen"].tap()
        XCTAssertTrue(barcodeRow(app, "4006381333931").waitForExistence(timeout: 5), "Neuer Barcode fehlt im Detail")
        shot(app, "40-barcode-12-detail-geaendert", dark: dark)
    }

    func testBarcodeFlowLight() throws { try checkFlow(dark: false) }
    func testBarcodeFlowDark() throws { try checkFlow(dark: true) }

    // MARK: Nicht gefunden und Dienst nicht erreichbar

    private func checkLookupFailure(dark: Bool, status: Int, message: String, shotName: String) throws {
        let app = try launch(dark: dark, status: status)
        app.buttons["Produkt anlegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        let lookup = app.buttons["Bei Open Food Facts nachschlagen"]
        XCTAssertTrue(lookup.waitForExistence(timeout: 5))
        XCTAssertFalse(lookup.isEnabled, "Ohne gültigen Barcode kein Abruf")
        try type(code, into: app.textFields["productBarcode"], app: app)
        XCTAssertTrue(lookup.isEnabled)
        lookup.tap()
        XCTAssertTrue(text(app, containing: message).waitForExistence(timeout: 5), "Meldung „\(message)“ fehlt")
        XCTAssertFalse(app.buttons["Vorschlag übernehmen"].exists)
        shot(app, shotName, dark: dark)
        // Von Hand weiter.
        try type("Handgel", into: app.textFields["Name (Pflicht)"], app: app)
        try type("30", into: app.textFields["z. B. 25"], app: app)
        app.buttons["Sichern"].tap()
        XCTAssertTrue(app.staticTexts["Handgel"].waitForExistence(timeout: 5))
    }

    func testLookupNotFoundLight() throws { try checkLookupFailure(dark: false, status: 404, message: "Nicht gefunden", shotName: "41-nicht-gefunden") }
    func testLookupNotFoundDark() throws { try checkLookupFailure(dark: true, status: 404, message: "Nicht gefunden", shotName: "41-nicht-gefunden") }
    func testLookupUnavailableLight() throws { try checkLookupFailure(dark: false, status: 503, message: "nicht erreichbar", shotName: "42-nicht-erreichbar") }
    func testLookupUnavailableDark() throws { try checkLookupFailure(dark: true, status: 503, message: "nicht erreichbar", shotName: "42-nicht-erreichbar") }
}
