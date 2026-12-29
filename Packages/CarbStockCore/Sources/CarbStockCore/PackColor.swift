import Foundation

// Colours of the drawn packs: the palette, what is stored at a product, and the ink and light on a pack.

/// The 24 named colours, in picker order. The raw value is what a product stores: never rename a case.
public enum PackHue: String, CaseIterable, Sendable {
    case yellow, lime, mango, orange, caramel, peach, bloodOrange, strawberry, pink, red, cranberry, cherry
    case violet, currant, blue, navy, green, apple, vanilla, nougat, cola, chocolate, black, white

    public var hex: UInt32 {
        switch self {
        case .yellow: 0xffe100
        case .lime: 0xe8ee2e
        case .mango: 0xf2b513
        case .orange: 0xff7a1a
        case .caramel: 0xdb8b31
        case .peach: 0xf3a486
        case .bloodOrange: 0xc8431c
        case .strawberry: 0xec6e6a
        case .pink: 0xf778a2
        case .red: 0xcc0e38
        case .cranberry: 0x9f0240
        case .cherry: 0x650420
        case .violet: 0x6a3df0
        case .currant: 0x4d2e65
        case .blue: 0x1552cf
        case .navy: 0x0c2545
        case .green: 0x0a6b36
        case .apple: 0x93c854
        case .vanilla: 0xd5c57f
        case .nougat: 0xddb482
        case .cola: 0xa3411a
        case .chocolate: 0x653b2a
        case .black: 0x1c1c20
        case .white: 0xf2f3f5
        }
    }

    /// The palette colour with this value, if it is one.
    public static func named(hex: UInt32) -> PackHue? { allCases.first { $0.hex == hex } }

    /// Flavour words, German and English. The first entry that matches wins, so compounds stand before their parts.
    private static let flavourWords: [(PackHue, [String])] = [
        (.bloodOrange, ["blutorange", "blood orange"]),
        (.currant, ["johannisbeer", "cassis", "currant"]),
        (.blue, ["blaubeer", "heidelbeer", "blueberry"]),
        (.strawberry, ["erdbeer", "strawberry"]),
        (.pink, ["himbeer", "raspberry", "tropical", "wassermelone", "watermelon"]),
        (.cranberry, ["cranberry", "preiselbeer", "granatapfel"]),
        (.cherry, ["kirsch", "cherry"]),
        (.chocolate, ["schoko", "choco", "kakao", "cocoa", "brownie"]),
        (.mango, ["colada"]),
        (.cola, ["cola"]),
        (.green, ["spearmint"]),
        (.nougat, ["nougat", "erdnuss", "peanut", "haselnuss", "hazelnut", "mandel", "almond"]),
        (.caramel, ["karamell", "caramel", "toffee"]),
        (.vanilla, ["vanill", "vanilla"]),
        (.peach, ["pfirsich", "peach", "aprikose", "apricot"]),
        (.mango, ["mango", "maracuja", "passion", "ananas", "pineapple"]),
        (.lime, ["limette", "lime"]),
        (.yellow, ["zitron", "zitrus", "lemon", "citrus", "banane", "banana"]),
        (.orange, ["orange"]),
        (.apple, ["apfel", "apple", "kiwi", "birne", "pear"]),
        (.violet, ["beere", "berry", "waldfrucht", "pflaume", "plum"]),
        (.green, ["minze", "mint", "matcha"]),
    ]

    /// The colour a new product is offered for its flavour; `nil` when the flavour says nothing.
    public static func suggested(forFlavor flavor: String?) -> PackHue? {
        guard let text = flavor?.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
        else { return nil }
        return flavourWords.first { $0.1.contains { text.contains($0) } }?.0
    }
}

/// A colour a product was given: one of the palette, or one of the user's own. Stored as the hue's name or "#rrggbb".
public enum PackColor: Hashable, Sendable {
    case hue(PackHue)
    case custom(UInt32)

    public init?(storage: String?) {
        guard let storage else { return nil }
        if let hue = PackHue(rawValue: storage) {
            self = .hue(hue)
            return
        }
        let digits = storage.dropFirst()
        guard storage.hasPrefix("#"), digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16)
        else { return nil }
        self = .custom(value)
    }

    public var storage: String {
        switch self {
        case .hue(let hue): hue.rawValue
        case .custom(let value): "#" + String(repeating: "0", count: max(0, 6 - String(value, radix: 16).count)) + String(value, radix: 16)
        }
    }

    public var hex: UInt32 {
        switch self {
        case .hue(let hue): hue.hex
        case .custom(let value): value
        }
    }
}

