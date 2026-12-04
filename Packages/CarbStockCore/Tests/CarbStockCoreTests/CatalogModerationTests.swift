import Foundation
import Testing
@testable import CarbStockCore

/// Moderation: Beiträge sind nicht öffentlich; erst ein Admin veröffentlicht den zusammengeführten Eintrag.
@Suite struct CatalogModerationTests {
    static let code = try! Barcode("3830081921591")
    static func sub(_ who: String, _ name: String = "Gel", carbs: Double = 22, at t: Double = 0) -> CatalogSubmission {
        CatalogSubmission(barcode: code, contributor: who, name: name, portionAmount: 1, carbsPerPortionG: carbs,
                          submittedAt: Date(timeIntervalSince1970: t))
    }

    @Test func permissionsForUnpublishedSubmissions() {
        let me = CatalogActor(id: "me", role: .user), admin = CatalogActor(id: "root", role: .admin)
        #expect(CatalogPermissions.allows(.readSubmission, by: me, owner: "me"))
        #expect(!CatalogPermissions.allows(.readSubmission, by: me, owner: "other"))
        #expect(!CatalogPermissions.allows(.readSubmission, by: CatalogActor(id: nil, role: .user), owner: nil))
        #expect(CatalogPermissions.allows(.readSubmission, by: admin, owner: "other"))
        #expect(!CatalogPermissions.allows(.publishEntry, by: me, owner: "me"))
        #expect(CatalogPermissions.allows(.publishEntry, by: admin, owner: nil))
    }

    @Test func proposalCarriesMergedEntry() throws {
        let p = try #require(CatalogModeration.proposal(for: [Self.sub("a"), Self.sub("b"), Self.sub("c")]))
        #expect(p.entry.name.confirmations == 3)
        #expect(p.flags.isEmpty)
    }

    @Test func singleContributorIsFlagged() throws {
        #expect(try #require(CatalogModeration.proposal(for: [Self.sub("a")])).flags == [.singleContributor])
    }

    @Test func disputedFieldsAreFlaggedWhenWinnerHasNoMajority() throws {
        let p = try #require(CatalogModeration.proposal(for: [
            Self.sub("a", carbs: 20, at: 1), Self.sub("b", carbs: 22, at: 2), Self.sub("c", carbs: 22, at: 3), Self.sub("d", carbs: 25, at: 4),
        ]))
        #expect(p.entry.carbsPerPortionG.value == 22)
        #expect(p.flags == [.disputed(.carbsPerPortionG)])
    }

    @Test func implausibleCarbsOverPortionWeightAreFlagged() throws {
        let heavy = CatalogSubmission(barcode: Self.code, contributor: "a", name: "Pulver", baseUnit: .gram, portionAmount: 30,
                                      carbsPerPortionG: 45, submittedAt: .distantPast)
        let other = CatalogSubmission(barcode: Self.code, contributor: "b", name: "Pulver", baseUnit: .gram, portionAmount: 30,
                                      carbsPerPortionG: 45, submittedAt: .distantPast)
        // Bei Gramm-Portionen kann ein Portionsgewicht von 30 g nicht 45 g Kohlenhydrate enthalten.
        let p = try #require(CatalogModeration.proposal(for: [heavy, other]))
        #expect(p.flags == [.implausibleCarbs])
    }

    @Test func nothingToReviewGivesNoProposal() {
        #expect(CatalogModeration.proposal(for: []) == nil)
    }
}

@Suite struct CatalogRecordTests {
    static let code = try! Barcode("3830081921591")
    let entry = CatalogModeration.proposal(for: [CatalogSubmission(
        barcode: code, contributor: "a", name: "Gel", brand: "Nduranz", portionAmount: 1, carbsPerPortionG: 22,
        submittedAt: .distantPast)])!.entry

