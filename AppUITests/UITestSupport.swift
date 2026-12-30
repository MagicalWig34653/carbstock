import notify
import XCTest

// Shared by all UI tests: waiting for what is on the screen instead of fixed pauses. docs/TESTLAUF.md has the numbers.

extension XCUIElement {
    /// Shadows XCTest's method of the same name, with the same result. The original looks for the first time after a full
    /// second, also when the element is already there; with about 800 waits that was 13 minutes of a full run.
    func waitForExistence(timeout: TimeInterval) -> Bool { poll(timeout) { exists } }

    /// Shadows XCTest's method of the same name, see `waitForExistence`.
    func waitForNonExistence(timeout: TimeInterval) -> Bool { poll(timeout) { !exists } }
}

/// Asks at once and then every tenth of a second until `condition` holds; false after `timeout`.
func poll(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while true {
        if condition() { return true }
        if Date() >= end { return false }
        Thread.sleep(forTimeInterval: 0.1)
    }
}

extension XCUIApplication {
    /// Launch arguments of every UI test (DEBUG builds only, `TestWindows` in the app): faster transitions, which still take
    /// place, and the look. `XCUIDevice.appearance` has no effect with Xcode 27.3; `LookUITests` checks that this one has.
    /// The inventory starts as the plain list, which most tests are written for; `plainList: false` gives the app's
    /// own defaults (tiles by kind).
    nonisolated static func testArguments(dark: Bool = false, plainList: Bool = true) -> [String] {
        ["-CarbStockInMemory", "-CarbStockFastTransitions", "-CarbStockLook", dark ? "dark" : "light"]
            + (plainList ? ["-CarbStockPlainList"] : [])
    }

    /// Scrolls down until `element` lies free between the bars and can be tapped in its middle. `isHittable` alone also says yes
    /// to a row of which only the upper edge is on the screen, and to one behind the navigation bar; the tap then goes past it.
    func scroll(to element: XCUIElement, swipes: Int = 8) {
        for turn in 0...swipes {
            if element.exists && element.isHittable && element.frame.maxY < frame.maxY - 40 {
                // Too far after a swipe. Without one the row is where it belongs, and pulling would close the sheet.
                guard turn > 0, element.frame.minY < 160 else { return }
                let middle = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
                middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 160)), withVelocity: .default,
                             thenHoldForDuration: 0.1)
                return
            }
            if turn < swipes { swipeUp() }
        }
    }

    /// Waits until two pictures in a row are the same, at most `limit` seconds, and returns the last one.
    /// Takes the whole screen: asking the app for its picture looks the app up first, a fifth of a second each time.
    @discardableResult func settled(limit: TimeInterval = 1.5) -> XCUIScreenshot {
        let end = Date().addingTimeInterval(limit)
        var last = XCUIScreen.main.screenshot()
        while Date() < end {
            Thread.sleep(forTimeInterval: 0.15)
            let next = XCUIScreen.main.screenshot()
            if next.pngRepresentation == last.pngRepresentation { return next }
            last = next
        }
        return last
    }
}

/// Review pictures. `CARBSTOCK_LOOK` is `light`, `dark` or `both`: with `both` every picture is taken light and dark in the
/// same run, so nothing has to run a second time only for the dark pictures.
enum Pictures {
    static var folder: String? { ProcessInfo.processInfo.environment["CARBSTOCK_SHOTS"] }
    private static var look: String { ProcessInfo.processInfo.environment["CARBSTOCK_LOOK"] ?? "light" }

    /// Launch arguments for the look a run starts in.
    static var arguments: [String] { XCUIApplication.testArguments(dark: look == "dark") }
    /// As `arguments`, with the inventory as a new install shows it.
    static var defaultViewArguments: [String] { XCUIApplication.testArguments(dark: look == "dark", plainList: false) }

    static func take(_ app: XCUIApplication, _ name: String) throws {
        guard folder != nil else { return }
        let first = app.settled()
        try write(first, "\(name)-\(look == "dark" ? "dark" : "light")")
        guard look == "both" else { return }
        try write(change(app, to: "dark", from: first), "\(name)-dark")
        _ = change(app, to: "light", from: XCUIScreen.main.screenshot())
    }

    /// Changes the look of the running app and returns the settled picture; fails when the screen stays as it was.
    static func change(_ app: XCUIApplication, to look: String, from before: XCUIScreenshot) -> XCUIScreenshot {
        let old = before.pngRepresentation
        var changed = false
        // On a busy Mac the app can take long to hear the message, or miss it while it starts: say it again.
        for _ in 0..<4 where !changed {
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                                 .init("de.linolaske.carbstock.look.\(look)" as CFString), nil, nil, true)
            changed = poll(8) { XCUIScreen.main.screenshot().pngRepresentation != old }
        }
        XCTAssertTrue(changed, "The app does not change to \(look)")
        return app.settled()
    }

    private static func write(_ picture: XCUIScreenshot, _ name: String) throws {
        guard let folder else { return }
        try picture.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }
}

/// The other end of `TestHold` in the app: answers of the stubbed lookup, catalog and account wait until the test lets them
/// go. The loading state can be checked for as long as that takes, and nobody waits longer than needed.
final class Hold {
    let path = NSTemporaryDirectory() + "hold-\(UUID().uuidString)"
    init() { FileManager.default.createFile(atPath: path, contents: nil) }
    deinit { try? FileManager.default.removeItem(atPath: path) }

    /// Lets the next `count` answers go, in the order of the requests; also ones that have not been asked for yet.
    func release(_ count: Int = 1) {
        guard let file = FileHandle(forWritingAtPath: path) else { return XCTFail("No hold file") }
        file.seekToEndOfFile()
        file.write(Data(repeating: 0x2e, count: count))
        file.closeFile()
    }

    /// Whether the app has passed on `count` held answers in total.
    func answered(_ count: Int, timeout: TimeInterval = 10) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while true {
            if let done = try? Data(contentsOf: URL(fileURLWithPath: path + ".done")), done.count >= count { return true }
            if Date() >= end { return false }
            Thread.sleep(forTimeInterval: 0.1)
        }
    }
}

/// Something the app tells the test because the screen does not show it (`TestWindows.tell`). Created before the step that
/// causes it; unlike `XCTDarwinNotificationExpectation` it can be asked again and again while the test looks at the screen.
final class AppEvent {
    private var token: Int32 = 0
    private(set) var happened = false

    init(_ name: String) {
        XCTAssertEqual(notify_register_check("de.linolaske.carbstock.\(name)", &token), UInt32(NOTIFY_STATUS_OK))
        _ = check() // The first question is always answered with yes.
        happened = false
    }

    deinit { notify_cancel(token) }

    func check() -> Bool {
        var new: Int32 = 0
        notify_check(token, &new)
        if new != 0 { happened = true }
        return happened
    }
}
