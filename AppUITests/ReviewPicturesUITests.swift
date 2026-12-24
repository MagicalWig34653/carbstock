import XCTest

/// Review pictures of the main views with sample data, written as PNG files. Run by the CI job "Review pictures"
/// (workflow_dispatch); skipped unless `TEST_RUNNER_CARBSTOCK_SHOTS` names an output folder.
final class ReviewPicturesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testReviewPictures() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let folder = environment["CARBSTOCK_SHOTS"] else { throw XCTSkip("CARBSTOCK_SHOTS is not set") }
        let look = environment["CARBSTOCK_LOOK"] == "dark" ? "dark" : "light"
        XCUIDevice.shared.appearance = look == "dark" ? .dark : .light

        let app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory", "-CarbStockSampleData",
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        func shot(_ name: String) throws {
            // Let push, sheet and tab animations settle.
            Thread.sleep(forTimeInterval: 1.5)
            try app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder)
                .appendingPathComponent("\(name)-\(look).png"))
        }
        func appears(_ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 30), "Missing: \(element)")
        }

        let product = app.staticTexts["Energy Gel 100"].firstMatch
        appears(product)
        try shot("01-inventory")

        product.tap()
        let batch = app.buttons.matching(NSPredicate(format: "label CONTAINS 'von '")).firstMatch
        appears(batch)
        try shot("02-product")
        for _ in 0..<4 where !batch.isHittable { app.swipeUp() }
        batch.tap()
        appears(app.navigationBars["Buchen"])
        try shot("03-booking")
        app.navigationBars["Buchen"].buttons["Abbrechen"].tap()

        for (tab, title, name) in [("Zuerst", "Verbrauch zuerst", "04-use-first"), ("Bedarf", "Bedarf", "05-demand"),
                                   ("Einkauf", "Einkauf", "06-shopping"), ("Training", "Training", "07-training")] {
            app.tabBars.buttons[tab].tap()
            appears(app.navigationBars[title])
            try shot(name)
        }

        // The inventory tab still shows the product; relaunch to start from the list again.
        app.terminate()
        app.launch()
        appears(product)
        app.buttons["Produkt anlegen"].firstMatch.tap()
        appears(app.navigationBars["Produkt anlegen"])
        try shot("08-new-product")
        app.navigationBars["Produkt anlegen"].buttons["Abbrechen"].tap()
        app.buttons["Einstellungen"].tap()
        appears(app.navigationBars["Einstellungen"])
        try shot("09-settings")
    }
}
