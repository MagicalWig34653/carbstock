import Foundation
import Testing
@testable import CarbStockCore

/// Caffeine in the shared catalog: contributed, merged and suggested on scan.
@Suite struct CatalogCaffeineTests {
    let code = try! Barcode("4006381333931")

    private func submission(_ who: String, caffeine: Double?, at: Double = 0) -> CatalogSubmission {
        let product = ProductInfo(name: "Testgel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25,
                                  hasCaffeine: caffeine != nil, barcode: code.digits, caffeinePerPortionMg: caffeine)
        return CatalogSubmission(product: product, contributor: who, submittedAt: Date(timeIntervalSince1970: at))!
    }

    @Test func aContributionCarriesTheCaffeineAmount() {
        let fields = CatalogRecord.fields(for: submission("a", caffeine: 75))
        #expect(fields["caffeinePerPortionMg"] as? Double == 75)
    }

    @Test func noAmountOrNoCaffeineSendsNoField() {
        #expect(CatalogRecord.fields(for: submission("a", caffeine: nil))["caffeinePerPortionMg"] == nil)
        #expect(CatalogRecord.fields(for: submission("a", caffeine: 0))["caffeinePerPortionMg"] == nil)
    }

    @Test func theMostFrequentAmountWinsAndContributionsWithoutOneDoNotVote() throws {
        let entry = try #require(CatalogMerge.merge([
            submission("a", caffeine: nil), submission("b", caffeine: nil), submission("c", caffeine: nil),
            submission("d", caffeine: 75, at: 1), submission("e", caffeine: 75, at: 2), submission("f", caffeine: 100, at: 3),
        ]))
        #expect(entry.caffeinePerPortionMg == Confirmed(value: 75, confirmations: 2))
        #expect(CatalogRecord.fields(for: entry)["caffeinePerPortionMg"] as? Double == 75)
    }

    @Test func anEvenSplitIsDisputed() throws {
        let proposal = try #require(CatalogModeration.proposal(for: [
            submission("a", caffeine: 75, at: 1), submission("b", caffeine: 100, at: 2),
        ]))
        #expect(proposal.flags.contains(.disputed(.caffeinePerPortionMg)))
        let agreed = try #require(CatalogModeration.proposal(for: [
            submission("a", caffeine: 75), submission("b", caffeine: 75), submission("c", caffeine: nil),
        ]))
        #expect(!agreed.flags.contains(.disputed(.caffeinePerPortionMg)))
    }

    @Test func aPublishedEntrySuggestsTheAmountAlsoAsAWholeNumber() throws {
        var fields = CatalogRecord.fields(for: try #require(CatalogMerge.merge([submission("a", caffeine: 75)])))
        #expect(CatalogRecord.suggestion(from: fields)?.caffeinePerPortionMg == 75)
        fields["caffeinePerPortionMg"] = 80
        #expect(CatalogRecord.suggestion(from: fields)?.caffeinePerPortionMg == 80)
    }
}
