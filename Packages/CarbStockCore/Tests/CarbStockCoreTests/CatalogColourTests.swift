import Testing
@testable import CarbStockCore

@Suite struct CatalogColourTests {
    private let fields: [String: any Sendable] = [
        "barcode": "4006381333931", "name": "Thing", "brand": "Acme", "baseUnit": "piece", "portionAmount": 1.0,
        "carbsPerPortionG": 25.0, "confirmations": 1, "packColor": "navy", "flavorColor": "#18a999",
    ]

    @Test func scannedAndBrowsedEntriesCarryTheColours() throws {
        let scanned = try #require(CatalogRecord.suggestion(from: fields))
        let browsed = try #require(CatalogItem(id: "x", fields: fields)).suggestion
        for suggestion in [scanned, browsed] {
            #expect(suggestion.packColor == .hue(.navy))
            #expect(suggestion.flavorColor == .custom(0x18a999))
        }
    }

    @Test func missingOrUnreadableColoursStayEmpty() throws {
        var other = fields
        other["packColor"] = "purple"
        other["flavorColor"] = nil
        let suggestion = try #require(CatalogRecord.suggestion(from: other))
        #expect(suggestion.packColor == nil && suggestion.flavorColor == nil)
    }

    @Test func theCatalogColourFillsAnUnchosenColour() {
        for unset in [PackColorChoice.suggested, .automatic] {
            #expect(unset.takingOver(.hue(.navy), previous: nil, unset: unset) == .picked(.hue(.navy)))
            #expect(unset.takingOver(nil, previous: nil, unset: unset) == unset)
        }
    }

    @Test func theUsersOwnColourStays() {
        let own = PackColorChoice.picked(.hue(.red))
        #expect(own.takingOver(.hue(.navy), previous: nil, unset: .suggested) == own)
        #expect(PackColorChoice.kept.takingOver(.hue(.navy), previous: nil, unset: .kept) == .kept)
    }

    @Test func aSecondSuggestionReplacesTheColourOfTheFirst() {
        let first = PackColorChoice.picked(.hue(.navy))
        #expect(first.takingOver(.hue(.black), previous: .hue(.navy), unset: .suggested) == .picked(.hue(.black)))
        #expect(first.takingOver(nil, previous: .hue(.navy), unset: .suggested) == .suggested)
    }
}
