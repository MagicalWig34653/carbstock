import XCTest

/// AC-S7 über die echte Oberfläche: erfundene Daten anlegen, Sicherung über den Dateien-Dialog speichern, App leer neu
/// starten, Sicherung wählen und alles wiederfinden; ein zweiter Import legt nichts an. Bilder hell und dunkel.
final class BackupRestoreUITests: XCTestCase {
    /// Je Lauf neu: findet sich die Kennung nach dem Import wieder, stammt die gewählte Datei sicher aus diesem Lauf.
    private let entry = "Salztabletten \(Int.random(in: 100_000...999_999))"

    override func setUp() { continueAfterFailure = false }

    private func shot(_ app: XCUIApplication, _ name: String, dark: Bool) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "\(name)-\(dark ? "dunkel" : "hell")"
        a.lifetime = .keepAlways
        add(a)
    }

    private func text(_ app: XCUIApplication, containing part: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        var swipes = 0
        // Behind the floating tab bar an element counts as hittable, but the tap does not reach it.
        while !(element.exists && element.isHittable && element.frame.maxY < app.frame.maxY - 100) && swipes < 8 {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
    }

    private func stock(_ app: XCUIApplication) -> [String] {
        app.tabBars.buttons["Bestand"].tap()
        XCTAssertTrue(app.staticTexts["Kurbel Gel 25"].waitForExistence(timeout: 5), "Bestand zeigt die Produkte nicht")
        return app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' Carbs'")).allElementsBoundByIndex.map { $0.label }.sorted()
    }

    private func openDataSettings(_ app: XCUIApplication, button: String) -> XCUIElement {
        app.tabBars.buttons["Bestand"].tap()
        app.buttons["Einstellungen"].tap()
        let element = app.buttons[button]
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 5))
        scroll(app, to: element)
        XCTAssertTrue(element.exists, "„\(button)“ fehlt in den Einstellungen")
        return element
    }

    /// Erfundene Daten kommen beim Start (`SampleData`); hier steht fest, dass alle drei vor der Sicherung da sind:
    /// Listeneintrag, Bewertung im Verlauf, Packliste mit Haken. Das Anlegen über die Oberfläche prüfen `HigFixesUITests`,
    /// `PurchaseVerdictUITests` und `PackListUITests`.
    private func checkData(_ app: XCUIApplication) {
        app.tabBars.buttons["Einkauf"].tap()
        app.buttons["Liste"].tap()
        XCTAssertTrue(text(app, containing: entry).waitForExistence(timeout: 5), "Listeneintrag fehlt")
        app.buttons["Verlauf"].tap()
        XCTAssertTrue(text(app, containing: "Kurbel Gel").waitForExistence(timeout: 5), "Bewertung fehlt im Verlauf")
        app.tabBars.buttons["Training"].tap()
        app.buttons["Packlisten"].tap()
        let list = text(app, containing: "Samstag")
        XCTAssertTrue(list.waitForExistence(timeout: 5), "Packliste fehlt")
        list.tap()
        XCTAssertTrue(app.navigationBars["Samstag"].waitForExistence(timeout: 5), "Packliste öffnet nicht")
        XCTAssertTrue(app.buttons["Gepackt, Haken entfernen"].waitForExistence(timeout: 5), "Haken fehlt")
    }

    // MARK: Dateien-Dialog (System). Beschriftungen je nach Simulatorsprache deutsch oder englisch.
    // The system picker runs out of process; on a loaded CI runner one query can take half a minute, so the waits are generous.

    private func first(_ app: XCUIApplication, _ labels: [String], timeout: TimeInterval = 5) -> XCUIElement? {
        let query = app.buttons.matching(NSPredicate(format: "label IN %@ OR identifier IN %@", labels, labels))
        return query.firstMatch.waitForExistence(timeout: timeout) ? query.firstMatch : nil
    }

    private func attachTree(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(string: app.debugDescription)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func saveInFiles(_ app: XCUIApplication, dark: Bool) {
        guard let save = first(app, ["Sichern", "Speichern", "Save", "Bewegen", "Move"], timeout: 90) else {
            attachTree(app, "dialog-sichern")
            return XCTFail("Dateien-Dialog zum Sichern erscheint nicht\n\(app.debugDescription)")
        }
        shot(app, "30-sicherung-1-sichern", dark: dark)
        // The dialog is gone before iOS has replaced an older file: without the message of the app the test went on too early.
        let written = AppEvent("exported")
        save.tap()
        confirmReplace(app, until: written)
        XCTAssertTrue(poll(60) { written.check() }, "Die Sicherung wird nicht geschrieben")
        XCTAssertTrue(filesDialog(app).waitForNonExistence(timeout: 90), "Sichern schließt den Dialog nicht")
    }

    private func filesDialog(_ app: XCUIApplication) -> XCUIElement { app.navigationBars["FullDocumentManagerViewControllerNavigationBar"] }

    /// Liegt von einem früheren Lauf schon eine Datei da, fragt iOS erst nach einigen Sekunden, ob sie ersetzt werden
    /// soll. Die Abfrage kommt vom System (meist SpringBoard). Solange gewartet wird, bis sie bestätigt oder die Datei
    /// ohne Abfrage geschrieben ist.
    private func confirmReplace(_ app: XCUIApplication, until written: AppEvent) {
        let hosts = [XCUIApplication(bundleIdentifier: "com.apple.springboard"), app]
        let start = Date()
        while Date().timeIntervalSince(start) < 60 {
            for host in hosts {
                if written.check() { return }
                let replace = host.buttons.matching(NSPredicate(format: "label IN %@", ["Ersetzen", "Replace"])).firstMatch
                // A question that is still appearing can swallow the tap: ask until the file is written.
                if replace.exists, replace.isHittable { replace.tap(); if poll(2, { written.check() }) { return } }
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        for host in hosts { attachTree(host, "dialog-ersetzen") }
    }

    private func pickBackup(_ app: XCUIApplication, dark: Bool) {
        let file = app.cells.matching(NSPredicate(format: "label CONTAINS 'CarbStock-Sicherung' OR identifier CONTAINS 'CarbStock-Sicherung'")).firstMatch
        if !file.waitForExistence(timeout: 30) {
            // Der Dialog öffnet bei „Zuletzt benutzt“: auf „Durchsuchen“ wechseln.
            first(app, ["Durchsuchen", "Browse"], timeout: 60)?.tap()
        }
        guard file.waitForExistence(timeout: 90) else {
            attachTree(app, "dialog-oeffnen")
            return XCTFail("Die gesicherte Datei ist im Dateien-Dialog nicht zu finden")
        }
        shot(app, "30-sicherung-3-auswaehlen", dark: dark)
        file.tap()
        // Depending on the view a tap opens the file at once or only selects it.
        let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["Öffnen", "Open"])).firstMatch
        if poll(3, { app.alerts.firstMatch.exists || open.exists }), !app.alerts.firstMatch.exists { open.tap() }
        // A freshly shown picker can swallow the first tap (seen on the CI simulator): tap the thumbnail once more.
        if !app.alerts.firstMatch.waitForExistence(timeout: 5) && file.exists {
            file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        }
    }

    private func check(dark: Bool) {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(dark: dark) + ["-CarbStockSampleData"]
        app.launchEnvironment = ["CarbStockSampleEntries": entry, "CarbStockSampleOffers": "Kurbel Gel 25", "CarbStockSamplePackList": "Samstag"]
        app.launch()

        checkData(app)
        let before = stock(app)
        openDataSettings(app, button: "Sicherung exportieren").tap()
        saveInFiles(app, dark: dark)

        // Leerer Bestand: neuer Start ohne Beispieldaten, Speicher nur im Arbeitsspeicher.
        app.terminate()
        app.launchArguments = XCUIApplication.testArguments(dark: dark)
        app.launchEnvironment = [:]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Bestand"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Kurbel Gel 25"].exists, "Nach dem Neustart ist der Bestand nicht leer")

        openDataSettings(app, button: "Sicherung importieren").tap()
        pickBackup(app, dark: dark)
        let imported = app.alerts["Hinweis"]
        XCTAssertTrue(imported.waitForExistence(timeout: 10), "Keine Meldung nach dem Import")
        for part in ["Einkaufsliste: 1", "Verlauf: 1", "Packlisten: 1"] {
            XCTAssertTrue(text(app, containing: part).exists, "Meldung nennt „\(part)“ nicht")
        }
        shot(app, "30-sicherung-4-importiert", dark: dark)
        imported.buttons["OK"].tap()

        // Zweiter Import: nichts Neues.
        let again = app.buttons["Sicherung importieren"]
        again.tap()
        pickBackup(app, dark: dark)
        XCTAssertTrue(imported.waitForExistence(timeout: 10))
        XCTAssertTrue(text(app, containing: "Nichts Neues").exists, "Zweiter Import legt etwas an")
        imported.buttons["OK"].tap()
        let footer = text(app, containing: "Die Sicherung ist eine JSON-Datei")
        scroll(app, to: footer)
        XCTAssertTrue(footer.label.contains("Packlisten"), "Erklärtext nennt die Packlisten nicht")
        shot(app, "30-sicherung-5-einstellungen", dark: dark)
        app.buttons["Fertig"].tap()

        XCTAssertEqual(stock(app), before, "Bestand weicht nach der Wiederherstellung ab")

        app.tabBars.buttons["Einkauf"].tap()
        app.buttons["Liste"].tap()
        XCTAssertTrue(text(app, containing: entry).waitForExistence(timeout: 5),
                      "Einkaufsliste fehlt oder die importierte Datei stammt nicht aus diesem Lauf")
        shot(app, "30-sicherung-6-einkaufsliste", dark: dark)
        app.buttons["Verlauf"].tap()
        XCTAssertTrue(text(app, containing: "Kurbel Gel").waitForExistence(timeout: 5), "Einkaufsverlauf fehlt")
        shot(app, "30-sicherung-7-verlauf", dark: dark)

        app.tabBars.buttons["Training"].tap()
        app.buttons["Packlisten"].tap()
        XCTAssertFalse(app.staticTexts["Keine Packlisten"].exists, "Packlisten fehlen")
        app.cells.firstMatch.tap()
        XCTAssertTrue(app.buttons["Gepackt, Haken entfernen"].waitForExistence(timeout: 5), "Packliste oder Haken fehlt")
        shot(app, "30-sicherung-8-packliste", dark: dark)
    }

    func testBackupAndRestoreLight() { check(dark: false) }
    func testBackupAndRestoreDark() { check(dark: true) }
}
