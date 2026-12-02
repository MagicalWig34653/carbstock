import Foundation
import Testing
@testable import CarbStockCore

/// Nachgestellte öffentliche Datenbank hinter dem Protokoll `ProductCatalog`.
final class FakeCatalog: ProductCatalog, @unchecked Sendable {
    var entries: [String: MergedCatalogEntry] = [:]
    var fails = false
    private(set) var lookups: [String] = []
    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry? {
        lookups.append(code.digits)
        if fails { throw CatalogError.unavailable }
        return entries[code.digits]
    }
}

final class FakeOFF: SuggestionSource, @unchecked Sendable {
    var result: OpenFoodFacts.Result = .notFound
    private(set) var calls = 0
    func suggestion(for code: Barcode) async -> OpenFoodFacts.Result { calls += 1; return result }
}

@Suite struct ScanResolverTests {
    let code = try! Barcode("3830081921591")
    func entry() -> MergedCatalogEntry {
        CatalogMerge.merge([CatalogSubmission(barcode: code, contributor: "a", name: "Katalog-Gel", portionAmount: 1,
                                              carbsPerPortionG: 22, submittedAt: .distantPast)])!
    }
    func own(archived: Bool = false) -> ProductInfo { archived ? ownArchived : ownActive }
    let ownActive: ProductInfo
    let ownArchived: ProductInfo
    init() {
        ownActive = ProductInfo(name: "Eigenes Gel", category: .gel, baseUnit: .piece, carbsPerPortionG: 20, barcode: code.digits)
        ownArchived = ProductInfo(name: "Altes Gel", category: .gel, baseUnit: .piece, carbsPerPortionG: 20, isArchived: true, barcode: code.digits)
    }

    @Test func ownStockComesFirstAndSkipsNetwork() async {
        let cat = FakeCatalog(), off = FakeOFF()
        cat.entries[code.digits] = entry()
        let r = await ScanResolver(catalog: cat, openFoodFacts: off).resolve(code, own: [own()])
        #expect(r == .own([ownActive]))
        #expect(cat.lookups.isEmpty && off.calls == 0)
    }

    @Test func catalogBeforeOpenFoodFacts() async {
        let cat = FakeCatalog(), off = FakeOFF()
        cat.entries[code.digits] = entry()
        off.result = .found(ProductSuggestion(name: "OFF"))
        let r = await ScanResolver(catalog: cat, openFoodFacts: off).resolve(code, own: [])
        #expect(r == .catalog(entry()))
        #expect(off.calls == 0)
    }

    @Test func openFoodFactsWhenCatalogHasNothing() async {
        let cat = FakeCatalog(), off = FakeOFF()
        off.result = .found(ProductSuggestion(name: "OFF"))
        let r = await ScanResolver(catalog: cat, openFoodFacts: off).resolve(code, own: [])
        #expect(r == .openFoodFacts(ProductSuggestion(name: "OFF")))
        #expect(cat.lookups == [code.digits])
    }

    @Test func catalogOutageFallsThroughToOpenFoodFacts() async {
        let cat = FakeCatalog(), off = FakeOFF()
        cat.fails = true
        off.result = .found(ProductSuggestion(name: "OFF"))
        let r = await ScanResolver(catalog: cat, openFoodFacts: off).resolve(code, own: [])
        #expect(r == .openFoodFacts(ProductSuggestion(name: "OFF")))
    }

    @Test func nothingFoundMeansManualEntryAndReportsOutage() async {
        let cat = FakeCatalog(), off = FakeOFF()
        #expect(await ScanResolver(catalog: cat, openFoodFacts: off).resolve(code, own: []) == .unknown(offUnavailable: false))
        off.result = .unavailable
        #expect(await ScanResolver(catalog: cat, openFoodFacts: off).resolve(code, own: []) == .unknown(offUnavailable: true))
    }

    @Test func archivedOwnProductStillWinsWhenNoActiveOne() async {
        let cat = FakeCatalog(), off = FakeOFF()
        let r = await ScanResolver(catalog: cat, openFoodFacts: off).resolve(code, own: [own(archived: true)])
        #expect(r == .own([ownArchived]))
    }
}

@Suite struct SuggestionResolverTests {
    let code = try! Barcode("3830081921591")
    func merged() -> MergedCatalogEntry {
        CatalogModeration.proposal(for: [CatalogSubmission(barcode: code, contributor: "a", name: "Katalog", portionAmount: 1,
                                                           carbsPerPortionG: 22, submittedAt: .distantPast)])!.entry
    }

    @Test func formLookupAsksCatalogFirstThenOpenFoodFacts() async {
        let cat = FakeCatalog(), off = FakeOFF()
        cat.entries[code.digits] = merged()
        off.result = .found(ProductSuggestion(name: "OFF"))
        let r = await ScanResolver(catalog: cat, openFoodFacts: off).suggest(code)
        #expect(r == .found(merged().suggestion, source: .catalog))
        #expect(off.calls == 0)
        cat.entries = [:]
        #expect(await ScanResolver(catalog: cat, openFoodFacts: off).suggest(code) == .found(ProductSuggestion(name: "OFF"), source: .openFoodFacts))
    }

    @Test func formLookupFallsBackWhenCatalogIsDown() async {
        let cat = FakeCatalog(), off = FakeOFF()
        cat.fails = true
        off.result = .notFound
        #expect(await ScanResolver(catalog: cat, openFoodFacts: off).suggest(code) == .notFound)
        off.result = .unavailable
        #expect(await ScanResolver(catalog: cat, openFoodFacts: off).suggest(code) == .unavailable)
    }
}
