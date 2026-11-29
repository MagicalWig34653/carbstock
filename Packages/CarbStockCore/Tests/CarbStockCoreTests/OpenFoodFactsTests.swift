import Foundation
import Testing
@testable import CarbStockCore

/// Antworten von Open Food Facts (API v2) lesen. Kein Netzwerk: die Fixture ist die echte Antwort vom 29.11.2026
/// für 3830081921591 (Daten: Open Food Facts, openfoodfacts.org, ODbL).
@Suite struct OpenFoodFactsTests {
    static func fixture() throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/off-3830081921591.json"))
    }

    private func found(_ json: String) throws -> ProductSuggestion {
        let result = OpenFoodFacts.result(status: 200, data: Data(json.utf8))
        guard case .found(let suggestion) = result else {
            Issue.record("kein Treffer: \(result)")
            throw Barcode.Failure.empty
        }
        return suggestion
    }

    /// Der Abruf enthält nur die Nummer und die Liste der gewünschten Felder.
    @Test func theRequestCarriesOnlyTheNumber() throws {
        let url = OpenFoodFacts.productURL(for: try Barcode("3830081921591"))
        #expect(url.scheme == "https" && url.host() == "world.openfoodfacts.org")
        #expect(url.path() == "/api/v2/product/3830081921591.json")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.map(\.name) == ["fields"])
        #expect(items.first?.value == "product_name,product_name_de,brands,quantity,product_quantity,serving_size,serving_quantity,nutriments")
    }

    @Test func theTestProductIsRead() throws {
        guard case .found(let s) = OpenFoodFacts.result(status: 200, data: try Self.fixture()) else {
            Issue.record("kein Treffer"); return
        }
        #expect(s.name == "NRGY Unit Gel")
        #expect(s.brand == "Nduranz")
        #expect(s.sizeText == "75g")
        #expect(s.portionAmount == 75)
        #expect(s.carbsPerPortionG == 45)
        #expect(s.carbsPer100 == 60)
        #expect(!s.carbsAreComputed)
    }

    /// Treffer ohne Kohlenhydrate reichen: Name, Marke, Größe, den Rest trägt man von Hand ein.
    @Test func aHitWithoutCarbsIsStillAHit() throws {
        let s = try found(#"{"status":1,"product":{"product_name":"Gel","brands":"4Endurance, Nduranz","quantity":"60 ml","nutriments":{}}}"#)
        #expect(s.name == "Gel")
        #expect(s.brand == "4Endurance")
        #expect(s.sizeText == "60 ml")
        #expect(s.carbsPerPortionG == nil)
        #expect(s.carbsPer100 == nil)
    }

    @Test func theGermanNameWins() throws {
        #expect(try found(#"{"status":1,"product":{"product_name":"Strawberry","product_name_de":"Erdbeere"}}"#).name == "Erdbeere")
        #expect(try found(#"{"status":1,"product":{"product_name":" Strawberry ","product_name_de":""}}"#).name == "Strawberry")
    }

    @Test func carbsPerPortionAreComputedFromHundredGramsAndPortionSize() throws {
        let s = try found(#"{"status":1,"product":{"product_name":"Riegel","product_quantity":"120","serving_quantity":"40","nutriments":{"carbohydrates_100g":"65"}}}"#)
        #expect(s.portionAmount == 40)
        #expect(s.carbsPerPortionG == 26)
        #expect(s.carbsAreComputed)
    }

    @Test func aSmallPackageCountsAsOnePortion() throws {
        let s = try found(#"{"status":1,"product":{"product_name":"Gel","product_quantity":60,"nutriments":{"carbohydrates_100g":50}}}"#)
        #expect(s.portionAmount == 60)
        #expect(s.carbsPerPortionG == 30)
        #expect(s.carbsAreComputed)
    }

    /// Eine große Dose ist keine Portion: dann bleibt nur der Wert je 100 g.
    @Test func aLargePackageIsNotAPortion() throws {
        let s = try found(#"{"status":1,"product":{"product_name":"Pulver","product_quantity":1000,"nutriments":{"carbohydrates_100g":90}}}"#)
        #expect(s.portionAmount == nil)
        #expect(s.carbsPerPortionG == nil)
        #expect(s.carbsPer100 == 90)
    }

    /// Unmögliche Werte (mehr Kohlenhydrate als Gewicht, negativ, null) werden nicht vorgeschlagen.
    @Test func impossibleValuesAreDropped() throws {
        let s = try found(#"{"status":1,"product":{"product_name":"Gel","serving_quantity":40,"nutriments":{"carbohydrates_100g":160,"carbohydrates_serving":55}}}"#)
        #expect(s.carbsPer100 == nil)
        #expect(s.carbsPerPortionG == nil)
        let zero = try found(#"{"status":1,"product":{"product_name":"Wasser","nutriments":{"carbohydrates_100g":0,"carbohydrates_serving":-3}}}"#)
        #expect(zero.carbsPer100 == nil && zero.carbsPerPortionG == nil)
    }

    @Test func notFoundIsItsOwnState() {
        #expect(OpenFoodFacts.result(status: 404, data: Data(#"{"status":0,"status_verbose":"product not found"}"#.utf8)) == .notFound)
        #expect(OpenFoodFacts.result(status: 200, data: Data(#"{"status":0,"status_verbose":"no code or invalid code"}"#.utf8)) == .notFound)
        // Ein Eintrag ohne irgendetwas Brauchbares ist kein Treffer.
        #expect(OpenFoodFacts.result(status: 200, data: Data(#"{"status":1,"product":{"product_name":""}}"#.utf8)) == .notFound)
    }

    @Test(arguments: [429, 500, 502, 503])
    func anOverloadedServiceIsUnavailable(status: Int) {
        #expect(OpenFoodFacts.result(status: status, data: Data("<html>busy</html>".utf8)) == .unavailable)
    }

    @Test func anUnreadableAnswerIsUnavailable() {
        #expect(OpenFoodFacts.result(status: 200, data: Data("<html>Wartung</html>".utf8)) == .unavailable)
        #expect(OpenFoodFacts.result(status: 200, data: Data()) == .unavailable)
    }
}
