import CarbStockCore
import CloudKit
import Foundation
import SwiftData
import Testing
@testable import CarbStock

@MainActor private var retainedContainers: [ModelContainer] = []

/// Sodium, bicarbonate and products without carbohydrates in the app.
@MainActor
@Suite struct SodiumAppTests {
    private func make() -> InventoryService {
        let container = Stores.make(inMemory: true).container
        retainedContainers.append(container)
        return InventoryService(context: container.mainContext)
    }

    private func capsule() -> ProductDraft {
        var d = ProductDraft()
        d.name = "Testkapsel"; d.category = .supplement; d.carbsPerPortionG = 0; d.sodiumPerPortionMg = 215
        d.barcode = "4006381333931"; d.quantity = 30
        return d
    }

    @Test func aCapsuleWithoutCarbsIsSavedAndShowsItsSodium() throws {
        let service = make()
        let product = try service.createProduct(capsule())
        #expect(product.carbsPerPortionG == 0 && product.sodiumPerPortionMg == 215 && !product.hasBicarbonate)
        let summary = service.summary(of: product)
        #expect(summary.isCarbFree && summary.sodiumTotalMg == 6450)
        #expect(ProductDraft(product).sodiumPerPortionMg == 215)
    }

    @Test func unknownAndNoSodiumStayApart() throws {
        let service = make()
        var d = ProductDraft()
        d.name = "Gel"; d.carbsPerPortionG = 25
        let unknown = try service.createProduct(d)
        #expect(unknown.sodiumPerPortionMg == nil)
        d.sodiumPerPortionMg = 0
        let none = try service.createProduct(d)
        #expect(none.sodiumPerPortionMg == 0)
        #expect(service.summary(of: unknown).detailLine == nil)
        #expect(service.summary(of: none).detailLine == "ohne Elektrolyte")
        var edited = ProductDraft(none)
        edited.sodiumPerPortionMg = nil
        edited.hasBicarbonate = true
        try service.update(none, with: edited)
        #expect(none.sodiumPerPortionMg == nil && none.hasBicarbonate)
        #expect(service.summary(of: none).detailLine == "mit Bicarb")
    }

    @Test func theFormNamesWhatIsMissing() {
        var d = ProductDraft()
        d.name = "Kapsel"
        #expect(d.problems == [.carbsUnusable])
        d.carbsPerPortionG = 0
        #expect(d.problems == [.carbsUnusable])
        d.sodiumPerPortionMg = 0
        #expect(d.problems == [.carbsUnusable])
        d.sodiumPerPortionMg = 215
        #expect(d.problems.isEmpty)
        d.carbsPerPortionG = 25
        d.sodiumPerPortionMg = -1
        #expect(d.problems == [.sodiumNegative])
    }

    /// A capsule entered in the purchase advisor or at "Gekauft" keeps its sodium.
    @Test func purchaseKeepsSodiumAndBicarbonate() throws {
        var offer = OfferDraft()
        offer.newProduct = capsule()
        offer.newProduct.hasBicarbonate = true
        offer.quantity = 30
        #expect(offer.problems().isEmpty)
        let info = try #require(offer.productInfo(existing: nil))
        #expect(info.sodiumPerPortionMg == 215 && info.hasBicarbonate)
        let container = Stores.make(inMemory: true).container
        retainedContainers.append(container)
        let saved = try PurchaseService(context: container.mainContext).assess(offer).saved
        let back = saved.offer.productDraft
        #expect(back.sodiumPerPortionMg == 215 && back.hasBicarbonate && back.carbsPerPortionG == 0)
    }

    /// CloudKit hands numbers back as `NSNumber`: whole numbers must stay readable as `Int`.
    @Test func aCloudKitRecordOfACapsuleIsReadAsAnEntry() throws {
        let record = CKRecord(recordType: "CatalogEntry")
        record["barcode"] = "4006381333931"
        record["name"] = "Testkapsel"
        record["baseUnit"] = "piece"
        record["portionAmount"] = 1.0
        record["carbsPerPortionG"] = 0.0
        record["sodiumPerPortionMg"] = 215.0
        record["hasBicarbonate"] = 1
        record["confirmations"] = 2
        let entry = try #require(CatalogRecord.entry(from: CloudKitCatalog.fields(record)))
        #expect(entry.sodiumPerPortionMg?.value == 215 && entry.hasBicarbonate.value && entry.contributors == 2)
    }

    @Test func theSuggestionFillsSodiumBicarbonateAndTheCategory() {
        let suggestion = ProductSuggestion(name: "Testkapsel", carbsPerPortionG: 0, sodiumPerPortionMg: 215,
                                           hasBicarbonate: true, portionUnit: .piece)
        let fill = SuggestionFill(suggestion, baseUnit: .piece)
        #expect(fill.carbs == 0 && fill.sodium == 215 && fill.bicarbonate == true && fill.category == .supplement)
        #expect(SuggestionFill(suggestion, baseUnit: .gram).sodium == nil)
        let gel = SuggestionFill(ProductSuggestion(name: "Gel", carbsPerPortionG: 25), baseUnit: .piece)
        #expect(gel.sodium == nil && gel.bicarbonate == nil && gel.category == nil)
    }

    @Test func theContributionSendsAndRemembersSodiumAndBicarbonate() throws {
        var info = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25, barcode: "4006381333931")
        let plain = try #require(CatalogContribution.values(of: info))
        info.sodiumPerPortionMg = 0
        let zero = try #require(CatalogContribution.values(of: info))
        #expect(zero != plain)
        #expect(CatalogContributionModel.preview(of: info)?.contains("0 mg Natrium") == true)
        info.hasBicarbonate = true
        #expect(try #require(CatalogContribution.values(of: info)) != zero)
        #expect(CatalogContributionModel.preview(of: info)?.contains("Bicarb") == true)
        var capsule = info
        capsule.carbsPerPortionG = 0
        capsule.sodiumPerPortionMg = nil
        #expect(CatalogContributionModel.hint(for: CatalogSubmission.missing(in: capsule)).contains("Natrium"))
    }
}
