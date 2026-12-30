import Foundation

// Open Food Facts (API v2): Adresse bauen und Antwort lesen. Reine Logik; den Abruf macht die App, und nur auf Knopfdruck.
// Die Daten sind von Freiwilligen gepflegt, lückenhaft und teils falsch: alles hier ist ein Vorschlag zum Bestätigen.

/// Was ein Treffer zum Vorbelegen hergibt. Jedes Feld darf fehlen.
public struct ProductSuggestion: Equatable, Sendable {
    public var name: String?
    public var brand: String?
    /// Nur Katalog.
    public var flavor: String?
    /// Packungsgröße, wie sie im Eintrag steht („75g“, „60 ml“).
    public var sizeText: String?
    /// Portionsgröße in g bzw. ml.
    public var portionAmount: Double?
    public var carbsPerPortionG: Double?
    public var carbsPer100: Double?
    /// Catalog only.
    public var sodiumPerPortionMg: Double?
    public var hasBicarbonate: Bool?
    /// Catalog only.
    public var category: ProductCategory?
    public var proteinPerPortionG: Double?
    public var caffeinePerPortionMg: Double?
    /// Catalog only: the barcode of the single piece, to be filled into an empty field.
    public var barcode: String?
    /// Catalog only: the reviewer's colours of pack and flavour.
    public var packColor: PackColor?
    public var flavorColor: PackColor?
    /// `carbsPerPortionG` stammt nicht aus dem Eintrag, sondern aus „je 100 g × Portionsgröße“.
    public var carbsAreComputed = false
    /// Nur Katalog: Stück (Kohlenhydrate je Stück) oder Gramm (Portion in g). Open Food Facts: `nil`, Portion in g bzw. ml.
    public var portionUnit: BaseUnit?
    /// Nur Katalog: wie viele Beitragende die Kohlenhydrat-Angabe teilen.
    public var confirmations: Int?

    public init(name: String? = nil, brand: String? = nil, flavor: String? = nil, sizeText: String? = nil, portionAmount: Double? = nil,
                carbsPerPortionG: Double? = nil, carbsPer100: Double? = nil, carbsAreComputed: Bool = false,
                sodiumPerPortionMg: Double? = nil, hasBicarbonate: Bool? = nil, portionUnit: BaseUnit? = nil, confirmations: Int? = nil) {
        self.name = name
        self.brand = brand
        self.flavor = flavor
        self.sizeText = sizeText
        self.portionAmount = portionAmount
        self.carbsPerPortionG = carbsPerPortionG
        self.carbsPer100 = carbsPer100
        self.sodiumPerPortionMg = sodiumPerPortionMg
        self.hasBicarbonate = hasBicarbonate
        self.carbsAreComputed = carbsAreComputed
        self.portionUnit = portionUnit
        self.confirmations = confirmations
    }
}

public enum OpenFoodFacts {
    public enum Result: Equatable, Sendable {
        case found(ProductSuggestion)
        case notFound
        /// Überlastet (503), gedrosselt oder unlesbare Antwort: später noch einmal oder von Hand.
        case unavailable
    }

    /// Eine Packung bis zu dieser Größe gilt als eine Portion (Gel, Riegel); eine Pulverdose nicht.
    static let largestSinglePortion = 150.0

    private static let fields = "product_name,product_name_de,brands,quantity,product_quantity,serving_size,serving_quantity,nutriments"

    /// Die Anfrage enthält nur die Nummer.
    public static func productURL(for code: Barcode) -> URL {
        // `digits` besteht nur aus Ziffern, die Adresse ist damit immer gültig.
        URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code.digits).json?fields=\(fields)")!
    }

    public static func result(status: Int, data: Data) -> Result {
        if status == 404 { return .notFound }
        guard status == 200,
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let found = number(root["status"]) else { return .unavailable }
        guard found == 1, let product = root["product"] as? [String: Any] else { return .notFound }
        let s = suggestion(product)
        let usable = s.name != nil || s.brand != nil || s.carbsPerPortionG != nil || s.carbsPer100 != nil
        return usable ? .found(s) : .notFound
    }

    private static func suggestion(_ product: [String: Any]) -> ProductSuggestion {
        let nutriments = product["nutriments"] as? [String: Any] ?? [:]
        let serving = positive(product["serving_quantity"])
        let package = positive(product["product_quantity"])
        let portion = serving ?? package.flatMap { $0 <= largestSinglePortion ? $0 : nil }
        let per100 = positive(nutriments["carbohydrates_100g"]).flatMap { $0 <= 100 ? $0 : nil }
        // Mehr Kohlenhydrate als die Portion wiegt, ist ein Tippfehler.
        let stated = positive(nutriments["carbohydrates_serving"]).flatMap { $0 <= (portion ?? 500) ? $0 : nil }
        // Nur rechnen, wenn der Eintrag gar keinen Portionswert nennt: ein unmöglicher wird nicht ersetzt.
        let computed = nutriments["carbohydrates_serving"] == nil
            ? per100.flatMap { c in portion.map { (c * $0).rounded() / 100 } } : nil
        let brand = text(product["brands"])?.split(separator: ",").first.map(String.init)
        return ProductSuggestion(
            name: text(product["product_name_de"]) ?? text(product["product_name"]),
            brand: text(brand), sizeText: text(product["quantity"]), portionAmount: portion,
            carbsPerPortionG: stated ?? computed, carbsPer100: per100, carbsAreComputed: stated == nil && computed != nil)
    }

    private static func text(_ value: Any?) -> String? {
        guard let t = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return String(t.prefix(120))
    }

    /// Zahlen stehen mal als Zahl, mal als Text im Eintrag.
    private static func number(_ value: Any?) -> Double? {
        let n = (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap(Double.init)
        return n.flatMap { $0.isFinite ? $0 : nil }
    }

    private static func positive(_ value: Any?) -> Double? { number(value).flatMap { $0 > 0 ? $0 : nil } }
}
