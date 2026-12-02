import CryptoKit
import Foundation

// Gemeinsamer Produktkatalog (öffentliche CloudKit-Datenbank), Stufe 1: reine Logik. Die Datenbank steckt hinter
// `ProductCatalog`; ein Schema- oder Deploy-Eingriff ist hier nicht nötig. Keine Gesundheitsdaten, nur Produktstammdaten.

/// Ein Beitrag eines Nutzers zu einem Barcode. `contributor` ist eine undurchsichtige Kennung (kein Klarname).
public struct CatalogSubmission: Hashable, Sendable {
    public var barcode: Barcode
    public var contributor: String
    public var name: String
    public var brand: String?
    public var portionAmount: Double
    public var carbsPerPortionG: Double
    public var submittedAt: Date

    public init(barcode: Barcode, contributor: String, name: String, brand: String? = nil, portionAmount: Double,
                carbsPerPortionG: Double, submittedAt: Date) {
        self.barcode = barcode
        self.contributor = contributor
        self.name = name
        self.brand = brand
        self.portionAmount = portionAmount
        self.carbsPerPortionG = carbsPerPortionG
        self.submittedAt = submittedAt
    }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && portionAmount > 0 && carbsPerPortionG > 0
    }
}

/// Ein zusammengeführter Wert und wie viele Beitragende ihn teilen.
public struct Confirmed<Value: Hashable & Sendable>: Hashable, Sendable {
    public var value: Value
    public var confirmations: Int
    public init(value: Value, confirmations: Int) {
        self.value = value
        self.confirmations = confirmations
    }
}

public struct MergedCatalogEntry: Hashable, Sendable {
    public var barcode: Barcode
    public var name: Confirmed<String>
    public var brand: Confirmed<String>?
    public var portionAmount: Confirmed<Double>
    public var carbsPerPortionG: Confirmed<Double>
    /// Beitragende mit gültigem Beitrag (einer je Person).
    public var contributors: Int
}

