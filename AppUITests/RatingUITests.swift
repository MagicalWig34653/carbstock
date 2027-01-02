import XCTest

/// Card 37B71FCD from start to end: a person rates a product with stars and a note and sees the stars in the inventory.
final class RatingUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private static let german = ["-CarbStockSampleData", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
    private static let note = "Gut am Berg, etwas süß"

    private func appears(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 30), "Missing: \(element)")
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func spoken(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func open(_ app: XCUIApplication, _ product: String) {
        let row = element(app, "product.\(product)")
        appears(row)
        app.scroll(to: row)
        row.tap()
        appears(element(app, "rating.1"))
    }

    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    private func rate(_ app: XCUIApplication, _ product: String, _ stars: Int) {
        open(app, product)
        element(app, "rating.\(stars)").tap()
        XCTAssertTrue(poll(10) { self.element(app, "rating.\(stars)").isSelected }, "\(stars) stars are not chosen")
        back(app)
    }

    private func check(dark: Bool) throws {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(dark: dark, plainList: false) + Self.german
        app.launch()

        // Nothing rated: nothing says stars.
        appears(element(app, "product.Kurbel Gel 25"))
        XCTAssertFalse(spoken(app, "Stern").exists)

        // Stars and a note on the product page.
        open(app, "Kurbel Gel 25")
        try picture(app, "40-rating-empty", dark: dark)
        element(app, "rating.4").tap()
        XCTAssertTrue(poll(10) { self.element(app, "rating.4").isSelected })
        let note = element(app, "ratingNote")
        note.tap()
        note.typeText(Self.note)
        app.buttons["keyboardDone"].tap()
        XCTAssertEqual(note.value as? String, Self.note)
        try picture(app, "40-rating-product", dark: dark)
        back(app)

        // Two more, so the pictures show different ratings.
        rate(app, "Anstieg Mix", 5)
        rate(app, "Riegel Salz", 2)

        // Tiles.
        XCTAssertTrue(poll(10) { self.element(app, "product.Kurbel Gel 25").label.contains("4 Sterne") },
                      element(app, "product.Kurbel Gel 25").label)
        app.swipeDown()
        try picture(app, "41-rating-tiles", dark: dark)

        // List.
        app.buttons["Filter"].tap()
        let list = app.buttons["Liste"].firstMatch
        appears(list)
        list.tap()
        appears(spoken(app, "Rennschmiede, 4 Sterne"))
        appears(spoken(app, "5 Sterne"))
        try picture(app, "42-rating-list", dark: dark)

        // The note is still there, and the chosen star once more clears the rating but not the note.
        open(app, "Kurbel Gel 25")
        XCTAssertEqual(element(app, "ratingNote").value as? String, Self.note)
        element(app, "rating.4").tap()
        XCTAssertTrue(poll(10) { !self.element(app, "rating.4").isSelected })
        XCTAssertEqual(element(app, "ratingNote").value as? String, Self.note)
        back(app)
        XCTAssertTrue(spoken(app, "4 Sterne").waitForNonExistence(timeout: 10))
    }

    /// The same way with large text, for the pictures: unrated page, rated page, tile and list.
    private func checkLargeText(dark: Bool) throws {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(dark: dark, plainList: false) + Self.german
            + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()

        open(app, "Kurbel Gel 25")
        let note = element(app, "ratingNote")
        app.scroll(to: note)
        try picture(app, "43-rating-large-empty", dark: dark)
        let star = element(app, "rating.4")
        if !star.isHittable { app.swipeDown() }
        star.tap()
        XCTAssertTrue(poll(10) { star.isSelected })
        app.scroll(to: note)
        note.tap()
        note.typeText(Self.note)
        app.buttons["keyboardDone"].tap()
        app.scroll(to: note)
        try picture(app, "44-rating-large-product", dark: dark)
        back(app)

        let tile = element(app, "product.Kurbel Gel 25")
        XCTAssertTrue(poll(10) { tile.label.contains("4 Sterne") }, tile.label)
        app.scroll(to: tile)
        try picture(app, "45-rating-large-tiles", dark: dark)

        app.buttons["Filter"].tap()
        let list = app.buttons["Liste"].firstMatch
        appears(list)
        list.tap()
        let row = spoken(app, "Rennschmiede, 4 Sterne")
        appears(row)
        app.scroll(to: row)
        try picture(app, "46-rating-large-list", dark: dark)
    }

    /// The look is fixed per test here, so the file name says what the picture really shows.
    private func picture(_ app: XCUIApplication, _ name: String, dark: Bool) throws {
        guard let folder = Pictures.folder else { return }
        try app.settled().pngRepresentation
            .write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name)-\(dark ? "dark" : "light").png"))
    }

    func testRatingFromProductToInventoryLight() throws { try check(dark: false) }
    func testRatingFromProductToInventoryDark() throws { try check(dark: true) }
    func testRatingWithLargeTextLight() throws { try checkLargeText(dark: false) }
    func testRatingWithLargeTextDark() throws { try checkLargeText(dark: true) }
}
