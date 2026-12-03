import CarbStockCore
import CloudKit
import Foundation
import Observation
import Synchronization

// Gemeinsamer Produktkatalog in der öffentlichen CloudKit-Datenbank (Karte „Produktkatalog“, Maintainer-Entscheidung 02.12.2026).
// Abfrage nur auf Knopfdruck (nur die Barcode-Nummer), Beitragen nur nach ausdrücklicher Handlung. Beiträge (`CatalogSubmission`)
// sind nicht öffentlich; gelesen wird nur, was der Prüfer veröffentlicht hat (`CatalogEntry`). Fehlt der Satztyp (z. B. in
// Production, solange das Schema nicht dort ist) oder fehlt das Netz, gilt der Katalog als nicht erreichbar: Open Food Facts folgt.

/// iCloud-Konto aus Sicht des Beitragens (`CKAccountStatus`). Lesen geht in jedem Fall.
enum CatalogAccount: Equatable, Sendable {
    case available
    /// Nicht angemeldet, oder iCloud ist für CarbStock ausgeschaltet.
    case noAccount
    /// Bildschirmzeit, Kinderkonto oder Geräteverwaltung sperrt iCloud.
    case restricted
    /// Angemeldet, aber gerade nicht bereit (meist: Passwort neu bestätigen).
    case temporarilyUnavailable
    /// Ließ sich nicht prüfen (z. B. ohne Netz).
    case unknown
}

/// Schreibseite für Beiträge, damit Tests ohne CloudKit laufen.
protocol CatalogSubmitting: Sendable {
    func account() async -> CatalogAccount
    /// Kennung des iCloud-Nutzers; nur bei `account() == .available` sinnvoll.
    func userID() async throws -> String
    func save(_ submission: CatalogSubmission) async throws
}

struct CloudKitCatalog: ProductCatalog, CatalogSubmitting {
    private var container: CKContainer { CKContainer(identifier: Stores.cloudContainerID) }
    private var database: CKDatabase { container.publicCloudDatabase }

    static let live = CloudKitCatalog()

    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry? {
        do {
            let record = try await database.record(for: CKRecord.ID(recordName: CatalogRecord.entryRecordName(code)))
            return CatalogRecord.entry(from: Self.fields(record))
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        } catch {
            throw CatalogError.unavailable
        }
    }

    func account() async -> CatalogAccount {
        switch try? await container.accountStatus() {
        case .available: .available
        case .noAccount: .noAccount
        case .restricted: .restricted
        case .temporarilyUnavailable: .temporarilyUnavailable
        default: .unknown
        }
    }

    func userID() async throws -> String {
        try await container.userRecordID().recordName
    }

    func save(_ submission: CatalogSubmission) async throws {
        let id = CKRecord.ID(recordName: CatalogRecord.submissionRecordName(submission.barcode, contributor: submission.contributor))
        // Ein zweiter Beitrag derselben Person ersetzt den ersten.
        let record = (try? await database.record(for: id)) ?? CKRecord(recordType: "CatalogSubmission", recordID: id)
        for (key, value) in CatalogRecord.fields(for: submission) { record[key] = value as? CKRecordValue }
        if submission.brand == nil { record["brand"] = nil }
        do { _ = try await database.save(record) } catch { throw CatalogError.unavailable }
    }

    static func fields(_ record: CKRecord) -> [String: any Sendable] {
        var out: [String: any Sendable] = [:]
        for key in record.allKeys() {
            switch record[key] {
            case let v as String: out[key] = v
            case let v as Double: out[key] = v
            case let v as Int: out[key] = v
            case let v as NSNumber: out[key] = v.intValue
            case let v as Date: out[key] = v
            default: break
            }
        }
        return out
    }
}

