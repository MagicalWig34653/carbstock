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
    /// Launch argument that runs the transitions of the app faster (DEBUG builds only). They still take place.
    static let fastTransitions = "-CarbStockFastTransitions"

    /// Waits until two pictures in a row are the same, at most `limit` seconds, and returns the last one.
    @discardableResult func settled(limit: TimeInterval = 1.5) -> XCUIScreenshot {
        let end = Date().addingTimeInterval(limit)
        var last = screenshot()
        while Date() < end {
            Thread.sleep(forTimeInterval: 0.15)
            let next = screenshot()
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

    /// The look a run starts in.
    static func setLook() { XCUIDevice.shared.appearance = look == "dark" ? .dark : .light }

    static func take(_ app: XCUIApplication, _ name: String) throws {
        guard folder != nil else { return }
        try write(app, name)
        guard look == "both" else { return }
        // Switching takes two seconds, so the run goes on in the other look and the next picture switches back.
        XCUIDevice.shared.appearance = XCUIDevice.shared.appearance == .dark ? .light : .dark
        try write(app, name)
    }

    private static func write(_ app: XCUIApplication, _ name: String) throws {
        guard let folder else { return }
        let look = XCUIDevice.shared.appearance == .dark ? "dark" : "light"
        try app.settled().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name)-\(look).png"))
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
