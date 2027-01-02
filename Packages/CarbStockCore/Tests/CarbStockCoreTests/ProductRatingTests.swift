import Foundation
import Testing
@testable import CarbStockCore

/// Own rating per product: stars and a short note (card 37B71FCD). Private: backup and merge yes, shared catalog never.
@Suite struct ProductRatingTests {
    private func product(stars: Int? = nil, note: String? = nil, barcode: String? = nil) -> ProductInfo {
        ProductInfo(name: "Test Gel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25, barcode: barcode,
                    rating: stars, ratingNote: note)
    }

    @Test func tappingAStarSetsItAndTappingItAgainClears() {
        #expect(ProductRating.tapping(4, current: nil) == 4)
        #expect(ProductRating.tapping(2, current: 4) == 2)
        #expect(ProductRating.tapping(4, current: 4) == nil)
    }

    @Test func onlyOneToFiveStarsAndNoBlankNote() {
        #expect(ProductRating(stars: 0, note: "  \n").stars == nil)
        #expect(ProductRating(stars: 6, note: nil).stars == nil)
        #expect(ProductRating(stars: 5, note: "  gut am Berg \n") == ProductRating(stars: 5, note: "gut am Berg"))
        #expect(ProductRating(stars: nil, note: " ").note == nil)
    }

    @Test func ratingAndNoteSurviveTheBackup() throws {
        let doc = BackupDocument(exportedAt: Date(timeIntervalSince1970: 0), products: [product(stars: 4, note: "etwas süß")])
        let back = try BackupDocument.decode(try doc.encoded())
        #expect(back.products.first?.rating == 4)
        #expect(back.products.first?.ratingNote == "etwas süß")
    }

    @Test func olderBackupWithoutRatingStillDecodes() throws {
        let doc = BackupDocument(exportedAt: Date(timeIntervalSince1970: 0), products: [product()])
        let text = String(decoding: try doc.encoded(), as: UTF8.self)
        #expect(!text.contains("rating"), "an unrated product writes no key")
        let back = try BackupDocument.decode(Data(text.utf8))
        #expect(back.products.first?.rating == nil && back.products.first?.ratingNote == nil)
    }

    @Test func importPlanCarriesTheRating() {
        let doc = BackupDocument(exportedAt: Date(timeIntervalSince1970: 0), products: [product(stars: 3, note: "ok")])
        let plan = doc.importPlan(knownProducts: [], knownBatches: [], knownMovements: [], knownSessions: [], knownTemplate: [])
        #expect(plan.products.first?.ownRating == ProductRating(stars: 3, note: "ok"))
    }

    /// Merging duplicates: the product that stays keeps its own rating, gaps are filled from the other one.
    @Test func mergeKeepsTheTargetAndFillsGaps() {
        let target = ProductRating(stars: nil, note: "eigene Notiz")
        let source = ProductRating(stars: 2, note: "andere Notiz")
        #expect(target.filledUp(from: source) == ProductRating(stars: 2, note: "eigene Notiz"))
        #expect(source.filledUp(from: target) == source)
    }

    @Test func theRatingNeverReachesTheSharedCatalog() throws {
        let plain = product(barcode: "4006381333931"), rated = product(stars: 1, note: "nie wieder", barcode: "4006381333931")
        let at = Date(timeIntervalSince1970: 0)
        let without = try #require(CatalogSubmission(product: plain, contributor: "c", submittedAt: at))
        let with = try #require(CatalogSubmission(product: rated, contributor: "c", submittedAt: at))
        let fields = CatalogRecord.fields(for: with)
        #expect(Set(fields.keys) == Set(CatalogRecord.fields(for: without).keys))
        #expect(!String(describing: fields).contains("nie wieder"))
        #expect(with == without)
    }
}
