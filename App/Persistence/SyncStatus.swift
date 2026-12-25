import CloudKit
import CoreData
import Foundation
import Observation

/// Zustand des iCloud-Kontos, losgelöst von CloudKit, damit die Darstellung ohne Konto testbar ist (Spec 9.5, AC-S2).
enum AccountState: Equatable, Sendable {
    case notChecked, available, noAccount, restricted, temporarilyUnavailable, unknown

    init(_ status: CKAccountStatus) {
        switch status {
        case .available: self = .available
        case .noAccount: self = .noAccount
        case .restricted: self = .restricted
        case .temporarilyUnavailable: self = .temporarilyUnavailable
        case .couldNotDetermine: self = .unknown
        @unknown default: self = .unknown
        }
    }
}

/// Was die Einstellungen zum Abgleich anzeigen. Reine Funktion.
struct SyncPresentation: Equatable {
    var symbol: String
    var title: String
    var detail: String?
    var isProblem: Bool

    static func make(mode: Stores.SyncMode, account: AccountState, lastSync: Date?, lastError: String?,
                     now: Date = .now, formatter: RelativeDateTimeFormatter = .init()) -> SyncPresentation {
        switch mode {
        case .inMemory:
            return .init(symbol: "testtube.2", title: "Testmodus (nur im Speicher)", detail: nil, isProblem: false)
        case .localOnly:
            return .init(symbol: "icloud.slash", title: "Nicht synchronisiert",
                         detail: "iCloud ist in dieser Version der App nicht eingerichtet. Der Bestand bleibt auf diesem Gerät.",
                         isProblem: true)
        case .iCloud:
            switch account {
            case .noAccount:
                return .init(symbol: "icloud.slash", title: "Nicht bei iCloud angemeldet",
                             detail: "Melde dich in den iOS-Einstellungen bei iCloud an. Bis dahin bleibt alles auf diesem Gerät und wird später abgeglichen.",
                             isProblem: true)
            case .restricted:
                return .init(symbol: "exclamationmark.icloud", title: "iCloud ist eingeschränkt",
                             detail: "Auf diesem Gerät ist iCloud für Apps beschränkt (z. B. Bildschirmzeit oder Geräteverwaltung).",
                             isProblem: true)
            case .temporarilyUnavailable:
                return .init(symbol: "exclamationmark.icloud", title: "iCloud gerade nicht erreichbar",
                             detail: "Das ist meist vorübergehend. Die App versucht es später erneut.", isProblem: true)
            case .unknown:
                return .init(symbol: "exclamationmark.icloud", title: "iCloud-Status unbekannt",
                             detail: "Der Status konnte nicht ermittelt werden.", isProblem: true)
            case .notChecked, .available:
                if let lastError {
                    return .init(symbol: "exclamationmark.icloud", title: "Abgleich mit Fehler", detail: lastError, isProblem: true)
                }
                let detail = lastSync.map { "Letzte Änderung abgeglichen \(formatter.localizedString(for: $0, relativeTo: now))." }
                    ?? "Noch keine Änderung abgeglichen."
                return .init(symbol: "icloud", title: "Bestand wird über iCloud abgeglichen", detail: detail, isProblem: false)
            }
        }
    }
}

/// What the delete button really removes, depending on where the data lives.
enum DeleteHint {
    static func text(mode: Stores.SyncMode, account: AccountState) -> String {
        let base = "Löscht Vorrat, Buchungen, Einkaufsliste und Trainingsdaten auf diesem Gerät."
        let end = "Das lässt sich nicht rückgängig machen."
        guard mode == .iCloud else { return "\(base) \(end)" }
        switch account {
        case .available, .notChecked: return "\(base) Vorrat, Buchungen, Einkaufsliste und Einkaufsverlauf werden auch in deiner iCloud gelöscht. \(end)"
        default: return "\(base) Ohne Zugriff auf iCloud bleibt eine frühere Kopie in iCloud erhalten. \(end)"
        }
    }
}

/// Lives as long as the app: listens to the sync events from launch on and keeps the last result across restarts.
@MainActor @Observable
final class SyncMonitor {
    private(set) var account: AccountState = .notChecked
    private(set) var lastSync: Date?
    private(set) var lastError: String?

    /// Set once the container exists; the observer is registered before that so no early event is missed.
    var mode: Stores.SyncMode = .inMemory

    private static let lastSyncKey = "sync.lastSync"
    private static let failedKey = "sync.lastFailed"
    private static let failureText = "Der letzte Abgleich ist fehlgeschlagen. Die App versucht es später erneut. Prüfe deine Internetverbindung und den freien iCloud-Speicher."

    private let defaults: UserDefaults
    @ObservationIgnored private var observer: NSObjectProtocol?
    #if DEBUG
    /// UI tests only: show an iCloud state that an unsigned simulator build cannot reach.
    @ObservationIgnored private var preview: String?
    #endif

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        lastSync = defaults.object(forKey: Self.lastSyncKey) as? Date
        lastError = defaults.bool(forKey: Self.failedKey) ? Self.failureText : nil
        observer = NotificationCenter.default.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification,
                                                          object: nil, queue: .main) { [weak self] note in
            let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event
            guard let finished = event?.endDate else { return }
            let failed = event?.error != nil
            let countsAsSync = event?.type != .setup
            Task { @MainActor [weak self] in
                self?.record(finished: finished, failed: failed, countsAsSync: countsAsSync)
            }
        }
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-CarbStockSyncPreview"), i + 1 < args.count { preview = args[i + 1] }
        #endif
    }

    func record(finished: Date, failed: Bool, countsAsSync: Bool) {
        // A successful setup syncs nothing: only a real import or export clears an earlier failure.
        guard failed || countsAsSync else { return }
        lastError = failed ? Self.failureText : nil
        defaults.set(failed, forKey: Self.failedKey)
        if !failed {
            lastSync = finished
            defaults.set(finished, forKey: Self.lastSyncKey)
        }
    }

    func refreshAccount() async {
        guard mode == .iCloud else { return }
        #if DEBUG
        if preview != nil { return }
        #endif
        account = AccountState((try? await CKContainer(identifier: Stores.cloudContainerID).accountStatus()) ?? .couldNotDetermine)
    }

    /// Mode and account as shown, including the DEBUG preview.
    var shown: (mode: Stores.SyncMode, account: AccountState, lastSync: Date?) {
        #if DEBUG
        switch preview {
        case "active": return (.iCloud, .available, .now.addingTimeInterval(-7200))
        case "noAccount": return (.iCloud, .noAccount, nil)
        default: break
        }
        #endif
        return (mode, account, lastSync)
    }

    var presentation: SyncPresentation {
        let state = shown
        return .make(mode: state.mode, account: state.account, lastSync: state.lastSync, lastError: lastError)
    }

    var deleteHint: String { DeleteHint.text(mode: shown.mode, account: shown.account) }
}
