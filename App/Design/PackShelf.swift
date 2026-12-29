import CarbStockCore
import Foundation

/// Which colours a product wears. A chosen colour is stored at the product; without one the pack takes one of the
/// six first colours in the order the products came onto the shelf, so a new product repaints nothing.
enum PackShelf {
    static let automaticHues: [PackHue] = [.orange, .blue, .green, .red, .violet, .yellow]

    /// `index` is the place of the product on the shelf, oldest first.
    static func look(category: ProductCategory, packColor: String?, flavorColor: String?, index: Int,
                     marks: [ProductMark] = []) -> PackLook {
        let pack = PackColor(storage: packColor)?.hex ?? automaticHues[index % automaticHues.count].hex
        return PackLook(category: category, pack: pack, flavor: PackColor(storage: flavorColor)?.hex ?? pack, marks: marks)
    }

    static func assign(_ productsByAge: [ProductInfo]) -> [UUID: PackLook] {
        Dictionary(productsByAge.enumerated().map { index, p in
            (p.id, look(category: p.category, packColor: p.packColor, flavorColor: p.flavorColor, index: index,
                  marks: ProductMark.of(p)))
        }, uniquingKeysWith: { first, _ in first })
    }
}

extension PackHue {
    var title: String {
        switch self {
        case .yellow: "Gelb"
        case .lime: "Limette"
        case .mango: "Mango"
        case .orange: "Orange"
        case .caramel: "Karamell"
        case .peach: "Pfirsich"
        case .bloodOrange: "Blutorange"
        case .strawberry: "Erdbeere"
        case .pink: "Pink"
        case .red: "Rot"
        case .cranberry: "Cranberry"
        case .cherry: "Kirsche"
        case .violet: "Lila"
        case .currant: "Johannisbeere"
        case .blue: "Blau"
        case .navy: "Dunkelblau"
        case .green: "Grün"
        case .apple: "Apfel"
        case .vanilla: "Vanille"
        case .nougat: "Nougat"
        case .cola: "Cola"
        case .chocolate: "Schokolade"
        case .black: "Schwarz"
        case .white: "Weiß"
        }
    }
}
