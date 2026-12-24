import Foundation

/// The six foil colours of the design language. Every product keeps one, derived from its name, brand and flavour.
enum FoilColor: CaseIterable, Sendable {
    case orange, blue, green, red, violet, yellow

    var baseHex: UInt32 {
        switch self {
        case .orange: 0xff7a1a
        case .red: 0xcc0e38
        case .violet: 0x6a3df0
        case .blue: 0x1552cf
        case .yellow: 0xffe100
        case .green: 0x0a6b36
        }
    }

    var inkHex: UInt32 {
        switch self {
        case .orange, .yellow: 0x15151a
        case .red, .violet, .blue, .green: 0xffffff
        }
    }

    /// Strength of the white sheen under the print. White ink only takes a faint one, else it gets unreadable.
    var sheen: Double { inkHex == 0xffffff ? 0.12 : 0.44 }
    /// Strength of the darkest fold.
    static let shade = 0.2
}

/// Products wear the foils in the order they came onto the shelf: the first six are all different, and no product
/// changes its colour when another one is added. Derived, so nothing is stored in the model.
enum FoilShelf {
    static func assign(_ idsByAge: [UUID]) -> [UUID: FoilColor] {
        let foils = FoilColor.allCases
        return Dictionary(idsByAge.enumerated().map { ($1, foils[$0 % foils.count]) }, uniquingKeysWith: { first, _ in first })
    }
}
