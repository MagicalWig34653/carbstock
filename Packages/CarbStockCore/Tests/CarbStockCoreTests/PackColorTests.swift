import CarbStockCore
import Foundation
import Testing

@Suite struct PackColorTests {
    /// The approved palette: value and ink per hue, in picker order.
    static let approved: [(PackHue, UInt32, UInt32)] = [
        (.yellow, 0xffe100, 0x15151a), (.lime, 0xe8ee2e, 0x15151a), (.mango, 0xf2b513, 0x15151a),
        (.orange, 0xff7a1a, 0x15151a), (.caramel, 0xdb8b31, 0x15151a), (.peach, 0xf3a486, 0x15151a),
        (.bloodOrange, 0xc8431c, 0xffffff), (.strawberry, 0xec6e6a, 0x15151a), (.pink, 0xf778a2, 0x15151a),
        (.red, 0xcc0e38, 0xffffff), (.cranberry, 0x9f0240, 0xffffff), (.cherry, 0x650420, 0xffffff),
        (.violet, 0x6a3df0, 0xffffff), (.currant, 0x4d2e65, 0xffffff), (.blue, 0x1552cf, 0xffffff),
        (.navy, 0x0c2545, 0xffffff), (.green, 0x0a6b36, 0xffffff), (.apple, 0x93c854, 0x15151a),
        (.vanilla, 0xd5c57f, 0x15151a), (.nougat, 0xddb482, 0x15151a), (.cola, 0xa3411a, 0xffffff),
        (.chocolate, 0x653b2a, 0xffffff), (.black, 0x1c1c20, 0xffffff), (.white, 0xf2f3f5, 0x15151a),
    ]

    @Test func paletteHasTheTwentyFourApprovedColours() {
        #expect(PackHue.allCases == Self.approved.map(\.0))
        for (hue, hex, ink) in Self.approved {
            #expect(hue.hex == hex, "\(hue)")
            #expect(PackStyle(hex: hue.hex).inkHex == ink, "\(hue)")
        }
    }

    private static func luminance(_ c: (Double, Double, Double)) -> Double {
        func lin(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.0) + 0.7152 * lin(c.1) + 0.0722 * lin(c.2)
    }

