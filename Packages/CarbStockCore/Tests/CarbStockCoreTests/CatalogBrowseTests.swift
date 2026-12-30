import Foundation
import Testing
@testable import CarbStockCore

/// Browsing the public catalog (brand, product, flavour), recovery as a category and what does not count as fuel.
/// Only invented names and values.
@Suite struct CatalogBrowseTests {
    private func item(_ brand: String, _ name: String, _ flavor: String?, category: ProductCategory = .gel,
                      id: String? = nil) -> CatalogItem {
        CatalogItem(id: id ?? "\(brand)-\(name)-\(flavor ?? "")", brand: brand, name: name, flavor: flavor, category: category,
                    baseUnit: .piece, portionAmount: 1, carbsPerPortionG: 20)
    }

    private var items: [CatalogItem] {
        [item("Zeta", "Fizz Gel", "Lime"), item("Acme", "Power Gel", "Orange"), item("Acme", "Power Gel", "Cherry"),
         item("Acme", "Shake", "Cocoa", category: .recovery)]
    }

    @Test func brandsAreSortedAndCountTheirFlavours() {
        #expect(CatalogBrowser.brands(items).map(\.name) == ["Acme", "Zeta"])
        #expect(CatalogBrowser.brands(items).map(\.items.count) == [3, 1])
    }

    @Test func productsAndFlavoursOfABrandAreSorted() {
        let products = CatalogBrowser.products(of: "Acme", in: items)
        #expect(products.map(\.name) == ["Power Gel", "Shake"])
        #expect(products[0].items.map(\.flavor) == ["Cherry", "Orange"])
    }

    @Test func searchMatchesEveryWordAcrossBrandProductAndFlavour() {
        #expect(CatalogBrowser.search("acme cherry", in: items).map(\.flavor) == ["Cherry"])
        #expect(CatalogBrowser.search("  GEL lime ", in: items).map(\.brand) == ["Zeta"])
        #expect(CatalogBrowser.search("cocoa zeta", in: items).isEmpty)
        #expect(CatalogBrowser.search("  ", in: items).count == items.count)
    }

    @Test func searchIgnoresAccents() {
        let list = [item("Acme", "Riegel", "Karamell-Crème")]
        #expect(CatalogBrowser.search("creme", in: list).count == 1)
    }

    @Test func itemIsReadFromAnEntryWithoutBarcodeAndWithoutPortionOrCarbs() {
        let read = CatalogItem(id: "item-1", fields: ["name": "Salt Tab", "brand": "Acme", "category": "supplement",
                                                      "baseUnit": "piece", "portionAmount": 1.0, "confirmations": 1])
        #expect(read?.category == .supplement)
        #expect(read?.carbsPerPortionG == nil)
        #expect(read?.barcode == nil)
        let powder = CatalogItem(id: "item-2", fields: ["name": "Powder", "brand": "Acme", "category": "drink", "baseUnit": "gram"])
        #expect(powder != nil)
        #expect(powder?.portionAmount == nil)
    }

    @Test func itemReadsWholeNumbersFromCloudKit() {
        let read = CatalogItem(id: "item-3", fields: ["name": "Bar", "brand": "Acme", "category": "bar", "baseUnit": "piece",
                                                      "portionAmount": 1, "carbsPerPortionG": 40, "sodiumPerPortionMg": 120,
                                                      "caffeinePerPortionMg": 0, "proteinPerPortionG": 5])
        #expect(read?.portionAmount == 1)
        #expect(read?.carbsPerPortionG == 40)
        #expect(read?.sodiumPerPortionMg == 120)
        #expect(read?.caffeinePerPortionMg == 0)
        #expect(read?.proteinPerPortionG == 5)
    }

    @Test func itemCarriesEverythingIntoTheSuggestion() {
        let read = CatalogItem(id: "entry-4006381333931", fields: [
            "barcode": "4006381333931", "name": "Power Gel", "brand": "Acme", "flavor": "Orange", "category": "gel",
            "baseUnit": "piece", "portionAmount": 1.0, "carbsPerPortionG": 30.0, "sodiumPerPortionMg": 100.0,
            "caffeinePerPortionMg": 75.0, "proteinPerPortionG": 0.0, "hasBicarbonate": 1,
        ])!
        let s = read.suggestion
        #expect(s.category == .gel)
        #expect(s.flavor == "Orange")
        #expect(s.carbsPerPortionG == 30)
        #expect(s.caffeinePerPortionMg == 75)
        #expect(s.hasBicarbonate == true)
        #expect(s.barcode == "4006381333931")
        #expect(s.portionUnit == .piece)
    }

