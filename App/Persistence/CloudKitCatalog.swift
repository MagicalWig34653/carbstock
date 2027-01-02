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
    /// Speichert den Beitrag; lag der eigene frühere unter einem anderen Barcode (`previous`), wird jener zurückgezogen.
    func save(_ submission: CatalogSubmission, replacing previous: Barcode?) async throws
}

struct CloudKitCatalog: ProductCatalog, CatalogSubmitting {
    private var container: CKContainer { CKContainer(identifier: Stores.cloudContainerID) }
    private var database: CKDatabase { container.publicCloudDatabase }

    static let live = CloudKitCatalog()

    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry? {
        try await published(code).flatMap(CatalogRecord.entry(from:))
    }

    func suggestion(for code: Barcode) async throws -> ProductSuggestion? {
        try await published(code).flatMap(CatalogRecord.suggestion(from:))
    }

    private func published(_ code: Barcode) async throws -> [String: any Sendable]? {
        do {
            do {
                let record = try await database.record(for: CKRecord.ID(recordName: CatalogRecord.entryRecordName(code)))
                return Self.fields(record)
            } catch let error as CKError where error.code == .unknownItem {
                // Imported entries have generated record names (cktool cannot set one); `barcode` is queryable.
                let query = CKQuery(recordType: "CatalogEntry", predicate: NSPredicate(format: "barcode == %@", code.digits))
                let found = try await database.records(matching: query, resultsLimit: 1).matchResults.first
                return try found.map { Self.fields(try $0.1.get()) }
            }
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        } catch {
            throw CatalogError.unavailable
        }
    }

