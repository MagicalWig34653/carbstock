import XCTest

/// End-to-end checks of the HIG blockers and high findings: edit, confirm before loss,
/// actions without swiping, permanent field labels, typed booking quantities.
/// With `TEST_RUNNER_CARBSTOCK_SHOTS` the same run writes the pictures; `TEST_RUNNER_CARBSTOCK_LOOK` picks light or dark.
final class HigFixesUITests: XCTestCase {
    private var app: XCUIApplication!
    private var look: String { ProcessInfo.processInfo.environment["CARBSTOCK_LOOK"] == "dark" ? "dark" : "light" }

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.appearance = look == "dark" ? .dark : .light
        app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory", "-CarbStockSampleData", "-CarbStockSampleRide",
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
    }

    // MARK: Helpers

    private func shot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["CARBSTOCK_SHOTS"] else { return }
        Thread.sleep(forTimeInterval: 1.2)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder)
            .appendingPathComponent("\(name)-\(look).png"))
    }

    private func appears(_ element: XCUIElement, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "Missing: \(element) \(message)\n\(app.debugDescription)", file: file, line: line)
    }

    private func gone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForNonExistence(timeout: 8), "Still there: \(element)", file: file, line: line)
    }

    private func text(containing part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func reveal(_ element: XCUIElement) {
        // Right after a push the element may not be there yet, and an early swipe scrolls the new screen away
        // from what is checked next. A row further down of a lazy list only appears by swiping, after this wait.
        _ = element.waitForExistence(timeout: 3)
        // At the very bottom edge an element counts as hittable but does not take the focus.
        for _ in 0..<6 where !(element.exists && element.isHittable && element.frame.maxY < app.frame.maxY - 100) {
            app.swipeUp(velocity: .slow)
        }
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        reveal(element)
        appears(element, file: file, line: line)
        element.tap()
    }

    private func type(_ value: String, into field: XCUIElement, replacing: Bool = false) {
        // A field further down can sit under the keyboard of the one before.
        closeKeyboard()
        reveal(field)
        appears(field)
        // The very end of a right-aligned field, so that the cursor lands behind the old value.
        field.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -1, dy: 0)).tap()
        if replacing, let old = field.value as? String {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        field.typeText(value)
    }

    private func closeKeyboard() {
        let done = app.buttons["keyboardDone"]
        if done.exists { done.tap() }
    }

    private func swipeSheetAway(_ title: String) {
        let bar = app.navigationBars[title]
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)),
                   withVelocity: .fast, thenHoldForDuration: 0)
    }

    /// Swiping the sheet away keeps it; "Abbrechen" asks, "Weiter bearbeiten" keeps the input, "Verwerfen" closes.
    private func assertAsksBeforeDiscard(_ title: String, picture: String, file: StaticString = #filePath, line: UInt = #line) {
        let bar = app.navigationBars[title]
        swipeSheetAway(title)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(bar.exists && bar.isHittable, "\(title): swiping away discards the input", file: file, line: line)
        shot("\(picture)-before")
        bar.buttons["Abbrechen"].tap()
        let alert = app.alerts["Eingaben verwerfen?"]
        appears(alert, "\(title): cancel does not ask", file: file, line: line)
        shot(picture)
        alert.buttons["Weiter bearbeiten"].tap()
        gone(alert, file: file, line: line)
        shot("\(picture)-after")
        XCTAssertTrue(bar.exists, "\(title): keeping the input closes the sheet", file: file, line: line)
        bar.buttons["Abbrechen"].tap()
        alert.buttons["Verwerfen"].tap()
        gone(bar, file: file, line: line)
    }

    private func openGel() {
        tap(app.staticTexts["Kurbel Gel 25"].firstMatch)
    }

    private func firstBatchMenu() -> XCUIElement {
        app.buttons.matching(identifier: "batchActions").firstMatch
    }

    private func openTab(_ name: String) { app.tabBars.buttons[name].tap() }

    // MARK: B1

    func testEditProductAndBatch() {
        openGel()
        tap(app.buttons["Bearbeiten"])
        appears(app.navigationBars["Produkt bearbeiten"])
        shot("b1-edit-product")
        type("Kurbel Gel 40", into: app.textFields["Name"], replacing: true)
        type("Zitrone", into: app.textFields["Geschmack"])
        closeKeyboard()
        // The unit picker can sit below the first screen, and a form only builds the rows it shows.
        // Scrolled to here and not before, because `reveal` for the name field only scrolls further down.
        let unit = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Basiseinheit'")).firstMatch
        for _ in 0..<3 where !unit.exists { app.swipeUp(velocity: .slow) }
        appears(unit)
        XCTAssertFalse(unit.isEnabled, "The unit of a booked product can be changed")
        type("40", into: app.textFields["Carbs je Stück (g)"], replacing: true)
        closeKeyboard()
        app.navigationBars["Produkt bearbeiten"].buttons["Sichern"].tap()
        appears(app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS 'Kurbel Gel 40'")).firstMatch)
        appears(text(containing: "40 g"))
        shot("b1-edited-product")

        tap(firstBatchMenu())
        tap(app.buttons["Charge bearbeiten"])
        appears(app.navigationBars["Charge ändern"])
        XCTAssertFalse(app.textFields["Menge (Stück)"].exists, "The booked quantity must not be editable")
        type("9,99", into: app.textFields["Gesamtpreis (€)"], replacing: true)
        closeKeyboard()
        shot("b1-edit-batch")
        app.navigationBars["Charge ändern"].buttons["Sichern"].tap()
        gone(app.navigationBars["Charge ändern"])
        tap(firstBatchMenu())
        tap(app.buttons["Charge bearbeiten"])
        XCTAssertEqual(app.textFields["Gesamtpreis (€)"].value as? String, "9,99")
    }

    // MARK: B2

    func testMergeAsksFirst() {
        app.buttons["Produkt anlegen"].firstMatch.tap()
        type("Kurbel Gel 25", into: app.textFields["Name"])
        type("Rennschmiede", into: app.textFields["Marke"])
        closeKeyboard()
        type("25", into: app.textFields["Carbs je Stück (g)"])
        closeKeyboard()
        app.navigationBars["Produkt anlegen"].buttons["Sichern"].tap()
        gone(app.navigationBars["Produkt anlegen"])
        app.buttons["Einstellungen"].tap()
        tap(app.buttons["Doppelte Produkte"])
        let merge = app.buttons.matching(NSPredicate(format: "label CONTAINS 'zusammenführen'")).firstMatch
        reveal(merge)
        shot("b2-merge-confirm-before")
        tap(merge)
        let question = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'nicht rückgängig'")).firstMatch
        appears(question, "Merging does not ask")
        shot("b2-merge-confirm")
        // A tap outside (or "Abbrechen", where the system shows it) keeps both.
        if app.buttons["Abbrechen"].exists {
            app.buttons["Abbrechen"].tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        }
        gone(question)
        shot("b2-merge-confirm-after")
        XCTAssertTrue(merge.exists, "Cancelling merged anyway")
        merge.tap()
        app.buttons["Zusammenführen"].tap()
        gone(merge)
    }

    func testDeleteAllDataAsksFirst() {
        app.buttons["Einstellungen"].tap()
        reveal(app.buttons["Alle Daten löschen"])
        shot("h3-delete-all-before")
        tap(app.buttons["Alle Daten löschen"])
        let question = app.staticTexts["Wirklich alle Daten löschen?"]
        appears(question, "Deleting everything does not ask")
        shot("h3-delete-all")
        // A tap outside (or "Abbrechen", where the system shows it) keeps the data.
        if app.buttons["Abbrechen"].exists {
            app.buttons["Abbrechen"].tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.3)).tap()
        }
        gone(question)
        shot("h3-delete-all-after")
        app.buttons["Fertig"].tap()
        appears(app.staticTexts["Kurbel Gel 25"].firstMatch, "Cancelling deleted the data")
    }

    // MARK: H-1

    func testProductAndBatchSheetsAsk() {
        app.buttons["Produkt anlegen"].firstMatch.tap()
        appears(app.navigationBars["Produkt anlegen"])
        // Nothing typed: closes without a question.
        app.navigationBars["Produkt anlegen"].buttons["Abbrechen"].tap()
        gone(app.navigationBars["Produkt anlegen"])
        app.buttons["Produkt anlegen"].firstMatch.tap()
        type("Testgel", into: app.textFields["Name"])
        closeKeyboard()
        assertAsksBeforeDiscard("Produkt anlegen", picture: "h1-new-product")

        openGel()
        tap(app.buttons["Charge hinzufügen"])
        // Still in the number field: the typed value has to count already.
        type("4", into: app.textFields["Menge (Stück)"])
        assertAsksBeforeDiscard("Neue Charge", picture: "h1-new-batch")
    }

    func testTrainingSheetsAsk() {
        openTab("Training")
        app.buttons["Session hinzufügen"].tap()
        type("Lange Runde", into: app.textFields["Titel"])
        assertAsksBeforeDiscard("Neue Session", picture: "h1-new-session")

        tap(app.buttons["Wochenvorlage"])
        tap(app.buttons["Eintrag hinzufügen"].firstMatch)
        app.switches["Eigener Wert"].switches.firstMatch.tap()
        assertAsksBeforeDiscard("Neuer Eintrag", picture: "h1-new-template")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(app.buttons["Packlisten"])
        app.buttons["Packliste anlegen"].firstMatch.tap()
        type("Samstag", into: app.textFields["Name der Packliste"])
        assertAsksBeforeDiscard("Neue Packliste", picture: "h1-new-packlist")
    }

    func testShoppingSheetsAsk() {
        openTab("Einkauf")
        app.buttons["Liste"].tap()
        app.buttons["Eintrag hinzufügen"].firstMatch.tap()
        type("Gel Sorte X", into: app.textFields["Text"])
        assertAsksBeforeDiscard("Zur Einkaufsliste", picture: "h1-new-entry")

        addShoppingEntry("Gel Sorte X")
        tap(app.buttons["Gekauft …"])
        type("5", into: app.textFields["Menge (Stück)"])
        assertAsksBeforeDiscard("Gekauft", picture: "h1-bought")
    }

    private func addShoppingEntry(_ name: String) {
        app.buttons["Eintrag hinzufügen"].firstMatch.tap()
        type(name, into: app.textFields["Text"])
        closeKeyboard()
        type("3", into: app.textFields["Menge (Stück)"])
        closeKeyboard()
        app.navigationBars["Zur Einkaufsliste"].buttons["Hinzufügen"].tap()
        gone(app.navigationBars["Zur Einkaufsliste"])
    }

    // MARK: H-2

    func testInventoryKeepsCounts() {
        app.buttons["Inventur"].tap()
        let counted = app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Gezählt'")).firstMatch
        // Switch while the field still has the focus.
        type("7", into: counted)
        app.buttons["Erstaufnahme"].tap()
        app.buttons["Zählen"].tap()
        appears(counted)
        XCTAssertEqual(counted.value as? String, "7", "Counted value lost when switching modes")
        closeKeyboard()
        shot("h2-counts-kept")
        swipeSheetAway("Inventur")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.navigationBars["Inventur"].isHittable, "Swiping away drops the counts")
        shot("h2-close-inventory-before")
        app.navigationBars["Inventur"].buttons["Schließen"].tap()
        let alert = app.alerts["Inventur schließen?"]
        appears(alert, "Closing does not ask")
        shot("h2-close-inventory")
        alert.buttons["Weiter bearbeiten"].tap()
        gone(alert)
        shot("h2-close-inventory-after")
        XCTAssertEqual(counted.value as? String, "7")
        app.navigationBars["Inventur"].buttons["Schließen"].tap()
        alert.buttons["Verwerfen"].tap()
        gone(app.navigationBars["Inventur"])
    }

    func testOfferSurvivesSwitching() {
        openTab("Einkauf")
        type("Angebotsgel", into: app.textFields["Name"])
        app.buttons["Liste"].tap()
        app.buttons["Entscheiden"].tap()
        appears(app.textFields["Name"])
        XCTAssertEqual(app.textFields["Name"].value as? String, "Angebotsgel", "Offer lost when switching")
        closeKeyboard()
        app.buttons["Verlauf"].tap()
        app.buttons["Entscheiden"].tap()
        XCTAssertEqual(app.textFields["Name"].value as? String, "Angebotsgel")
        shot("h2-offer-kept")
    }

    // MARK: H-3 and H-5

    private func confirmDelete(_ title: String, button: String, picture: String, open: () -> Void,
                               file: StaticString = #filePath, line: UInt = #line) {
        shot("\(picture)-before")
        open()
        let alert = app.alerts[title]
        appears(alert, "deletes without asking", file: file, line: line)
        shot(picture)
        alert.buttons["Abbrechen"].tap()
        gone(alert)
        shot("\(picture)-after")
        open()
        app.alerts[title].buttons[button].tap()
    }

    func testSessionActionsAndDelete() {
        openTab("Training")
        let session = app.staticTexts["Intervalle"].firstMatch
        reveal(session)
        confirmDelete("Session löschen?", button: "Löschen", picture: "h3-delete-session-swipe") {
            session.swipeLeft()
            app.buttons["Löschen"].firstMatch.tap()
        }
        gone(session)

        app.buttons["Session hinzufügen"].tap()
        type("Ohne Wischen", into: app.textFields["Titel"])
        closeKeyboard()
        app.navigationBars["Neue Session"].buttons["Sichern"].tap()
        let added = app.staticTexts["Ohne Wischen"].firstMatch
        tap(added)
        appears(app.navigationBars["Session"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Status'")).firstMatch)
        app.buttons["Erledigt"].firstMatch.tap()
        shot("h5-session-status")
        app.navigationBars["Session"].buttons["Sichern"].tap()
        appears(text(containing: "Erledigt"))
        tap(added)
        confirmDelete("Session löschen?", button: "Löschen", picture: "h5-delete-session") {
            tap(app.buttons["Session löschen"])
        }
        gone(added)
    }

    func testTemplateDelete() {
        openTab("Training")
        tap(app.buttons["Wochenvorlage"])
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS 'g/h'")).firstMatch
        appears(entry)
        let count = app.buttons.matching(NSPredicate(format: "label CONTAINS 'g/h'")).count
        confirmDelete("Eintrag löschen?", button: "Löschen", picture: "h3-delete-template-swipe") {
            entry.swipeLeft()
            app.buttons["Löschen"].firstMatch.tap()
        }
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'g/h'")).element(boundBy: count - 1)
            .waitForNonExistence(timeout: 8))
        entry.tap()
        shot("h5-template-entry")
        confirmDelete("Eintrag löschen?", button: "Löschen", picture: "h5-delete-template") {
            tap(app.buttons["Eintrag löschen"])
        }
        gone(app.navigationBars["Eintrag"])
    }

    func testPackListPutBackAndDelete() {
        openTab("Training")
        tap(app.buttons["Packlisten"])
        app.buttons["Packliste anlegen"].firstMatch.tap()
        app.buttons["Anlegen"].tap()
        let row = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Entwurf'")).firstMatch
        appears(row)
        confirmDelete("Packliste löschen?", button: "Löschen", picture: "h3-delete-packlist-swipe") {
            row.swipeLeft()
            app.buttons["Löschen"].firstMatch.tap()
        }
        gone(row)

        app.buttons["Packliste anlegen"].firstMatch.tap()
        app.buttons["Anlegen"].tap()
        tap(row)
        app.buttons["Als gepackt abhaken"].firstMatch.tap()
        appears(app.buttons["Gepackt, Haken entfernen"].firstMatch)
        // With ticked items the app says why it cannot delete, instead of asking first.
        shot("h3-packlist-refusal-before")
        app.buttons["Packlisten-Aktionen"].tap()
        app.buttons["Packliste löschen"].tap()
        let refusal = app.alerts["Aktion nicht möglich"]
        appears(refusal)
        shot("h3-packlist-refusal")
        XCTAssertFalse(app.alerts["Packliste löschen?"].exists)
        refusal.buttons["OK"].tap()
        gone(refusal)
        shot("h3-packlist-refusal-after")
        let putBack = app.buttons["Rest zurücklegen"].firstMatch
        reveal(putBack)
        shot("h5-packlist-rows")
        tap(putBack)
        appears(app.navigationBars["Rest zurücklegen"])
        app.navigationBars["Rest zurücklegen"].buttons["Zurücklegen"].tap()
        appears(text(containing: "zurückgelegt"))
        // A finished list can still be deleted, from the menu.
        app.buttons["Packlisten-Aktionen"].tap()
        app.buttons["Fertig"].tap()
        app.buttons.matching(NSPredicate(format: "label == 'Fertig'")).firstMatch.tap()
        app.buttons["Packlisten-Aktionen"].tap()
        app.buttons["Packliste löschen"].tap()
        let alert = app.alerts["Packliste löschen?"]
        appears(alert)
        shot("h5-delete-packlist-menu")
        alert.buttons["Löschen"].tap()
        appears(app.staticTexts["Keine Packlisten"])
    }

    func testShoppingAndHistoryActions() {
        openTab("Einkauf")
        app.buttons["Liste"].tap()
        addShoppingEntry("Gel Sorte X")
        addShoppingEntry("Gel Sorte Y")
        let dropButton = app.buttons["Verwerfen"].firstMatch
        shot("h5-shopping-list")
        confirmDelete("Eintrag verwerfen?", button: "Verwerfen", picture: "h3-drop-entry") {
            tap(dropButton)
        }
        let removeButton = app.buttons["Entfernen"].firstMatch
        appears(removeButton)
        shot("h5-shopping-done")
        confirmDelete("Eintrag entfernen?", button: "Entfernen", picture: "h3-remove-entry") {
            tap(removeButton)
        }
        gone(removeButton)
        confirmDelete("Eintrag verwerfen?", button: "Verwerfen", picture: "h3-drop-entry-swipe") {
            app.staticTexts["Gel Sorte Y"].firstMatch.swipeLeft()
            app.buttons["Verwerfen"].firstMatch.tap()
        }

        app.buttons["Entscheiden"].tap()
        type("Verlaufsgel", into: app.textFields["Name"])
        closeKeyboard()
        type("25", into: app.textFields["Carbs je Stück (g)"])
        closeKeyboard()
        type("10", into: app.textFields["Menge (Stück)"])
        closeKeyboard()
        tap(app.buttons["Im Verlauf sichern"])
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        tap(app.buttons["Verlauf"])
        let entry = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Verlaufsgel'")).firstMatch
        appears(entry)
        confirmDelete("Verlaufseintrag löschen?", button: "Löschen", picture: "h3-delete-history-swipe") {
            entry.swipeLeft()
            app.buttons["Löschen"].firstMatch.tap()
        }
        gone(entry)
    }

    func testHistoryDetailDelete() {
        openTab("Einkauf")
        type("Verlaufsgel", into: app.textFields["Name"])
        closeKeyboard()
        type("25", into: app.textFields["Carbs je Stück (g)"])
        closeKeyboard()
        type("10", into: app.textFields["Menge (Stück)"])
        closeKeyboard()
        tap(app.buttons["Im Verlauf sichern"])
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        tap(app.buttons["Verlauf"])
        let entry = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Verlaufsgel'")).firstMatch
        tap(entry)
        confirmDelete("Verlaufseintrag löschen?", button: "Löschen", picture: "h5-delete-history") {
            tap(app.buttons["Eintrag löschen"])
        }
        appears(app.staticTexts["Noch kein Verlauf"])
    }

    func testBatchArchiveAndRideHideWithoutSwipe() {
        openGel()
        tap(firstBatchMenu())
        shot("h5-batch-menu")
        app.buttons["Charge archivieren"].firstMatch.tap()
        reveal(text(containing: "Archiviert"))
        appears(text(containing: "Archiviert"))

        openTab("Training")
        tap(app.buttons["Fahrten aus Apple Health"])
        let hide = app.buttons["Fahrt ausblenden"].firstMatch
        reveal(hide)
        shot("h5-ride")
        tap(hide)
        appears(app.buttons["Fahrt einblenden"].firstMatch)
    }

    // MARK: H-4

    func testBookingQuantityCanBeTyped() {
        tap(app.staticTexts["Anstieg Mix"].firstMatch)
        let batch = app.buttons.matching(NSPredicate(format: "label CONTAINS 'von '")).firstMatch
        tap(batch)
        appears(app.navigationBars["Buchen"])
        type("60", into: app.textFields["Menge (g)"], replacing: true)
        shot("h4-booking-typed")
        app.navigationBars["Buchen"].buttons["Buchen"].tap()
        gone(app.navigationBars["Buchen"])
        appears(text(containing: "940 g"))
        // Changed input is not dropped without asking.
        tap(batch)
        type("12", into: app.textFields["Menge (g)"], replacing: true)
        assertAsksBeforeDiscard("Buchen", picture: "h4-booking-discard")
    }

    // MARK: H-6

    func testFieldsKeepTheirLabels() {
        app.buttons["Produkt anlegen"].firstMatch.tap()
        for (field, value) in [("Name", "Testgel"), ("Marke", "Testmarke"), ("Geschmack", "Zitrone")] {
            type(value, into: app.textFields[field])
            XCTAssertEqual(app.textFields[field].label, field, "VoiceOver must read the name once")
            XCTAssertTrue(app.staticTexts[field].exists, "\(field): label gone after typing")
        }
        closeKeyboard()
        app.swipeDown()
        XCTAssertTrue(app.staticTexts["Barcode"].firstMatch.exists)
        shot("h6-new-product")
        app.navigationBars["Produkt anlegen"].buttons["Abbrechen"].tap()
        app.alerts["Eingaben verwerfen?"].buttons["Verwerfen"].tap()
        // A tab tapped while the sheet is still closing is ignored.
        gone(app.navigationBars["Produkt anlegen"])

        openTab("Einkauf")
        type("Angebotsgel", into: app.textFields["Name"])
        XCTAssertTrue(app.staticTexts["Name"].exists)
        closeKeyboard()
        shot("h6-offer")

        openTab("Training")
        app.buttons["Session hinzufügen"].tap()
        reveal(app.textFields["Notiz"])
        XCTAssertTrue(app.staticTexts["Titel"].exists)
        shot("h6-session")
        app.navigationBars["Neue Session"].buttons["Abbrechen"].tap()
        gone(app.navigationBars["Neue Session"])

        openTab("Bestand")
        openGel()
        tap(app.buttons["Charge hinzufügen"])
        reveal(app.textFields["Quelle"])
        XCTAssertTrue(app.staticTexts["Quelle"].exists)
        shot("h6-new-batch")
    }
}
