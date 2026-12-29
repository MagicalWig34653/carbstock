import XCTest

/// Care round 2026-12-22 end to end, light and dark: booking more than a batch holds, deleting a never booked product,
/// first batch details without a quantity. Screenshots before / during / after are the upload evidence.
final class CareRoundUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func shot(_ app: XCUIApplication, _ name: String, dark: Bool) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "\(name)-\(dark ? "dunkel" : "hell")"
        a.lifetime = .keepAlways
        add(a)
    }

    private func launch(dark: Bool, sampleData: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(dark: dark) + (sampleData ? ["-CarbStockSampleData"] : [])
        app.launch()
        return app
    }

    private func overbooking(dark: Bool) {
        let app = launch(dark: dark, sampleData: true)
        app.staticTexts["Kurbel Gel 25"].firstMatch.tap()
        let batch = app.buttons.matching(NSPredicate(format: "label CONTAINS 'von '")).firstMatch
        for _ in 0..<4 {
            if batch.isHittable { break }
            app.swipeUp()
        }
        batch.tap()
        XCTAssertTrue(app.navigationBars["Buchen"].waitForExistence(timeout: 5))
        let book = app.navigationBars["Buchen"].buttons["Buchen"]
        let hint = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'In dieser Charge sind nur'")).firstMatch
        XCTAssertFalse(hint.exists)
        XCTAssertTrue(book.isEnabled)
        shot(app, "50-buchen-1-vorher", dark: dark)
        let plus = app.steppers.firstMatch.buttons.element(boundBy: 1)
        var taps = 0
        while !hint.exists && taps < 60 { plus.tap(); taps += 1 }
        XCTAssertTrue(hint.exists, "Kein Hinweis, obwohl mehr gebucht würde als da ist")
        XCTAssertFalse(book.isEnabled)
        shot(app, "50-buchen-2-zuviel", dark: dark)
        app.steppers.firstMatch.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5), "Hinweis bleibt nach dem Verringern")
        XCTAssertTrue(book.isEnabled)
        shot(app, "50-buchen-3-nachher", dark: dark)
    }

    private func formAndDelete(dark: Bool) {
        let app = launch(dark: dark, sampleData: false)
        app.buttons["Produkt anlegen"].firstMatch.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Testgel")
        app.buttons["Fertig"].firstMatch.tap() // Close the keyboard so the form scrolls down to the carbs field.
        let carbs = app.textFields["z. B. 25"]
        for _ in 0..<4 {
            if carbs.isHittable { break }
            app.swipeUp()
        }
        carbs.tap()
        carbs.typeText("25")
        app.buttons["Fertig"].firstMatch.tap()
        let expiry = app.switches["Mit MHD"]
        for _ in 0..<5 {
            if expiry.isHittable { break }
            app.swipeUp()
        }
        let hint = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Bitte die Menge der ersten Charge'")).firstMatch
        let save = app.buttons["Sichern"]
        XCTAssertFalse(hint.exists)
        XCTAssertTrue(save.isEnabled)
        shot(app, "51-formular-1-vorher", dark: dark)
        expiry.switches.firstMatch.tap()
        for _ in 0..<3 {
            if hint.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(hint.waitForExistence(timeout: 5), "Kein Hinweis auf die fehlende Menge")
        XCTAssertFalse(save.isEnabled)
        shot(app, "51-formular-2-menge-fehlt", dark: dark)
        for _ in 0..<3 {
            if expiry.isHittable { break }
            app.swipeDown()
        }
        expiry.switches.firstMatch.tap()
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5), "Hinweis bleibt nach dem Ausschalten")
        XCTAssertTrue(save.isEnabled)
        shot(app, "51-formular-3-nachher", dark: dark)
        save.tap()

        // A product that was never booked is deleted for good, and the dialog says so.
        app.staticTexts["Testgel"].firstMatch.tap()
        let delete = app.buttons["Löschen"].firstMatch
        for _ in 0..<5 {
            if delete.isHittable { break }
            app.swipeUp()
        }
        shot(app, "52-loeschen-1-vorher", dark: dark)
        delete.tap()
        XCTAssertTrue(app.staticTexts["Produkt endgültig löschen?"].firstMatch.waitForExistence(timeout: 5))
        shot(app, "52-loeschen-2-nachfrage", dark: dark)
        app.buttons["Endgültig löschen"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 5), "Produkt ist nach dem Löschen noch da")
        shot(app, "52-loeschen-3-nachher", dark: dark)
    }

    func testOverbookingLight() { overbooking(dark: false) }
    func testOverbookingDark() { overbooking(dark: true) }
    func testFormAndDeleteLight() { formAndDelete(dark: false) }
    func testFormAndDeleteDark() { formAndDelete(dark: true) }
}
