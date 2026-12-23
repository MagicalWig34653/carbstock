import Testing
import UIKit
@testable import CarbStock

/// Text printed on a foil pack must stay readable (WCAG AA, 4.5:1) where the foil is lightest (sheen) and darkest (shade).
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

    private func mix(_ base: (Double, Double, Double), _ over: Double, _ alpha: Double) -> (Double, Double, Double) {
        (base.0 * (1 - alpha) + over * alpha, base.1 * (1 - alpha) + over * alpha, base.2 * (1 - alpha) + over * alpha)
    }

    @Test(arguments: FoilColor.allCases)
    func inkOnFoilMeetsAA(foil: FoilColor) {
        let base = rgb(foil.baseHex)
        let ink = rgb(foil.inkHex)
        for (name, surface) in [("base", base), ("sheen", mix(base, 1, foil.sheen)), ("shade", mix(base, 0, FoilColor.shade))] {
            #expect(ratio(ink, surface) >= 4.5, "\(foil) \(name): \(ratio(ink, surface))")
        }
    }

    @Test func greenFoilCarriesWhiteInk() {
        #expect(FoilColor.green.inkHex == 0xffffff)
    }

    /// The same product keeps its colour, on every launch and device.
    @Test func foilColourIsStable() {
        #expect(FoilColor.of("Energy Gel 100|Maurten|") == FoilColor.of("Energy Gel 100|Maurten|"))
        #expect(Set((0..<60).map { FoilColor.of("product \($0)") }).count == FoilColor.allCases.count)
    }
}
