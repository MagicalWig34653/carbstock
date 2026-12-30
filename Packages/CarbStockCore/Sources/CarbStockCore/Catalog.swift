import CryptoKit
import Foundation

// Gemeinsamer Produktkatalog (öffentliche CloudKit-Datenbank), Stufe 1: reine Logik. Die Datenbank steckt hinter
// `ProductCatalog`; ein Schema- oder Deploy-Eingriff ist hier nicht nötig. Keine Gesundheitsdaten, nur Produktstammdaten.

/// Ein Beitrag eines Nutzers zu einem Barcode. `contributor` ist eine undurchsichtige Kennung (kein Klarname).
/// `baseUnit` sagt, wie die Portion gemeint ist: Stück (Portion 1, Kohlenhydrate je Stück) oder Gramm (Portion in g).
public struct CatalogSubmission: Hashable, Sendable {
    public var barcode: Barcode
    public var contributor: String
    public var name: String
    public var brand: String?
    public var flavor: String?
    public var category: ProductCategory?
    public var baseUnit: BaseUnit
    public var portionAmount: Double
    public var carbsPerPortionG: Double
    /// `nil` = unknown, 0 = without electrolytes.
    public var sodiumPerPortionMg: Double?
    public var hasBicarbonate: Bool
    /// `nil` = unknown or none.
    public var caffeinePerPortionMg: Double?
    public var submittedAt: Date

    public init(barcode: Barcode, contributor: String, name: String, brand: String? = nil, flavor: String? = nil,
                category: ProductCategory? = nil, baseUnit: BaseUnit = .piece,
                portionAmount: Double, carbsPerPortionG: Double, sodiumPerPortionMg: Double? = nil,
                hasBicarbonate: Bool = false, caffeinePerPortionMg: Double? = nil, submittedAt: Date) {
        self.barcode = barcode
        self.contributor = contributor
        self.name = name
        self.brand = brand
        self.flavor = flavor
        self.category = category
        self.baseUnit = baseUnit
        self.portionAmount = portionAmount
        self.carbsPerPortionG = carbsPerPortionG
        self.sodiumPerPortionMg = sodiumPerPortionMg
        self.hasBicarbonate = hasBicarbonate
        self.caffeinePerPortionMg = caffeinePerPortionMg
        self.submittedAt = submittedAt
    }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && portionAmount > 0
            && Nutrition.isUsable(carbs: carbsPerPortionG, sodium: sodiumPerPortionMg, category: category)
    }

    /// Was einem eigenen Produkt zum Beitragen fehlt.
    public enum Missing: Hashable, Sendable { case barcode, name, portion, carbs }

    public static func missing(in product: ProductInfo) -> [Missing] {
        var list: [Missing] = []
        if (try? Barcode(product.barcode ?? "")) == nil { list.append(.barcode) }
        if product.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { list.append(.name) }
        if product.baseUnit == .gram, !(product.portionAmount > 0) { list.append(.portion) }
        if !Nutrition.isUsable(carbs: product.carbsPerPortionG, sodium: product.sodiumPerPortionMg, category: product.category) { list.append(.carbs) }
        return list
    }

    /// Beitrag aus einem eigenen Produkt: nur Produktstammdaten, nie Bestand, Preis oder Training. Stück-Produkte melden
    /// Portion 1 (ein Stück). `nil`, wenn etwas fehlt (`missing(in:)`).
    public init?(product: ProductInfo, contributor: String, submittedAt: Date) {
        guard Self.missing(in: product).isEmpty, let code = try? Barcode(product.barcode ?? "") else { return nil }
        let brand = product.brand?.trimmingCharacters(in: .whitespacesAndNewlines)
        let flavor = product.flavor?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(barcode: code, contributor: contributor, name: product.name.trimmingCharacters(in: .whitespacesAndNewlines),
                  brand: brand?.isEmpty == false ? brand : nil, flavor: flavor?.isEmpty == false ? flavor : nil,
                  category: product.category, baseUnit: product.baseUnit,
                  portionAmount: product.baseUnit == .piece ? 1 : product.portionAmount,
                  carbsPerPortionG: product.carbsPerPortionG, sodiumPerPortionMg: product.sodiumPerPortionMg,
                  hasBicarbonate: product.hasBicarbonate,
                  caffeinePerPortionMg: Self.caffeine(of: product),
                  submittedAt: submittedAt)
    }

    /// 0 = without caffeine, `nil` = not known. A gel with the switch off is without; with the switch on and no amount
    /// the amount is not known and never sent as 0.
    private static func caffeine(of product: ProductInfo) -> Double? {
        if product.category == .gel && !product.hasCaffeine { return 0 }
        return product.caffeinePerPortionMg.flatMap { $0.isFinite && ($0 > 0 || ($0 == 0 && !product.hasCaffeine)) ? $0 : nil }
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
    public var flavor: Confirmed<String>?
    public var category: Confirmed<ProductCategory>?
    /// Stück oder Gramm; Portion und Kohlenhydrate stammen nur aus Beiträgen dieser Einheit.
    public var baseUnit: Confirmed<BaseUnit>
    public var portionAmount: Confirmed<Double>
    public var carbsPerPortionG: Confirmed<Double>
    /// `nil` if nobody stated a value; contributions without one do not vote.
    public var sodiumPerPortionMg: Confirmed<Double>?
    /// Like sodium: only contributions with an amount vote.
    public var caffeinePerPortionMg: Confirmed<Double>?
    public var hasBicarbonate: Confirmed<Bool>
    /// Beitragende mit gültigem Beitrag (einer je Person).
    public var contributors: Int
    /// Set by the reviewer on a published entry; contributions never carry colours.
    public var packColor: PackColor? = nil
    public var flavorColor: PackColor? = nil
}

