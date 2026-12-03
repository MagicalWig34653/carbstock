import CarbStockCore
import CloudKit
import Foundation
import Observation
import Synchronization

// Gemeinsamer Produktkatalog in der öffentlichen CloudKit-Datenbank (Karte „Produktkatalog“, Maintainer-Entscheidung 02.12.2026).
// Abfrage nur auf Knopfdruck (nur die Barcode-Nummer), Beitragen nur nach ausdrücklicher Handlung. Beiträge (`CatalogSubmission`)
// sind nicht öffentlich; gelesen wird nur, was der Prüfer veröffentlicht hat (`CatalogEntry`). Fehlt der Satztyp (z. B. in
// Production, solange das Schema nicht dort ist) oder fehlt das Netz, gilt der Katalog als nicht erreichbar: Open Food Facts folgt.

/// Schreibseite für Beiträge, damit Tests ohne CloudKit laufen.
protocol CatalogSubmitting: Sendable {
    /// Kennung des iCloud-Nutzers; `nil` ohne Konto.
    func userID() async throws -> String?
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

    func userID() async throws -> String? {
        guard try await container.accountStatus() == .available else { return nil }
        return try await container.userRecordID().recordName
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
/// `CarbStockCatalog`: `down` (nicht erreichbar) oder `Name|Marke|Portion|Kohlenhydrate|Bestätigungen` (veröffentlichter
/// Eintrag, gilt für jeden Barcode); sonst kein Eintrag. `CarbStockCatalogSubmit`: Ausgang je Beitrag, z. B. `noaccount,fail,ok`;
/// der letzte Wert gilt weiter. `CarbStockCatalogDelayMs`: Wartezeit je Abfrage (Ladezustand sichtbar machen).
final class TestCatalog: ProductCatalog, CatalogSubmitting {
    private let entry: String
    private let delayMs: Int
    /// Offene Ausgänge und ob der laufende Beitrag beim Sichern scheitert.
    private let state: Mutex<(outcomes: [String], failNextSave: Bool)>

    init?(_ environment: [String: String]) {
        guard environment["CarbStockCatalog"] != nil || environment["CarbStockCatalogSubmit"] != nil else { return nil }
        entry = environment["CarbStockCatalog"] ?? ""
        delayMs = environment["CarbStockCatalogDelayMs"].flatMap(Int.init) ?? 0
        let outcomes = (environment["CarbStockCatalogSubmit"] ?? "ok").split(separator: ",").map(String.init)
        state = Mutex((outcomes, false))
    }

    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry? {
        try await Task.sleep(for: .milliseconds(delayMs))
        if entry == "down" { throw CatalogError.unavailable }
        let parts = entry.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 5 else { return nil }
        return CatalogRecord.entry(from: [
            "barcode": code.digits, "name": parts[0], "brand": parts[1], "portionAmount": Double(parts[2]) ?? 0,
            "carbsPerPortionG": Double(parts[3]) ?? 0, "confirmations": Int(parts[4]) ?? 0,
        ])
    }

    func userID() async throws -> String? {
        let outcome = state.withLock { s in
            let next = s.outcomes.count > 1 ? s.outcomes.removeFirst() : (s.outcomes.first ?? "ok")
            s.failNextSave = next == "fail"
            return next
        }
        return outcome == "noaccount" ? nil : "ui-test-user"
    }

    func save(_ submission: CatalogSubmission) async throws {
        if state.withLock({ $0.failNextSave }) { throw CatalogError.unavailable }
    }
}
#endif

/// Kein Katalog (Tests, Läufe ohne CloudKit).
struct NoCatalog: ProductCatalog {
    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry? { nil }
}

/// Zustand von „Zum Katalog beitragen“.
@MainActor @Observable
final class CatalogContributionModel {
    enum State: Equatable, Sendable { case idle, sending, sent, needsAccount, invalid, failed }
    private(set) var state = State.idle

    func contribute(_ product: ProductInfo, using submitter: any CatalogSubmitting, now: Date = .now) async {
        guard let raw = product.barcode, let code = try? Barcode(raw),
              !product.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              product.portionAmount > 0, product.carbsPerPortionG > 0 else {
            state = .invalid
            return
        }
        state = .sending
        do {
            guard let user = try await submitter.userID() else {
                state = .needsAccount
                return
            }
            try await submitter.save(CatalogSubmission(
                barcode: code, contributor: CatalogRecord.pseudonym(forUserID: user), name: product.name, brand: product.brand,
                portionAmount: product.portionAmount, carbsPerPortionG: product.carbsPerPortionG, submittedAt: now))
            state = .sent
        } catch {
            state = .failed
        }
    }

    func reset() { state = .idle }
}
