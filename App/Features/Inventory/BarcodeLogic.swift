import CarbStockCore
import Foundation
import SwiftData

// Barcode in der App: Meldungen, Ziel nach einem Scan, Kamerazustand und die Schreibzugriffe.
// Normalisierung, Prüfziffer und Zuordnung liegen im Core (`Barcode`).

extension Barcode.Failure {
    var message: String {
        switch self {
        case .empty: "Bitte eine Barcode-Nummer eingeben."
        case .notDigits: "Der Barcode darf nur Ziffern enthalten."
        case .length: "Ein Barcode hat 8, 12, 13 oder 14 Ziffern."
        case .checkDigit: "Die Prüfziffer des Barcodes passt nicht. Bitte die Nummer prüfen."
        }
    }
}

/// Wohin ein erfasster Code führt.
enum BarcodeRoute: Equatable {
    case product(Product)
    /// Mehrere Produkte tragen den Code: nur ein Hinweis, der Nutzer wählt.
    case choose([Product])
    case newProduct(String)

    @MainActor
    static func resolve(_ code: Barcode, service: InventoryService) -> BarcodeRoute {
        let hits = service.products(with: code)
        switch hits.count {
        case 0: return .newProduct(code.digits)
        case 1: return .product(hits[0])
        default: return .choose(hits)
        }
    }
}

/// Ob gescannt werden kann (ohne Kamera, im Simulator und ohne Erlaubnis bleibt die Handeingabe).
enum ScannerAccess: Equatable, Sendable {
    enum Permission: Sendable { case notDetermined, denied, restricted, authorized }
    case unsupported, ask, denied, ready

    static func state(supported: Bool, permission: Permission) -> ScannerAccess {
        guard supported else { return .unsupported }
        return switch permission {
        case .notDetermined: .ask
        case .denied, .restricted: .denied
        case .authorized: .ready
        }
    }
}

extension InventoryService {
    /// Produkte mit diesem Code (Regel im Core), nach Name sortiert.
    func products(with code: Barcode) -> [Product] {
        let all = (try? context.fetch(FetchDescriptor<Product>(sortBy: [SortDescriptor(\.name)]))) ?? []
        let hits = Set(code.matches(in: all.map(\.info)).map(\.id))
        return all.filter { hits.contains($0.id) }
    }

    /// Aktive Produkte, die den Code schon tragen (für den Hinweis; ungültige Eingabe = keine).
    func barcodeOwners(_ text: String, except product: Product?) -> [Product] {
        guard let code = try? Barcode(text) else { return [] }
        return products(with: code).filter { !$0.isArchived && $0.id != product?.id }
    }

    /// Barcode eines vorhandenen Produkts setzen oder entfernen (leer = keiner).
    func setBarcode(_ text: String, on product: Product) throws {
        product.barcode = try Self.normalisedBarcode(text)
        product.updatedAt = Date.now
        try context.save()
    }

    nonisolated static func normalisedBarcode(_ text: String) throws(Barcode.Failure) -> String? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : try Barcode(text).digits
    }
}
