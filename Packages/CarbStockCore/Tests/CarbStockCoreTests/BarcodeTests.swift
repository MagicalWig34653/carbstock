import Foundation
import Testing
@testable import CarbStockCore

/// Barcode am Produkt: Normalisierung, Prüfziffer (GS1) und Zuordnung bekannt/unbekannt.
@Suite struct BarcodeTests {
    @Test(arguments: [
        ("2000000000015", "2000000000015"),     // EAN-13 (invented in-store number)
        ("4006381333931", "4006381333931"),     // EAN-13
        ("96385074", "96385074"),               // EAN-8
        ("012345678905", "0012345678905"),      // UPC-A → 13 Stellen
        ("0012345678905", "0012345678905"),     // dieselbe Nummer als EAN-13
        ("00012345678905", "0012345678905"),    // dieselbe Nummer als GTIN-14
        ("10012345678902", "10012345678902"),   // GTIN-14 mit Verpackungsstufe bleibt 14-stellig
        ("0000096385074", "96385074"),          // EAN-8, auf 13 Stellen aufgefüllt
        (" 2 000000-000015\n", "2000000000015") // spaces, hyphen, line break
    ])
    func validNumbersAreNormalised(raw: String, canonical: String) throws {
        #expect(try Barcode(raw).digits == canonical)
    }

    @Test(arguments: [
        ("", Barcode.Failure.empty),
        ("   ", .empty),
        ("20000000000AB", .notDigits),
        ("٣٨٣٠٠٨١٩٢١٥٩١", .notDigits),   // nur ASCII-Ziffern
        ("200000000001\u{0035}\u{0302}", .notDigits), // digit with a combining character
        ("1234567", .length),
        ("12345678901", .length),
        ("123456789012345", .length),
        ("2000000000016", .checkDigit),
        ("96385075", .checkDigit),
        ("012345678900", .checkDigit),
        ("00000000", .checkDigit),       // lauter Nullen ist keine Artikelnummer
        ("0000000000000", .checkDigit)
    ])
    func invalidNumbersAreRejectedWithTheReason(raw: String, reason: Barcode.Failure) {
        #expect(throws: reason) { try Barcode(raw) }
    }

    /// UPC-E (8 Stellen, wie aufgedruckt) steht für eine UPC-A: gleiche Nummer, egal wie erfasst.
    @Test(arguments: [
        ("04252614", "0042100005264"),
        ("01234565", "0012345000065")
    ])
    func upcEIsExpanded(raw: String, canonical: String) throws {
        #expect(try Barcode(raw, upcE: true).digits == canonical)
    }

    @Test func aTypedNumberIsEAN8FirstAndUPCEOnlyOtherwise() throws {
        // Passt die Prüfziffer nicht als EAN-8, gilt die Nummer mit führender 0 als UPC-E.
        #expect(try Barcode("04252614").digits == "0042100005264")
        // Gültig als beides: eingetippt bleibt sie die EAN-8.
        #expect(try Barcode("01234565").digits == "01234565")
    }

    private func product(_ name: String, barcode: String?, archived: Bool = false) -> ProductInfo {
        ProductInfo(name: name, category: .gel, baseUnit: .piece, carbsPerPortionG: 25, isArchived: archived, barcode: barcode)
    }

    @Test func aKnownCodeFindsTheProductHoweverItWasWritten() throws {
        let gel = product("Gel", barcode: "0012345678905")
        let other = product("Riegel", barcode: "4006381333931")
        let none = product("Pulver", barcode: nil)
        #expect(try Barcode("012345678905").matches(in: [other, gel, none]) == [gel])
    }

    @Test func anUnknownCodeFindsNothing() throws {
        let products = [product("Gel", barcode: "4006381333931"), product("Ohne", barcode: nil), product("Kaputt", barcode: "abc")]
        #expect(try Barcode("2000000000015").matches(in: products).isEmpty)
    }

    @Test func theSameCodeOnTwoProductsFindsBoth() throws {
        let a = product("Gel Erdbeere", barcode: "2000000000015"), b = product("Gel Zitrone", barcode: "2000000000015")
        #expect(try Barcode("2000000000015").matches(in: [a, b]) == [a, b])
    }

    /// Archivierte Produkte zählen nur, wenn kein aktives den Code trägt (dann lässt sich das alte wiederherstellen).
    @Test func activeProductsWinOverArchivedOnes() throws {
        let old = product("Alt", barcode: "2000000000015", archived: true), new = product("Neu", barcode: "2000000000015")
        let code = try Barcode("2000000000015")
        #expect(code.matches(in: [old, new]) == [new])
        #expect(code.matches(in: [old]) == [old])
    }

    // MARK: Sicherung

    @Test func theBackupCarriesTheBarcode() throws {
        let doc = BackupDocument(exportedAt: Date(timeIntervalSince1970: 0), products: [product("Gel", barcode: "2000000000015")])
        let data = try doc.encoded()
        #expect(String(decoding: data, as: UTF8.self).contains("2000000000015"))
        #expect(try BackupDocument.decode(data).products.first?.barcode == "2000000000015")
    }

    /// Sicherungen aus der Zeit vor dem Barcode bleiben lesbar.
    @Test func backupsWithoutBarcodeStayReadable() throws {
        let json = """
        {"version":1,"exportedAt":0,"batches":[],"movements":[],"products":[{"id":"11111111-1111-1111-1111-111111111111",
        "name":"Alt","category":"gel","baseUnit":"piece","portionAmount":1,"carbsPerPortionG":25,"isArchived":false}]}
        """
        let doc = try BackupDocument.decode(Data(json.utf8))
        #expect(doc.products.first?.name == "Alt")
        #expect(doc.products.first?.barcode == nil)
    }
}
