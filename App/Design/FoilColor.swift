import Foundation

/// The six foil colours of the design language. Every product keeps one, derived from its name, brand and flavour.
enum FoilColor: CaseIterable, Sendable {
    case orange, red, violet, blue, yellow, green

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

    /// FNV-1a: `Hasher` is seeded per launch and would repaint the shelf every time.
    static func product(name: String, brand: String?, flavor: String?) -> FoilColor {
        of("\(name)|\(brand ?? "")|\(flavor ?? "")")
    }

    static func of(_ key: String) -> FoilColor {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in key.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return allCases[Int((hash >> 32) % UInt64(allCases.count))]
    }
}
