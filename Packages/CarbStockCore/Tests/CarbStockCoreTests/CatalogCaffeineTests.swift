import Foundation
import Testing
@testable import CarbStockCore

/// Caffeine in the shared catalog: contributed, merged and suggested on scan.
@Suite struct CatalogCaffeineTests {
    let code = try! Barcode("4006381333931")

    /// `caffeinated`: the "with caffeine" switch of a gel; `nil` amount with the switch on = not known.
    private func submission(_ who: String, caffeine: Double?, caffeinated: Bool = true, category: ProductCategory = .gel,
                            at: Double = 0) -> CatalogSubmission {
        let product = ProductInfo(name: "Testgel", category: category, baseUnit: .piece, carbsPerPortionG: 25,
                                  hasCaffeine: caffeinated, barcode: code.digits, caffeinePerPortionMg: caffeine)
        return CatalogSubmission(product: product, contributor: who, submittedAt: Date(timeIntervalSince1970: at))!
    }

    @Test func aContributionCarriesTheCaffeineAmount() {
        let fields = CatalogRecord.fields(for: submission("a", caffeine: 75))
        #expect(fields["caffeinePerPortionMg"] as? Double == 75)
    }

    /// 0 mg means "without caffeine", a missing field means "not known".
    @Test func withoutCaffeineIsZeroAndAnUnknownAmountSendsNoField() {
        func sent(_ s: CatalogSubmission) -> Double? { CatalogRecord.fields(for: s)["caffeinePerPortionMg"] as? Double }
        #expect(sent(submission("a", caffeine: nil, caffeinated: false)) == 0)
        #expect(sent(submission("a", caffeine: nil)) == nil)
        #expect(sent(submission("a", caffeine: 0)) == nil)
        #expect(sent(submission("a", caffeine: nil, caffeinated: false, category: .drink)) == nil)
        #expect(sent(submission("a", caffeine: 0, caffeinated: false, category: .drink)) == 0)
    }

    @Test func withoutCaffeineSurvivesMergeAndSuggestion() throws {
        let entry = try #require(CatalogMerge.merge([
            submission("a", caffeine: nil, caffeinated: false), submission("b", caffeine: nil, caffeinated: false, at: 1),
        ]))
        #expect(entry.caffeinePerPortionMg == Confirmed(value: 0, confirmations: 2))
        #expect(CatalogRecord.suggestion(from: CatalogRecord.fields(for: entry))?.caffeinePerPortionMg == 0)
    }

    /// An older app reads an entry whose category a newer version introduced.
    @Test func anUnknownCategoryDoesNotHideTheEntry() throws {
        var fields = CatalogRecord.fields(for: try #require(CatalogMerge.merge([submission("a", caffeine: 75)])))
        fields["category"] = "chews-of-a-later-version"
        let suggestion = try #require(CatalogRecord.suggestion(from: fields))
        #expect(suggestion.category == nil)
        #expect(suggestion.caffeinePerPortionMg == 75)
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

    /// Who votes is decided like for sodium: the latest contribution of a person, an earlier amount of theirs is gone.
    @Test func anEarlierAmountOfAContributorDoesNotCount() throws {
        let proposal = try #require(CatalogModeration.proposal(for: [
            submission("a", caffeine: 75, at: 1), submission("b", caffeine: 80, at: 2), submission("b", caffeine: nil, at: 3),
        ]))
        #expect(!proposal.flags.contains(.disputed(.caffeinePerPortionMg)))
    }

    @Test func aPublishedEntrySuggestsTheAmountAlsoAsAWholeNumber() throws {
        var fields = CatalogRecord.fields(for: try #require(CatalogMerge.merge([submission("a", caffeine: 75)])))
        #expect(CatalogRecord.suggestion(from: fields)?.caffeinePerPortionMg == 75)
        fields["caffeinePerPortionMg"] = 80
        #expect(CatalogRecord.suggestion(from: fields)?.caffeinePerPortionMg == 80)
    }
}
