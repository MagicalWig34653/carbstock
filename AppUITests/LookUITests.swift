import XCTest

/// The other tests rely on the look they ask for: at the start and when a review picture changes it. Measured on the screen,
/// because the setting of the test device was ignored for a while and every dark picture was light.
final class LookUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func brightness(_ picture: XCUIScreenshot) throws -> Double {
        let image = try XCTUnwrap(picture.image.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Double(Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2])) / 765
    }

    func testTheRequestedLookIsOnTheScreen() throws {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments(dark: true)
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 25))
        let dark = app.settled()
        XCTAssertLessThan(try brightness(dark), 0.35, "Started dark, but the screen is light")
        let light = Pictures.change(app, to: "light", from: dark)
        XCTAssertGreaterThan(try brightness(light), 0.65, "Changed to light, but the screen is dark")
        XCTAssertLessThan(try brightness(Pictures.change(app, to: "dark", from: light)), 0.35, "Changed to dark, but the screen is light")
    }
}
