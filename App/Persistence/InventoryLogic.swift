import CarbStockCore
import Foundation

// Pure inventory logic: no SwiftData, no clock, no UI. FEFO, Bestand und Haltbarkeit kommen aus
// CarbStockCore (Ledger, FEFO, Expiry); hier liegt nur Darstellung und Listenlogik der App.

/// Haltbarkeitsanzeige: Core-Status plus Resttage (für Text und Symbol).
struct ExpiryBadge: Equatable, Sendable {
    var status: CarbStockCore.ExpiryStatus
    /// Days left (negative when expired); nil without best-before date.
    var days: Int?

    static func of(_ expiry: CalendarDay?, today: CalendarDay,
                   thresholds: ExpiryThresholds = .standard) -> ExpiryBadge {
        ExpiryBadge(status: Expiry.status(expiry: expiry, today: today, thresholds: thresholds),
                    days: Expiry.remainingDays(expiry: expiry, today: today))
    }

    var symbol: String {
        switch status {
        case .expired: "xmark.octagon.fill"
        case .red: "exclamationmark.triangle.fill"
        case .yellow: "clock.fill"
        case .green: "checkmark.circle.fill"
        case .noExpiry: "infinity"
        }
    }

    var text: String {
        let d = days ?? 0
        return switch status {
        case .expired: d == 0 ? "abgelaufen" : "abgelaufen seit \(-d) \(-d == 1 ? "Tag" : "Tagen")"
        case .red, .yellow, .green: d == 0 ? "läuft heute ab" : "noch \(d) \(d == 1 ? "Tag" : "Tage")"
        case .noExpiry: "ohne MHD"
        }
    }
}

/// One list row (derived, never stored).
struct ProductSummary: Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    var brand: String?
    var flavor: String?
    var hasCaffeine = false
    var hasLactate = false
    var category: ProductCategory
    var baseUnit: BaseUnit
    var portionAmount: Double = 1
    var sodiumPerPortionMg: Double?
    var hasBicarbonate = false
    /// No carbohydrates: lists show the sodium instead.
    var isCarbFree = false
    /// `nil` if the sodium per portion is unknown.
    var sodiumTotalMg: Double? = 0
    var isArchived: Bool
    /// Own rating, `nil` = not rated.
    var rating: Int?
    var stock: Int
    var carbsTotalG: Double
    /// Earliest best-before among batches with stock > 0; nil if none has one.
    var earliestExpiry: CalendarDay?
    var displayName: String { ProductInfo(id: id, name: name, flavor: flavor, category: category, baseUnit: baseUnit, carbsPerPortionG: 1,
                                         hasCaffeine: hasCaffeine, hasLactate: hasLactate).displayName }
    /// Zweite Zeile der Liste: Marke, Geschmack, Zusätze (nil, wenn nichts davon gesetzt ist).
    var detailLine: String? {
        var parts = [brand, flavor].compactMap { Flavor.normalised($0) }
        if hasCaffeine { parts.append("mit Koffein") }
        if hasLactate { parts.append("mit Laktat") }
        parts += Self.sodiumNotes(sodiumPerPortionMg, hasBicarbonate: hasBicarbonate)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
    /// The words for "no electrolytes" and "bicarbonate".
    static func sodiumNotes(_ sodiumPerPortionMg: Double?, hasBicarbonate: Bool) -> [String] {
        (sodiumPerPortionMg == 0 ? ["ohne Elektrolyte"] : []) + (hasBicarbonate ? ["mit Bicarb"] : [])
    }
    var hasStock: Bool { stock > 0 }
    var isConflict: Bool { stock < 0 }
    var batchesWithStock: [CalendarDay?] = []
}

enum InventoryFilterMode: String, CaseIterable, Identifiable, Sendable {
    case all, expiringSoon, expired, noExpiry, archive
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: "Alle"
        case .expiringSoon: "Läuft in ≤ 60 Tagen ab"
        case .expired: "Abgelaufen"
        case .noExpiry: "Ohne MHD"
        case .archive: "Archiv"
        }
    }
}

struct InventoryFilter: Equatable, Sendable {
    var search = ""
    var category: ProductCategory?
    var mode: InventoryFilterMode = .all
    var expiringWithinDays = 60
}

/// Warum die Bestandsliste nichts zeigt (M4b).
enum InventoryEmptyState: Equatable, Sendable {
    case noStock, noSearchResults, allArchived, filtered
}

enum InventoryList {
    /// `nil`, solange die Liste etwas zeigt.
    static func emptyState(_ filter: InventoryFilter, in products: [ProductSummary], today: CalendarDay) -> InventoryEmptyState? {
        if products.isEmpty { return .noStock }
        guard apply(filter, to: products, today: today).isEmpty else { return nil }
        if !filter.search.trimmingCharacters(in: .whitespaces).isEmpty { return .noSearchResults }
        // Ohne Suche und Filter bleibt nur dann nichts übrig, wenn alles archiviert ist.
        return filter.category == nil && filter.mode == .all ? .allArchived : .filtered
    }

