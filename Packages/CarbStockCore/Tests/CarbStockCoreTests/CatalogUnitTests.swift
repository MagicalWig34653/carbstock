import Foundation
import Testing
@testable import CarbStockCore

/// Abnahme B1: Ein Beitrag trägt seine Basiseinheit. Stück-Produkte melden Kohlenhydrate je Stück, Gramm-Produkte
/// eine Portion in Gramm. Die Zusammenführung vermischt beides nicht, der Vorschlag zeigt die Einheit.
@Suite struct CatalogUnitTests {
    static let code = try! Barcode("3830081921591")
    static func sub(_ who: String, _ unit: BaseUnit, portion: Double, carbs: Double, at t: Double = 0) -> CatalogSubmission {
        CatalogSubmission(barcode: code, contributor: who, name: "Gel", baseUnit: unit, portionAmount: portion,
                          carbsPerPortionG: carbs, submittedAt: Date(timeIntervalSince1970: t))
    }

    // MARK: Beitrag aus einem eigenen Produkt

    @Test func pieceProductContributesCarbsPerPiece() throws {
        let gel = ProductInfo(name: " NRGY Unit Gel ", brand: "NRGY", category: .gel, baseUnit: .piece, carbsPerPortionG: 45,
                              barcode: Self.code.digits)
        let s = try #require(CatalogSubmission(product: gel, contributor: "p", submittedAt: .distantPast))
        #expect(s.baseUnit == .piece && s.portionAmount == 1 && s.carbsPerPortionG == 45)
        #expect(s.name == "NRGY Unit Gel" && s.brand == "NRGY")
    }

    @Test func gramProductContributesPortionInGram() throws {
        let powder = ProductInfo(name: "Drink Mix", category: .drink, baseUnit: .gram, portionAmount: 60, carbsPerPortionG: 40,
                                 barcode: Self.code.digits)
        let s = try #require(CatalogSubmission(product: powder, contributor: "p", submittedAt: .distantPast))
        #expect(s.baseUnit == .gram && s.portionAmount == 60 && s.carbsPerPortionG == 40)
    }

    @Test func incompleteProductGivesNoSubmission() {
        let noCode = ProductInfo(name: "Gel", category: .gel, baseUnit: .piece, carbsPerPortionG: 45)
        let noName = ProductInfo(name: "  ", category: .gel, baseUnit: .piece, carbsPerPortionG: 45, barcode: Self.code.digits)
        let noCarbs = ProductInfo(name: "Gel", category: .gel, baseUnit: .piece, carbsPerPortionG: 0, barcode: Self.code.digits)
        for p in [noCode, noName, noCarbs] {
            #expect(CatalogSubmission(product: p, contributor: "p", submittedAt: .distantPast) == nil)
            #expect(CatalogSubmission.missing(in: p).isEmpty == false)
        }
        #expect(CatalogSubmission.missing(in: noCarbs) == [.carbs])
    }

    // MARK: Zusammenführung

    @Test func mergeVotesTheUnitFirstAndIgnoresOtherUnits() throws {
        // Zwei melden „45 g je Stück“, einer „60 g Portion mit 40 g“: Die Portion 60 darf nicht mit „1 Stück“ konkurrieren.
        let merged = try #require(CatalogMerge.merge([
            Self.sub("a", .piece, portion: 1, carbs: 45, at: 1), Self.sub("b", .piece, portion: 1, carbs: 45, at: 2),
            Self.sub("c", .gram, portion: 60, carbs: 40, at: 3),
        ]))
        #expect(merged.baseUnit == .init(value: .piece, confirmations: 2))
        #expect(merged.carbsPerPortionG == .init(value: 45, confirmations: 2))
        #expect(merged.portionAmount.value == 1)
        #expect(merged.contributors == 3)
    }

    @Test func splitUnitIsFlaggedForReview() throws {
        let p = try #require(CatalogModeration.proposal(for: [
            Self.sub("a", .piece, portion: 1, carbs: 45, at: 1), Self.sub("b", .gram, portion: 60, carbs: 40, at: 2),
        ]))
        #expect(p.flags.contains(.disputed(.baseUnit)))
    }

    @Test func implausibleCarbsUseTheEntryUnit() throws {
        let gram = try #require(CatalogModeration.proposal(for: [
            Self.sub("a", .gram, portion: 30, carbs: 45), Self.sub("b", .gram, portion: 30, carbs: 45),
        ]))
        #expect(gram.flags == [.implausibleCarbs])
        let piece = try #require(CatalogModeration.proposal(for: [
            Self.sub("a", .piece, portion: 1, carbs: 45), Self.sub("b", .piece, portion: 1, carbs: 45),
        ]))
        #expect(piece.flags.isEmpty)
    }

    // MARK: Datensatz und Vorschlag

    @Test func unitTravelsThroughRecordFields() throws {
        let sub = Self.sub("a", .piece, portion: 1, carbs: 45)
        #expect(CatalogRecord.fields(for: sub)["baseUnit"] as? String == "piece")
        let entry = try #require(CatalogMerge.merge([sub]))
        let fields = CatalogRecord.fields(for: entry)
        #expect(fields["baseUnit"] as? String == "piece")
        #expect(CatalogRecord.entry(from: fields)?.baseUnit.value == .piece)
        // Ohne Einheit ist ein Eintrag mehrdeutig und wird nicht gezeigt.
        var noUnit = fields
        noUnit["baseUnit"] = nil
        #expect(CatalogRecord.entry(from: noUnit) == nil)
    }

    @Test func pieceEntrySuggestsCarbsPerPieceWithoutGramPortion() throws {
        let entry = try #require(CatalogMerge.merge([
            Self.sub("a", .piece, portion: 1, carbs: 45), Self.sub("b", .piece, portion: 1, carbs: 45),
        ]))
        let s = entry.suggestion
        #expect(s.portionUnit == .piece)
        #expect(s.portionAmount == nil, "1 Stück ist keine Portion in Gramm")
        #expect(s.carbsPerPortionG == 45)
        #expect(s.confirmations == 2)
    }

    @Test func gramEntrySuggestsPortionInGram() throws {
        let entry = try #require(CatalogMerge.merge([Self.sub("a", .gram, portion: 60, carbs: 40)]))
        let s = entry.suggestion
        #expect(s.portionUnit == .gram && s.portionAmount == 60 && s.carbsPerPortionG == 40 && s.confirmations == 1)
    }
}

/// Abnahme N4: Hat der Katalog geantwortet (ohne Treffer) und nur Open Food Facts ist weg, sagt das Ergebnis genau das.
@Suite struct SuggestionOutageTests {
    let code = try! Barcode("3830081921591")

    @Test func onlyOpenFoodFactsDownIsReportedAsSuch() async {
        let cat = FakeCatalog(), off = FakeOFF()
        off.result = .unavailable
        #expect(await ScanResolver(catalog: cat, openFoodFacts: off).suggest(code) == .openFoodFactsUnavailable)
        cat.fails = true
        #expect(await ScanResolver(catalog: cat, openFoodFacts: off).suggest(code) == .unavailable)
    }
}
