import CarbStockCore
import Foundation
import SwiftData
import Testing
@testable import CarbStock

/// Barcode am Produkt: speichern, wiederfinden, sichern. Prüfziffer und Zuordnung selbst prüft der Core.
@MainActor
@Suite struct BarcodeAppTests {
    let container: ModelContainer // keep alive: the context does not retain it
    let context: ModelContext
    let service: InventoryService

    init() {
        container = Stores.make(inMemory: true).container
        context = container.mainContext
        let day = CalendarDay(year: 2026, month: 11, day: 29)
        service = InventoryService(context: context, today: { day })
    }

    func gel(_ name: String = "Gel", barcode: String = "") throws -> Product {
        var d = ProductDraft()
        d.name = name; d.category = .gel; d.carbsPerPortionG = 25; d.barcode = barcode
        return try service.createProduct(d)
    }

    func code(_ raw: String) throws -> Barcode { try Barcode(raw) }

    @Test func aNewProductStoresTheNormalisedBarcode() throws {
        #expect(try gel(barcode: " 012345-678905 ").barcode == "0012345678905")
    }

    /// Datensätze ohne Barcode (alle alten) bleiben gültig.
    @Test func withoutABarcodeTheFieldStaysEmpty() throws {
        let p = try gel()
        #expect(p.barcode == nil)
        #expect(p.info.barcode == nil)
        #expect(try gel("Zwei", barcode: "   ").barcode == nil)
    }

    @Test func anInvalidBarcodeIsAProblemAndNothingIsCreated() throws {
        var d = ProductDraft()
        d.name = "Gel"; d.carbsPerPortionG = 25; d.barcode = "3830081921592"
        #expect(d.problems == [.barcodeInvalid(.checkDigit)])
        #expect(throws: InventoryService.Failure.invalid([.barcodeInvalid(.checkDigit)])) { try service.createProduct(d) }
        #expect(try context.fetch(FetchDescriptor<Product>()).isEmpty)
    }

    @Test func theBarcodeOfAnExistingProductCanBeSetAndRemoved() throws {
        let p = try gel()
        try service.setBarcode("3 830081 921591", on: p)
        #expect(p.barcode == "3830081921591")
        #expect(throws: Barcode.Failure.length) { try service.setBarcode("123", on: p) }
        #expect(p.barcode == "3830081921591")
        try service.setBarcode("", on: p)
        #expect(p.barcode == nil)
    }

    // MARK: Scan → Ziel

    @Test func aKnownCodeLeadsToTheProduct() throws {
        let p = try gel(barcode: "3830081921591")
        try gel("Anderes", barcode: "4006381333931")
        #expect(BarcodeRoute.resolve(try code("3830081921591"), service: service) == .product(p))
    }

    @Test func anUnknownCodeLeadsToTheForm() throws {
        try gel(barcode: "4006381333931")
        #expect(BarcodeRoute.resolve(try code("3830081921591"), service: service) == .newProduct("3830081921591"))
    }

    /// Doppelt vergebener Code: kein Fehler, beide stehen zur Wahl.
    @Test func aCodeOnTwoProductsOffersBoth() throws {
        let b = try gel("B Zitrone", barcode: "3830081921591")
        let a = try gel("A Erdbeere", barcode: "3830081921591")
        #expect(BarcodeRoute.resolve(try code("3830081921591"), service: service) == .choose([a, b]))
    }

    @Test func theHintNamesTheOtherProductsWithTheSameCode() throws {
        let a = try gel("Erdbeere", barcode: "3830081921591")
        #expect(service.barcodeOwners("3830081921591", except: a).isEmpty)
        let b = try gel("Zitrone", barcode: "3830081921591")
        #expect(service.barcodeOwners("3830081921591", except: a) == [b])
        #expect(service.barcodeOwners("3830081921591", except: nil) == [a, b])
        #expect(service.barcodeOwners("unfug", except: nil).isEmpty)
        try service.remove(b) // ohne Buchungen: gelöscht
        #expect(service.barcodeOwners("3830081921591", except: a).isEmpty)
    }

    // MARK: Sicherung

    @Test func theBarcodeSurvivesExportAndImport() throws {
        try gel(barcode: "3830081921591")
        let data = try BackupService(context: context).exportData()
        let other = Stores.make(inMemory: true).container
        try BackupService(context: other.mainContext).importBackup(data)
        #expect(try other.mainContext.fetch(FetchDescriptor<Product>()).map(\.barcode) == ["3830081921591"])
    }

