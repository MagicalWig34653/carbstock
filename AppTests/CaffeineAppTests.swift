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

    @Test func aSuggestionWithoutCaffeineSwitchesItOff() {
        var suggestion = ProductSuggestion(name: "Testgel", carbsPerPortionG: 25, portionUnit: .piece)
        suggestion.caffeinePerPortionMg = 0
        let fill = SuggestionFill(suggestion, baseUnit: .piece)
        #expect(fill.caffeine == 0 && fill.hasCaffeine == false)
        #expect(ProductBarcodeSection.appliedText(fill).contains("ohne Koffein"))
    }

    @Test func theConfirmationNamesCategoryAndCaffeineAlsoWhenWithoutOrUnknown() throws {
        var info = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25, barcode: "4006381333931")
        let without = try #require(CatalogContributionModel.preview(of: info))
        #expect(without.contains("Kategorie „Gel“"))
        #expect(without.contains("Ohne Koffein"))
        info.hasCaffeine = true
        #expect(CatalogContributionModel.preview(of: info)?.contains("Koffein: keine Angabe") == true)
    }

    private static let code = "4006381333931"

    private func offered(_ info: ProductInfo, previous values: String) async throws -> CatalogContributionModel {
        let model = CatalogContributionModel()
        let stub = try #require(TestCatalog(["CarbStockCatalog": "none"]))
        await model.check(info, previous: CatalogContribution(date: .distantPast, values: values), using: stub)
        return model
    }

    /// The fingerprint of build 11 and earlier has neither category nor caffeine.
    @Test func anOlderContributionNamesCategoryAndCaffeine() async throws {
        let info = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25, barcode: Self.code)
        let model = try await offered(info, previous: "\(Self.code)|Testgel||piece|1.0|25.0")
        #expect(model.state == .ready)
        #expect(model.lacking == [.category, .caffeine])
        #expect(CatalogContributionModel.changedText(.distantPast, lacking: model.lacking)
            .contains("damals noch ohne Kategorie und Angabe zum Koffein. Ein neuer Beitrag ergänzt beides."))
    }

    @Test func anOlderContributionNamesOnlyTheCategory() async throws {
        let info = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25,
                               hasCaffeine: true, barcode: Self.code)
        let model = try await offered(info, previous: "\(Self.code)|Testgel||piece|1.0|25.0")
        #expect(model.lacking == [.category])
        #expect(CatalogContributionModel.changedText(.distantPast, lacking: model.lacking)
            .contains("damals noch ohne Kategorie. Ein neuer Beitrag ergänzt sie."))
    }

    @Test func anOlderContributionNamesOnlyTheCaffeine() async throws {
        var info = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25,
                               hasCaffeine: true, barcode: Self.code)
        let older = try #require(CatalogContribution.values(of: info))
        info.caffeinePerPortionMg = 75
        let model = try await offered(info, previous: older)
        #expect(model.lacking == [.caffeine])
        #expect(CatalogContributionModel.changedText(.distantPast, lacking: model.lacking)
            .contains("damals noch ohne Angabe zum Koffein. Ein neuer Beitrag ergänzt sie."))
    }

    /// A changed value is not "something missing".
    @Test func aChangedValueIsNotOfferedAsMissing() async throws {
        let info = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 30, barcode: Self.code)
        let model = try await offered(info, previous: "\(Self.code)|Testgel||piece|1.0|25.0")
        #expect(model.lacking.isEmpty)
        #expect(model.changedSince == .distantPast)
    }

    @Test func anOpenCategoryBlocksSaving() {
        var d = gelDraft(caffeine: 75)
        d.categoryMissing = true
        #expect(d.problems == [.categoryMissing])
        #expect(throws: (any Error).self) { try make().createProduct(d) }
    }

    @Test func theFeedbackAsksForAnOpenCategory() {
        var fill = SuggestionFill(ProductSuggestion(name: "Chews", carbsPerPortionG: 25, portionUnit: .piece), baseUnit: .piece)
        fill.categoryOpen = true
        #expect(ProductBarcodeSection.appliedText(fill).contains("Bitte noch die Kategorie wählen."))
    }

    @Test func aDrinkShowsItsAmount() throws {
        var draft = gelDraft(caffeine: 80)
        draft.category = .drink; draft.hasCaffeine = false
        let product = try make().createProduct(draft)
        #expect(ProductDetailView.caffeineText(product) == "80 mg je Stück")
    }

    @Test func zeroWithTheSwitchOnIsReported() {
        #expect(gelDraft(caffeine: 0).problems == [.caffeineNotPositive])
        #expect(gelDraft(caffeine: nil).problems.isEmpty)
    }

    /// The purchase decider keeps the amount up to the product that is created from the saved offer.
    @Test func thePurchaseFlowKeepsTheAmount() throws {
        var offer = OfferDraft()
        offer.newProduct = gelDraft(caffeine: 75)
        let info = try #require(offer.productInfo(existing: nil))
        #expect(info.caffeinePerPortionMg == 75)
        offer.quantity = 10
        let container = Stores.make(inMemory: true).container
        retainedContainers.append(container)
        let saved = try PurchaseService(context: container.mainContext).assess(offer).saved
        #expect(saved.offer.productDraft.caffeinePerPortionMg == 75)
    }
}
