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
        if endlessMotionStops {
            speed = 5
            AnimationCount.watch()
        }
        if let i = arguments.firstIndex(of: "-CarbStockLook"), arguments.indices.contains(i + 1) {
            style = arguments[i + 1] == "dark" ? .dark : .light
            observe(event: "look.light") { _, _, _, _, _ in DispatchQueue.main.async { TestWindows.change(to: .light) } }
            observe(event: "look.dark") { _, _, _, _, _ in DispatchQueue.main.async { TestWindows.change(to: .dark) } }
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

    private static func observe(event: String, _ callback: @escaping CFNotificationCallback) {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, callback,
                                        "de.linolaske.carbstock.\(event)" as CFString, nil, .deliverImmediately)
    }

    /// The Darwin notification `de.linolaske.carbstock.lose-animation` loses the end of an animation, for the test of `AnimationCount`.
    fileprivate static func observeLostAnimation() {
        observe(event: "lose-animation") { _, _, _, _, _ in DispatchQueue.main.async { AnimationCount.lose() } }
    }

    private static func change(to new: UIUserInterfaceStyle) {
        style = new
        for scene in UIApplication.shared.connectedScenes {
            for window in (scene as? UIWindowScene)?.windows ?? [] { window.overrideUserInterfaceStyle = new }
        }
    }
}

/// XCTest counts the starts and ends of UIView animations inside the app and waits until as many ended as started. Now and
/// then an end gets lost (Xcode 27.3, tapping a filled field right after a row changed): from then on it waits 60 s before
/// every further step, up to 17 minutes in one test. This watches the count: when it stays above zero for three seconds
/// although no layer is moving, the missing ends are counted.
@MainActor private enum AnimationCount {
    private typealias Ask = @convention(c) (AnyClass, Selector) -> Bool
    private typealias Tell = @convention(c) (AnyClass, Selector) -> Void
    private static var stuck = 0

    static func watch() {
        TestWindows.observeLostAnimation()
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { check() } }
    }

    static func lose() { method("animationDidStart", Tell.self).map { $0.call($0.type, $0.name) } }

    private static func check() {
        guard inProgress, !isMoving else { stuck = 0; return }
        stuck += 1
        guard stuck >= 3, let end = method("animationDidStop", Tell.self) else { return }
        for _ in 0..<100 where inProgress { end.call(end.type, end.name) }
        stuck = 0
    }

    private static var inProgress: Bool { method("isAnimationInProgress", Ask.self).map { $0.call($0.type, $0.name) } ?? false }

    /// The class is loaded into the app by XCTest shortly after the start.
    private static func method<F>(_ name: String, _: F.Type) -> (call: F, type: AnyClass, name: Selector)? {
        let selector = NSSelectorFromString(name)
        guard let type: AnyClass = NSClassFromString("XCTAnimationsIdleNotifier"), let method = class_getClassMethod(type, selector) else { return nil }
        return (unsafeBitCast(method_getImplementation(method), to: F.self), type, selector)
    }

    /// Whether an animation with an end is on any layer. The blinking cursor and the glass of the tab bar have none.
    private static var isMoving: Bool {
        func moves(_ layer: CALayer) -> Bool {
            (layer.animationKeys() ?? []).contains { key in
                guard let animation = layer.animation(forKey: key) else { return false }
                return animation.duration.isFinite && animation.repeatCount.isFinite && animation.repeatCount < 1e6
            } || (layer.sublayers ?? []).contains(where: moves)
        }
        return UIApplication.shared.connectedScenes.contains { scene in
            ((scene as? UIWindowScene)?.windows ?? []).contains { moves($0.layer) }
        }
    }
}
#endif
