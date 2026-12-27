import CarbStockCore
import Foundation
import Testing

@Suite struct CatalogFlavorTests {
    let code = try! Barcode("4006381333931")

    private func submission(_ who: String, flavor: String?, at: Double = 0) -> CatalogSubmission {
        CatalogSubmission(barcode: code, contributor: who, name: "Testgel", flavor: flavor, portionAmount: 1,
                          carbsPerPortionG: 25, submittedAt: Date(timeIntervalSince1970: at))
    }

    @Test func aContributionCarriesTheFlavour() throws {
        let product = ProductInfo(name: "Testgel", flavor: "  Kirsche ", category: .gel, baseUnit: .piece,
                                  carbsPerPortionG: 25, barcode: code.digits)
        let s = try #require(CatalogSubmission(product: product, contributor: "a", submittedAt: .distantPast))
        #expect(s.flavor == "Kirsche")
        #expect(CatalogRecord.fields(for: s)["flavor"] as? String == "Kirsche")
        let empty = ProductInfo(name: "Testgel", flavor: " ", category: .gel, baseUnit: .piece,
                                carbsPerPortionG: 25, barcode: code.digits)
        let none = try #require(CatalogSubmission(product: empty, contributor: "a", submittedAt: .distantPast))
        #expect(none.flavor == nil)
        #expect(CatalogRecord.fields(for: none)["flavor"] == nil)
    }

    /// Most frequent flavour wins; contributions from versions without the field do not vote.
    @Test func mergeVotesOnTheFlavour() throws {
        let merged = try #require(CatalogMerge.merge([
            submission("a", flavor: nil, at: 3), submission("b", flavor: nil, at: 4),
            submission("c", flavor: "Kirsche", at: 1), submission("d", flavor: "kirsche", at: 2),
            submission("e", flavor: "Zitrone", at: 5),
        ]))
        #expect(merged.flavor == Confirmed(value: "kirsche", confirmations: 2))
        #expect(CatalogRecord.fields(for: merged)["flavor"] as? String == "kirsche")
        #expect(try #require(CatalogMerge.merge([submission("a", flavor: nil)])).flavor == nil)
    }

    @Test func aPublishedEntryBringsTheFlavourIntoTheSuggestion() throws {
        var fields: [String: any Sendable] = ["barcode": code.digits, "name": "Testgel", "baseUnit": "piece",
                                              "portionAmount": 1.0, "carbsPerPortionG": 25.0, "confirmations": 2,
                                              "flavor": "Kirsche"]
        #expect(try #require(CatalogRecord.entry(from: fields)).suggestion.flavor == "Kirsche")
        // Entries published before the field exist and stay readable.
        fields["flavor"] = nil
        #expect(try #require(CatalogRecord.entry(from: fields)).suggestion.flavor == nil)
    }

    /// Backups carry the colour; files written before it still decode.
    @Test func productInfoKeepsColourAndReadsOldFiles() throws {
        var product = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25,
                                  packColor: "cherry", flavorColor: "mango", proteinPerPortionG: 10, caffeinePerPortionMg: 80)
        let data = try JSONEncoder().encode(product)
        #expect(try JSONDecoder().decode(ProductInfo.self, from: data) == product)
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["packColor", "flavorColor", "proteinPerPortionG", "caffeinePerPortionMg"] { object[key] = nil }
        let old = try JSONDecoder().decode(ProductInfo.self, from: JSONSerialization.data(withJSONObject: object))
        product.packColor = nil; product.flavorColor = nil; product.proteinPerPortionG = nil; product.caffeinePerPortionMg = nil
        #expect(old == product)
    }
}
