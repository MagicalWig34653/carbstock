import CarbStockCore
import SwiftUI
import Testing
import UIKit
@testable import CarbStock

/// The colours products wear (ink contrast is tested in CarbStockCore, `PackColorTests`), and muted text in the app.
@MainActor
@Suite struct FoilContrastTests {
    private func luminance(_ c: (Double, Double, Double)) -> Double {
        func lin(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.0) + 0.7152 * lin(c.1) + 0.0722 * lin(c.2)
    }

    private func ratio(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private func rgb(_ hex: UInt32) -> (Double, Double, Double) {
        (Double((hex >> 16) & 0xff) / 255, Double((hex >> 8) & 0xff) / 255, Double(hex & 0xff) / 255)
    }

    /// Sorts must be told apart: the first six products wear six different colours, and a new one repaints nothing.
    @Test func shelfGivesTheFirstSixProductsDifferentColours() {
        let products = (0..<9).map { ProductInfo(name: "P\($0)", category: .gel, baseUnit: .piece, carbsPerPortionG: 25) }
        let six = PackShelf.assign(Array(products.prefix(6)))
        #expect(Set(six.values.map(\.pack)).count == 6)
        let nine = PackShelf.assign(products)
        for p in products.prefix(6) { #expect(nine[p.id] == six[p.id]) }
    }

    @Test func chosenColoursAndShapeReachTheShelf() {
        let product = ProductInfo(name: "P", category: .jelly, baseUnit: .piece, carbsPerPortionG: 25,
                                  packColor: "black", flavorColor: "#123456")
        let plain = ProductInfo(name: "Q", category: .bar, baseUnit: .piece, carbsPerPortionG: 25, packColor: "white")
        let shelf = PackShelf.assign([product, plain])
        #expect(shelf[product.id] == PackLook(category: .jelly, pack: PackHue.black.hex, flavor: 0x123456))
        #expect(shelf[plain.id] == PackLook(category: .bar, pack: PackHue.white.hex, flavor: PackHue.white.hex))
    }

    /// VoiceOver reads these names: each colour has its own.
    @Test func everyColourHasItsOwnName() {
        #expect(Set(PackHue.allCases.map(\.title)).count == 24)
    }

    /// Secondary text (brand, dates, hints) on ground and panel, both appearances.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func mutedTextMeetsAA(style: UIUserInterfaceStyle) {
        let traits = UITraitCollection(userInterfaceStyle: style)
        func components(_ color: Color) -> (Double, Double, Double) {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(color).resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
            return (Double(r), Double(g), Double(b))
        }
        for background in [Color.ground, .panel] {
            #expect(ratio(components(.muted), components(background)) >= 4.5)
        }
    }
}
