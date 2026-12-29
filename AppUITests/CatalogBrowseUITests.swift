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

    private let hold = Hold()

    override func setUp() { continueAfterFailure = false }

    private func openBrowser(dark: Bool, list: String, held: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(dark: dark)
        app.launchEnvironment["CarbStockCatalog"] = ""
        app.launchEnvironment["CarbStockCatalogList"] = list
        if held {
            app.launchEnvironment["CarbStockHold"] = hold.path
            app.launchEnvironment["CarbStockCatalogHeld"] = "1"
        }
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 15))
        app.buttons["Produkt anlegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        let browse = app.buttons["Im Katalog stöbern"]
        reveal(browse, app, swipes: 4)
        shot(app, "92-katalog-vorher", dark: dark)
        browse.tap()
        XCTAssertTrue(app.navigationBars["Katalog"].waitForExistence(timeout: 10))
        return app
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

        let take = app.buttons["Vorschlag übernehmen"]
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        _ = app.settled()
        reveal(take, app, swipes: 5) // below the fold of the lazy list
        XCTAssertTrue(take.isHittable, "Picking a flavour shows no suggestion")
        shot(app, "90-katalog-5-vorschlag", dark: dark)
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
        XCTAssertTrue(app.staticTexts["Lade den Katalog …"].waitForExistence(timeout: 5), "No loading state")
        shot(app, "92-katalog-laedt", dark: dark)
        hold.release()
        XCTAssertTrue(row(app, "Acme Sport").waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["Lade den Katalog …"].exists)
        shot(app, "92-katalog-geladen", dark: dark)
    }

    func testLoadingLight() { checkLoading(dark: false) }
    func testLoadingDark() { checkLoading(dark: true) }
    func testBrowseAndTakeOverLight() { checkBrowseAndTakeOver(dark: false) }
    func testBrowseAndTakeOverDark() { checkBrowseAndTakeOver(dark: true) }
    func testUnreachableLight() { checkUnreachable(dark: false) }
    func testUnreachableDark() { checkUnreachable(dark: true) }
}