    @Test func entryRoundTripsThroughRecordFields() throws {
        let fields = CatalogRecord.fields(for: entry)
        #expect(fields["barcode"] as? String == Self.code.digits)
        #expect(fields["confirmations"] as? Int == 1)
        let back = try #require(CatalogRecord.entry(from: fields))
        #expect(back.barcode == entry.barcode)
        #expect(back.name.value == "Gel")
        #expect(back.brand?.value == "Nduranz")
        #expect(back.carbsPerPortionG.value == 22)
    }

    @Test func recordIDsAreStable() {
        #expect(CatalogRecord.entryRecordName(Self.code) == "entry-3830081921591")
        #expect(CatalogRecord.submissionRecordName(Self.code, contributor: "abc") == "3830081921591-abc")
    }

    /// Abnahme R4 B1: Beiträge liegen je Barcode und Person. Ändert jemand den Barcode und trägt neu bei, schreibt der Beitrag
    /// unter dem neuen Barcode und zieht den eigenen alten unter dem alten Barcode zurück; sonst bliebe der vertippte stehen.
    @Test func aChangedBarcodeWithdrawsTheOwnOldSubmission() throws {
        let old = try Barcode("4006381333931")
        let write = CatalogRecord.submissionWrite(CatalogModerationTests.sub("abc"), replacing: old)
        #expect(write.save == "3830081921591-abc")
        #expect(write.withdraw == "4006381333931-abc")
        // Gleicher Barcode: derselbe Datensatz wird überschrieben, nichts zurückzuziehen. Ohne früheren Beitrag ebenso.
        #expect(CatalogRecord.submissionWrite(CatalogModerationTests.sub("abc"), replacing: Self.code).withdraw == nil)
        #expect(CatalogRecord.submissionWrite(CatalogModerationTests.sub("abc"), replacing: nil).withdraw == nil)
        // Nur der eigene: zurückgezogen wird immer unter der Kennung des Absenders.
        #expect(CatalogRecord.submissionWrite(CatalogModerationTests.sub("xyz"), replacing: old).withdraw == "4006381333931-xyz")
    }

    @Test(arguments: [
        ["barcode": "123"],                                                    // keine gültige Nummer
        ["barcode": "3830081921591", "name": "", "portionAmount": 1.0, "carbsPerPortionG": 22.0, "confirmations": 1, "baseUnit": "piece"],
        ["barcode": "3830081921591", "name": "G", "portionAmount": 0.0, "carbsPerPortionG": 22.0, "confirmations": 1, "baseUnit": "piece"],
        ["barcode": "3830081921591", "name": "G", "portionAmount": 1.0, "carbsPerPortionG": -1.0, "confirmations": 1, "baseUnit": "piece"],
    ] as [[String: any Sendable]])
    func malformedRecordsAreRejected(fields: [String: any Sendable]) {
        #expect(CatalogRecord.entry(from: fields) == nil)
    }

    @Test func submissionFieldsContainOnlyCatalogData() {
        let sub = CatalogSubmission(barcode: Self.code, contributor: "abc", name: "Gel", portionAmount: 1, carbsPerPortionG: 22,
                                    submittedAt: Date(timeIntervalSince1970: 5))
        let fields = CatalogRecord.fields(for: sub)
        #expect(Set(fields.keys) == ["barcode", "contributor", "name", "baseUnit", "portionAmount", "carbsPerPortionG", "submittedAt"])
    }

    @Test func entryBecomesSuggestion() {
        let s = entry.suggestion
        #expect(s.name == "Gel" && s.brand == "Nduranz" && s.carbsPerPortionG == 22 && s.portionUnit == .piece)
    }

    @Test func pseudonymIsStableAndNotTheInput() {
        let a = CatalogRecord.pseudonym(forUserID: "_abc123")
        #expect(a == CatalogRecord.pseudonym(forUserID: "_abc123"))
        #expect(a != CatalogRecord.pseudonym(forUserID: "_abc124"))
        #expect(!a.contains("abc123") && a.count == 32)
    }
}
