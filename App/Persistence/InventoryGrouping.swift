import CarbStockCore
import Foundation

/// Display of the inventory and its grouping, chosen in the filter menu and kept on this device only.
enum InventoryLayout: String, CaseIterable, Identifiable, Sendable {
    case tiles, list

    static let key = "inventoryLayout"
    var id: String { rawValue }
    var title: String { self == .tiles ? "Kacheln" : "Liste" }
}

enum InventoryGrouping: String, CaseIterable, Identifiable, Sendable {
    case category, brand, product, none

    static let key = "inventoryGrouping"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .category: "Art"
        case .brand: "Marke"
        case .product: "Produkt"
        case .none: "Nicht gruppieren"
        }
    }

    /// The rows in their groups, keeping their order within a group. Names that differ only in upper and lower case
    /// are one group under the spelling seen first. Best-before dates never group.
    func groups(_ rows: [ProductSummary]) -> [InventoryGroup] {
        var order: [String] = []
        var byKey: [String: InventoryGroup] = [:]
        for row in rows {
            let title: String? = switch self {
            case .category: row.category.title
            case .brand: Flavor.normalised(row.brand) ?? Self.noBrand
            case .product: row.name.trimmingCharacters(in: .whitespacesAndNewlines)
            case .none: nil
            }
            let key = title?.folding(options: .caseInsensitive, locale: nil) ?? ""
            if byKey[key] == nil {
                order.append(key)
                byKey[key] = InventoryGroup(id: key, title: title, countsVarieties: self == .product, rows: [])
            }
            byKey[key]?.rows.append(row)
        }
        let groups = order.compactMap { byKey[$0] }
        switch self {
        case .none: return groups
        case .category:
            let kinds = ProductCategory.allCases
            return groups.sorted { kinds.firstIndex(of: $0.rows[0].category)! < kinds.firstIndex(of: $1.rows[0].category)! }
        case .brand, .product:
            return groups.sorted { a, b in
                if (a.title == Self.noBrand) != (b.title == Self.noBrand) { return b.title == Self.noBrand }
                return (a.title ?? "").localizedCaseInsensitiveCompare(b.title ?? "") == .orderedAscending
            }
        }
    }

    private static let noBrand = "Ohne Marke"
}

struct InventoryGroup: Identifiable, Equatable, Sendable {
    let id: String
    /// `nil` without grouping: no header.
    let title: String?
    let countsVarieties: Bool
    var rows: [ProductSummary]

    /// "3 Produkte · 885 g Carbs" (a group of carb-free products shows its sodium).
    var subtitle: String {
        let count = countsVarieties ? CountText.varieties(rows.count) : CountText.products(rows.count)
        if rows.allSatisfy(\.isCarbFree) {
            let known = rows.compactMap(\.sodiumTotalMg)
            return known.isEmpty ? "\(count) · Natrium unbekannt"
                : "\(count) · \(known.count < rows.count ? "mind. " : "")\(Fmt.milligrams(known.reduce(0, +))) Natrium"
        }
        return "\(count) · \(Fmt.grams(rows.reduce(0) { $0 + $1.carbsTotalG })) Carbs"
    }
}

#if DEBUG
enum InventoryViewChoice {
    /// UI tests share one simulator: every test starts with the defaults of a new install, or with the plain list
    /// (`-CarbStockPlainList`). `-CarbStockKeepViewChoice` keeps what the test chose before a relaunch.
    static func prepareForTests(_ arguments: [String], defaults: UserDefaults = .standard) {
        guard arguments.contains("-CarbStockInMemory"), !arguments.contains("-CarbStockKeepViewChoice") else { return }
        let plain = arguments.contains("-CarbStockPlainList")
        defaults.set((plain ? InventoryLayout.list : .tiles).rawValue, forKey: InventoryLayout.key)
        defaults.set((plain ? InventoryGrouping.none : .category).rawValue, forKey: InventoryGrouping.key)
    }
}
#endif
