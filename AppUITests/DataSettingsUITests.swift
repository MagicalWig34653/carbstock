import XCTest

/// Sync status, merging duplicates (AC-S4) and "delete all data" (AC-D3) through the real UI, on the on-disk store
/// (no `-CarbStockInMemory`; unsigned builds have no CloudKit). Screenshots in light and dark.
final class DataSettingsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.appearance = .dark }

    private let product = "Energy Gel 100"

    private func launch(sampleData: Bool, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-rateSetupDone", "YES", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        if sampleData { app.launchArguments.append("-CarbStockSampleData") }
        app.launchArguments += extra
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Bestand"].waitForExistence(timeout: 15))
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String, dark: Bool) {
        // Let sheet, push and dialog animations settle.
        Thread.sleep(forTimeInterval: 1.5)
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "\(name)-\(dark ? "dunkel" : "hell")"
        a.lifetime = .keepAlways
        add(a)
    }

    private func text(_ app: XCUIApplication, containing part: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < 8 { app.swipeUp(); swipes += 1 }
    }

    private func openSettings(_ app: XCUIApplication) {
        app.tabBars.buttons["Bestand"].tap()
        app.buttons["Einstellungen"].tap()
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 5))
    }

    /// The button of the confirmation dialog, not the row that opened it (both carry the same label).
    private func confirm(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let dialog = app.sheets.buttons[label]
        if dialog.waitForExistence(timeout: 3) { return dialog }
        let all = app.buttons.matching(identifier: label)
        return all.element(boundBy: all.count - 1)
    }

    private func deleteAll(_ app: XCUIApplication, shotName: String? = nil, dark: Bool = false) {
        openSettings(app)
        let row = app.buttons["Alle Daten löschen"].firstMatch
        scroll(app, to: row)
        row.tap()
        XCTAssertTrue(text(app, containing: "Wirklich alle Daten löschen?").waitForExistence(timeout: 5))
        confirm(app, "Alle Daten löschen").tap()
        XCTAssertTrue(text(app, containing: "Alle Daten wurden gelöscht.").waitForExistence(timeout: 10))
        if let shotName { shot(app, shotName, dark: dark) }
        app.alerts.buttons["OK"].tap()
        app.buttons["Fertig"].tap()
    }

    private func check(dark: Bool) {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        // Start from an empty store, then insert the invented sample data twice: every product exists twice.
        var app = launch(sampleData: false)
        deleteAll(app)
        app.terminate()
        app = launch(sampleData: true)
        app.terminate()
        app = launch(sampleData: true)

        openSettings(app)
        XCTAssertTrue(text(app, containing: "Nicht synchronisiert").waitForExistence(timeout: 5), "Sync-Stand fehlt")
        shot(app, "40-1-einstellungen", dark: dark)

        // Merge: asks first, cancelling changes nothing.
        app.buttons["Doppelte Produkte"].tap()
        let merge = app.buttons.matching(NSPredicate(format: "label CONTAINS 'zusammenführen' AND label CONTAINS '18 Stk (Gel)'")).firstMatch
        XCTAssertTrue(merge.waitForExistence(timeout: 5), "Doppeltes Produkt wird nicht angeboten")
        shot(app, "40-2-doppelte", dark: dark)
        merge.tap()
        XCTAssertTrue(text(app, containing: "Produkte zusammenführen?").waitForExistence(timeout: 5), "Keine Rückfrage")
        shot(app, "40-3-rueckfrage", dark: dark)
        confirm(app, "Zusammenführen").tap()
        XCTAssertTrue(merge.waitForNonExistence(timeout: 5), "Gruppe bleibt nach dem Zusammenführen stehen")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Fertig"].tap()
        // The row is one combined element, not a plain static text.
        let total = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '36 Stk'")).firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 5), "Bestände wurden nicht addiert")
        shot(app, "40-4-bestand-zusammen", dark: dark)

        // Delete all: the dialog can be dismissed without loss.
        openSettings(app)
        let row = app.buttons["Alle Daten löschen"].firstMatch
        scroll(app, to: row)
        XCTAssertTrue(text(app, containing: "Einkaufsliste und Trainingsdaten").exists, "Fußzeile nennt nicht alles")
        row.tap()
        XCTAssertTrue(text(app, containing: "Wirklich alle Daten löschen?").waitForExistence(timeout: 5))
        shot(app, "40-5-loeschen-rueckfrage", dark: dark)
        let cancel = app.buttons["Abbrechen"]
        if cancel.exists { cancel.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap() }
        XCTAssertTrue(text(app, containing: "Wirklich alle Daten löschen?").waitForNonExistence(timeout: 5))
        app.buttons["Fertig"].tap()
        XCTAssertTrue(app.staticTexts[product].firstMatch.waitForExistence(timeout: 5), "Abbrechen hat gelöscht")

        deleteAll(app, shotName: "40-6-geloescht-meldung", dark: dark)
        XCTAssertTrue(app.staticTexts[product].waitForNonExistence(timeout: 5), "Bestand ist nach dem Löschen nicht leer")
        shot(app, "40-7-bestand-leer", dark: dark)
        openSettings(app)
        app.buttons["Doppelte Produkte"].tap()
        XCTAssertTrue(text(app, containing: "Keine Doppelten").waitForExistence(timeout: 5))
        shot(app, "40-8-doppelte-leer", dark: dark)

        // Really gone, not only off the screen.
        app.terminate()
        app = launch(sampleData: false)
        XCTAssertFalse(app.staticTexts[product].waitForExistence(timeout: 3), "Nach dem Neustart sind Daten wieder da")
        app.tabBars.buttons["Einkauf"].tap()
        app.buttons["Liste"].tap()
        XCTAssertFalse(app.staticTexts[product].exists)
    }

    /// iCloud states an unsigned build cannot reach are faked by a DEBUG launch argument; large text once per look.
    private func checkStates(dark: Bool) {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        for (state, expected, hint, name) in [
            ("active", "Letzte Änderung abgeglichen", "auch in deiner iCloud", "41-1-icloud-aktiv"),
            ("noAccount", "Nicht bei iCloud angemeldet", "in iCloud erhalten", "41-2-icloud-ohne-konto"),
        ] {
            let app = launch(sampleData: false, extra: ["-CarbStockSyncPreview", state])
            openSettings(app)
            XCTAssertTrue(text(app, containing: expected).waitForExistence(timeout: 5))
            shot(app, name, dark: dark)
            scroll(app, to: app.buttons["Alle Daten löschen"].firstMatch)
            app.swipeUp()
            XCTAssertTrue(text(app, containing: hint).waitForExistence(timeout: 3), "Löschhinweis passt nicht zum Zustand")
            shot(app, "\(name)-loeschhinweis", dark: dark)
            app.terminate()
        }
        let app = launch(sampleData: false, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        openSettings(app)
        shot(app, "41-3-grosse-schrift-oben", dark: dark)
        let row = app.buttons["Alle Daten löschen"].firstMatch
        scroll(app, to: row)
        app.swipeUp()
        XCTAssertTrue(row.exists)
        shot(app, "41-4-grosse-schrift-loeschen", dark: dark)
    }

    func testStatesLight() { checkStates(dark: false) }
    func testStatesDark() { checkStates(dark: true) }
    func testDataSettingsLight() { check(dark: false) }
    func testDataSettingsDark() { check(dark: true) }
}
