#if DEBUG
import Foundation
import Synchronization
import UIKit

/// Keeps the stubbed answers of UI tests waiting until the test lets them go (`CarbStockHold`: path of a file, one byte per
/// answer that may leave, in the order of the requests). Every answer that left adds a byte to `<path>.done`. With a fixed
/// delay the loading state was over too early on a slow machine, and every run waited for the whole delay.
struct TestHold: Sendable {
    private static let requests = Mutex(0)
    private let path: String

    init?(_ environment: [String: String]) {
        guard let path = environment["CarbStockHold"] else { return nil }
        self.path = path
    }

    private func size(_ path: String) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int) ?? 0
    }

    func wait() async throws {
        let mine = Self.requests.withLock { $0 += 1; return $0 }
        while size(path) < mine { try await Task.sleep(for: .milliseconds(50)) }
        try Data(repeating: 0x2e, count: mine).write(to: URL(fileURLWithPath: path + ".done"))
    }
}

/// How the windows behave under UI tests.
/// `-CarbStockFastTransitions`: animations run at several times the speed, so a test waits less for the app to come to
/// rest. Every transition still takes place. The endless seam of `SeamProgress` stands still as with reduced motion: when a
/// field was tapped while it ran, XCTest now and then waited 60 s before every further step for animations to end.
/// `-CarbStockLook light|dark`: the look at the start; the Darwin notification `de.linolaske.carbstock.look.<look>` changes it
/// while the app runs. `XCUIDevice.appearance` has no effect with Xcode 27.3, the tests named "Dark" ran in the light.
@MainActor enum TestWindows {
    private static var style = UIUserInterfaceStyle.unspecified
    private static var speed: Float = 1
    nonisolated static let endlessMotionStops = ProcessInfo.processInfo.arguments.contains("-CarbStockFastTransitions")

    static func applyIfRequested(_ arguments: [String]) {
        if endlessMotionStops { speed = 5 }
        if let i = arguments.firstIndex(of: "-CarbStockLook"), arguments.indices.contains(i + 1) {
            style = arguments[i + 1] == "dark" ? .dark : .light
            observe("light") { _, _, _, _, _ in DispatchQueue.main.async { TestWindows.change(to: .light) } }
            observe("dark") { _, _, _, _, _ in DispatchQueue.main.async { TestWindows.change(to: .dark) } }
        }
        guard speed != 1 || style != .unspecified else { return }
        NotificationCenter.default.addObserver(forName: UIWindow.didBecomeVisibleNotification, object: nil, queue: .main) { note in
            let window = note.object as? UIWindow
            MainActor.assumeIsolated {
                window?.layer.speed = speed
                window?.overrideUserInterfaceStyle = style
            }
        }
    }

    /// Tells a waiting UI test (`XCTDarwinNotificationExpectation`) about something the screen does not show.
    static func tell(_ event: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             .init("de.linolaske.carbstock.\(event)" as CFString), nil, nil, true)
    }

    private static func observe(_ look: String, _ callback: @escaping CFNotificationCallback) {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, callback,
                                        "de.linolaske.carbstock.look.\(look)" as CFString, nil, .deliverImmediately)
    }

    private static func change(to new: UIUserInterfaceStyle) {
        style = new
        for scene in UIApplication.shared.connectedScenes {
            for window in (scene as? UIWindowScene)?.windows ?? [] { window.overrideUserInterfaceStyle = new }
        }
    }
}
#endif