/// Wohin „Zum Katalog beitragen“ sendet; `nil` ohne CloudKit im Build (dann gibt es den Abschnitt nicht).
enum CatalogAccess {
    static let submitter: (any CatalogSubmitting)? = {
        #if DEBUG
        let process = ProcessInfo.processInfo
        if let stub = TestCatalog(process.environment) { return stub }
        if process.arguments.contains("-CarbStockInMemory") { return nil }
        #endif
        return Stores.cloudKitEnabledInBuild ? CloudKitCatalog.live : nil
    }()
}

#if DEBUG
/// Nachgestellte Katalog-Datenbank für UI-Tests, nie CloudKit.
/// `CarbStockCatalog`: `down` (nicht erreichbar) oder `Name|Marke|Einheit|Portion|Kohlenhydrate|Bestätigungen` mit Einheit
/// `piece`/`gram` (veröffentlichter Eintrag, gilt für jeden Barcode); sonst kein Eintrag.
/// `CarbStockCatalogAccount`: Kontostand je Prüfung, z. B. `noaccount,available` (`available`, `noaccount`, `restricted`,
/// `temporarilyunavailable`, `unknown`). `CarbStockCatalogSubmit`: Ausgang je Beitrag, z. B. `fail,ok`. Bei beiden gilt der
/// letzte Wert weiter. `CarbStockCatalogDelayMs`: Wartezeit je Abfrage, `CarbStockCatalogSubmitDelayMs` je Beitrag.
final class TestCatalog: ProductCatalog, CatalogSubmitting {
    private let entry: String
    private let delayMs: Int
    private let submitDelayMs: Int
    private let accounts: Mutex<[String]>
    private let outcomes: Mutex<[String]>

    init?(_ environment: [String: String]) {
        let keys = ["CarbStockCatalog", "CarbStockCatalogSubmit", "CarbStockCatalogAccount"]
        guard keys.contains(where: { environment[$0] != nil }) else { return nil }
        entry = environment["CarbStockCatalog"] ?? ""
        delayMs = environment["CarbStockCatalogDelayMs"].flatMap(Int.init) ?? 0
        submitDelayMs = environment["CarbStockCatalogSubmitDelayMs"].flatMap(Int.init) ?? 0
        func list(_ key: String, _ fallback: String) -> [String] {
            (environment[key] ?? fallback).split(separator: ",").map(String.init)
        }
        accounts = Mutex(list("CarbStockCatalogAccount", "available"))
        outcomes = Mutex(list("CarbStockCatalogSubmit", "ok"))
    }

    private static func next(_ list: borrowing Mutex<[String]>, _ fallback: String) -> String {
        list.withLock { $0.count > 1 ? $0.removeFirst() : ($0.first ?? fallback) }
    }

    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry? {
        try await Task.sleep(for: .milliseconds(delayMs))
        if entry == "down" { throw CatalogError.unavailable }
        let parts = entry.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 6 else { return nil }
        return CatalogRecord.entry(from: [
            "barcode": code.digits, "name": parts[0], "brand": parts[1], "baseUnit": parts[2],
            "portionAmount": Double(parts[3]) ?? 0, "carbsPerPortionG": Double(parts[4]) ?? 0,
            "confirmations": Int(parts[5]) ?? 0,
        ])
    }

    func account() async -> CatalogAccount {
        switch Self.next(accounts, "available") {
        case "available": .available
        case "noaccount": .noAccount
        case "restricted": .restricted
        case "temporarilyunavailable": .temporarilyUnavailable
        default: .unknown
        }
    }

    func userID() async throws -> String { "ui-test-user" }

    func save(_ submission: CatalogSubmission) async throws {
        try await Task.sleep(for: .milliseconds(submitDelayMs))
        if Self.next(outcomes, "ok") == "fail" { throw CatalogError.unavailable }
    }
}
#endif

/// Kein Katalog (Tests, Läufe ohne CloudKit).
struct NoCatalog: ProductCatalog {
    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry? { nil }
}

