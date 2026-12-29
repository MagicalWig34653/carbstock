import Foundation
import Testing
@testable import CarbStockCore

/// Sodium, bicarbonate and products without carbohydrates (docs/konzept-karoo.md, stage 1).
@Suite struct SodiumProductTests {
    let code = try! Barcode("4006381333931")

    private func capsule(carbs: Double = 0, sodium: Double? = 215, bicarbonate: Bool = false) -> ProductInfo {
        ProductInfo(name: "Salzkapsel", category: .supplement, baseUnit: .piece, carbsPerPortionG: carbs,
                    barcode: code.digits, sodiumPerPortionMg: sodium, hasBicarbonate: bicarbonate)
    }

    private func submission(_ who: String, carbs: Double = 25, sodium: Double?, bicarbonate: Bool = false,
                            at: Double = 0) -> CatalogSubmission {
        CatalogSubmission(barcode: code, contributor: who, name: "Testgel", portionAmount: 1, carbsPerPortionG: carbs,
                          sodiumPerPortionMg: sodium, hasBicarbonate: bicarbonate,
                          submittedAt: Date(timeIntervalSince1970: at))
    }

    // MARK: Which values make a product

    @Test func zeroCarbsNeedSodium() {
        #expect(Nutrition.isUsable(carbs: 25, sodium: nil))
        #expect(Nutrition.isUsable(carbs: 25, sodium: 0))
        #expect(Nutrition.isUsable(carbs: 0, sodium: 215))
        #expect(!Nutrition.isUsable(carbs: 0, sodium: nil))
        #expect(!Nutrition.isUsable(carbs: 0, sodium: 0))
        #expect(!Nutrition.isUsable(carbs: nil, sodium: 215))
        #expect(!Nutrition.isUsable(carbs: 25, sodium: -1))
        #expect(!Nutrition.isUsable(carbs: -1, sodium: 215))
        #expect(!Nutrition.isUsable(carbs: .infinity, sodium: nil))
        #expect(!Nutrition.isUsable(carbs: 25, sodium: .nan))
    }

    // MARK: Marks on the pack

    @Test func marksTellUnknownFromNoSodium() {
        #expect(ProductMark.of(capsule(carbs: 25, sodium: nil)) == [])
        #expect(ProductMark.of(capsule(carbs: 25, sodium: 0)) == [.noElectrolytes])
        #expect(ProductMark.of(capsule(carbs: 25, sodium: 200)) == [])
        #expect(ProductMark.of(capsule()) == [.electrolytes])
        #expect(ProductMark.of(capsule(bicarbonate: true)) == [.bicarbonate])
        var gel = capsule(carbs: 25, sodium: 0)
        gel.hasCaffeine = true
        #expect(ProductMark.of(gel) == [.caffeine, .noElectrolytes])
    }

    // MARK: Stored values

    @Test func productInfoRoundTripsAndOldDataReadsAsUnknown() throws {
        let data = try JSONEncoder().encode(capsule(sodium: 0, bicarbonate: true))
        let back = try JSONDecoder().decode(ProductInfo.self, from: data)
        #expect(back.sodiumPerPortionMg == 0 && back.hasBicarbonate && back.category == .supplement)
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["sodiumPerPortionMg"] = nil
        object["hasBicarbonate"] = nil
        let old = try JSONDecoder().decode(ProductInfo.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.sodiumPerPortionMg == nil && !old.hasBicarbonate)
    }

    // MARK: Catalog

    @Test func aCapsuleWithoutCarbsCanBeContributed() throws {
        #expect(CatalogSubmission.missing(in: capsule(bicarbonate: true)) == [])
        let s = try #require(CatalogSubmission(product: capsule(bicarbonate: true), contributor: "a", submittedAt: .distantPast))
        let fields = CatalogRecord.fields(for: s)
        #expect(fields["carbsPerPortionG"] as? Double == 0)
        #expect(fields["sodiumPerPortionMg"] as? Double == 215)
        #expect(fields["hasBicarbonate"] as? Int == 1)
        // Supplements may bring no sodium at all (vitamins); for other categories 0 g still needs sodium.
        #expect(CatalogSubmission.missing(in: capsule(sodium: nil)) == [])
        var gel = capsule(sodium: nil)
        gel.category = .gel
        #expect(CatalogSubmission.missing(in: gel) == [.carbs])
    }

