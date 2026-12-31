import Foundation

/// One published entry as it is browsed: brand, product, flavour. Unlike a scan hit it may lack a barcode (no code of
/// the single piece is known), a portion size or the carbohydrates; missing stays missing.
public struct CatalogItem: Hashable, Sendable, Identifiable {
    public var id: String
    public var brand: String
    public var name: String
    public var flavor: String?
    /// `nil`: a category this version does not know, or none.
    public var category: ProductCategory?
    public var baseUnit: BaseUnit
    public var portionAmount: Double?
    public var carbsPerPortionG: Double?
    public var proteinPerPortionG: Double?
    public var caffeinePerPortionMg: Double?
    public var sodiumPerPortionMg: Double?
    public var hasBicarbonate: Bool
    public var barcode: String?
    public var packColor: PackColor?
    public var flavorColor: PackColor?

    public init(id: String, brand: String, name: String, flavor: String? = nil, category: ProductCategory? = .gel,
                baseUnit: BaseUnit = .piece, portionAmount: Double? = nil, carbsPerPortionG: Double? = nil,
                proteinPerPortionG: Double? = nil, caffeinePerPortionMg: Double? = nil, sodiumPerPortionMg: Double? = nil,
                hasBicarbonate: Bool = false, barcode: String? = nil) {
        self.id = id
        self.brand = brand
        self.name = name
        self.flavor = flavor
        self.category = category
        self.baseUnit = baseUnit
        self.portionAmount = portionAmount
        self.carbsPerPortionG = carbsPerPortionG
        self.proteinPerPortionG = proteinPerPortionG
        self.caffeinePerPortionMg = caffeinePerPortionMg
        self.sodiumPerPortionMg = sodiumPerPortionMg
        self.hasBicarbonate = hasBicarbonate
        self.barcode = barcode
    }

    /// From the fields of a `CatalogEntry` record; `nil` without a name or unit.
    public init?(id: String, fields: [String: any Sendable]) {
        func text(_ key: String) -> String? {
            let value = (fields[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return value?.isEmpty == false ? value : nil
        }
        func number(_ key: String) -> Double? { CatalogRecord.number(fields[key]).flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } }
        guard let name = text("name"), let unit = text("baseUnit").flatMap(BaseUnit.init(rawValue:)) else { return nil }
        let portion = number("portionAmount")
        self.init(id: id, brand: text("brand") ?? "Ohne Marke", name: name, flavor: text("flavor"),
                  category: text("category").flatMap(ProductCategory.init(rawValue:)), baseUnit: unit,
                  portionAmount: portion.flatMap { $0 > 0 ? $0 : nil }, carbsPerPortionG: number("carbsPerPortionG"),
                  proteinPerPortionG: number("proteinPerPortionG"), caffeinePerPortionMg: number("caffeinePerPortionMg"),
                  sodiumPerPortionMg: number("sodiumPerPortionMg"), hasBicarbonate: fields["hasBicarbonate"] as? Int == 1,
                  barcode: text("barcode").flatMap { try? Barcode($0).digits })
        packColor = PackColor(storage: text("packColor"))
        flavorColor = PackColor(storage: text("flavorColor"))
    }

    /// The suggestion the form shows for confirmation, the same as after a barcode lookup.
    public var suggestion: ProductSuggestion {
        var s = ProductSuggestion(name: name, brand: brand, flavor: flavor, portionAmount: baseUnit == .gram ? portionAmount : nil,
                                  carbsPerPortionG: carbsPerPortionG, sodiumPerPortionMg: sodiumPerPortionMg,
                                  hasBicarbonate: hasBicarbonate, portionUnit: baseUnit)
        s.category = category
        s.proteinPerPortionG = proteinPerPortionG
        s.caffeinePerPortionMg = caffeinePerPortionMg
        s.barcode = barcode
        (s.packColor, s.flavorColor) = (packColor, flavorColor)
        return s
    }
}

public enum CatalogBrowser {
    public struct Group: Hashable, Sendable, Identifiable {
        public var name: String
        public var items: [CatalogItem]
        public var id: String { name }
    }

    public static func brands(_ items: [CatalogItem]) -> [Group] { groups(items, by: \.brand) }

    public static func products(of brand: String, in items: [CatalogItem]) -> [Group] {
        groups(items.filter { $0.brand == brand }, by: \.name)
    }

    /// Every word must occur in brand, product or flavour; case and accents do not matter.
    public static func search(_ text: String, in items: [CatalogItem]) -> [CatalogItem] {
        let words = fold(text).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return sorted(items) }
        return sorted(items.filter { item in
            let haystack = fold([item.brand, item.name, item.flavor ?? ""].joined(separator: " "))
            return words.allSatisfy { haystack.contains($0) }
        })
    }

    private static func groups(_ items: [CatalogItem], by key: (CatalogItem) -> String) -> [Group] {
        Dictionary(grouping: items, by: key).map { Group(name: $0.key, items: sorted($0.value)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func sorted(_ items: [CatalogItem]) -> [CatalogItem] {
        items.sorted {
            let a = [$0.brand, $0.name, $0.flavor ?? "", $0.id].joined(separator: "\u{1}")
            let b = [$1.brand, $1.name, $1.flavor ?? "", $1.id].joined(separator: "\u{1}")
            return a.localizedStandardCompare(b) == .orderedAscending
        }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
    }
}