/// Zustand von „Zum Katalog beitragen“. Konto und Vollständigkeit werden vor dem Knopf geprüft (`check`), damit niemand
/// erst bestätigt und dann hört, dass es nicht geht.
@MainActor @Observable
final class CatalogContributionModel {
    enum State: Equatable, Sendable {
        case checking, ready, sending, sent, failed
        case blocked(CatalogAccount)
        case incomplete([CatalogSubmission.Missing])
    }
    private(set) var state = State.checking

    func check(_ product: ProductInfo, using submitter: any CatalogSubmitting) async {
        if state == .sent || state == .sending { return }
        let missing = CatalogSubmission.missing(in: product)
        guard missing.isEmpty else {
            state = .incomplete(missing)
            return
        }
        let account = await submitter.account()
        if account != .available {
            state = .blocked(account)
        } else if state != .failed {
            state = .ready
        }
    }

    func contribute(_ product: ProductInfo, using submitter: any CatalogSubmitting, now: Date = .now) async {
        guard CatalogSubmission.missing(in: product).isEmpty else {
            state = .incomplete(CatalogSubmission.missing(in: product))
            return
        }
        state = .sending
        let account = await submitter.account()
        guard account == .available else {
            state = .blocked(account)
            return
        }
        do {
            let user = try await submitter.userID()
            guard let submission = CatalogSubmission(product: product, contributor: CatalogRecord.pseudonym(forUserID: user),
                                                     submittedAt: now) else {
                state = .failed
                return
            }
            try await submitter.save(submission)
            state = .sent
        } catch {
            state = .failed
        }
    }

    /// Hinweis statt des Knopfs, mit dem Weg, der hilft.
    static func hint(for account: CatalogAccount) -> String {
        switch account {
        case .available: ""
        case .noAccount:
            "Zum Beitragen braucht CarbStock iCloud. Öffne Einstellungen, tippe oben auf deinen Namen (oder „Anmelden“) und dann auf iCloud. Dort unter „In iCloud gesichert“ → „Alle anzeigen“ CarbStock einschalten."
        case .restricted:
            "Auf diesem iPhone ist iCloud eingeschränkt, etwa durch Bildschirmzeit, ein Kinderkonto oder eine Geräteverwaltung. Aufheben kann das nur, wer die Einschränkung eingerichtet hat. Vorschläge aus dem Katalog abrufen geht trotzdem."
        case .temporarilyUnavailable:
            "iCloud ist gerade nicht bereit, meist weil das Passwort neu bestätigt werden muss. Öffne Einstellungen, tippe oben auf deinen Namen und folge dem Hinweis dort. Dann hier „Erneut prüfen“."
        case .unknown:
            "Ob du beitragen kannst, lässt sich gerade nicht prüfen, vielleicht fehlt das Netz. Versuch es gleich noch einmal."
        }
    }

    static func hint(for missing: [CatalogSubmission.Missing]) -> String {
        let names = missing.map { m -> String in
            switch m {
            case .barcode: "Barcode"
            case .name: "Name"
            case .portion: "Portionsgröße"
            case .carbs: "Kohlenhydrate"
            }
        }
        return "Zum Beitragen fehlt noch: \(names.formatted(.list(type: .and).locale(Locale(identifier: "de_DE")))). Ergänze es oben, dann geht es."
    }

    /// Was gesendet wird, mit den echten Werten (Bestätigungsdialog).
    static func preview(of product: ProductInfo) -> String? {
        guard let s = CatalogSubmission(product: product, contributor: "", submittedAt: .distantPast) else { return nil }
        let g = ProductBarcodeSection.grams
        var lines = ["Barcode \(s.barcode.digits)", "„\(s.name)“"]
        if let brand = s.brand { lines.append("Marke „\(brand)“") }
        lines.append(s.baseUnit == .piece ? "\(g(s.carbsPerPortionG)) Kohlenhydrate je Stück"
                                          : "\(g(s.carbsPerPortionG)) Kohlenhydrate je Portion von \(g(s.portionAmount))")
        return lines.joined(separator: "\n")
    }
}