    /// Case- and diacritic-insensitive search over name, brand and flavor (AC-B5), then filters, sorted by name.
    static func apply(_ filter: InventoryFilter, to products: [ProductSummary], today: CalendarDay) -> [ProductSummary] {
        let query = filter.search.trimmingCharacters(in: .whitespaces)
        func matches(_ text: String?) -> Bool {
            text?.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        return products.filter { p in
            if filter.mode == .archive { if !p.isArchived { return false } } else if p.isArchived { return false }
            if !query.isEmpty, !(matches(p.name) || matches(p.brand) || matches(p.flavor)) { return false }
            if let c = filter.category, p.category != c { return false }
            let dated = p.batchesWithStock
            switch filter.mode {
            case .all, .archive: return true
            case .expiringSoon:
                return dated.contains { d in d.map { $0 >= today && today.days(until: $0) <= filter.expiringWithinDays } ?? false }
            case .expired: return dated.contains { d in d.map { $0 < today } ?? false }
            case .noExpiry: return dated.contains { $0 == nil }
            }
        }
        .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }
}

/// Input of "Produkt anlegen" (spec 4.1) with its validation.
struct ProductDraft: Equatable, Sendable {
    enum Problem: Error, Hashable, Sendable {
        case nameMissing, carbsUnusable, sodiumNegative, portionNotPositive, quantityNegative, priceNegative, quantityMissing
        case barcodeInvalid(Barcode.Failure)
        case categoryMissing, caffeineNotPositive
        static let carbsMessage = "Bitte die Carbs eingeben. 0 g geht nur mit Natrium über 0 mg."

        var message: String {
            switch self {
            case .nameMissing: "Bitte einen Namen eingeben."
            case .carbsUnusable: Self.carbsMessage
            case .sodiumNegative: "Natrium darf nicht negativ sein."
            case .portionNotPositive: "Die Portionsgröße muss größer als 0 sein."
            case .quantityNegative: "Die Menge darf nicht negativ sein."
            case .priceNegative: "Der Preis darf nicht negativ sein."
            case .quantityMissing: "Bitte die Menge der ersten Charge eingeben, sonst gehen Preis, MHD und Quelle verloren."
            case .barcodeInvalid(let reason): reason.message
            case .categoryMissing: "Bitte eine Kategorie wählen."
            case .caffeineNotPositive: "Die Koffeinmenge muss größer als 0 sein oder leer bleiben."
            }
        }
    }

    var name = ""
    var brand = ""
    var flavor = ""
    var hasCaffeine = false
    var hasLactate = false
    /// `nil` = unknown.
    var caffeinePerPortionMg: Double?
    var category: ProductCategory = .gel
    /// A catalog entry without a known category was taken over; somebody has to choose one.
    var categoryMissing = false
    var baseUnit: BaseUnit = .piece
    var portionAmount: Double = 1
    /// `nil` = not entered yet; 0 g is a value.
    var carbsPerPortionG: Double?
    /// `nil` = unknown, 0 = without electrolytes.
    var sodiumPerPortionMg: Double?
    var hasBicarbonate = false
    var glucoseFructoseRatio: Double?
    var quantity: Int = 0
    var totalPriceCents: Int?
    var expiry: CalendarDay?
    var purchaseDay: CalendarDay?
    var source = ""
    var barcode = ""
    var packColor: PackColorChoice = .suggested
    var flavorColor: PackColorChoice = .suggested

    init() {}

    /// The current master data of a product, to edit it.
    init(_ product: Product) {
        name = product.name; brand = product.brand ?? ""; flavor = product.flavor ?? ""
        hasCaffeine = product.hasCaffeine; hasLactate = product.hasLactate
        category = product.category; baseUnit = product.baseUnit; portionAmount = product.portionAmount
        carbsPerPortionG = product.carbsPerPortionG; glucoseFructoseRatio = product.glucoseFructoseRatio
        sodiumPerPortionMg = product.sodiumPerPortionMg; hasBicarbonate = product.hasBicarbonate
        caffeinePerPortionMg = product.caffeinePerPortionMg
        barcode = product.barcode ?? ""
        packColor = PackColorChoice(stored: product.packColor)
        flavorColor = PackColorChoice(stored: product.flavorColor)
    }

    /// Pieces always have a portion of 1; only powder takes a portion size in g.
    var effectivePortion: Double { baseUnit == .piece ? 1 : portionAmount }

    /// The amount leaves with the "Mit Koffein" switch; only gels have the switch.
    var effectiveCaffeineMg: Double? {
        category == .gel && !hasCaffeine ? nil : caffeinePerPortionMg.flatMap { $0 > 0 ? $0 : nil }
    }

    /// Only where the switch is on: a zero from the catalog for a drink just means none.
    var caffeineNotPositive: Bool { category == .gel && hasCaffeine && (caffeinePerPortionMg ?? 1) <= 0 }

    var problems: [Problem] {
        var list: [Problem] = []
        if categoryMissing { list.append(.categoryMissing) }
        if caffeineNotPositive { list.append(.caffeineNotPositive) }
        if name.trimmingCharacters(in: .whitespaces).isEmpty { list.append(.nameMissing) }
        if !Nutrition.isUsable(carbs: carbsPerPortionG, sodium: sodiumPerPortionMg.map { max(0, $0) }, category: category) { list.append(.carbsUnusable) }
        if let sodiumPerPortionMg, sodiumPerPortionMg < 0 { list.append(.sodiumNegative) }
        if !(effectivePortion > 0) { list.append(.portionNotPositive) }
        if quantity < 0 { list.append(.quantityNegative) }
        if let p = totalPriceCents, p < 0 { list.append(.priceNegative) }
        let hasBatchDetails = totalPriceCents != nil || expiry != nil || !source.trimmingCharacters(in: .whitespaces).isEmpty
        if quantity == 0, hasBatchDetails { list.append(.quantityMissing) }
        do { _ = try InventoryService.normalisedBarcode(barcode) } catch { list.append(.barcodeInvalid(error)) }
        return list
    }
}
