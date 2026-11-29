import Foundation

/// Artikelnummer eines Produkts (EAN-8, EAN-13, UPC-A, UPC-E, GTIN-14) mit geprüfter Prüfziffer.
///
/// Gespeichert wird eine einheitliche Schreibweise, damit dieselbe Nummer gefunden wird, egal wie sie erfasst wurde:
/// UPC-A, EAN-13 und eine mit Nullen aufgefüllte GTIN-14 sind dieselbe GTIN. Führende Nullen ändern die Prüfziffer nicht.
public struct Barcode: Hashable, Sendable {
    /// 8, 13 oder 14 Ziffern.
    public let digits: String

    public enum Failure: Error, Hashable, Sendable { case empty, notDigits, length, checkDigit }

    /// `upcE`: Die 8 Ziffern stammen von einem UPC-E-Strichcode (meldet der Scanner). Von Hand eingetippt gilt eine
    /// 8-stellige Nummer mit führender 0 als UPC-E, wenn sie keine gültige EAN-8 ist.
    public init(_ raw: String, upcE: Bool = false) throws(Failure) {
        let text = raw.filter { !$0.isWhitespace && $0 != "-" }
        guard !text.isEmpty else { throw .empty }
        // Nur ASCII: andere Ziffernzeichen und Kombinationszeichen sind keine Artikelnummer.
        guard text.allSatisfy({ $0.isASCII && $0.isNumber }) else { throw .notDigits }
        guard [8, 12, 13, 14].contains(text.count) else { throw .length }
        guard text.contains(where: { $0 != "0" }) else { throw .checkDigit }
        let number: String
        if text.count == 8, upcE || (!Self.isValid(text) && text.first == "0") {
            guard let expanded = Self.expandUPCE(text), Self.isValid(expanded) else { throw .checkDigit }
            number = expanded
        } else {
            guard Self.isValid(text) else { throw .checkDigit }
            number = text
        }
        let gtin = String(repeating: "0", count: 14 - number.count) + number
        digits = gtin.hasPrefix("000000") ? String(gtin.suffix(8))
            : gtin.hasPrefix("0") ? String(gtin.suffix(13)) : gtin
    }

    /// GS1-Prüfziffer: von rechts abwechselnd mal 3 und mal 1, Summe auf den nächsten Zehner ergänzt.
    private static func isValid(_ number: String) -> Bool {
        let values = number.compactMap(\.wholeNumberValue)
        guard let check = values.last else { return false }
        let sum = values.dropLast().reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset.isMultiple(of: 2) ? 3 : 1) }
        return (10 - sum % 10) % 10 == check
    }

    /// UPC-E (Systemziffer 0 oder 1, sechs Ziffern, Prüfziffer) zur zwölfstelligen UPC-A.
    private static func expandUPCE(_ code: String) -> String? {
        let c = code.map(String.init)
        guard c.count == 8, c[0] == "0" || c[0] == "1" else { return nil }
        let d = Array(c[1...6])
        let body: String
        switch d[5] {
        case "0", "1", "2": body = d[0] + d[1] + d[5] + "0000" + d[2] + d[3] + d[4]
        case "3": body = d[0] + d[1] + d[2] + "00000" + d[3] + d[4]
        case "4": body = d[0] + d[1] + d[2] + d[3] + "00000" + d[4]
        default: body = d[0] + d[1] + d[2] + d[3] + d[4] + "0000" + d[5]
        }
        return c[0] + body + c[7]
    }

    /// Produkte mit diesem Code. Aktive haben Vorrang; archivierte zählen nur, wenn kein aktives ihn trägt.
    /// Mehrere Treffer sind erlaubt (dann zeigt die App einen Hinweis).
    public func matches(in products: [ProductInfo]) -> [ProductInfo] {
        let hits = products.filter { $0.barcode.flatMap { try? Barcode($0) } == self }
        let active = hits.filter { !$0.isArchived }
        return active.isEmpty ? hits : active
    }
}
