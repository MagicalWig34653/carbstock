import CarbStockCore
import Foundation
import Observation

/// Abruf bei Open Food Facts (openfoodfacts.org, ODbL). Neben CloudKit die einzige Netzwerkverbindung der App:
/// nur auf Knopfdruck, je Produkt, und es geht nur die Barcode-Nummer hinaus. Adresse und Antwort liest der Core.
struct ProductLookup: Sendable {
    /// Antwort-Inhalt und HTTP-Status.
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)
    let transport: Transport

    init(transport: @escaping Transport) { self.transport = transport }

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

    /// Ohne Cache und Cookies.
    private static let session = URLSession(configuration: .ephemeral)

    static let live = ProductLookup { request in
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
    /// `CarbStockLookupBody`/`-Status`/`-DelayMs` setzt der UI-Test. Mit `-CarbStockInMemory` ohne Vorgabe: 503.
    static func testStub(_ process: ProcessInfo) -> ProductLookup? {
        let environment = process.environment
        guard environment["CarbStockLookupStatus"] != nil || process.arguments.contains("-CarbStockInMemory") else { return nil }
        let status = environment["CarbStockLookupStatus"].flatMap(Int.init) ?? 503
        let body = Data((environment["CarbStockLookupBody"] ?? "").utf8)
        let delay = environment["CarbStockLookupDelayMs"].flatMap(Int.init) ?? 0
        return ProductLookup { _ in
            try await Task.sleep(for: .milliseconds(delay))
            return (body, status)
        }
    }
    #endif
}

/// Zustand eines Abrufs im Formular.
@MainActor @Observable
final class ProductLookupModel {
    enum State: Equatable, Sendable { case idle, loading, found(ProductSuggestion), notFound, unavailable }
    private(set) var state = State.idle
    @ObservationIgnored private let lookup: ProductLookup
    /// Zählt Anfragen: Eine Antwort gilt nur, wenn danach weder neu gefragt noch zurückgesetzt wurde.
    @ObservationIgnored private var generation = 0

    init(lookup: ProductLookup = .app) { self.lookup = lookup }

    func lookUp(_ code: Barcode) async {
        generation += 1
        let mine = generation
        state = .loading
        let result = await lookup.result(for: code)
        guard mine == generation else { return }
        state = switch result {
        case .found(let suggestion): .found(suggestion)
        case .notFound: .notFound
        case .unavailable: .unavailable
        }
    }

    /// Verwerfen, oder der Code wurde geändert.
    func reset() {
        generation += 1
        state = .idle
    }
}

/// Was „Vorschlag übernehmen“ ins Formular schreibt; `nil` lässt das Feld, wie es ist.
struct SuggestionFill: Equatable, Sendable {
    var name: String?
    var brand: String?
    /// Portionsgröße in g (nur Basiseinheit Gramm).
    var portion: Double?
    var carbs: Double?
}

extension SuggestionFill {
    init(_ suggestion: ProductSuggestion, baseUnit: BaseUnit) {
        self.init(name: suggestion.name, brand: suggestion.brand)
        switch baseUnit {
        case .piece:
            carbs = suggestion.carbsPerPortionG
        case .gram:
            // Portionsgröße und Kohlenhydrate gehören zusammen.
            if let size = suggestion.portionAmount, let value = suggestion.carbsPerPortionG {
                (portion, carbs) = (size, value)
            } else if let value = suggestion.carbsPer100 {
                (portion, carbs) = (100, value)
            }
        }
    }
}