    @Test func mergingKeepsTheBarcode() throws {
        let source = try gel(barcode: "3830081921591"), target = try gel()
        try BackupService(context: context).merge(source, into: target)
        #expect(target.barcode == "3830081921591")
        let third = try gel(barcode: "4006381333931")
        try BackupService(context: context).merge(third, into: target)
        #expect(target.barcode == "3830081921591", "ein vorhandener Code wird nicht überschrieben")
    }

    // MARK: Kamera

    @Test(arguments: [
        (false, ScannerAccess.Permission.authorized, ScannerAccess.unsupported),
        (true, .notDetermined, .ask),
        (true, .denied, .denied),
        (true, .restricted, .denied),
        (true, .authorized, .ready)
    ])
    func theScannerStateFollowsDeviceAndPermission(supported: Bool, permission: ScannerAccess.Permission, expected: ScannerAccess) {
        #expect(ScannerAccess.state(supported: supported, permission: permission) == expected)
    }
}

/// Abruf bei Open Food Facts mit eingesetztem Transport: kein Netzwerk in Tests.
@MainActor
@Suite struct ProductLookupTests {
    static func fixture() throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packages/CarbStockCore/Tests/CarbStockCoreTests/Fixtures/off-3830081921591.json"))
    }

    let code = try! Barcode("3830081921591")

    /// Nur die Nummer geht hinaus: keine Cookies, kein Inhalt, keine Gerätesprache, kein persönlicher User-Agent.
    @Test func theRequestSendsOnlyTheNumber() {
        let request = ProductLookup.request(for: code)
        #expect(request.url == OpenFoodFacts.productURL(for: code))
        #expect(request.httpMethod == "GET")
        #expect(request.httpBody == nil)
        #expect(!request.httpShouldHandleCookies)
        let headers = request.allHTTPHeaderFields ?? [:]
        #expect(headers.keys.sorted() == ["Accept", "Accept-Language", "User-Agent"])
        #expect(headers["Accept-Language"] == "de")
        #expect(headers["User-Agent"]?.hasPrefix("CarbStock/") == true)
        #expect(headers["User-Agent"]?.contains("@") == false)
    }

    @Test func aHitBecomesASuggestion() async throws {
        let data = try Self.fixture()
        let model = ProductLookupModel(lookup: ProductLookup { _ in (data, 200) })
        #expect(model.state == .idle)
        await model.lookUp(code)
        guard case .found(let s) = model.state else { Issue.record("\(model.state)"); return }
        #expect(s.name == "NRGY Unit Gel" && s.carbsPerPortionG == 45)
    }

    @Test(arguments: [(404, ProductLookupModel.State.notFound), (503, .unavailable)])
    func errorStatusesHaveTheirOwnState(status: Int, state: ProductLookupModel.State) async {
        let model = ProductLookupModel(lookup: ProductLookup { _ in (Data(#"{"status":0}"#.utf8), status) })
        await model.lookUp(code)
        #expect(model.state == state)
    }

    @Test func noConnectionIsUnavailable() async {
        let model = ProductLookupModel(lookup: ProductLookup { _ in throw URLError(.notConnectedToInternet) })
        await model.lookUp(code)
        #expect(model.state == .unavailable)
    }

    @Test func itShowsLoadingWhileTheAnswerIsOut() async throws {
        let gate = Gate()
        let data = try Self.fixture()
        let model = ProductLookupModel(lookup: ProductLookup { _ in await gate.wait(); return (data, 200) })
        let task = Task { await model.lookUp(code) }
        await gate.arrived()
        #expect(model.state == .loading)
        await gate.open()
        await task.value
        #expect(model.state != .loading)
    }

    /// Wird der Code geändert, während die Antwort noch unterwegs ist, verfällt sie.
    @Test func aLateAnswerForAnOldCodeIsIgnored() async throws {
        let gate = Gate()
        let data = try Self.fixture()
        let model = ProductLookupModel(lookup: ProductLookup { _ in await gate.wait(); return (data, 200) })
        let task = Task { await model.lookUp(code) }
        await gate.arrived()
        model.reset()
        await gate.open()
        await task.value
        #expect(model.state == .idle)
    }

    // MARK: Übernehmen (erst nach Bestätigung)

    @Test func aPieceProductTakesNameBrandAndCarbsPerPortion() {
        let s = ProductSuggestion(name: "NRGY Unit Gel", brand: "Nduranz", portionAmount: 75, carbsPerPortionG: 45, carbsPer100: 60)
        #expect(SuggestionFill(s, baseUnit: .piece) == SuggestionFill(name: "NRGY Unit Gel", brand: "Nduranz", portion: nil, carbs: 45))
    }

    @Test func aPowderProductTakesPortionSizeAndCarbsTogether() {
        let s = ProductSuggestion(name: "Pulver", portionAmount: 40, carbsPerPortionG: 36, carbsPer100: 90)
        #expect(SuggestionFill(s, baseUnit: .gram) == SuggestionFill(name: "Pulver", brand: nil, portion: 40, carbs: 36))
        // Nur „je 100 g“ bekannt: als Portion von 100 g vorschlagen.
        let dose = ProductSuggestion(name: "Dose", carbsPer100: 90)
        #expect(SuggestionFill(dose, baseUnit: .gram) == SuggestionFill(name: "Dose", brand: nil, portion: 100, carbs: 90))
        // Für ein Stück sagt „je 100 g“ ohne Gewicht nichts.
        #expect(SuggestionFill(dose, baseUnit: .piece).carbs == nil)
    }

    @Test func aHitWithoutCarbsLeavesCarbsToTheUser() {
        let fill = SuggestionFill(ProductSuggestion(name: "Gel", brand: "4Endurance"), baseUnit: .gram)
        #expect(fill == SuggestionFill(name: "Gel", brand: "4Endurance", portion: nil, carbs: nil))
    }
}

/// Hält den Transport an, bis der Test ihn freigibt.
actor Gate {
    private var waiting: CheckedContinuation<Void, Never>?
    private var arrival: CheckedContinuation<Void, Never>?

    func wait() async {
        await withCheckedContinuation { c in
            waiting = c
            arrival?.resume()
            arrival = nil
        }
    }

    func arrived() async {
        if waiting != nil { return }
        await withCheckedContinuation { arrival = $0 }
    }

    func open() {
        waiting?.resume()
        waiting = nil
    }
}

private struct StubCatalog: ProductCatalog {
    var entry: MergedCatalogEntry?
    var fails = false
    func lookup(_ code: Barcode) async throws -> MergedCatalogEntry? {
        if fails { throw CatalogError.unavailable }
        return entry
    }
}

/// Katalog vor Open Food Facts, beides ohne Netz.
@MainActor
@Suite struct CatalogLookupTests {
    let code = try! Barcode("3830081921591")
    var entry: MergedCatalogEntry {
        CatalogModeration.proposal(for: [CatalogSubmission(barcode: code, contributor: "a", name: "Katalog-Gel", portionAmount: 1,
                                                           carbsPerPortionG: 22, submittedAt: .distantPast)])!.entry
    }

    @Test func aCatalogHitSkipsOpenFoodFacts() async {
        let sent = Counter()
        let model = ProductLookupModel(lookup: ProductLookup(catalog: StubCatalog(entry: entry)) { _ in
            await sent.increment()
            return (Data(), 503)
        })
        await model.lookUp(code)
        #expect(model.state == .found(entry.suggestion))
        #expect(model.origin == .catalog)
        #expect(await sent.value == 0)
    }

    @Test func aCatalogOutageFallsBackToOpenFoodFacts() async throws {
        let data = try ProductLookupTests.fixture()
        let model = ProductLookupModel(lookup: ProductLookup(catalog: StubCatalog(fails: true)) { _ in (data, 200) })
        await model.lookUp(code)
        guard case .found = model.state else { Issue.record("kein Vorschlag"); return }
        #expect(model.origin == .openFoodFacts)
    }

    @Test func resetForgetsTheOrigin() async {
        let model = ProductLookupModel(lookup: ProductLookup(catalog: StubCatalog(entry: entry)) { _ in (Data(), 503) })
        await model.lookUp(code)
        model.reset()
        #expect(model.origin == nil && model.state == .idle)
    }
}

private actor Counter {
    private(set) var value = 0
    func increment() { value += 1 }
}

private final class StubSubmitter: CatalogSubmitting, @unchecked Sendable {
    var user: String? = "_user1"
    var fails = false
    private(set) var saved: [CatalogSubmission] = []
    func userID() async throws -> String? { user }
    func save(_ submission: CatalogSubmission) async throws {
        if fails { throw CatalogError.unavailable }
        saved.append(submission)
    }
}

/// Beitragen: nur auf Knopfdruck, nur Stammdaten, nur mit iCloud-Konto, mit pseudonymer Kennung.
@MainActor
@Suite struct CatalogContributionTests {
    let info = ProductInfo(name: "NRGY Gel", brand: "Nduranz", category: .gel, baseUnit: .piece, carbsPerPortionG: 22,
                           barcode: "3830081921591")

    @Test func sendsOnlyCatalogDataWithAPseudonym() async throws {
        let submitter = StubSubmitter()
        let model = CatalogContributionModel()
        await model.contribute(info, using: submitter, now: Date(timeIntervalSince1970: 7))
        #expect(model.state == .sent)
        let s = try #require(submitter.saved.first)
        #expect(s.barcode.digits == "3830081921591" && s.name == "NRGY Gel" && s.brand == "Nduranz" && s.carbsPerPortionG == 22)
        #expect(s.contributor == CatalogRecord.pseudonym(forUserID: "_user1") && !s.contributor.contains("user1"))
        #expect(s.submittedAt == Date(timeIntervalSince1970: 7))
    }

    @Test func withoutICloudAccountNothingIsSent() async {
        let submitter = StubSubmitter()
        submitter.user = nil
        let model = CatalogContributionModel()
        await model.contribute(info, using: submitter, now: .now)
        #expect(model.state == .needsAccount && submitter.saved.isEmpty)
    }

    @Test func withoutBarcodeOrWithBadValuesNothingIsSent() async {
        let submitter = StubSubmitter()
        let model = CatalogContributionModel()
        var noCode = info
        noCode.barcode = nil
        await model.contribute(noCode, using: submitter, now: .now)
        #expect(model.state == .invalid)
        var noCarbs = info
        noCarbs.carbsPerPortionG = 0
        await model.contribute(noCarbs, using: submitter, now: .now)
        #expect(model.state == .invalid && submitter.saved.isEmpty)
    }

    @Test func aFailedSendIsReportedAndCanBeRetried() async {
        let submitter = StubSubmitter()
        submitter.fails = true
        let model = CatalogContributionModel()
        await model.contribute(info, using: submitter, now: .now)
        #expect(model.state == .failed)
        submitter.fails = false
        await model.contribute(info, using: submitter, now: .now)
        #expect(model.state == .sent && submitter.saved.count == 1)
    }
}

/// Nachgestellte Katalog-Datenbank der UI-Tests: liest die Vorgaben aus der Umgebung, nie CloudKit.
@MainActor
@Suite struct TestCatalogTests {
    private let code = try! Barcode("3830081921591")

    @Test func withoutSettingsThereIsNoStub() {
        #expect(TestCatalog([:]) == nil)
    }

    @Test func entryDownAndEmpty() async throws {
        let hit = try #require(TestCatalog(["CarbStockCatalog": "Gel|Marke|60|40|3"]))
        let entry = try #require(try await hit.lookup(code))
        #expect(entry.barcode == code && entry.name.value == "Gel" && entry.brand?.value == "Marke")
        #expect(entry.portionAmount.value == 60 && entry.carbsPerPortionG.value == 40 && entry.contributors == 3)
        await #expect(throws: CatalogError.self) { try await TestCatalog(["CarbStockCatalog": "down"])!.lookup(code) }
        #expect(try await TestCatalog(["CarbStockCatalog": ""])!.lookup(code) == nil)
    }

    @Test func submitOutcomesFollowTheSequenceAndTheLastOneSticks() async {
        let stub = TestCatalog(["CarbStockCatalogSubmit": "noaccount,fail,ok"])!
        let model = CatalogContributionModel()
        let info = ProductInfo(name: "Gel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25, barcode: "3830081921591")
        var states: [CatalogContributionModel.State] = []
        for _ in 0..<4 {
            await model.contribute(info, using: stub)
            states.append(model.state)
        }
        #expect(states == [.needsAccount, .failed, .sent, .sent])
    }
}