public enum CatalogMerge {
    /// Je Feld gewinnt der häufigste Wert (eine Stimme je Beitragenden, zählt der jüngste Beitrag); bei Gleichstand der
    /// jüngste Beitrag. Text ohne Groß-/Kleinschreibung und Leerraum verglichen, Kohlenhydrate auf 0,1 g gerundet.
    /// Beiträge zu anderen Barcodes und ungültige Beiträge zählen nicht. Ergebnis hängt nicht von der Reihenfolge ab.
    public static func merge(_ submissions: [CatalogSubmission]) -> MergedCatalogEntry? {
        guard let code = submissions.first(where: \.isValid)?.barcode ?? submissions.first?.barcode else { return nil }
        // Reihenfolge-unabhängig: der Barcode mit den meisten gültigen Beiträgen, sonst der kleinste.
        let valid = submissions.filter(\.isValid)
        let target = Dictionary(grouping: valid, by: \.barcode.digits)
            .max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }.flatMap { $0.value.first?.barcode } ?? code
        var latest: [String: CatalogSubmission] = [:]
        for s in valid where s.barcode == target {
            if let old = latest[s.contributor], order(old, s) { latest[s.contributor] = s } else if latest[s.contributor] == nil { latest[s.contributor] = s }
        }
        let subs = Array(latest.values)
        guard !subs.isEmpty,
              let name = vote(subs, key: { Optional(textKey($0.name)) }, value: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }),
              let portion = vote(subs, key: { Optional($0.portionAmount) }, value: { $0.portionAmount }),
              let carbs = vote(subs, key: { Optional(tenth($0.carbsPerPortionG)) }, value: { $0.carbsPerPortionG })
        else { return nil }
        let brand = vote(subs, key: { $0.brand.map(textKey).flatMap { $0.isEmpty ? nil : $0 } },
                         value: { $0.brand?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" })
        return MergedCatalogEntry(barcode: target, name: name, brand: brand, portionAmount: portion,
                                  carbsPerPortionG: carbs, contributors: subs.count)
    }

    /// `a` ist älter als `b` (Gleichstand: feste Ordnung nach Kennung und Name).
    private static func order(_ a: CatalogSubmission, _ b: CatalogSubmission) -> Bool {
        (a.submittedAt, a.contributor, a.name) < (b.submittedAt, b.contributor, b.name)
    }

    private static func vote<K: Hashable, V: Hashable & Sendable>(
        _ subs: [CatalogSubmission], key: (CatalogSubmission) -> K?, value: (CatalogSubmission) -> V
    ) -> Confirmed<V>? {
        let groups = Dictionary(grouping: subs.compactMap { s in key(s).map { ($0, s) } }, by: \.0)
        let best = groups.values.map { g -> (count: Int, newest: CatalogSubmission) in
            (g.count, g.map(\.1).max(by: order)!)
        }.max { a, b in a.count != b.count ? a.count < b.count : order(a.newest, b.newest) }
        return best.map { Confirmed(value: value($0.newest), confirmations: $0.count) }
    }

    private static func textKey(_ t: String) -> String {
        t.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    private static func tenth(_ x: Double) -> Int { Int((x * 10).rounded()) }
}

// MARK: Rechte

public enum CatalogRole: Hashable, Sendable { case user, admin }

public struct CatalogActor: Hashable, Sendable {
    /// `nil`: nicht bei iCloud angemeldet.
    public var id: String?
    public var role: CatalogRole
    public init(id: String?, role: CatalogRole) {
        self.id = id
        self.role = role
    }
}

public enum CatalogAction: Hashable, Sendable {
    case read, submit
    /// Einen noch nicht veröffentlichten Beitrag lesen: nur der Ersteller und Admin (Beiträge sind nicht öffentlich).
    case readSubmission
    /// Zusammengeführten Eintrag veröffentlichen (Moderation): nur Admin.
    case publishEntry
    /// Eigenen Beitrag ändern bzw. löschen.
    case update, delete
    /// Zusammengeführten Eintrag samt allen Beiträgen löschen (Moderation).
    case deleteEntry
}

public enum CatalogPermissions {
    /// Lesen (veröffentlichte Einträge) darf jeder. Beitragen nur Angemeldete. Ändern/Löschen eines Beitrags: der Ersteller oder Admin.
    /// Ganzen Eintrag löschen: nur Admin. `owner` ist der Ersteller des betroffenen Beitrags.
    public static func allows(_ action: CatalogAction, by actor: CatalogActor, owner: String?) -> Bool {
        switch action {
        case .read: return true
        case .submit: return actor.id != nil
        case .update, .delete:
            if actor.role == .admin { return true }
            guard let id = actor.id else { return false }
            return id == owner
        case .deleteEntry, .publishEntry: return actor.role == .admin
        case .readSubmission:
            if actor.role == .admin { return true }
            guard let id = actor.id else { return false }
            return id == owner
        }
    }
}

// MARK: Scan-Reihenfolge

public enum CatalogError: Error, Sendable { case unavailable }

/// Öffentliche Datenbank. Die App liefert die CloudKit-Anbindung, Tests eine nachgestellte.
public protocol ProductCatalog: Sendable {
    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry?
}

/// Open Food Facts hinter einem Protokoll (Abruf nur auf Knopfdruck, Tests ohne Netz).
public protocol SuggestionSource: Sendable {
    func suggestion(for code: Barcode) async -> OpenFoodFacts.Result
}

public enum ScanOutcome: Equatable, Sendable {
    case own([ProductInfo])
    case catalog(MergedCatalogEntry)
    case openFoodFacts(ProductSuggestion)
    case unknown(offUnavailable: Bool)
}

/// Reihenfolge: eigener Bestand → öffentlicher Katalog → Open Food Facts → Handeingabe. Ein Ausfall des Katalogs
/// fällt auf Open Food Facts durch. Netz wird erst gefragt, wenn der Bestand nichts hat.
public struct ScanResolver: Sendable {
    let catalog: any ProductCatalog
    let openFoodFacts: any SuggestionSource
    public init(catalog: any ProductCatalog, openFoodFacts: any SuggestionSource) {
        self.catalog = catalog
        self.openFoodFacts = openFoodFacts
    }

    public func resolve(_ code: Barcode, own products: [ProductInfo]) async -> ScanOutcome {
        let mine = code.matches(in: products)
        if !mine.isEmpty { return .own(mine) }
        if let entry = try? await catalog.lookup(code) { return .catalog(entry) }
        switch await openFoodFacts.suggestion(for: code) {
        case .found(let s): return .openFoodFacts(s)
        case .notFound: return .unknown(offUnavailable: false)
        case .unavailable: return .unknown(offUnavailable: true)
        }
    }
}

/// Woher ein Vorschlag im Formular stammt.
public enum SuggestionOrigin: Equatable, Sendable { case catalog, openFoodFacts }

public enum SuggestionOutcome: Equatable, Sendable {
    case found(ProductSuggestion, source: SuggestionOrigin)
    case notFound
    case unavailable
}

extension MergedCatalogEntry {
    /// Katalogeintrag als Vorschlag zum Bestätigen (wie bei Open Food Facts).
    public var suggestion: ProductSuggestion {
        ProductSuggestion(name: name.value, brand: brand?.value, portionAmount: portionAmount.value,
                          carbsPerPortionG: carbsPerPortionG.value)
    }
}

extension ScanResolver {
    /// Abruf auf Knopfdruck im Formular (der eigene Bestand ist dort schon geprüft): erst Katalog, dann Open Food Facts.
    public func suggest(_ code: Barcode) async -> SuggestionOutcome {
        if let entry = try? await catalog.lookup(code) { return .found(entry.suggestion, source: .catalog) }
        switch await openFoodFacts.suggestion(for: code) {
        case .found(let s): return .found(s, source: .openFoodFacts)
        case .notFound: return .notFound
        case .unavailable: return .unavailable
        }
    }
}

// MARK: Moderation

public enum CatalogField: Hashable, Sendable { case name, portionAmount, carbsPerPortionG }

/// Vorschlag für den Prüfer (Maintainer oder Claude-Agent): zusammengeführter Eintrag und Auffälligkeiten.
public struct ReviewProposal: Equatable, Sendable {
    public enum Flag: Hashable, Sendable {
        /// Nur eine Person hat beigetragen.
        case singleContributor
        /// Der Gewinner hat nicht mehr als die Hälfte der Stimmen.
        case disputed(CatalogField)
        /// Gramm-Portion mit mehr Kohlenhydraten als die Portion wiegt.
        case implausibleCarbs
    }
    public var entry: MergedCatalogEntry
    public var flags: [Flag]
}

public enum CatalogModeration {
    /// Beiträge zu einem Barcode → Vorschlag zur Veröffentlichung. Veröffentlicht wird nie automatisch: das tut der Prüfer
    /// (`CatalogPermissions` `.publishEntry`) in der öffentlichen Datenbank.
    public static func proposal(for submissions: [CatalogSubmission], baseUnit: BaseUnit = .piece) -> ReviewProposal? {
        guard let entry = CatalogMerge.merge(submissions) else { return nil }
        var flags: [ReviewProposal.Flag] = []
        if entry.contributors == 1 { flags.append(.singleContributor) }
        let n = entry.contributors
        for (field, c) in [(CatalogField.name, entry.name.confirmations), (.portionAmount, entry.portionAmount.confirmations),
                           (.carbsPerPortionG, entry.carbsPerPortionG.confirmations)] where n > 1 && c * 2 <= n {
            flags.append(.disputed(field))
        }
        if baseUnit == .gram, entry.carbsPerPortionG.value > entry.portionAmount.value { flags.append(.implausibleCarbs) }
        return ReviewProposal(entry: entry, flags: flags)
    }
}

// MARK: Datensatz-Felder

/// Abbildung auf die CloudKit-Felder (`cloudkit/development-stand-*.ckdb`): reine Logik, die App legt die `CKRecord`s an.
public enum CatalogRecord {
    public static func entryRecordName(_ code: Barcode) -> String { "entry-\(code.digits)" }
    public static func submissionRecordName(_ code: Barcode, contributor: String) -> String { "\(code.digits)-\(contributor)" }

    public static func fields(for entry: MergedCatalogEntry) -> [String: any Sendable] {
        var f: [String: any Sendable] = [
            "barcode": entry.barcode.digits, "name": entry.name.value, "portionAmount": entry.portionAmount.value,
            "carbsPerPortionG": entry.carbsPerPortionG.value, "confirmations": entry.name.confirmations,
        ]
        if let brand = entry.brand { f["brand"] = brand.value }
        return f
    }

    public static func fields(for submission: CatalogSubmission) -> [String: any Sendable] {
        var f: [String: any Sendable] = [
            "barcode": submission.barcode.digits, "contributor": submission.contributor, "name": submission.name,
            "portionAmount": submission.portionAmount, "carbsPerPortionG": submission.carbsPerPortionG,
            "submittedAt": submission.submittedAt,
        ]
        if let brand = submission.brand { f["brand"] = brand }
        return f
    }

    /// Veröffentlichten Eintrag aus Feldern lesen; Unlesbares oder Unmögliches (leerer Name, Portion ≤ 0) ergibt `nil`.
    public static func entry(from fields: [String: any Sendable]) -> MergedCatalogEntry? {
        guard let raw = fields["barcode"] as? String, let code = try? Barcode(raw),
              let name = (fields["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
              let portion = fields["portionAmount"] as? Double, portion > 0,
              let carbs = fields["carbsPerPortionG"] as? Double, carbs > 0,
              let n = fields["confirmations"] as? Int, n >= 1 else { return nil }
        let brand = (fields["brand"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        return MergedCatalogEntry(barcode: code, name: .init(value: name, confirmations: n),
                                  brand: brand.map { .init(value: $0, confirmations: n) },
                                  portionAmount: .init(value: portion, confirmations: n),
                                  carbsPerPortionG: .init(value: carbs, confirmations: n), contributors: n)
    }

    /// Pseudonyme Kennung aus der iCloud-Nutzerkennung: SHA-256 mit Salz, 32 Hex-Zeichen. Nicht umkehrbar, ohne Name oder E-Mail.
    public static func pseudonym(forUserID id: String) -> String {
        SHA256.hash(data: Data("carbstock-catalog-v1:\(id)".utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
