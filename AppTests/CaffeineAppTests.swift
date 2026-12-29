import CarbStockCore
import Foundation
import SwiftData
import Testing
@testable import CarbStock

@MainActor private var retainedContainers: [ModelContainer] = []

/// The caffeine amount from the form to the catalog contribution and back from a suggestion.
@MainActor
@Suite struct CaffeineAppTests {
    private func make() -> InventoryService {
        let container = Stores.make(inMemory: true).container
        retainedContainers.append(container)
        return InventoryService(context: container.mainContext)
    }

    private func gelDraft(caffeine: Double?) -> ProductDraft {
        var d = ProductDraft()
        d.name = "Testgel"; d.carbsPerPortionG = 25; d.hasCaffeine = true; d.caffeinePerPortionMg = caffeine
        return d
    }

    @Test func theAmountIsSavedAndLeavesWithTheSwitch() throws {
        let service = make()
        let product = try service.createProduct(gelDraft(caffeine: 75))
        #expect(product.caffeinePerPortionMg == 75)
        #expect(ProductDraft(product).caffeinePerPortionMg == 75)
        var edited = ProductDraft(product)
        edited.hasCaffeine = false
        try service.update(product, with: edited)
        #expect(product.caffeinePerPortionMg == nil)
    }

    /// Only gels have the switch: the amount of a drink from the catalog stays.
    @Test func otherCategoriesKeepTheAmount() throws {
        let service = make()
        var draft = gelDraft(caffeine: 80)
        draft.category = .drink; draft.hasCaffeine = false
        let product = try service.createProduct(draft)
        #expect(product.caffeinePerPortionMg == 80)
        var edited = ProductDraft(product)
        edited.brand = "Test"
        try service.update(product, with: edited)
        #expect(product.caffeinePerPortionMg == 80)
    }

    @Test func aSuggestionFillsTheAmountForTheSameUnit() {
        var suggestion = ProductSuggestion(name: "Testgel", carbsPerPortionG: 25, portionUnit: .piece)
        suggestion.caffeinePerPortionMg = 75
        let fill = SuggestionFill(suggestion, baseUnit: .piece)
        #expect(fill.caffeine == 75 && fill.hasCaffeine == true)
        #expect(SuggestionFill(suggestion, baseUnit: .gram).caffeine == nil)
        #expect(ProductBarcodeSection.appliedText(fill).contains("75 mg Koffein"))
    }

    @Test func theContributionNamesAndRemembersTheAmount() throws {
        var info = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25,
                               hasCaffeine: true, barcode: "4006381333931")
        let without = try #require(CatalogContribution.values(of: info))
        info.caffeinePerPortionMg = 75
        #expect(try #require(CatalogContribution.values(of: info)) == without + "|caffeine=75.0")
        #expect(CatalogContributionModel.preview(of: info)?.contains("75 mg Koffein je Stück") == true)
    }
}
