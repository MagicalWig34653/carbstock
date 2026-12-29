import CarbStockCore
import Foundation
import SwiftData
import Testing
@testable import CarbStock

@MainActor private var retainedContainers: [ModelContainer] = []

/// Findings of the second review of products without carbohydrates.
/// Numbers stay below 1000, so the runner's locale does not change the expected text.
@MainActor
@Suite struct SecondReviewAppTests {
    private func make() -> InventoryService {
        let container = Stores.make(inMemory: true).container
        retainedContainers.append(container)
        return InventoryService(context: container.mainContext)
    }

    private func capsule(sodium: Double?) -> ProductInfo {
        ProductInfo(name: "Testkapsel", category: .supplement, baseUnit: .piece, carbsPerPortionG: 0,
                    sodiumPerPortionMg: sodium)
    }

    private func row(carbsG: Double = 0, sodiumMg: Double?, carbFree: Bool) -> ProductSummary {
        ProductSummary(id: UUID(), name: "Test", category: carbFree ? .supplement : .gel, baseUnit: .piece,
                       isCarbFree: carbFree, sodiumTotalMg: sodiumMg ?? 0, isArchived: false, stock: 4,
                       carbsTotalG: carbsG)
    }

    @Test func aProductWithoutCarbsIsNotExplainedWithAMissingNeed() {
        let reason = ReasonSnapshot(rule: "R1", text: "Dieses Produkt hat keine Kohlenhydrate.",
                                    values: ["carbsPerUnitG": 0])
        let outcome = PurchaseOutcome(verdict: .notAssessable, reasons: [reason], unit: .piece)
        #expect(outcome.detail == "Ohne Kohlenhydrate lässt sich der Kauf weder am Bedarf noch am Preis messen.")
        let unknownNeed = PurchaseOutcome(verdict: .notAssessable, reasons: [], unit: .piece)
        #expect(unknownNeed.detail?.contains("Preis je 100 g Carbs") == true)
    }

    @Test func theListHeaderNamesSodiumWhenNothingShownHasCarbs() {
        let free = [row(sodiumMg: 500, carbFree: true), row(sodiumMg: 360, carbFree: true)]
        #expect(InventoryListView.headline(for: free) == "2 Produkte mit 860\u{00a0}mg Natrium")
        let mixed = free + [row(carbsG: 100, sodiumMg: 0, carbFree: false)]
        #expect(InventoryListView.headline(for: mixed) == "3 Produkte mit 100\u{00a0}g Carbs")
    }

    @Test func unknownSodiumIsNotShownAsNone() throws {
        let service = make()
        var draft = ProductDraft()
        draft.name = "Testkapsel"; draft.category = .supplement
        draft.carbsPerPortionG = 0; draft.sodiumPerPortionMg = 215; draft.quantity = 4
        let product = try service.createProduct(draft)
        // Saved by another version or device: no sodium, no carbohydrates.
        product.sodiumPerPortionMg = nil
        let summary = service.summary(of: product)
        #expect(Fmt.content(carbsG: summary.carbsTotalG, sodiumMg: summary.sodiumTotalMg,
                            carbFree: summary.isCarbFree) == "Natrium unbekannt")
        #expect(InventoryListView.headline(for: [summary]) == "1 Produkt, Natrium unbekannt")
    }

    @Test func thePackPrintKeepsUnknownSodiumApartAndSaysPerPortion() {
        let unknown = ProductDetailView.packPrint(baseUnit: .piece, carbsPerPortionG: 0, sodiumPerPortionMg: nil)
        #expect(unknown.number == "?" && unknown.caption == "Natrium unbekannt")
        let powder = ProductDetailView.packPrint(baseUnit: .gram, carbsPerPortionG: 0, sodiumPerPortionMg: 215)
        #expect(powder.number == "215" && powder.caption == "mg Natrium je Portion")
        let gel = ProductDetailView.packPrint(baseUnit: .piece, carbsPerPortionG: 25, sodiumPerPortionMg: nil)
        #expect(gel.number == "25" && gel.caption == "g Carbs")
    }

    @Test func theUseFirstRowSaysWhatItsMarksShow() {
        var info = capsule(sodium: 0)
        info.hasBicarbonate = true
        #expect(UseFirstView.rowText(product: info, quantity: 4, carbsG: 0)
                == "4 Stk · 0 mg Natrium · ohne Elektrolyte · mit Bicarb")
        #expect(UseFirstView.rowText(product: capsule(sodium: nil), quantity: 4, carbsG: 0)
                == "4 Stk · Natrium unbekannt")
        #expect(UseFirstView.rowText(product: capsule(sodium: 215), quantity: 4, carbsG: 0)
                == "4 Stk · 860 mg Natrium")
    }

    @Test func thePurchaseAdvisorShowsSodiumPerPortionAndBicarbonate() {
        var info = capsule(sodium: 0)
        info.hasBicarbonate = true
        #expect(OfferDeciderView.facts(of: info).map { "\($0.label): \($0.value)" } == [
            "Carbs: 0 g je Stück", "Natrium: 0 mg je Stück (ohne Elektrolyte)", "Bicarb: Ja",
        ])
        let powder = ProductInfo(name: "Pulver", category: .drink, baseUnit: .gram, portionAmount: 40,
                                 carbsPerPortionG: 36, sodiumPerPortionMg: 215)
        #expect(OfferDeciderView.facts(of: powder).map { "\($0.label): \($0.value)" } == [
            "Carbs: 36 g je Portion", "Natrium: 215 mg je Portion",
        ])
    }

    @Test func theAutomaticChoiceNamesTheColourItShows() {
        #expect(PackColorSection.automaticValue(isAutomatic: true, shownHex: PackHue.orange.hex) == "Orange")
        #expect(PackColorSection.automaticValue(isAutomatic: false, shownHex: PackHue.orange.hex) == "")
    }

    /// An older version must not turn a category it does not know into "Gel" by saving the product.
    @Test func savingKeepsACategoryFromANewerVersion() throws {
        let service = make()
        var draft = ProductDraft()
        draft.name = "Testshake"; draft.carbsPerPortionG = 25
        let product = try service.createProduct(draft)
        product.categoryRaw = "fromANewerVersion"
        var edited = ProductDraft(product)
        edited.brand = "Test"
        try service.update(product, with: edited)
        #expect(product.categoryRaw == "fromANewerVersion")
        edited.category = .bar
        try service.update(product, with: edited)
        #expect(product.categoryRaw == "bar")
    }
}
