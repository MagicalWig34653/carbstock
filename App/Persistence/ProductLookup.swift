import CarbStockCore
import Foundation
import Observation

/// Abruf auf Knopfdruck: erst der gemeinsame Katalog (öffentliche CloudKit-Datenbank), dann Open Food Facts
/// (openfoodfacts.org, ODbL). Je Produkt, und es geht nur die Barcode-Nummer hinaus. Adresse und Antwort liest der Core.
struct ProductLookup: Sendable {
    /// Antwort-Inhalt und HTTP-Status.
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)
    let transport: Transport
    let catalog: any ProductCatalog

    init(catalog: any ProductCatalog = NoCatalog(), transport: @escaping Transport) {
        self.catalog = catalog
        self.transport = transport
    }

    static func request(for code: Barcode) -> URLRequest {
        var request = URLRequest(url: OpenFoodFacts.productURL(for: code),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpShouldHandleCookies = false
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        // Open Food Facts verlangt eine Kennung der App, ohne Kontaktdaten. Die Sprache ist fest, nicht die des Geräts.
        request.setValue("CarbStock/\(version) (iOS)", forHTTPHeaderField: "User-Agent")
        request.setValue("de", forHTTPHeaderField: "Accept-Language")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    func result(for code: Barcode) async -> OpenFoodFacts.Result {
        guard let (data, status) = try? await transport(Self.request(for: code)) else { return .unavailable }
        return OpenFoodFacts.result(status: status, data: data)
    }

    /// Katalog, dann Open Food Facts (Reihenfolge im Core).
    func outcome(for code: Barcode) async -> SuggestionOutcome {
        await ScanResolver(catalog: catalog, openFoodFacts: self).suggest(code)
    }

    /// Ohne Cache und Cookies.
    private static let session = URLSession(configuration: .ephemeral)

    static let live = ProductLookup(catalog: Stores.cloudKitEnabledInBuild ? CloudKitCatalog.live : NoCatalog()) { request in
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// Der Abruf der App. In Testläufen (nur DEBUG) kommt die Antwort aus der Umgebung, nie aus dem Netz.
    static var app: ProductLookup {
        #if DEBUG
        if let stub = testStub(ProcessInfo.processInfo) { return stub }
        #endif
        return live
    }

    #if DEBUG
    /// `CarbStockLookupBody`/`-Status` setzt der UI-Test, `CarbStockLookupHeld` hält die Antwort zurück (`TestHold`). Mit `-CarbStockInMemory` ohne Vorgabe: 503.
    /// Der Katalog ist dann die nachgestellte Datenbank (`TestCatalog`) oder keiner, nie CloudKit.
    static func testStub(_ process: ProcessInfo) -> ProductLookup? {
        let environment = process.environment
        guard environment["CarbStockLookupStatus"] != nil || process.arguments.contains("-CarbStockInMemory") else { return nil }
        let status = environment["CarbStockLookupStatus"].flatMap(Int.init) ?? 503
        let body = Data((environment["CarbStockLookupBody"] ?? "").utf8)
        let hold = environment["CarbStockLookupHeld"] == nil ? nil : TestHold(environment)
        return ProductLookup(catalog: TestCatalog(environment) ?? NoCatalog()) { _ in
            try await hold?.wait()
            return (body, status)
        }
    }
    #endif
}

/// Zustand eines Abrufs im Formular.
@MainActor @Observable
final class ProductLookupModel {
    /// `unavailable`: Katalog und Open Food Facts nicht erreichbar; `openFoodFactsUnavailable`: Katalog ohne Eintrag, nur
    /// Open Food Facts nicht erreichbar.
    enum State: Equatable, Sendable { case idle, loading, found(ProductSuggestion), notFound, unavailable, openFoodFactsUnavailable }
    private(set) var state = State.idle
    /// Woher der Vorschlag stammt (für die Beschriftung).
    private(set) var origin: SuggestionOrigin?
    @ObservationIgnored private let lookup: ProductLookup
    /// Zählt Anfragen: Eine Antwort gilt nur, wenn danach weder neu gefragt noch zurückgesetzt wurde.
    @ObservationIgnored private var generation = 0

    init(lookup: ProductLookup = .app) { self.lookup = lookup }

    func lookUp(_ code: Barcode) async {
        generation += 1
        let mine = generation
        state = .loading
        origin = nil
        let result = await lookup.outcome(for: code)
        guard mine == generation else { return }
        switch result {
        case .found(let suggestion, let source):
            state = .found(suggestion)
            origin = source
        case .notFound: state = .notFound
        case .unavailable: state = .unavailable
        case .openFoodFactsUnavailable: state = .openFoodFactsUnavailable
        }
    }

    /// Verwerfen, oder der Code wurde geändert.
    func reset() {
        generation += 1
        state = .idle
        origin = nil
    }
}

/// Was „Vorschlag übernehmen“ ins Formular schreibt; `nil` lässt das Feld, wie es ist.
struct SuggestionFill: Equatable, Sendable {
    var name: String?
    var brand: String?
    var flavor: String?
    /// Portionsgröße in g (nur Basiseinheit Gramm).
    var portion: Double?
    var carbs: Double?
    var sodium: Double?
    var bicarbonate: Bool?
    var category: ProductCategory?
}

extension SuggestionFill {
    init(_ suggestion: ProductSuggestion, baseUnit: BaseUnit) {
        self.init(name: suggestion.name, brand: suggestion.brand, flavor: suggestion.flavor)
        switch baseUnit {
        case .piece:
            carbs = suggestion.carbsPerPortionG
            sodium = suggestion.sodiumPerPortionMg
        case .gram:
            // Portionsgröße und Kohlenhydrate gehören zusammen. „Je Stück“ aus dem Katalog sagt nichts über Gramm.
            if suggestion.portionUnit == .piece { break }
            if let size = suggestion.portionAmount, let value = suggestion.carbsPerPortionG {
                (portion, carbs) = (size, value)
                sodium = suggestion.sodiumPerPortionMg
            } else if let value = suggestion.carbsPer100 {
                (portion, carbs) = (100, value)
            }
        }
        if suggestion.hasBicarbonate == true { bicarbonate = true }
        // The catalog carries no category yet: nothing but a supplement has no carbohydrates.
        if carbs == 0 { category = .supplement }
    }
}

extension ProductLookup: SuggestionSource {
    func suggestion(for code: Barcode) async -> OpenFoodFacts.Result { await result(for: code) }
}