/// What the form holds for one of the two colours of a product.
public enum PackColorChoice: Hashable, Sendable {
    /// New product: follows the flavour until the user chooses.
    case suggested
    case automatic
    case picked(PackColor)
    /// A stored value this version cannot read (a newer app wrote it): left as it is.
    case kept

    public init(stored: String?) {
        if let color = PackColor(storage: stored) {
            self = .picked(color)
        } else {
            self = stored == nil ? .automatic : .kept
        }
    }

    /// The choice after a catalog suggestion was taken over: the colour of the entry, unless the user chose one or a
    /// newer app wrote one. `previous` is what an earlier suggestion put here, `unset` what the form opened with.
    public func takingOver(_ color: PackColor?, previous: PackColor?, unset: PackColorChoice) -> PackColorChoice {
        switch self {
        case .kept: return self
        case .picked(let own) where own != previous: return self
        default: break
        }
        if let color { return .picked(color) }
        return previous == nil ? self : unset
    }

    /// What the product stores after saving.
    public func storage(flavor: String?, current: String?) -> String? {
        switch self {
        case .suggested: PackHue.suggested(forFlavor: flavor)?.rawValue
        case .automatic: nil
        case .picked(let color): color.storage
        case .kept: current
        }
    }
}

/// Ink and light on a pack of one colour. The ink reads at 4.5:1 or better on the bare colour, under the strongest
/// sheen and in the darkest fold, for every colour there is.
public struct PackStyle: Hashable, Sendable {
    public let baseHex: UInt32
    public let inkHex: UInt32
    /// Strength of white light on the pack.
    public let sheen: Double
    /// Strength of the darkest fold.
    public let shade: Double

    private static let white: UInt32 = 0xffffff
    private static let darkInk: UInt32 = 0x15151a

    public init(hex: UInt32) {
        baseHex = hex
        let onWhite = Self.contrast(Self.white, hex), onDark = Self.contrast(Self.darkInk, hex)
        // Mid greys and the like: neither white nor the brand's near-black reaches 4.5, pure black does.
        let ink: UInt32 = max(onWhite, onDark) < 4.5 ? 0 : onWhite > onDark ? Self.white : Self.darkInk
        inkHex = ink
        // White ink only takes a faint sheen, else it gets unreadable.
        sheen = Self.strength(upTo: ink == Self.white ? 0.12 : 0.44, ink: ink, base: hex, over: Self.white)
        shade = Self.strength(upTo: 0.2, ink: ink, base: hex, over: 0)
    }

    /// Colour of the big number: the flavour colour where it reads on this pack, else the ink.
    public func numberHex(flavor: UInt32) -> UInt32 {
        let text = Self.luminance(Self.channels(flavor))
        let surfaces = [Self.channels(baseHex), Self.mix(baseHex, Self.white, sheen), Self.mix(baseHex, 0, shade)]
        return surfaces.allSatisfy { Self.ratio(text, Self.luminance($0)) >= 4.5 } ? flavor : inkHex
    }

    /// Whether the pack would melt into the app's panel and needs a fine edge: dark packs in the dark appearance,
    /// white ones in the light.
    public func needsOutline(onDark: Bool) -> Bool {
        onDark ? Self.contrast(baseHex, 0x25252d) < 1.7 : Self.contrast(baseHex, Self.white) < 1.2
    }

    public static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        ratio(luminance(channels(a)), luminance(channels(b)))
    }

    private static func ratio(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    private static func channels(_ hex: UInt32) -> [Double] {
        [UInt32(16), 8, 0].map { Double((hex >> $0) & 0xff) / 255 }
    }

    private static func luminance(_ rgb: [Double]) -> Double {
        let linear = rgb.map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    /// `alpha` of `over` on `base`, as the screen blends it (not rounded to 8 bit: the check stays on the safe side).
    private static func mix(_ base: UInt32, _ over: UInt32, _ alpha: Double) -> [Double] {
        zip(channels(base), channels(over)).map { $0 * (1 - alpha) + $1 * alpha }
    }

    /// The nominal strength, or as much of it as the ink can take.
    private static func strength(upTo nominal: Double, ink: UInt32, base: UInt32, over: UInt32) -> Double {
        let text = luminance(channels(ink))
        var alpha = nominal
        while alpha > 0, ratio(text, luminance(mix(base, over, alpha))) < 4.5 { alpha -= 0.005 }
        return max(0, alpha)
    }
}
