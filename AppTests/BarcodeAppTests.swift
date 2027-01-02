import CarbStockCore
import CloudKit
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
        d.name = "Gel"; d.carbsPerPortionG = 25; d.barcode = "2000000000016"
        #expect(d.problems == [.barcodeInvalid(.checkDigit)])
        #expect(throws: InventoryService.Failure.invalid([.barcodeInvalid(.checkDigit)])) { try service.createProduct(d) }
        #expect(try context.fetch(FetchDescriptor<Product>()).isEmpty)
    }

    @Test func theBarcodeOfAnExistingProductCanBeSetAndRemoved() throws {
        let p = try gel()
        var d = ProductDraft(p)
        d.barcode = "2 000000 000015"
        try service.update(p, with: d)
        #expect(p.barcode == "2000000000015")
        d.barcode = "123"
        #expect(throws: InventoryService.Failure.invalid([.barcodeInvalid(.length)])) { try service.update(p, with: d) }
        #expect(p.barcode == "2000000000015")
        d.barcode = ""
        try service.update(p, with: d)
        #expect(p.barcode == nil)
    }

    // MARK: Scan → Ziel

    @Test func aKnownCodeLeadsToTheProduct() throws {
        let p = try gel(barcode: "2000000000015")
        try gel("Anderes", barcode: "4006381333931")
        #expect(BarcodeRoute.resolve(try code("2000000000015"), service: service) == .product(p))
    }

    @Test func anUnknownCodeLeadsToTheForm() throws {
        try gel(barcode: "4006381333931")
        #expect(BarcodeRoute.resolve(try code("2000000000015"), service: service) == .newProduct("2000000000015"))
    }

    /// Doppelt vergebener Code: kein Fehler, beide stehen zur Wahl.
    @Test func aCodeOnTwoProductsOffersBoth() throws {
        let b = try gel("B Zitrone", barcode: "2000000000015")
        let a = try gel("A Erdbeere", barcode: "2000000000015")
        #expect(BarcodeRoute.resolve(try code("2000000000015"), service: service) == .choose([a, b]))
    }

    @Test func theHintNamesTheOtherProductsWithTheSameCode() throws {
        let a = try gel("Erdbeere", barcode: "2000000000015")
        #expect(service.barcodeOwners("2000000000015", except: a).isEmpty)
        let b = try gel("Zitrone", barcode: "2000000000015")
        #expect(service.barcodeOwners("2000000000015", except: a) == [b])
        #expect(service.barcodeOwners("2000000000015", except: nil) == [a, b])
        #expect(service.barcodeOwners("unfug", except: nil).isEmpty)
        try service.remove(b) // ohne Buchungen: gelöscht
        #expect(service.barcodeOwners("2000000000015", except: a).isEmpty)
    }

    // MARK: Sicherung

    @Test func theBarcodeSurvivesExportAndImport() throws {
        try gel(barcode: "2000000000015")
        let data = try BackupService(context: context).exportData()
        let other = Stores.make(inMemory: true).container
        try BackupService(context: other.mainContext).importBackup(data)
        #expect(try other.mainContext.fetch(FetchDescriptor<Product>()).map(\.barcode) == ["2000000000015"])
    }

    @Test func mergingKeepsTheBarcode() throws {
        let source = try gel(barcode: "2000000000015"), target = try gel()
        try BackupService(context: context).merge(source, into: target)
        #expect(target.barcode == "2000000000015")
        let third = try gel(barcode: "4006381333931")
        try BackupService(context: context).merge(third, into: target)
        #expect(target.barcode == "2000000000015", "ein vorhandener Code wird nicht überschrieben")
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
            .appendingPathComponent("Packages/CarbStockCore/Tests/CarbStockCoreTests/Fixtures/off-2000000000015.json"))
    }

    let code = try! Barcode("2000000000015")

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
        #expect(s.name == "NVLT Unit Gel" && s.carbsPerPortionG == 45)
    }

    // Ohne Katalog (kein Eintrag) und Open Food Facts weg: nur Open Food Facts ist nicht erreichbar (Abnahme N4).
    @Test(arguments: [(404, ProductLookupModel.State.notFound), (503, .openFoodFactsUnavailable)])
    func errorStatusesHaveTheirOwnState(status: Int, state: ProductLookupModel.State) async {
        let model = ProductLookupModel(lookup: ProductLookup { _ in (Data(#"{"status":0}"#.utf8), status) })
        await model.lookUp(code)
        #expect(model.state == state)
    }

    @Test func noConnectionIsUnavailable() async {
        let model = ProductLookupModel(lookup: ProductLookup { _ in throw URLError(.notConnectedToInternet) })
        await model.lookUp(code)
        #expect(model.state == .openFoodFactsUnavailable)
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
        let s = ProductSuggestion(name: "NVLT Unit Gel", brand: "Nabenwerk", portionAmount: 75, carbsPerPortionG: 45, carbsPer100: 60)
        #expect(SuggestionFill(s, baseUnit: .piece) == SuggestionFill(name: "NVLT Unit Gel", brand: "Nabenwerk", portion: nil, carbs: 45))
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

    @Test func catalogColoursGoIntoTheFill() {
        var s = ProductSuggestion(name: "Gel")
        s.packColor = .hue(.navy)
        s.flavorColor = .custom(0x18a999)
        let fill = SuggestionFill(s, baseUnit: .piece)
        #expect(fill.packColor == .hue(.navy) && fill.flavorColor == .custom(0x18a999))
    }

    @Test func aHitWithoutCarbsLeavesCarbsToTheUser() {
        let fill = SuggestionFill(ProductSuggestion(name: "Gel", brand: "7Gipfel"), baseUnit: .gram)
        #expect(fill == SuggestionFill(name: "Gel", brand: "7Gipfel", portion: nil, carbs: nil))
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
    let code = try! Barcode("2000000000015")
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
    var account = CatalogAccount.available
    var fails = false
    private(set) var saved: [CatalogSubmission] = []
    func account() async -> CatalogAccount { account }
    func userID() async throws -> String { "_user1" }
    func save(_ submission: CatalogSubmission, replacing previous: Barcode?) async throws {
        if fails { throw CatalogError.unavailable }
        saved.append(submission)
    }
}

/// Nachgestellte öffentliche Datenbank: Beiträge liegen unter ihrem Datensatznamen wie in CloudKit (je Barcode und Person),
/// geschrieben nach demselben Plan wie `CloudKitCatalog` (`CatalogRecord.submissionWrite`). So sieht der Test den alten Datensatz.
private final class SubmissionDatabase: CatalogSubmitting, @unchecked Sendable {
    private(set) var records: [String: CatalogSubmission] = [:]
    func account() async -> CatalogAccount { .available }
    func userID() async throws -> String { "_user1" }
    func save(_ submission: CatalogSubmission, replacing previous: Barcode?) async throws {
        let write = CatalogRecord.submissionWrite(submission, replacing: previous)
        records[write.save] = submission
        if let old = write.withdraw { records[old] = nil }
    }
}

/// Merkt sich, welchen Zustand das Modell zeigt, während es nach dem Konto fragt.
private final class ObservingSubmitter: CatalogSubmitting, @unchecked Sendable {
    var observe: (@Sendable () async -> CatalogContributionModel.State)?
    private(set) var stateDuringCheck: CatalogContributionModel.State?
    func account() async -> CatalogAccount {
        stateDuringCheck = await observe?()
        return .available
    }
    func userID() async throws -> String { "_user1" }
    func save(_ submission: CatalogSubmission, replacing previous: Barcode?) async throws {}
}

/// Beitragen: nur auf Knopfdruck, nur Stammdaten mit Einheit, nur mit nutzbarem iCloud-Konto (vorher geprüft), pseudonym.
@MainActor
@Suite struct CatalogContributionTests {
    let info = ProductInfo(name: "NVLT Gel", brand: "Nabenwerk", category: .gel, baseUnit: .piece, carbsPerPortionG: 22,
                           barcode: "2000000000015")

    @Test func sendsOnlyCatalogDataWithUnitAndAPseudonym() async throws {
        let submitter = StubSubmitter()
        let model = CatalogContributionModel()
        await model.check(info, using: submitter)
        #expect(model.state == .ready)
        await model.contribute(info, using: submitter, now: Date(timeIntervalSince1970: 7))
        #expect(model.state == .sent)
        let s = try #require(submitter.saved.first)
        #expect(s.barcode.digits == "2000000000015" && s.name == "NVLT Gel" && s.brand == "Nabenwerk" && s.carbsPerPortionG == 22)
        #expect(s.baseUnit == .piece && s.portionAmount == 1)
        #expect(s.contributor == CatalogRecord.pseudonym(forUserID: "_user1") && !s.contributor.contains("user1"))
        #expect(s.submittedAt == Date(timeIntervalSince1970: 7))
    }

    /// Abnahme B2/B4: Das Konto wird vor dem Knopf geprüft; jede Kontoart bekommt ihren eigenen Hinweis.
    @Test(arguments: [CatalogAccount.noAccount, .restricted, .temporarilyUnavailable, .unknown])
    func anUnusableAccountBlocksBeforeTheButton(account: CatalogAccount) async {
        let submitter = StubSubmitter()
        submitter.account = account
        let model = CatalogContributionModel()
        await model.check(info, using: submitter)
        #expect(model.state == .blocked(account))
        #expect(CatalogContributionModel.hint(for: account).isEmpty == false)
        // Auch ein Beitrag am Hinweis vorbei sendet nichts.
        await model.contribute(info, using: submitter, now: .now)
        #expect(model.state == .blocked(account) && submitter.saved.isEmpty)
    }

    @Test func hintsNameTheWayOut() {
        #expect(CatalogContributionModel.hint(for: .noAccount).contains("Einstellungen"))
        #expect(CatalogContributionModel.hint(for: .noAccount).contains("iCloud"))
        #expect(CatalogContributionModel.hint(for: .noAccount).contains("CarbStock"))
        #expect(CatalogContributionModel.hint(for: .restricted).contains("Bildschirmzeit"))
        #expect(!CatalogContributionModel.hint(for: .restricted).contains("angemeldet sein"))
        #expect(CatalogContributionModel.hint(for: .temporarilyUnavailable).contains("Passwort"))
    }

    @Test func aSignInAfterTheHintIsPickedUpByCheckingAgain() async {
        let submitter = StubSubmitter()
        submitter.account = .noAccount
        let model = CatalogContributionModel()
        await model.check(info, using: submitter)
        submitter.account = .available
        await model.check(info, using: submitter)
        #expect(model.state == .ready)
    }

    @Test func anIncompleteProductIsShownBeforeTheButton() async {
        let submitter = StubSubmitter()
        let model = CatalogContributionModel()
        var noCarbs = info
        noCarbs.carbsPerPortionG = 0
        await model.check(noCarbs, using: submitter)
        #expect(model.state == .incomplete([.carbs]))
        await model.contribute(noCarbs, using: submitter, now: .now)
        #expect(submitter.saved.isEmpty)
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

    @Test func aSentContributionStaysThankedWhenTheViewComesBack() async {
        let submitter = StubSubmitter()
        let model = CatalogContributionModel()
        await model.contribute(info, using: submitter, now: .now)
        await model.check(info, using: submitter)
        #expect(model.state == .sent)
    }

    // MARK: Abnahme R2 B2: Ein Beitrag bleibt sichtbar, auch wenn das Produkt später erneut geöffnet wird.

    @Test func aSentContributionIsReturnedForSaving() async throws {
        let submitter = StubSubmitter()
        let model = CatalogContributionModel()
        let day = Date(timeIntervalSince1970: 1_796_385_600) // 04.12.2026, 12 Uhr UTC
        let record = try #require(await model.contribute(info, using: submitter, now: day))
        #expect(record.date == day)
        #expect(record.values == CatalogContribution.values(of: info))
        submitter.fails = true
        #expect(await CatalogContributionModel().contribute(info, using: submitter, now: day) == nil)
    }

    @Test func anEarlierContributionWithTheSameValuesIsShownInsteadOfTheButton() async throws {
        let submitter = StubSubmitter()
        submitter.account = .noAccount // Ohne Kontoprüfung: der eigene Beitrag zählt auch ohne iCloud.
        let day = Date(timeIntervalSince1970: 1_796_385_600)
        let earlier = CatalogContribution(date: day, values: try #require(CatalogContribution.values(of: info)))
        let model = CatalogContributionModel()
        await model.check(info, previous: earlier, using: submitter)
        #expect(model.state == .contributed(day))
        let text = CatalogContributionModel.contributedText(day)
        #expect(text.contains("04.12.2026") && text.contains("beigetragen") && text.contains("geprüft"))
    }

    @Test func changedValuesSinceTheContributionOfferItAgain() async throws {
        let submitter = StubSubmitter()
        let day = Date(timeIntervalSince1970: 1_796_385_600)
        var before = info
        before.carbsPerPortionG = 20
        let earlier = CatalogContribution(date: day, values: try #require(CatalogContribution.values(of: before)))
        let model = CatalogContributionModel()
        await model.check(info, previous: earlier, using: submitter)
        #expect(model.state == .ready)
        #expect(model.changedSince == day)
        #expect(CatalogContributionModel.changedText(day).contains("04.12.2026"))
    }

    @Test func editingAfterSendingOffersTheChangedValues() async throws {
        let submitter = StubSubmitter()
        let now = Date(timeIntervalSince1970: 1_796_385_600)
        let model = CatalogContributionModel()
        await model.check(info, using: submitter)
        _ = await model.contribute(info, using: submitter, now: now)
        await model.check(info, using: submitter) // dieselbe Ansicht, Werte unverändert: Dank bleibt
        #expect(model.state == .sent)
        var changed = info
        changed.carbsPerPortionG = 30
        await model.check(changed, using: submitter) // im selben Detail bearbeitet
        #expect(model.state == .ready)
        #expect(model.changedSince == now)
    }

    @Test func aChangedProductShowsTheCheckInsteadOfTheOldContribution() async throws {
        let submitter = ObservingSubmitter()
        let day = Date(timeIntervalSince1970: 1_796_385_600)
        let earlier = CatalogContribution(date: day, values: try #require(CatalogContribution.values(of: info)))
        let model = CatalogContributionModel()
        await model.check(info, previous: earlier, using: submitter)
        #expect(model.state == .contributed(day))
        submitter.observe = { await MainActor.run { model.state } }
        var changed = info
        changed.carbsPerPortionG = 30
        await model.check(changed, previous: earlier, using: submitter)
        #expect(submitter.stateDuringCheck == .checking)
        #expect(model.state == .ready)
    }

    // MARK: Abnahme R3: Wortlaut „geändert“, Fußzeile und Angebot nur passend zum Knopf, Speicherfehler sichtbar.

    @Test func theChangedHintSaysTheContributionHoldsTheOldValues() {
        let text = CatalogContributionModel.changedText(Date(timeIntervalSince1970: 1_796_385_600))
        #expect(text.contains("04.12.2026") && text.contains("alten Werte"))
        #expect(!text.contains("andere Werte")) // „andere“ las sich wie „falsche“
    }

    @Test func footerAndOfferFollowTheButton() async throws {
        let submitter = StubSubmitter()
        let model = CatalogContributionModel()
        #expect(!model.offersContribution && !model.isAnswered) // Prüfe iCloud …
        await model.check(info, using: submitter)
        #expect(model.offersContribution && !model.isAnswered)
        submitter.fails = true
        await model.contribute(info, using: submitter)
        #expect(model.offersContribution && !model.isAnswered) // Fehler: Knopf bleibt
        submitter.fails = false
        await model.contribute(info, using: submitter)
        #expect(!model.offersContribution && model.isAnswered) // Danke: keine Frage, keine Fußzeile mehr

        let day = Date(timeIntervalSince1970: 1_796_385_600)
        let earlier = CatalogContribution(date: day, values: try #require(CatalogContribution.values(of: info)))
        let later = CatalogContributionModel()
        await later.check(info, previous: earlier, using: submitter)
        #expect(!later.offersContribution) // beigetragen: kein Knopf
        submitter.account = .noAccount
        let blocked = CatalogContributionModel()
        await blocked.check(info, using: submitter)
        #expect(!blocked.offersContribution)
    }

    @Test func aFailureToRememberTheContributionIsShown() async throws {
        struct StoreFailed: Error {}
        let submitter = StubSubmitter()
        let model = CatalogContributionModel()
        let record = await model.contribute(info, using: submitter) { _ in throw StoreFailed() }
        #expect(record != nil && model.state == .sent) // gesendet ist gesendet
        #expect(model.notRemembered)
        var stored: CatalogContribution?
        let ok = CatalogContributionModel()
        await ok.contribute(info, using: submitter) { stored = $0 }
        #expect(stored != nil && !ok.notRemembered)
    }

    // MARK: Abnahme R4: Ein geänderter Barcode ersetzt den eigenen alten Beitrag, und die Nutzerin erfährt es.

    @Test func contributingAfterABarcodeChangeWithdrawsTheOldSubmission() async throws {
        let database = SubmissionDatabase()
        let model = CatalogContributionModel()
        await model.check(info, using: database)
        let first = try #require(await model.contribute(info, using: database, now: Date(timeIntervalSince1970: 1_796_385_600)))
        let me = CatalogRecord.pseudonym(forUserID: "_user1")
        #expect(Set(database.records.keys) == ["2000000000015-\(me)"])

        // Später, neu geöffnet: Barcode war vertippt und ist jetzt korrigiert.
        var corrected = info
        corrected.barcode = "4006381333931"
        let later = CatalogContributionModel()
        await later.check(corrected, previous: first, using: database)
        #expect(later.state == .ready && later.changedBarcode == "2000000000015")
        await later.contribute(corrected, using: database)
        #expect(later.state == .sent)
        #expect(Set(database.records.keys) == ["4006381333931-\(me)"], "alter Beitrag unter dem alten Barcode steht noch")
        #expect(later.withdrawnBarcode == "2000000000015")
    }

    @Test func changingTheBarcodeTwiceInTheSameDetailWithdrawsTheLastSent() async throws {
        let database = SubmissionDatabase()
        let model = CatalogContributionModel()
        await model.check(info, using: database)
        await model.contribute(info, using: database)
        var corrected = info
        corrected.barcode = "4006381333931"
        await model.check(corrected, using: database) // im selben Detail bearbeitet
        #expect(model.changedBarcode == "2000000000015")
        await model.contribute(corrected, using: database)
        #expect(Set(database.records.keys) == ["4006381333931-\(CatalogRecord.pseudonym(forUserID: "_user1"))"])
    }

    @Test func otherChangesKeepTheBarcodeAndWithdrawNothing() async throws {
        let database = SubmissionDatabase()
        let model = CatalogContributionModel()
        let first = try #require(await model.contribute(info, using: database))
        var more = info
        more.carbsPerPortionG = 30
        let later = CatalogContributionModel()
        await later.check(more, previous: first, using: database)
        #expect(later.changedSince != nil && later.changedBarcode == nil)
        await later.contribute(more, using: database)
        #expect(database.records.count == 1 && database.records.values.first?.carbsPerPortionG == 30)
        #expect(later.withdrawnBarcode == nil)
    }

    @Test func theTextsNameTheOldBarcodeAndTheReplacement() {
        let day = Date(timeIntervalSince1970: 1_796_385_600)
        let changed = CatalogContributionModel.changedText(day, previousBarcode: "2000000000015")
        #expect(changed.contains("04.12.2026") && changed.contains("Barcode 2000000000015") && changed.contains("Barcode geändert"))
        #expect(changed.contains("ersetzt den alten"))
        #expect(CatalogContributionModel.changedText(day).contains("ersetzt den alten"))
        let sent = CatalogContributionModel.sentText(withdrawn: "2000000000015")
        #expect(sent.hasPrefix("Danke.") && sent.contains("Barcode 2000000000015") && sent.contains("zurückgezogen"))
        #expect(!CatalogContributionModel.sentText(withdrawn: nil).contains("zurückgezogen"))
        let product = ProductInfo(name: "NVLT Gel", category: .gel, baseUnit: .piece, carbsPerPortionG: 22, barcode: "4006381333931")
        let ask = CatalogContributionSection.confirmation(for: product, replacing: "2000000000015")
        #expect(ask.contains("Barcode 2000000000015") && ask.contains("zurückgezogen"))
        #expect(!CatalogContributionSection.confirmation(for: product, replacing: nil).contains("zurückgezogen"))
    }

    /// Abnahme R4 N1: Der Warnhinweis gilt nur für den Beitrag, bei dem das Vermerken schiefging.
    @Test func aLaterSuccessfulSendClearsTheNotRememberedHint() async throws {
        struct StoreFailed: Error {}
        let submitter = StubSubmitter()
        let model = CatalogContributionModel()
        await model.contribute(info, using: submitter) { _ in throw StoreFailed() }
        #expect(model.notRemembered)
        var changed = info
        changed.carbsPerPortionG = 30
        await model.check(changed, using: submitter)
        await model.contribute(changed, using: submitter) { _ in }
        #expect(model.state == .sent && !model.notRemembered)
    }

    @Test func theNotReadyHintIsShort() {
        let hint = CatalogContributionModel.hint(for: .temporarilyUnavailable)
        #expect(hint.contains("Passwort") && hint.contains("Erneut prüfen"))
        #expect(hint.count <= 130, "\(hint.count) Zeichen")
    }

    @Test func theFingerprintCoversWhatIsSent() throws {
        let base = try #require(CatalogContribution.values(of: info))
        var flavor = info
        flavor.flavor = "Zitrone"
        #expect(CatalogContribution.values(of: flavor) != base)
        var brand = info
        brand.brand = "Andere"
        #expect(CatalogContribution.values(of: brand) != base)
        var code = info
        code.barcode = "4006381333931"
        #expect(CatalogContribution.values(of: code) != base)
        var incomplete = info
        incomplete.carbsPerPortionG = 0
        #expect(CatalogContribution.values(of: incomplete) == nil)
    }

    /// Abnahme B5: Die Bestätigung nennt die Werte, die hinausgehen, mit Einheit.
    @Test func previewListsTheValuesThatAreSent() throws {
        let piece = try #require(CatalogContributionModel.preview(of: info))
        #expect(piece.contains("2000000000015") && piece.contains("NVLT Gel") && piece.contains("Nabenwerk"))
        #expect(piece.contains("22 g Kohlenhydrate je Stück"))
        let powder = ProductInfo(name: "Mix", category: .drink, baseUnit: .gram, portionAmount: 60, carbsPerPortionG: 40.5,
                                 barcode: "2000000000015")
        let gram = try #require(CatalogContributionModel.preview(of: powder))
        #expect(gram.contains("40,5 g Kohlenhydrate je Portion von 60 g"))
        #expect(!gram.contains("Marke"))
    }
}

/// Abnahme R4 B1, CloudKit-Seite: Ein Beitrag löscht den eigenen alten Datensatz und speichert dann den neuen. War der alte
/// schon weg, gilt er als zurückgezogen; jeder andere Fehler macht den Beitrag zum Fehlschlag (neuer Versuch möglich).
@Suite struct CloudKitSubmissionTests {
    @Test func theWriteSavesTheNewAndDeletesTheOldRecord() throws {
        let s = CatalogSubmission(barcode: try Barcode("4006381333931"), contributor: "abc", name: "Gel", portionAmount: 1,
                                  carbsPerPortionG: 22, submittedAt: .now)
        let ids = CloudKitCatalog.recordIDs(for: s, replacing: try Barcode("2000000000015"))
        #expect(ids.save.recordName == "4006381333931-abc")
        #expect(ids.delete.map(\.recordName) == ["2000000000015-abc"])
        #expect(CloudKitCatalog.recordIDs(for: s, replacing: nil).delete.isEmpty)
        #expect(CloudKitCatalog.recordIDs(for: s, replacing: s.barcode).delete.isEmpty)
    }

    @Test func anAlreadyMissingOldRecordCountsAsWithdrawn() {
        let id = CKRecord.ID(recordName: "2000000000015-abc")
        #expect(CloudKitCatalog.withdrawn([:]))
        #expect(CloudKitCatalog.withdrawn([id: .success(())]))
        #expect(CloudKitCatalog.withdrawn([id: .failure(CKError(.unknownItem))]))
        #expect(!CloudKitCatalog.withdrawn([id: .failure(CKError(.networkFailure))]))
        #expect(!CloudKitCatalog.withdrawn([id: .failure(CKError(.permissionFailure))]))
    }
}

/// Abnahme R2 B2: Der Beitrag wird am Produkt gespeichert (synchronisiert mit den übrigen Produktdaten, optionale Felder).
@MainActor
@Suite struct CatalogContributionRecordTests {
    let container = Stores.make(inMemory: true).container

    @Test func theContributionIsStoredOnTheProduct() throws {
        let service = InventoryService(context: container.mainContext)
        var d = ProductDraft()
        d.name = "NVLT Gel"; d.category = .gel; d.carbsPerPortionG = 22; d.barcode = "2000000000015"
        let product = try service.createProduct(d)
        #expect(product.catalogContribution == nil)
        let record = CatalogContribution(date: Date(timeIntervalSince1970: 1_796_385_600), values: "x")
        try service.recordCatalogContribution(record, on: product)
        let fetched = try #require(try container.mainContext.fetch(FetchDescriptor<Product>()).first)
        #expect(fetched.catalogContribution == record)
    }
}

/// Nachgestellte Katalog-Datenbank der UI-Tests: liest die Vorgaben aus der Umgebung, nie CloudKit.
@MainActor
@Suite struct TestCatalogTests {
    private let code = try! Barcode("2000000000015")

    @Test func withoutSettingsThereIsNoStub() {
        #expect(TestCatalog([:]) == nil)
    }

    @Test func entryDownAndEmpty() async throws {
        let hit = try #require(TestCatalog(["CarbStockCatalog": "Gel|Marke|gram|60|40|3"]))
        let entry = try #require(try await hit.lookup(code))
        #expect(entry.barcode == code && entry.name.value == "Gel" && entry.brand?.value == "Marke")
        #expect(entry.baseUnit.value == .gram && entry.portionAmount.value == 60 && entry.carbsPerPortionG.value == 40)
        #expect(entry.contributors == 3)
        let piece = try #require(try await TestCatalog(["CarbStockCatalog": "Gel||piece|1|45|2"])!.lookup(code))
        #expect(piece.baseUnit.value == .piece && piece.brand == nil)
        await #expect(throws: CatalogError.self) { try await TestCatalog(["CarbStockCatalog": "down"])!.lookup(code) }
        #expect(try await TestCatalog(["CarbStockCatalog": ""])!.lookup(code) == nil)
    }

    @Test func browsingListStub() async throws {
        let stub = TestCatalog(["CarbStockCatalogList": "Acme|Gel|Cola|gel|piece|1|40|30|75|4006381333931|;Acme|Shake||recovery|gram|50|0||||20"])!
        let items = try await stub.all()
        #expect(items.map(\.name) == ["Gel", "Shake"])
        #expect(items[0].caffeinePerPortionMg == 75 && items[0].barcode == "4006381333931" && items[1].category == .recovery)
        await #expect(throws: CatalogError.self) { try await TestCatalog(["CarbStockCatalogList": "down"])!.all() }
    }

    /// Every category is sent, so an earlier contribution without it is offered again and says what was missing.
    @Test func fingerprintCarriesEveryCategory() throws {
        func values(_ category: ProductCategory) throws -> String {
            let info = ProductInfo(name: "X", category: category, baseUnit: .piece, carbsPerPortionG: 10, barcode: "4006381333931")
            return try #require(CatalogContribution.values(of: info))
        }
        #expect(try values(.bar).contains("category=bar"))
        #expect(try values(.recovery).contains("category=recovery"))
        let bar = ProductInfo(name: "X", category: .bar, baseUnit: .piece, carbsPerPortionG: 10, barcode: "4006381333931")
        #expect(CatalogContribution.lacking("4006381333931|X||piece|1.0|10.0", of: bar) == [.category])
    }

    @Test func accountAndSubmitOutcomesFollowTheirSequences() async {
        let stub = TestCatalog(["CarbStockCatalogAccount": "noaccount,available", "CarbStockCatalogSubmit": "fail,ok"])!
        #expect(await stub.account() == .noAccount)
        #expect(await stub.account() == .available)
        #expect(await stub.account() == .available)
        let model = CatalogContributionModel()
        let info = ProductInfo(name: "Gel", category: .gel, baseUnit: .piece, carbsPerPortionG: 25, barcode: "2000000000015")
        var states: [CatalogContributionModel.State] = []
        for _ in 0..<3 {
            await model.contribute(info, using: stub)
            states.append(model.state)
        }
        #expect(states == [.failed, .sent, .sent])
        #expect(await TestCatalog(["CarbStockCatalogAccount": "restricted"])!.account() == .restricted)
        // Abnahme R4 B2: Vermerken am Produkt schlägt auf Wunsch fehl, damit der Hinweis ein Bild bekommt.
        #expect(TestCatalog(["CarbStockCatalog": "", "CarbStockCatalogRemember": "fail"])!.failsToRemember)
        #expect(!TestCatalog(["CarbStockCatalog": ""])!.failsToRemember)
        #expect(await TestCatalog(["CarbStockCatalogAccount": "temporarilyunavailable"])!.account() == .temporarilyUnavailable)
    }
}

/// Abnahme B1: Ein Katalog-Eintrag eines Stück-Produkts liefert Kohlenhydrate je Stück, nie eine Portion „1 g“.
@MainActor
@Suite struct CatalogSuggestionFillTests {
    let piece = ProductSuggestion(name: "Gel", carbsPerPortionG: 45, portionUnit: .piece, confirmations: 2)
    let gram = ProductSuggestion(name: "Mix", portionAmount: 60, carbsPerPortionG: 40, portionUnit: .gram, confirmations: 3)

    @Test func pieceEntryIntoPieceProduct() {
        #expect(SuggestionFill(piece, baseUnit: .piece) == SuggestionFill(name: "Gel", brand: nil, portion: nil, carbs: 45))
    }

    @Test func pieceEntryIntoGramProductLeavesPortionAndCarbsToTheUser() {
        #expect(SuggestionFill(piece, baseUnit: .gram) == SuggestionFill(name: "Gel", brand: nil, portion: nil, carbs: nil))
    }

    @Test func gramEntryIntoGramProduct() {
        #expect(SuggestionFill(gram, baseUnit: .gram) == SuggestionFill(name: "Mix", brand: nil, portion: 60, carbs: 40))
    }

    /// A browsed entry brings unit, category, caffeine and barcode; a product with bookings keeps its unit.
    @Test func browsedEntryFillsUnitCategoryCaffeineAndBarcode() throws {
        let item = try #require(CatalogItem(id: "a", fields: ["name": "Powder", "brand": "Acme", "baseUnit": "gram", "category": "recovery",
                                                             "portionAmount": 50.0, "carbsPerPortionG": 20.0,
                                                             "caffeinePerPortionMg": 40.0, "barcode": "4006381333931"]))
        let free = SuggestionFill(item.suggestion, baseUnit: .piece, canChangeUnit: true)
        #expect(free.baseUnit == .gram && free.portion == 50 && free.carbs == 20 && free.category == .recovery)
        #expect(free.hasCaffeine == true && free.barcode == "4006381333931")
        let locked = SuggestionFill(item.suggestion, baseUnit: .piece)
        #expect(locked.baseUnit == nil && locked.portion == nil)
    }

    @Test func carbsTextNamesTheUnit() {
        #expect(ProductBarcodeSection.carbsText(piece) == "45 g je Stück")
        #expect(ProductBarcodeSection.carbsText(gram) == "40 g je Portion (60 g)")
        #expect(ProductBarcodeSection.carbsText(ProductSuggestion(carbsPerPortionG: 45, carbsPer100: 60)) == "45 g je Portion")
        #expect(ProductBarcodeSection.confirmationsText(piece) == "Von 2 Personen bestätigt, vom Entwickler geprüft")
        #expect(ProductBarcodeSection.confirmationsText(ProductSuggestion(confirmations: 1)) == "Vom Entwickler geprüft")
    }
}

/// Abnahme N4: Hat nur Open Food Facts nicht geantwortet, sagt das Formular nicht „Katalog und Open Food Facts“.
@MainActor
@Suite struct LookupOutageTests {
    @Test func onlyOpenFoodFactsDown() async throws {
        let code = try Barcode("2000000000015")
        let model = ProductLookupModel(lookup: ProductLookup(catalog: StubCatalog()) { _ in (Data(), 503) })
        await model.lookUp(code)
        #expect(model.state == .openFoodFactsUnavailable)
        let both = ProductLookupModel(lookup: ProductLookup(catalog: StubCatalog(fails: true)) { _ in (Data(), 503) })
        await both.lookUp(code)
        #expect(both.state == .unavailable)
    }
}
