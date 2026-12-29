import notify
import XCTest

/// The app repairs the animation count of XCTest (`AnimationCount` in the app): without that, one lost end costs 60 s per step.
final class LostAnimationUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testALostAnimationEndCostsSecondsNotMinutes() {
        let app = XCUIApplication()
        app.launchArguments = XCUIApplication.testArguments()
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 25))
        notify_post("de.linolaske.carbstock.lose-animation")
        Thread.sleep(forTimeInterval: 0.5) // the lost end cannot be seen, only waited for
        let start = Date()
        app.tabBars.buttons["Zuerst"].tap()
        app.tabBars.buttons["Bestand"].tap()
        let seconds = Date().timeIntervalSince(start)
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 10))
        XCTAssertGreaterThan(seconds, 2, "The lost end had no effect, this test checks nothing")
        XCTAssertLessThan(seconds, 40, "XCTest waited for an animation that had ended long ago")
    }
}