public enum CatalogMerge {
    /// Je Feld gewinnt der häufigste Wert (eine Stimme je Beitragenden, zählt der jüngste Beitrag); bei Gleichstand der
    /// jüngste Beitrag. Text ohne Groß-/Kleinschreibung und Leerraum verglichen, Kohlenhydrate auf 0,1 g gerundet.
    /// Beiträge zu anderen Barcodes und ungültige Beiträge zählen nicht. Ergebnis hängt nicht von der Reihenfolge ab.
    public static func merge(_ submissions: [CatalogSubmission]) -> MergedCatalogEntry? {
        guard let (target, all, unit) = electorate(submissions) else { return nil }
        let subs = all.filter { $0.baseUnit == unit.value }
        guard !subs.isEmpty,
              let name = vote(subs, key: { Optional(textKey($0.name)) }, value: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }),
              let portion = vote(subs, key: { Optional($0.portionAmount) }, value: { $0.portionAmount }),
              let carbs = vote(subs, key: { Optional(tenth($0.carbsPerPortionG)) }, value: { $0.carbsPerPortionG })
        else { return nil }
        let brand = vote(subs, key: { $0.brand.map(textKey).flatMap { $0.isEmpty ? nil : $0 } },
                         value: { $0.brand?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" })
        let flavor = vote(subs, key: { $0.flavor.map(textKey).flatMap { $0.isEmpty ? nil : $0 } },
                          value: { $0.flavor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" })
        let sodium = vote(subs, key: { $0.sodiumPerPortionMg.map { Int($0.rounded()) } },
                          value: { $0.sodiumPerPortionMg ?? 0 })
        let caffeine = vote(subs, key: { $0.caffeinePerPortionMg.map { Int($0.rounded()) } },
                            value: { $0.caffeinePerPortionMg ?? 0 })
        let category = vote(subs, key: { $0.category }, value: { $0.category ?? .gel })
        guard let bicarbonate = vote(subs, key: { Optional($0.hasBicarbonate) }, value: { $0.hasBicarbonate }) else { return nil }
        return MergedCatalogEntry(barcode: target, name: name, brand: brand, flavor: flavor, category: category, baseUnit: unit, portionAmount: portion,
                                  carbsPerPortionG: carbs, sodiumPerPortionMg: sodium, caffeinePerPortionMg: caffeine,
                                  hasBicarbonate: bicarbonate,
                                  contributors: all.count)
    }

    /// Who votes: per person the latest valid contribution for the most contributed barcode, and the unit most of them
    /// use. `merge` and `CatalogModeration` count the same contributions.
    static func electorate(_ submissions: [CatalogSubmission])
        -> (barcode: Barcode, all: [CatalogSubmission], unit: Confirmed<BaseUnit>)? {
        guard let code = submissions.first(where: \.isValid)?.barcode ?? submissions.first?.barcode else { return nil }
        // Reihenfolge-unabhängig: der Barcode mit den meisten gültigen Beiträgen, sonst der kleinste.
        let valid = submissions.filter(\.isValid)
        let target = Dictionary(grouping: valid, by: \.barcode.digits)
            .max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }.flatMap { $0.value.first?.barcode } ?? code
        var latest: [String: CatalogSubmission] = [:]
        for s in valid where s.barcode == target {
            if let old = latest[s.contributor], order(old, s) { latest[s.contributor] = s } else if latest[s.contributor] == nil { latest[s.contributor] = s }
        }
        let all = Array(latest.values)
        // Erst die Einheit: „1 Stück“ und „60 g“ sind keine konkurrierenden Portionen, sondern verschiedene Angaben.
        guard let unit = vote(all, key: { Optional($0.baseUnit) }, value: { $0.baseUnit }) else { return nil }
        return (target, all, unit)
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
    /// Every published entry, for browsing. Nothing about the user is sent; filtering happens on the device.
    func all() async throws -> [CatalogItem]
    /// What a scan shows for this barcode, also for entries that state no carbohydrates.
    func suggestion(for code: Barcode) async throws -> ProductSuggestion?
}

extension ProductCatalog {
    public func all() async throws -> [CatalogItem] { [] }
    public func suggestion(for code: Barcode) async throws -> ProductSuggestion? { try await lookup(code)?.suggestion }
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
    /// Katalog und Open Food Facts nicht erreichbar.
    case unavailable
    /// Der Katalog hat geantwortet (kein Eintrag), nur Open Food Facts ist nicht erreichbar.
    case openFoodFactsUnavailable
}

extension MergedCatalogEntry {
    /// Katalogeintrag als Vorschlag zum Bestätigen (wie bei Open Food Facts).
    public var suggestion: ProductSuggestion {
        // Bei Stück-Einträgen ist die Portion „1 Stück“, keine Gramm-Angabe.
        var s = ProductSuggestion(name: name.value, brand: brand?.value, flavor: flavor?.value,
                          portionAmount: baseUnit.value == .gram ? portionAmount.value : nil,
                          carbsPerPortionG: carbsPerPortionG.value, sodiumPerPortionMg: sodiumPerPortionMg?.value,
                          hasBicarbonate: hasBicarbonate.value, portionUnit: baseUnit.value,
                          confirmations: carbsPerPortionG.confirmations)
        s.category = category?.value
        s.caffeinePerPortionMg = caffeinePerPortionMg?.value
        (s.packColor, s.flavorColor) = (packColor, flavorColor)
        return s
    }
}

extension ScanResolver {
    /// Abruf auf Knopfdruck im Formular (der eigene Bestand ist dort schon geprüft): erst Katalog, dann Open Food Facts.
    public func suggest(_ code: Barcode) async -> SuggestionOutcome {
        var catalogDown = false
        do {
            if let hit = try await catalog.suggestion(for: code) { return .found(hit, source: .catalog) }
        } catch { catalogDown = true }
        switch await openFoodFacts.suggestion(for: code) {
        case .found(let s): return .found(s, source: .openFoodFacts)
        case .notFound: return .notFound
        case .unavailable: return catalogDown ? .unavailable : .openFoodFactsUnavailable
        }
    }
}

// MARK: Moderation

public enum CatalogField: Hashable, Sendable { case name, baseUnit, portionAmount, carbsPerPortionG, sodiumPerPortionMg, caffeinePerPortionMg, hasBicarbonate }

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
    public static func proposal(for submissions: [CatalogSubmission]) -> ReviewProposal? {
        guard let entry = CatalogMerge.merge(submissions) else { return nil }
        var flags: [ReviewProposal.Flag] = []
        if entry.contributors == 1 { flags.append(.singleContributor) }
        let n = entry.contributors
        for (field, c) in [(CatalogField.name, entry.name.confirmations), (.baseUnit, entry.baseUnit.confirmations),
                           (.portionAmount, entry.portionAmount.confirmations),
                           (.carbsPerPortionG, entry.carbsPerPortionG.confirmations),
                           (.hasBicarbonate, entry.hasBicarbonate.confirmations)] where n > 1 && c * 2 <= n {
            flags.append(.disputed(field))
        }
        // The same voters as in the merge; only those that state sodium take part in this vote.
        let voters = CatalogMerge.electorate(submissions)?.all.filter { $0.baseUnit == entry.baseUnit.value } ?? []
        let sodiumVotes = voters.filter { $0.sodiumPerPortionMg != nil }.count
        if let sodium = entry.sodiumPerPortionMg, sodiumVotes > 1, sodium.confirmations * 2 <= sodiumVotes {
            flags.append(.disputed(.sodiumPerPortionMg))
        }
        let caffeineVotes = voters.filter { $0.caffeinePerPortionMg != nil }.count
        if let caffeine = entry.caffeinePerPortionMg, caffeineVotes > 1, caffeine.confirmations * 2 <= caffeineVotes {
            flags.append(.disputed(.caffeinePerPortionMg))
        }
        // "No bicarbonate" also stands for contributions from before the field existed: it never silently beats a "yes".
        if !entry.hasBicarbonate.value, voters.contains(where: \.hasBicarbonate), !flags.contains(.disputed(.hasBicarbonate)) {
            flags.append(.disputed(.hasBicarbonate))
        }
        if entry.baseUnit.value == .gram, entry.carbsPerPortionG.value > entry.portionAmount.value { flags.append(.implausibleCarbs) }
        return ReviewProposal(entry: entry, flags: flags)
    }
}

// MARK: Datensatz-Felder

/// Abbildung auf die CloudKit-Felder (`cloudkit/development-stand-*.ckdb`): reine Logik, die App legt die `CKRecord`s an.
public enum CatalogRecord {
    public static func entryRecordName(_ code: Barcode) -> String { "entry-\(code.digits)" }
    public static func submissionRecordName(_ code: Barcode, contributor: String) -> String { "\(code.digits)-\(contributor)" }

    /// Was ein Beitrag schreibt: den Datensatz unter seinem Barcode und, wenn der eigene frühere Beitrag unter einem anderen
    /// Barcode lag (Barcode seitdem geändert), dessen Namen zum Zurückziehen. Je Person zählt so nur der neueste Beitrag.
    public static func submissionWrite(_ submission: CatalogSubmission, replacing previous: Barcode?)
        -> (save: String, withdraw: String?) {
        let save = submissionRecordName(submission.barcode, contributor: submission.contributor)
        guard let previous, previous != submission.barcode else { return (save, nil) }
        return (save, submissionRecordName(previous, contributor: submission.contributor))
    }

    public static func fields(for entry: MergedCatalogEntry) -> [String: any Sendable] {
        var f: [String: any Sendable] = [
            "barcode": entry.barcode.digits, "name": entry.name.value, "baseUnit": entry.baseUnit.value.rawValue,
            "portionAmount": entry.portionAmount.value,
            "carbsPerPortionG": entry.carbsPerPortionG.value, "confirmations": entry.name.confirmations,
        ]
        if let brand = entry.brand { f["brand"] = brand.value }
        if let flavor = entry.flavor { f["flavor"] = flavor.value }
        if let category = entry.category { f["category"] = category.value.rawValue }
        if let sodium = entry.sodiumPerPortionMg { f["sodiumPerPortionMg"] = sodium.value }
        if let caffeine = entry.caffeinePerPortionMg { f["caffeinePerPortionMg"] = caffeine.value }
        // CloudKit has no boolean; no field means no.
        if entry.hasBicarbonate.value { f["hasBicarbonate"] = 1 }
        if let color = entry.packColor { f["packColor"] = color.storage }
        if let color = entry.flavorColor { f["flavorColor"] = color.storage }
        return f
    }

    public static func fields(for submission: CatalogSubmission) -> [String: any Sendable] {
        var f: [String: any Sendable] = [
            "barcode": submission.barcode.digits, "contributor": submission.contributor, "name": submission.name,
            "baseUnit": submission.baseUnit.rawValue,
            "portionAmount": submission.portionAmount, "carbsPerPortionG": submission.carbsPerPortionG,
            "submittedAt": submission.submittedAt,
        ]
        if let brand = submission.brand { f["brand"] = brand }
        if let flavor = submission.flavor { f["flavor"] = flavor }
        if let category = submission.category { f["category"] = category.rawValue }
        if let sodium = submission.sodiumPerPortionMg { f["sodiumPerPortionMg"] = sodium }
        if let caffeine = submission.caffeinePerPortionMg { f["caffeinePerPortionMg"] = caffeine }
        if submission.hasBicarbonate { f["hasBicarbonate"] = 1 }
        return f
    }

    /// Veröffentlichten Eintrag aus Feldern lesen; Unlesbares oder Unmögliches (leerer Name, Portion ≤ 0, ohne Einheit)
    /// ergibt `nil`.
    public static func entry(from fields: [String: any Sendable]) -> MergedCatalogEntry? {
        let category = (fields["category"] as? String).flatMap(ProductCategory.init(rawValue:))
        guard let raw = fields["barcode"] as? String, let code = try? Barcode(raw),
              let name = (fields["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
              let portion = number(fields["portionAmount"]), portion > 0,
              let carbs = number(fields["carbsPerPortionG"]),
              Nutrition.isUsable(carbs: carbs, sodium: number(fields["sodiumPerPortionMg"]), category: category),
              let n = fields["confirmations"] as? Int, n >= 1,
              let unit = (fields["baseUnit"] as? String).flatMap(BaseUnit.init(rawValue:)) else { return nil }
        let brand = (fields["brand"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let flavor = (fields["flavor"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        var entry = MergedCatalogEntry(barcode: code, name: .init(value: name, confirmations: n),
                                  brand: brand.map { .init(value: $0, confirmations: n) },
                                  flavor: flavor.map { .init(value: $0, confirmations: n) },
                                  category: category.map { .init(value: $0, confirmations: n) },
                                  baseUnit: .init(value: unit, confirmations: n),
                                  portionAmount: .init(value: portion, confirmations: n),
                                  carbsPerPortionG: .init(value: carbs, confirmations: n),
                                  sodiumPerPortionMg: number(fields["sodiumPerPortionMg"]).map { .init(value: $0, confirmations: n) },
                                  caffeinePerPortionMg: number(fields["caffeinePerPortionMg"]).map { .init(value: $0, confirmations: n) },
                                  hasBicarbonate: .init(value: fields["hasBicarbonate"] as? Int == 1, confirmations: n),
                                  contributors: n)
        entry.packColor = PackColor(storage: fields["packColor"] as? String)
        entry.flavorColor = PackColor(storage: fields["flavorColor"] as? String)
        return entry
    }

    public static func suggestion(from fields: [String: any Sendable]) -> ProductSuggestion? {
        entry(from: fields)?.suggestion ?? CatalogItem(id: "", fields: fields)?.suggestion
    }

    /// A CloudKit number can arrive as whole number even where the field is a `DOUBLE`.
    static func number(_ value: (any Sendable)?) -> Double? {
        (value as? Double) ?? (value as? Int).map(Double.init)
    }

    /// Pseudonyme Kennung aus der iCloud-Nutzerkennung: SHA-256 mit Salz, 32 Hex-Zeichen. Nicht umkehrbar, ohne Name oder E-Mail.
    public static func pseudonym(forUserID id: String) -> String {
        SHA256.hash(data: Data("carbstock-catalog-v1:\(id)".utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
