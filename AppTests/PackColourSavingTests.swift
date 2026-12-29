import CarbStockCore
import Foundation
import SwiftData
import Testing
@testable import CarbStock

@MainActor private var retainedContainers: [ModelContainer] = []

/// Saving the two colours of a product, and the flavour in the own catalog contribution.
@MainActor
@Suite struct PackColourSavingTests {
    private func make() -> InventoryService {
        let container = Stores.make(inMemory: true).container
        retainedContainers.append(container)
        return InventoryService(context: container.mainContext)
    }

    private func draft(flavor: String = "") -> ProductDraft {
        var d = ProductDraft()
        d.name = "Testgel"; d.carbsPerPortionG = 25; d.flavor = flavor
        return d
    }

    @Test func aNewProductTakesTheColourOfItsFlavour() throws {
        let product = try make().createProduct(draft(flavor: "Kirsche"))
        #expect(product.packColor == "cherry")
        #expect(product.flavorColor == "cherry")
    }

    @Test func aChosenColourIsStoredAndAutomaticClearsIt() throws {
        let service = make()
        var d = draft(flavor: "Zitrone")
        d.packColor = .picked(.hue(.black))
        d.flavorColor = .picked(.custom(0x00ff00))
        let product = try service.createProduct(d)
        #expect(product.packColor == "black")
        #expect(product.flavorColor == "#00ff00")
        var edited = ProductDraft(product)
        edited.packColor = .automatic
        try service.update(product, with: edited)
        #expect(product.packColor == nil)
        #expect(product.flavorColor == "#00ff00")
    }

    @Test func editingKeepsTheColourEvenOneThisVersionCannotRead() throws {
        let service = make()
        let product = try service.createProduct(draft())
        product.packColor = "from-a-newer-app"
        var edited = ProductDraft(product)
        edited.flavor = "Kirsche"
        try service.update(product, with: edited)
        #expect(product.packColor == "from-a-newer-app")
        #expect(product.flavorColor == nil, "an existing product is not repainted by its flavour")
    }

    @Test func contributionsWithoutFlavourKeepTheirFingerprint() throws {
        var info = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25, barcode: "4006381333931")
        let plain = try #require(CatalogContribution.values(of: info))
        #expect(plain.split(separator: "|", omittingEmptySubsequences: false).count == 8)
        info.flavor = "Kirsche"
        #expect(CatalogContribution.values(of: info) == plain.replacingOccurrences(of: "|25.0|", with: "|25.0|Kirsche|"))
        #expect(CatalogContributionModel.preview(of: info)?.contains("Geschmack „Kirsche“") == true)
    }

    @Test func anOlderContributionIsOfferedAgainForTheFlavour() async throws {
        var info = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25, barcode: "4006381333931")
        let older = CatalogContribution(date: .distantPast, values: try #require(CatalogContribution.values(of: info)))
        info.flavor = "Kirsche"
        let model = CatalogContributionModel()
        let stub = try #require(TestCatalog(["CarbStockCatalog": "none"]))
        await model.check(info, previous: older, using: stub)
        #expect(model.state == .ready)
        #expect(model.lacking == [.flavor])
        #expect(CatalogContributionModel.changedText(older.date, lacking: model.lacking).contains("ohne Geschmack"))
    }

    @Test func theCatalogSuggestionFillsTheFlavour() throws {
        let entry = try #require(CatalogRecord.entry(from: [
            "barcode": "4006381333931", "name": "Testgel", "brand": "", "flavor": "Kirsche", "baseUnit": "piece",
            "portionAmount": 1.0, "carbsPerPortionG": 25.0, "confirmations": 2,
        ]))
        #expect(SuggestionFill(entry.suggestion, baseUnit: .piece).flavor == "Kirsche")
    }

    @Test func voiceOverNamesTheColourShownWhenTheChoiceNamesNone() {
        let orange = PackHue.orange.hex
        #expect(PackColorSection.spokenValue(of: .automatic, flavor: nil, shownHex: orange) == "Automatisch, Orange")
        #expect(PackColorSection.spokenValue(of: .suggested, flavor: nil, shownHex: orange) == "Automatisch, Orange")
        #expect(PackColorSection.spokenValue(of: .automatic, flavor: nil, shownHex: 0x123456) == "Automatisch, Eigene Farbe")
        #expect(PackColorSection.spokenValue(of: .picked(.hue(.orange)), flavor: nil, shownHex: orange) == "Orange")
    }
}
