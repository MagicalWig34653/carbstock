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

/// `-CarbStockFastTransitions`: the windows run their animations at several times the speed, so a UI test waits less for the
/// app to come to rest. Every transition still takes place.
enum TestTransitions {
    @MainActor static func applyIfRequested(_ arguments: [String]) {
        guard arguments.contains("-CarbStockFastTransitions") else { return }
        NotificationCenter.default.addObserver(forName: UIWindow.didBecomeVisibleNotification, object: nil, queue: .main) { note in
            let window = note.object as? UIWindow
            MainActor.assumeIsolated { window?.layer.speed = 5 }
        }
    }
}
#endif