    private static func ratio(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func rgb(_ hex: UInt32) -> (Double, Double, Double) {
        (Double((hex >> 16) & 0xff) / 255, Double((hex >> 8) & 0xff) / 255, Double(hex & 0xff) / 255)
    }

    private static func mix(_ base: (Double, Double, Double), _ over: Double, _ alpha: Double) -> (Double, Double, Double) {
        (base.0 * (1 - alpha) + over * alpha, base.1 * (1 - alpha) + over * alpha, base.2 * (1 - alpha) + over * alpha)
    }

    private static func check(_ hex: UInt32) {
        let style = PackStyle(hex: hex)
        let base = rgb(hex), ink = rgb(style.inkHex)
        for surface in [base, mix(base, 1, style.sheen), mix(base, 0, style.shade)] {
            #expect(ratio(ink, surface) >= 4.5, "\(String(hex, radix: 16)): \(ratio(ink, surface))")
        }
    }

    @Test(arguments: PackHue.allCases)
    func inkStaysReadableOnSheenAndFold(hue: PackHue) { Self.check(hue.hex) }

    /// Own colours from the system picker: a coarse grid over the whole cube.
    @Test func inkStaysReadableOnAnyOwnColour() {
        for r in stride(from: 0, through: 255, by: 15) {
            for g in stride(from: 0, through: 255, by: 15) {
                for b in stride(from: 0, through: 255, by: 15) { Self.check(UInt32(r << 16 | g << 8 | b)) }
            }
        }
    }

    /// The six foils of before look exactly as before.
    @Test func theFirstSixKeepTheirSheenAndFold() {
        for hue in [PackHue.orange, .yellow, .red, .violet, .blue, .green] {
            let style = PackStyle(hex: hue.hex)
            #expect(style.sheen == (style.inkHex == 0xffffff ? 0.12 : 0.44), "\(hue)")
            #expect(style.shade == 0.2, "\(hue)")
        }
    }

    @Test func aPaletteColourIsFoundByItsValueSoItCanBeSpoken() {
        for hue in PackHue.allCases { #expect(PackHue.named(hex: hue.hex) == hue) }
        #expect(PackHue.named(hex: 0x123456) == nil)
    }

    @Test func storageRoundTrips() {
        for hue in PackHue.allCases { #expect(PackColor(storage: PackColor.hue(hue).storage) == .hue(hue)) }
        #expect(PackColor.custom(0x0a0b0c).storage == "#0a0b0c")
        #expect(PackColor(storage: "#0A0B0C") == .custom(0x0a0b0c))
        #expect(PackColor(storage: nil) == nil)
        #expect(PackColor(storage: "#12345") == nil)
        #expect(PackColor(storage: "#+12345") == nil)
        #expect(PackColor(storage: "ultraviolet") == nil)
    }

    @Test(arguments: [
        ("Kirsche", PackHue.cherry), ("Zitrone", .yellow), ("Zitrone-Minze", .yellow), ("Limette", .lime),
        ("Mango Maracuja", .mango), ("Orange", .orange), ("Blutorange", .bloodOrange), ("Salted Caramel", .caramel),
        ("Pfirsich", .peach), ("Erdbeere", .strawberry), ("Erdbeer-Banane", .strawberry), ("Himbeere", .pink),
        ("Cranberry", .cranberry), ("Waldbeere", .violet), ("Schwarze Johannisbeere", .currant), ("Blaubeere", .blue),
        ("Apfel", .apple), ("Vanille", .vanilla), ("Nougat", .nougat), ("Cola", .cola), ("Cola Zitrone", .cola),
        ("Schoko", .chocolate), ("Chocolate", .chocolate), ("Cherry", .cherry), ("Lemon", .yellow),
    ])
    func flavourSuggestsAColour(flavor: String, hue: PackHue) {
        #expect(PackHue.suggested(forFlavor: flavor) == hue, "\(flavor)")
    }

    @Test func unknownOrMissingFlavourSuggestsNothing() {
        #expect(PackHue.suggested(forFlavor: nil) == nil)
        #expect(PackHue.suggested(forFlavor: "  ") == nil)
        #expect(PackHue.suggested(forFlavor: "Neutral") == nil)
    }

    @Test func aNewProductFollowsItsFlavourUntilAColourIsChosen() {
        #expect(PackColorChoice.suggested.storage(flavor: "Kirsche", current: nil) == "cherry")
        #expect(PackColorChoice.suggested.storage(flavor: "Neutral", current: nil) == nil)
        #expect(PackColorChoice.automatic.storage(flavor: "Kirsche", current: "blue") == nil)
        #expect(PackColorChoice.picked(.custom(0x112233)).storage(flavor: "Kirsche", current: nil) == "#112233")
        // A value from a newer app version survives an edit that does not touch the colour.
        #expect(PackColorChoice.kept.storage(flavor: "Kirsche", current: "ultraviolet") == "ultraviolet")
        #expect(PackColorChoice(stored: nil) == .automatic)
        #expect(PackColorChoice(stored: "blue") == .picked(.hue(.blue)))
        #expect(PackColorChoice(stored: "ultraviolet") == .kept)
    }

    @Test func darkPacksGetAnOutlineInTheDarkAndWhiteOnesInTheLight() {
        for hue in [PackHue.black, .navy, .cherry, .currant] {
            #expect(PackStyle(hex: hue.hex).needsOutline(onDark: true), "\(hue)")
            #expect(!PackStyle(hex: hue.hex).needsOutline(onDark: false), "\(hue)")
        }
        #expect(PackStyle(hex: PackHue.white.hex).needsOutline(onDark: false))
        #expect(!PackStyle(hex: PackHue.white.hex).needsOutline(onDark: true))
        for hue in [PackHue.orange, .yellow, .apple] {
            #expect(!PackStyle(hex: hue.hex).needsOutline(onDark: true), "\(hue)")
            #expect(!PackStyle(hex: hue.hex).needsOutline(onDark: false), "\(hue)")
        }
    }

    /// The big number of a gel wears the flavour colour only where it reads; otherwise the ink of the pack.
    @Test func theGelNumberWearsTheFlavourColourOnlyWhereItReads() {
        let black = PackStyle(hex: PackHue.black.hex)
        #expect(black.numberHex(flavor: PackHue.orange.hex) == PackHue.orange.hex)
        #expect(black.numberHex(flavor: PackHue.navy.hex) == black.inkHex)
        for base in PackHue.allCases {
            let style = PackStyle(hex: base.hex)
            for flavor in PackHue.allCases {
                let number = style.numberHex(flavor: flavor.hex)
                for surface in [Self.rgb(base.hex), Self.mix(Self.rgb(base.hex), 1, style.sheen), Self.mix(Self.rgb(base.hex), 0, style.shade)] {
                    #expect(Self.ratio(Self.rgb(number), surface) >= 4.5, "\(flavor) on \(base)")
                }
            }
        }
    }

    /// A flavour word hidden inside another word must not win.
    @Test func wordsInsideOtherWordsDoNotDecide() {
        #expect(PackHue.suggested(forFlavor: "Spearmint") == .green)
        #expect(PackHue.suggested(forFlavor: "Piña Colada") == .mango)
    }
}
