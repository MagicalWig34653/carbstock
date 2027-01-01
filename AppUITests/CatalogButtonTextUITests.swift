import Vision
import XCTest

/// The catalog button of the inventory shows its whole text at every text size, above the products and on the empty
/// inventory. The accessibility label stays complete when the drawn text is cut off, so the text is read from the screen.
@MainActor
final class CatalogButtonTextUITests: XCTestCase {
    private let sizes = ["XS", "S", "M", "L", "XL", "XXL", "XXXL",
                         "AccessibilityM", "AccessibilityL", "AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"]

    override func setUp() { continueAfterFailure = true }

    func testWholeTextAboveTheProducts() throws { try check(["-CarbStockSampleData"], picture: "98-catalog-button-list") }

    func testWholeTextOnTheEmptyInventory() throws { try check([], picture: "98-catalog-button-empty") }

    private func check(_ data: [String], picture: String) throws {
        for size in sizes {
            let app = XCUIApplication()
            app.launchArguments = Pictures.arguments + data
                + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
            app.launch()
            let button = app.buttons["browseCatalog"]
            // A lazy list builds the button only when it is near, and the tab bar must not cover its lower edge.
            let tabBar = app.tabBars.firstMatch
            _ = button.waitForExistence(timeout: 2)
            for _ in 0..<6 {
                app.settled() // A swipe can still be bouncing back.
                if button.exists && button.frame.maxY <= tabBar.frame.minY { break }
                app.swipeUp(velocity: .slow)
            }
            XCTAssertTrue(button.exists, "\(size): no catalog button")
            XCTAssertLessThanOrEqual(button.frame.maxY, tabBar.frame.minY, "\(size): the tab bar covers the button")
            let read = try text(in: button.screenshot().image)
            // The dots of the umlaut are too small to be read reliably, so they do not count.
            let whole = read.folding(options: .diacriticInsensitive, locale: nil).contains("Im Katalog stobern")
            XCTAssertTrue(whole, "\(size): the button reads “\(read)”")
            if !whole {
                let cut = XCTAttachment(screenshot: button.screenshot())
                cut.name = "\(picture)-\(size)"
                cut.lifetime = .keepAlways
                add(cut)
            }
            if size == sizes.last { try Pictures.take(app, picture) }
            app.terminate()
        }
    }

    /// The lines of text in `image`, top to bottom, joined by spaces.
    private func text(in image: UIImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["de-DE"]
        request.customWords = ["stöbern"]
        try VNImageRequestHandler(cgImage: XCTUnwrap(image.cgImage)).perform([request])
        return (request.results ?? []).sorted { $0.boundingBox.midY > $1.boundingBox.midY }
            .compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }
}
