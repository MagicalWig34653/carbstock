import Foundation
import Testing
@testable import CarbStockCore

/// Gemeinsamer Katalog: Zusammenführung der Beiträge je Barcode (häufigster Wert, von N bestätigt) und Rechte.
@Suite struct CatalogMergeTests {
    static let code = try! Barcode("2000000000015")
    static func sub(_ who: String, _ name: String, brand: String? = nil, portion: Double = 1, carbs: Double,
                    at t: Double = 0) -> CatalogSubmission {
        CatalogSubmission(barcode: code, contributor: who, name: name, brand: brand,
                          portionAmount: portion, carbsPerPortionG: carbs, submittedAt: Date(timeIntervalSince1970: t))
    }

    @Test func mostCommonValueWinsAndCountsConfirmations() throws {
        let merged = try #require(CatalogMerge.merge([
            Self.sub("a", "NVLT Gel", carbs: 22, at: 1), Self.sub("b", "NVLT Gel", carbs: 22, at: 2),
            Self.sub("c", "NVLT Gel", carbs: 25, at: 3),
        ]))
        #expect(merged.name == .init(value: "NVLT Gel", confirmations: 3))
        #expect(merged.carbsPerPortionG == .init(value: 22, confirmations: 2))
        #expect(merged.contributors == 3)
    }

    @Test func oneVotePerContributorLatestCounts() throws {
        // a ändert seine Meinung; zwei Beiträge von a zählen nur einmal, der jüngste.
        let merged = try #require(CatalogMerge.merge([
            Self.sub("a", "Alt", carbs: 20, at: 1), Self.sub("a", "Neu", carbs: 22, at: 5), Self.sub("b", "Neu", carbs: 22, at: 2),
        ]))
        #expect(merged.name.value == "Neu")
        #expect(merged.name.confirmations == 2)
        #expect(merged.contributors == 2)
    }

    @Test func tieGoesToMostRecentSubmission() throws {
        let merged = try #require(CatalogMerge.merge([Self.sub("a", "X", carbs: 20, at: 1), Self.sub("b", "Y", carbs: 21, at: 9)]))
        #expect(merged.name.value == "Y")
        #expect(merged.carbsPerPortionG.value == 21)
    }

    @Test func textIsComparedWithoutCaseAndWhitespaceAndKeepsMostRecentSpelling() throws {
        let merged = try #require(CatalogMerge.merge([
            Self.sub("a", "nvlt gel ", carbs: 22, at: 1), Self.sub("b", "NVLT Gel", carbs: 22, at: 2),
        ]))
        #expect(merged.name == .init(value: "NVLT Gel", confirmations: 2))
    }

    @Test func carbsAreComparedRoundedToTenthOfAGram() throws {
        let merged = try #require(CatalogMerge.merge([Self.sub("a", "G", carbs: 22.01, at: 1), Self.sub("b", "G", carbs: 21.98, at: 2)]))
        #expect(merged.carbsPerPortionG.confirmations == 2)
    }

    @Test func missingBrandDoesNotVoteButOthersDo() throws {
        let merged = try #require(CatalogMerge.merge([
            Self.sub("a", "G", carbs: 22, at: 1), Self.sub("b", "G", brand: "Nabenwerk", carbs: 22, at: 2),
            Self.sub("c", "G", brand: "nabenwerk", carbs: 22, at: 3),
        ]))
        #expect(merged.brand == .init(value: "nabenwerk", confirmations: 2))
    }

    @Test func noBrandAtAllGivesNil() throws {
        #expect(try #require(CatalogMerge.merge([Self.sub("a", "G", carbs: 22)])).brand == nil)
    }

    @Test func emptyAndForeignBarcodesAreIgnored() throws {
        #expect(CatalogMerge.merge([]) == nil)
        let other = CatalogSubmission(barcode: try Barcode("4006381333931"), contributor: "z", name: "Fremd",
                                      portionAmount: 1, carbsPerPortionG: 9, submittedAt: .distantPast)
        let merged = try #require(CatalogMerge.merge([Self.sub("a", "G", carbs: 22), other]))
        #expect(merged.name.value == "G")
        #expect(merged.contributors == 1)
    }

    @Test func invalidSubmissionsAreIgnored() throws {
        // Leerer Name, Kohlenhydrate ≤ 0 oder Portion ≤ 0 sind keine Stimme.
        let merged = try #require(CatalogMerge.merge([
            Self.sub("a", "  ", carbs: 22), Self.sub("b", "G", carbs: 0), Self.sub("c", "G", portion: 0, carbs: 5),
            Self.sub("d", "Gut", portion: 30, carbs: 22),
        ]))
        #expect(merged.name.value == "Gut")
        #expect(merged.contributors == 1)
        #expect(CatalogMerge.merge([Self.sub("a", "", carbs: 22)]) == nil)
    }

    @Test func mergeIsIndependentOfInputOrder() throws {
        let subs = [Self.sub("a", "X", carbs: 20, at: 1), Self.sub("b", "Y", carbs: 21, at: 2), Self.sub("c", "X", carbs: 21, at: 3)]
        #expect(CatalogMerge.merge(subs) == CatalogMerge.merge(subs.reversed()))
    }
}

/// Rechtemodell: jeder Angemeldete trägt bei, eigene Beiträge ändern/löschen; Löschen fremder Beiträge und
/// zusammengeführter Einträge nur Admin.
@Suite struct CatalogPermissionTests {
    typealias A = CatalogAction
    @Test func rules() {
        let me = CatalogActor(id: "me", role: .user), admin = CatalogActor(id: "root", role: .admin)
        let anon = CatalogActor(id: nil, role: .user)
        #expect(CatalogPermissions.allows(.read, by: anon, owner: nil))
        #expect(!CatalogPermissions.allows(.submit, by: anon, owner: nil))
        #expect(CatalogPermissions.allows(.submit, by: me, owner: nil))
        #expect(CatalogPermissions.allows(.update, by: me, owner: "me"))
        #expect(!CatalogPermissions.allows(.update, by: me, owner: "other"))
        #expect(CatalogPermissions.allows(.delete, by: me, owner: "me"))
        #expect(!CatalogPermissions.allows(.delete, by: me, owner: "other"))
        #expect(CatalogPermissions.allows(.delete, by: admin, owner: "other"))
        #expect(CatalogPermissions.allows(.update, by: admin, owner: "other"))
        #expect(!CatalogPermissions.allows(.deleteEntry, by: me, owner: "me"))
        #expect(CatalogPermissions.allows(.deleteEntry, by: admin, owner: nil))
        #expect(!CatalogPermissions.allows(.update, by: anon, owner: nil))
    }
}
