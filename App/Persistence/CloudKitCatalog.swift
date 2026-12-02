import CarbStockCore
import CloudKit
import Foundation
import Observation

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