    @Test func unknownSodiumSendsNoFieldAndZeroDoes() throws {
        let unknown = CatalogRecord.fields(for: submission("a", sodium: nil))
        #expect(unknown["sodiumPerPortionMg"] == nil)
        #expect(unknown["hasBicarbonate"] == nil)
        #expect(CatalogRecord.fields(for: submission("a", sodium: 0))["sodiumPerPortionMg"] as? Double == 0)
    }

    /// Contributions without a sodium value do not vote; zero is a value.
    @Test func mergeVotesOnSodiumAndBicarbonate() throws {
        let merged = try #require(CatalogMerge.merge([
            submission("a", sodium: nil, at: 1), submission("b", sodium: nil, at: 2), submission("c", sodium: 0, bicarbonate: true, at: 3),
        ]))
        #expect(merged.sodiumPerPortionMg == Confirmed(value: 0, confirmations: 1))
        #expect(!merged.hasBicarbonate.value)
        #expect(try #require(CatalogMerge.merge([submission("a", sodium: nil)])).sodiumPerPortionMg == nil)
        #expect(CatalogRecord.fields(for: merged)["sodiumPerPortionMg"] as? Double == 0)
        #expect(CatalogModeration.proposal(for: [submission("a", sodium: 100), submission("b", sodium: 300)])?
            .flags.contains(.disputed(.sodiumPerPortionMg)) == true)
    }

    @Test func aPublishedEntryWithoutCarbsIsReadAndSuggested() throws {
        var fields: [String: any Sendable] = ["barcode": code.digits, "name": "Salzkapsel", "baseUnit": "piece",
                                              "portionAmount": 1.0, "carbsPerPortionG": 0.0, "confirmations": 1,
                                              "sodiumPerPortionMg": 215.0, "hasBicarbonate": 1]
        let entry = try #require(CatalogRecord.entry(from: fields))
        #expect(entry.suggestion.sodiumPerPortionMg == 215)
        #expect(entry.suggestion.hasBicarbonate == true)
        #expect(entry.suggestion.carbsPerPortionG == 0)
        fields["sodiumPerPortionMg"] = nil
        #expect(CatalogRecord.entry(from: fields) == nil)
    }

    // MARK: Buying and merging

    /// An offer without carbohydrates cannot be weighed against the demand, and the text says why.
    @Test func advisorDoesNotJudgeAProductWithoutCarbs() {
        let today = CalendarDay(year: 2026, month: 12, day: 28)
        let context = PurchaseContext(today: today, lots: [],
                                      series: DemandSeries(start: today, dailyG: Array(repeating: 100, count: 300), reachedCap: true))
        let result = PurchaseAdvisor.assess(offer: PurchaseOffer(product: capsule(), quantity: 30, totalPriceCents: 900),
                                            context: context)
        #expect(result.verdict == .notAssessable)
        #expect(result.reasons.first?.text.contains("keine Kohlenhydrate") == true)
        #expect(result.offerPricePer100gCarbs == nil)
    }

    @Test func productsWithDifferentSodiumAreNotMerged() {
        let a = capsule(carbs: 25, sodium: 200)
        var b = a
        b.id = UUID()
        #expect(DuplicateProducts.canMerge(a, into: b))
        b.sodiumPerPortionMg = nil
        #expect(!DuplicateProducts.canMerge(a, into: b))
        b.sodiumPerPortionMg = 200
        b.hasBicarbonate = true
        #expect(!DuplicateProducts.canMerge(a, into: b))
    }

    @Test func carbBreakdownHasNoEmptyCategoryForCapsules() {
        let product = capsule()
        let batch = BatchInfo(productID: product.id, purchaseDate: CalendarDay(year: 2026, month: 12, day: 1),
                              quantityPurchased: 30)
        let ledger = Ledger([Movement(batchID: batch.id, type: .purchase, delta: 30,
                                      occurredAt: Date(timeIntervalSince1970: 0))])
        #expect(StockBreakdown.carbsByCategory(products: [product], batches: [batch], ledger: ledger).isEmpty)
    }
}