    /// A category of a later version (or none) stays unknown while browsing; it is not shown or taken over as a gel.
    @Test func anUnknownCategoryIsNotAGel() throws {
        for fields: [String: any Sendable] in [["name": "New", "baseUnit": "piece", "category": "chews-of-a-later-version"],
                                               ["name": "New", "baseUnit": "piece"]] {
            let read = try #require(CatalogItem(id: "x", fields: fields))
            #expect(read.category == nil)
            #expect(read.suggestion.category == nil)
        }
    }

    @Test func nameAndBaseUnitAreRequired() {
        #expect(CatalogItem(id: "x", fields: ["brand": "Acme", "baseUnit": "piece"]) == nil)
        #expect(CatalogItem(id: "x", fields: ["name": "Gel", "brand": "Acme"]) == nil)
    }

    // MARK: Categories

    @Test func recoveryAndSupplementsDoNotCountAsFuel() {
        #expect(ProductCategory.allCases.contains(.recovery))
        #expect(!ProductCategory.recovery.countsAsFuel)
        #expect(!ProductCategory.supplement.countsAsFuel)
        #expect(ProductCategory.gel.countsAsFuel)
        #expect(ProductCategory.homemade.countsAsFuel)
    }

    @Test func zeroCarbsWithoutSodiumIsAProductOnlyForRecoveryAndSupplements() {
        #expect(Nutrition.isUsable(carbs: 0, sodium: nil, category: .supplement))
        #expect(Nutrition.isUsable(carbs: 0, sodium: nil, category: .recovery))
        #expect(!Nutrition.isUsable(carbs: 0, sodium: nil, category: .gel))
        #expect(!Nutrition.isUsable(carbs: nil, sodium: nil, category: .supplement))
    }

    @Test func recoveryStockIsNotPartOfTheForecast() {
        let shake = ProductInfo(name: "Shake", category: .recovery, baseUnit: .piece, carbsPerPortionG: 40)
        let gel = ProductInfo(name: "Gel", category: .gel, baseUnit: .piece, carbsPerPortionG: 30)
        let batches = [shake, gel].map { BatchInfo(productID: $0.id, purchaseDate: CalendarDay(year: 2026, month: 12, day: 1), quantityPurchased: 2) }
        let ledger = Ledger(batches.map { Movement(batchID: $0.id, type: .purchase, delta: 2, occurredAt: .distantPast) })
        #expect(StockLot.lots(products: [shake, gel], batches: batches, ledger: ledger).map(\.productID) == [gel.id])
    }

    // MARK: Category in contributions and entries

    @Test func contributionSendsTheCategory() {
        let product = ProductInfo(name: "Shake", category: .recovery, baseUnit: .piece, carbsPerPortionG: 0,
                                  barcode: "4006381333931")
        let submission = CatalogSubmission(product: product, contributor: "a", submittedAt: .distantPast)
        #expect(submission != nil)
        #expect(CatalogRecord.fields(for: submission!)["category"] as? String == "recovery")
    }

    @Test func mergedEntryKeepsTheCategoryAndReadsItBack() {
        let code = try! Barcode("4006381333931")
        let sub = CatalogSubmission(barcode: code, contributor: "a", name: "Shake", category: .recovery, portionAmount: 1,
                                    carbsPerPortionG: 40, submittedAt: .distantPast)
        let merged = CatalogMerge.merge([sub])
        #expect(merged?.category?.value == .recovery)
        let fields = CatalogRecord.fields(for: merged!)
        #expect(fields["category"] as? String == "recovery")
        #expect(CatalogRecord.entry(from: fields)?.category?.value == .recovery)
        #expect(CatalogRecord.entry(from: fields)?.suggestion.category == .recovery)
    }
}

@Suite struct CatalogScanSuggestionTests {
    /// Capsules often state no carbohydrates: a scan still finds them, the value stays missing.
    @Test func scanFindsAnEntryWithoutCarbohydrates() throws {
        let fields: [String: any Sendable] = ["barcode": "4006381333931", "name": "Caps", "baseUnit": "piece",
                                              "portionAmount": 1.0, "category": "supplement", "confirmations": 1]
        #expect(CatalogRecord.entry(from: fields) == nil)
        let s = try #require(CatalogRecord.suggestion(from: fields))
        #expect(s.name == "Caps" && s.carbsPerPortionG == nil && s.category == .supplement && s.barcode == "4006381333931")
    }

    @Test func completeEntriesKeepTheirConfirmations() throws {
        let fields: [String: any Sendable] = ["barcode": "4006381333931", "name": "Gel", "baseUnit": "piece",
                                              "portionAmount": 1.0, "carbsPerPortionG": 40.0, "confirmations": 2]
        #expect(try #require(CatalogRecord.suggestion(from: fields)).confirmations == 2)
    }
}