    /// Every published entry. Nothing about the user leaves the device; search and grouping happen locally.
    func all() async throws -> [CatalogItem] {
        do {
            var items: [CatalogItem] = []
            var page = try await database.records(matching: CKQuery(recordType: "CatalogEntry", predicate: NSPredicate(value: true)),
                                                  resultsLimit: CKQueryOperation.maximumResults)
            while true {
                for (id, result) in page.matchResults {
                    if case .success(let record) = result, let item = CatalogItem(id: id.recordName, fields: Self.fields(record)) {
                        items.append(item)
                    }
                }
                guard let cursor = page.queryCursor else { return items }
                page = try await database.records(continuingMatchFrom: cursor, resultsLimit: CKQueryOperation.maximumResults)
            }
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

    /// Ein neuer Beitrag derselben Person ersetzt den alten: gleicher Barcode → derselbe Datensatz wird überschrieben; Barcode
    /// geändert → erst den alten Datensatz löschen (Recht `_creator`), dann den neuen speichern. Diese Reihenfolge hält die Meldung
    /// ehrlich: Schlägt etwas fehl, ist der neue Beitrag nicht gespeichert („nicht geklappt“), und ein neuer Versuch holt beides
    /// nach. Ein schon fehlender alter Datensatz gilt als zurückgezogen.
    func save(_ submission: CatalogSubmission, replacing previous: Barcode?) async throws {
        let ids = Self.recordIDs(for: submission, replacing: previous)
        do {
            if !ids.delete.isEmpty {
                let (_, deleted) = try await database.modifyRecords(saving: [], deleting: ids.delete, atomically: false)
                guard Self.withdrawn(deleted) else { throw CatalogError.unavailable }
            }
            let record = (try? await database.record(for: ids.save)) ?? CKRecord(recordType: "CatalogSubmission", recordID: ids.save)
            for (key, value) in CatalogRecord.fields(for: submission) { record[key] = value as? CKRecordValue }
            if submission.brand == nil { record["brand"] = nil }
            if submission.flavor == nil { record["flavor"] = nil }
            if submission.category == nil { record["category"] = nil }
            if submission.sodiumPerPortionMg == nil { record["sodiumPerPortionMg"] = nil }
            if !submission.hasBicarbonate { record["hasBicarbonate"] = nil }
            if submission.caffeinePerPortionMg == nil { record["caffeinePerPortionMg"] = nil }
            _ = try await database.save(record)
        } catch {
            throw CatalogError.unavailable
        }
    }

    static func recordIDs(for submission: CatalogSubmission, replacing previous: Barcode?) -> (save: CKRecord.ID, delete: [CKRecord.ID]) {
        let write = CatalogRecord.submissionWrite(submission, replacing: previous)
        return (CKRecord.ID(recordName: write.save), write.withdraw.map { [CKRecord.ID(recordName: $0)] } ?? [])
    }

    /// Alte Beiträge sind weg: gelöscht oder schon vorher nicht mehr da.
    static func withdrawn(_ results: [CKRecord.ID: Result<Void, any Error>]) -> Bool {
        results.values.allSatisfy { result in
            if case .failure(let error) = result { return (error as? CKError)?.code == .unknownItem }
            return true
        }
    }

    static func fields(_ record: CKRecord) -> [String: any Sendable] {
        var out: [String: any Sendable] = [:]
        for key in record.allKeys() {
            switch record[key] {
            case let v as String: out[key] = v
            case let v as Date: out[key] = v
            // Every number arrives as `NSNumber`, which also casts to `Double`: keep whole numbers whole.
            case let v as NSNumber: out[key] = CFNumberIsFloatType(v) ? v.doubleValue as any Sendable : v.intValue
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
/// `CarbStockCatalog`: `down` (nicht erreichbar) oder `Name|Marke|Einheit|Portion|Kohlenhydrate|Bestätigungen[|Geschmack[|Natrium[|bicarb[|Koffein]]]]` mit Einheit
/// `piece`/`gram` (veröffentlichter Eintrag, gilt für jeden Barcode); sonst kein Eintrag.
/// `CarbStockCatalogList`: entries for browsing, separated by `;`, each
/// `Brand|Name|Flavour|category|unit|portion|carbs|sodium|caffeine|barcode|protein[|packColor|flavorColor]`
/// (empty = missing); `down` fails.
/// `CarbStockCatalogAccount`: Kontostand je Prüfung, z. B. `noaccount,available` (`available`, `noaccount`, `restricted`,
/// `temporarilyunavailable`, `unknown`). `CarbStockCatalogSubmit`: Ausgang je Beitrag, z. B. `fail,ok`. Bei beiden gilt der
/// letzte Wert weiter. `CarbStockCatalogHeld`, `CarbStockCatalogSubmitHeld`, `CarbStockCatalogAccountHeld`: Die Antwort auf
/// Abfrage, Beitrag, Kontoprüfung wartet, bis der Test sie freigibt (`TestHold`). `CarbStockCatalogRemember=fail`: Vermerken am Produkt schlägt fehl.
final class TestCatalog: ProductCatalog, CatalogSubmitting {
    private let entry: String
    private let browseList: String
    private let hold: TestHold?
    private let submitHold: TestHold?
    private let accountHold: TestHold?
    private let accounts: Mutex<[String]>
    private let outcomes: Mutex<[String]>
    /// Vermerken eines gesendeten Beitrags am Produkt schlägt fehl (Hinweis „Gesendet, aber am Produkt nicht vermerkt“).
    let failsToRemember: Bool
    struct RememberFailed: Error {}

    init?(_ environment: [String: String]) {
        let keys = ["CarbStockCatalog", "CarbStockCatalogSubmit", "CarbStockCatalogAccount", "CarbStockCatalogList"]
        guard keys.contains(where: { environment[$0] != nil }) else { return nil }
        entry = environment["CarbStockCatalog"] ?? ""
        browseList = environment["CarbStockCatalogList"] ?? ""
        func held(_ key: String) -> TestHold? { environment[key] == nil ? nil : TestHold(environment) }
        hold = held("CarbStockCatalogHeld")
        submitHold = held("CarbStockCatalogSubmitHeld")
        accountHold = held("CarbStockCatalogAccountHeld")
        failsToRemember = environment["CarbStockCatalogRemember"] == "fail"
        func list(_ key: String, _ fallback: String) -> [String] {
            (environment[key] ?? fallback).split(separator: ",").map(String.init)
        }
        accounts = Mutex(list("CarbStockCatalogAccount", "available"))
        outcomes = Mutex(list("CarbStockCatalogSubmit", "ok"))
    }

    private static func next(_ list: borrowing Mutex<[String]>, _ fallback: String) -> String {
        list.withLock { $0.count > 1 ? $0.removeFirst() : ($0.first ?? fallback) }
    }

    func all() async throws -> [CatalogItem] {
        try await hold?.wait()
        if browseList == "down" { throw CatalogError.unavailable }
        return browseList.split(separator: ";").enumerated().compactMap { index, row in
            let parts = row.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 11 || parts.count == 13 else { return nil }
            var fields: [String: any Sendable] = ["brand": parts[0], "name": parts[1], "flavor": parts[2], "category": parts[3],
                                                  "baseUnit": parts[4], "barcode": parts[9]]
            for (key, i) in [("portionAmount", 5), ("carbsPerPortionG", 6), ("sodiumPerPortionMg", 7),
                             ("caffeinePerPortionMg", 8), ("proteinPerPortionG", 10)] {
                if let value = Double(parts[i]) { fields[key] = value }
            }
            if parts.count == 13 { (fields["packColor"], fields["flavorColor"]) = (parts[11], parts[12]) }
            return CatalogItem(id: "test-\(index)", fields: fields)
        }
    }

    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry? {
        try await hold?.wait()
        if entry == "down" { throw CatalogError.unavailable }
        let parts = entry.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard (6...10).contains(parts.count) else { return nil }
        var fields: [String: any Sendable] = [:]
        if parts.count > 7, let sodium = Double(parts[7]) { fields["sodiumPerPortionMg"] = sodium }
        if parts.count > 8, parts[8] == "bicarb" { fields["hasBicarbonate"] = 1 }
        if parts.count > 9, let caffeine = Double(parts[9]) { fields["caffeinePerPortionMg"] = caffeine }
        return CatalogRecord.entry(from: fields.merging([
            "flavor": parts.count > 6 ? parts[6] : "",
            "barcode": code.digits, "name": parts[0], "brand": parts[1], "baseUnit": parts[2],
            "portionAmount": Double(parts[3]) ?? 0, "carbsPerPortionG": Double(parts[4]) ?? 0,
            "confirmations": Int(parts[5]) ?? 0,
        ]) { first, _ in first })
    }

    func account() async -> CatalogAccount {
        try? await accountHold?.wait()
        return switch Self.next(accounts, "available") {
        case "available": .available
        case "noaccount": .noAccount
        case "restricted": .restricted
        case "temporarilyunavailable": .temporarilyUnavailable
        default: .unknown
        }
    }

    func userID() async throws -> String { "ui-test-user" }

    func save(_ submission: CatalogSubmission, replacing previous: Barcode?) async throws {
        try await submitHold?.wait()
        if Self.next(outcomes, "ok") == "fail" { throw CatalogError.unavailable }
    }
}
#endif

/// Kein Katalog (Tests, Läufe ohne CloudKit).
struct NoCatalog: ProductCatalog {
    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry? { nil }
}

/// Eigener Beitrag, am Produkt gespeichert: wann, und welche Werte gesendet wurden (Fingerabdruck der Beitragsfelder).
struct CatalogContribution: Equatable, Sendable {
    let date: Date
    let values: String

    /// What an older contribution can lack.
    enum Part: CaseIterable, Sendable {
        case flavor, category, caffeine

        var title: String {
            switch self {
            case .flavor: "Geschmack"
            case .category: "Kategorie"
            case .caffeine: "Angabe zum Koffein"
            }
        }
    }

    /// The parts `values` lacks, if that is its only difference to the product today. Fewest parts first.
    static func lacking(_ values: String, of product: ProductInfo) -> [Part] {
        let candidates = Part.allCases.reduce([[Part]]([[]])) { sets, part in sets + sets.map { $0 + [part] } }
        return candidates.filter { !$0.isEmpty }.sorted { $0.count < $1.count }
            .first { Self.values(of: product, omitting: Set($0)) == values } ?? []
    }

    /// Barcode, unter dem dieser Beitrag liegt (erstes Feld des Fingerabdrucks).
    var barcode: Barcode? {
        values.split(separator: "|", omittingEmptySubsequences: false).first.flatMap { try? Barcode(String($0)) }
    }

    /// Only what a contribution contains (barcode, name, brand, unit, portion, carbs, flavour, category, sodium,
    /// bicarbonate, caffeine); nil if nothing would be sent. Missing optional values add no part. Contributions from before
    /// category and caffeine were sent no longer match, so they are offered again (`lacking`).
    static func values(of product: ProductInfo, omitting: Set<Part> = []) -> String? {
        guard let s = CatalogSubmission(product: product, contributor: "", submittedAt: .distantPast) else { return nil }
        var optional = omitting.contains(.flavor) ? [] : s.flavor.map { [$0] } ?? []
        if !omitting.contains(.category), let category = s.category { optional.append("category=\(category.rawValue)") }
        if let sodium = s.sodiumPerPortionMg { optional.append("sodium=\(sodium)") }
        if s.hasBicarbonate { optional.append("bicarbonate") }
        if !omitting.contains(.caffeine), let caffeine = s.caffeinePerPortionMg { optional.append("caffeine=\(caffeine)") }
        return ([s.barcode.digits, s.name, s.brand ?? "", s.baseUnit.rawValue, "\(s.portionAmount)", "\(s.carbsPerPortionG)"] + optional)
            .joined(separator: "|")
    }
}

/// Zustand von „Zum Katalog beitragen“. Konto und Vollständigkeit werden vor dem Knopf geprüft (`check`), damit niemand
/// erst bestätigt und dann hört, dass es nicht geht.
@MainActor @Observable
final class CatalogContributionModel {
    enum State: Equatable, Sendable {
        case checking, ready, sending, sent, failed
        case blocked(CatalogAccount)
        case incomplete([CatalogSubmission.Missing])
        /// Früher mit denselben Werten beigetragen (am Produkt gespeichert): kein erneutes Angebot.
        case contributed(Date)
    }
    private(set) var state = State.checking
    /// Früher beigetragen, seitdem haben sich die Werte geändert: Knopf heißt „Geänderte Werte beitragen“.
    private(set) var changedSince: Date?
    /// What the earlier contribution lacks, if that is all that differs.
    private(set) var lacking: [CatalogContribution.Part] = []
    /// Früher beigetragen und seitdem den Barcode geändert: der alte Barcode (der Beitrag liegt noch dort).
    private(set) var changedBarcode: String?
    /// Zuletzt gesendet, aber vor diesem Beitrag unter einem anderen Barcode: dort zurückgezogen.
    private(set) var withdrawnBarcode: String?
    /// In dieser Ansicht gesendet; neuer als der am Produkt gespeicherte Stand, der erst beim nächsten Öffnen ankommt.
    private var lastSent: CatalogContribution?
    /// Am Produkt gespeicherter eigener Beitrag (aus `check`): Ihn ersetzt der nächste.
    private var stored: CatalogContribution?
    /// Gesendet, aber am Produkt merken ging nicht: sagen statt still verschlucken (sonst bietet das Detail es später erneut an).
    private(set) var notRemembered = false

    /// Der Knopf „… beitragen“ steht da; nur dann gilt die Fußzeile „Freiwillig und nur auf Knopfdruck“.
    var offersContribution: Bool { state == .ready || state == .failed }
    /// Die Frage ist beantwortet (wird gesendet oder ist gesendet): Ein Angebot darüber entfällt.
    var isAnswered: Bool { state == .sending || state == .sent }

    /// The product the section has already checked on its own.
    private var checkedOnAppear: ProductInfo?

    /// Called each time a row of the section appears: the list creates rows only while they are on screen and would
    /// otherwise check again after every scroll. The task is not bound to the row, so scrolling away never cancels it.
    func checkOnAppear(_ product: ProductInfo, previous: CatalogContribution? = nil, using submitter: any CatalogSubmitting) {
        guard checkedOnAppear != product else { return }
        checkedOnAppear = product
        Task { await check(product, previous: previous, using: submitter) }
    }

    /// `previous`: am Produkt gespeicherter eigener Beitrag. Gleiche Werte → `.contributed`, ohne iCloud zu fragen.
    func check(_ product: ProductInfo, previous: CatalogContribution? = nil, using submitter: any CatalogSubmitting) async {
        if state == .sending { return }
        stored = previous
        let previous = lastSent ?? previous
        // Gerade gesendet und unverändert: der Dank bleibt stehen. Danach bearbeitet: wie ein früherer Beitrag behandeln.
        if state == .sent, previous?.values == CatalogContribution.values(of: product) { return }
        let missing = CatalogSubmission.missing(in: product)
        guard missing.isEmpty else {
            state = .incomplete(missing)
            return
        }
        if let previous, previous.values == CatalogContribution.values(of: product) {
            state = .contributed(previous.date)
            return
        }
        changedSince = previous?.date
        lacking = previous.map { CatalogContribution.lacking($0.values, of: product) } ?? []
        let current = try? Barcode(product.barcode ?? "")
        changedBarcode = previous?.barcode.flatMap { $0 == current ? nil : $0.digits }
        // Erneute Prüfung (nach einem Hinweis, nach Änderungen): sichtbar machen, dass etwas passiert.
        switch state {
        case .blocked, .contributed, .sent, .incomplete: state = .checking
        default: break
        }
        let account = await submitter.account()
        if account != .available {
            state = .blocked(account)
        } else if state != .failed {
            state = .ready
        }
    }

    /// Sendet nach der Bestätigung. Gibt bei Erfolg zurück, was am Produkt gespeichert wird; `store` merkt es dort.
    @discardableResult
    func contribute(_ product: ProductInfo, using submitter: any CatalogSubmitting, now: Date = .now,
                    store: (CatalogContribution) throws -> Void = { _ in }) async -> CatalogContribution? {
        guard CatalogSubmission.missing(in: product).isEmpty else {
            state = .incomplete(CatalogSubmission.missing(in: product))
            return nil
        }
        state = .sending
        let account = await submitter.account()
        guard account == .available else {
            state = .blocked(account)
            return nil
        }
        do {
            let user = try await submitter.userID()
            guard let submission = CatalogSubmission(product: product, contributor: CatalogRecord.pseudonym(forUserID: user),
                                                     submittedAt: now),
                  let values = CatalogContribution.values(of: product) else {
                state = .failed
                return nil
            }
            let replaced = (lastSent ?? stored)?.barcode
            try await submitter.save(submission, replacing: replaced)
            withdrawnBarcode = replaced.flatMap { $0 == submission.barcode ? nil : $0.digits }
            state = .sent
            let record = CatalogContribution(date: now, values: values)
            lastSent = record
            do {
                try store(record)
                notRemembered = false
            } catch {
                notRemembered = true
            }
            return record
        } catch {
            state = .failed
            return nil
        }
    }

    static func contributedText(_ date: Date) -> String {
        "Du hast dieses Produkt am \(day(date)) zum Katalog beigetragen. Beiträge werden geprüft, bevor andere sie sehen."
    }

    static func changedText(_ date: Date, previousBarcode: String? = nil, lacking: [CatalogContribution.Part] = []) -> String {
        if !lacking.isEmpty {
            let names = lacking.map(\.title).formatted(.list(type: .and).locale(Locale(identifier: "de_DE")))
            let what = lacking.count > 2 ? "alles" : lacking.count == 2 ? "beides" : lacking == [.flavor] ? "ihn" : "sie"
            return "Am \(day(date)) hast du dieses Produkt beigetragen, damals noch ohne \(names). Ein neuer Beitrag ergänzt \(what)."
        }
        if let previousBarcode {
            return "Am \(day(date)) hast du dieses Produkt mit dem Barcode \(previousBarcode) beigetragen. Seitdem hast du den "
                + "Barcode geändert. Ein neuer Beitrag ersetzt den alten."
        }
        return "Am \(day(date)) hast du dieses Produkt beigetragen. Seitdem hast du es geändert, dein Beitrag enthält noch die "
            + "alten Werte. Ein neuer Beitrag ersetzt den alten."
    }

    static func sentText(withdrawn: String?) -> String {
        let thanks = "Danke. Dein Beitrag wird geprüft und ist erst danach für andere sichtbar."
        guard let withdrawn else { return thanks }
        return thanks + " Deinen alten Beitrag mit dem Barcode \(withdrawn) hat CarbStock zurückgezogen."
    }

    private static func day(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "dd.MM.yyyy"
        return f.string(from: date)
    }

    /// Hinweis statt des Knopfs, mit dem Weg, der hilft.
    static func hint(for account: CatalogAccount) -> String {
        switch account {
        case .available: ""
        case .noAccount:
            "Zum Beitragen braucht CarbStock iCloud: Einstellungen → dein Name (oder „Anmelden“) → iCloud → „Alle anzeigen“ → CarbStock einschalten."
        case .restricted:
            "Auf diesem iPhone ist iCloud eingeschränkt, etwa durch Bildschirmzeit, ein Kinderkonto oder eine Geräteverwaltung. Aufheben kann das nur, wer die Einschränkung eingerichtet hat. Vorschläge aus dem Katalog abrufen geht trotzdem."
        case .temporarilyUnavailable:
            "iCloud ist gerade nicht bereit, meist muss das Passwort neu bestätigt werden: Einstellungen → dein Name. Danach „Erneut prüfen“."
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
            case .carbs: "Kohlenhydrate (bei 0 g mit Natrium)"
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
        if let flavor = s.flavor { lines.append("Geschmack „\(flavor)“") }
        if let category = s.category { lines.append("Kategorie „\(category.title)“") }
        lines.append(s.baseUnit == .piece ? "\(g(s.carbsPerPortionG)) Kohlenhydrate je Stück"
                                          : "\(g(s.carbsPerPortionG)) Kohlenhydrate je Portion von \(g(s.portionAmount))")
        if let sodium = s.sodiumPerPortionMg {
            lines.append("\(ProductBarcodeSection.milligrams(sodium)) Natrium je \(s.baseUnit == .piece ? "Stück" : "Portion")")
        }
        if s.hasBicarbonate { lines.append("Natriumbikarbonat (Bicarb)") }
        switch s.caffeinePerPortionMg {
        case nil: lines.append("Koffein: keine Angabe")
        case 0?: lines.append("Ohne Koffein")
        case let caffeine?:
            lines.append("\(ProductBarcodeSection.milligrams(caffeine)) Koffein je \(s.baseUnit == .piece ? "Stück" : "Portion")")
        }
        return lines.joined(separator: "\n")
    }
}
