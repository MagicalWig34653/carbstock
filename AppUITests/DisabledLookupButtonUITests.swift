import XCTest

/// Der Knopf „Im Katalog und bei Open Food Facts nachschlagen“ muss im deaktivierten Zustand (ohne gültigen Barcode,
/// während des Abrufs) sichtbar ausgegraut sein: Text und Symbol, hell und dunkel. Geprüft werden die echten Pixel
/// des Knopfs in der laufenden App, nicht nur `isEnabled`. Der aktive Knopf dient als Gegenprobe für das Messverfahren.
final class DisabledLookupButtonUITests: XCTestCase {
    private let code = "3830081921591"
    private let title = "Im Katalog und bei Open Food Facts nachschlagen"

    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.appearance = .dark }

    /// Farbigkeit und Abstand der „Tinte“ (Text, Symbol) zum Hintergrund des Knopfs.
    private struct Ink {
        /// Größte Farbigkeit (max − min der RGB-Anteile, 0…1) über alle Pixel: Orange hat hier ≈ 0,7, Grau 0.
        var saturation = 0.0
        /// Größter Helligkeitsabstand eines Pixels zum Hintergrund (0…1): Schriftfarbe ≈ 0,9, ausgegraut deutlich weniger.
        var contrast = 0.0
    }

    private func ink(of element: XCUIElement) throws -> Ink {
        let cg = try XCTUnwrap(element.screenshot().image.cgImage)
        let (w, h) = (cg.width, cg.height)
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = try XCTUnwrap(CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        func rgb(_ i: Int) -> (Double, Double, Double) { (Double(data[i]) / 255, Double(data[i + 1]) / 255, Double(data[i + 2]) / 255) }
        func luma(_ c: (Double, Double, Double)) -> Double { 0.299 * c.0 + 0.587 * c.1 + 0.114 * c.2 }
        // Hintergrund: Pixel in der Mitte des linken Rands (links neben dem Symbol ist nichts).
        let background = luma(rgb(((h / 2) * w + 4) * 4))
        var result = Ink()
        // Rand weglassen (Zeilenkanten, Trennlinien).
        for y in (h / 6)..<(h - h / 6) {
            for x in 8..<(w - 8) {
                let c = rgb((y * w + x) * 4)
                result.saturation = max(result.saturation, max(c.0, c.1, c.2) - min(c.0, c.1, c.2))
                result.contrast = max(result.contrast, abs(luma(c) - background))
            }
        }
        return result
    }

    private func openForm(dark: Bool, delayMs: Int = 0) throws -> (XCUIApplication, XCUIElement) {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        app.launchArguments = ["-CarbStockInMemory"]
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packages/CarbStockCore/Tests/CarbStockCoreTests/Fixtures/off-3830081921591.json")
        app.launchEnvironment["CarbStockLookupStatus"] = "200"
        app.launchEnvironment["CarbStockLookupBody"] = try String(contentsOf: fixture, encoding: .utf8)
        app.launchEnvironment["CarbStockLookupDelayMs"] = "\(delayMs)"
        app.launch()
        XCTAssertTrue(app.staticTexts["Noch kein Vorrat"].waitForExistence(timeout: 25))
        app.buttons["Produkt anlegen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Produkt anlegen"].waitForExistence(timeout: 5))
        let lookup = app.buttons[title]
        var swipes = 0
        while !(lookup.exists && lookup.isHittable) && swipes < 8 { app.swipeUp(); swipes += 1 }
        return (app, lookup)
    }

    private func typeCode(_ app: XCUIApplication) throws {
        let field = app.textFields["productBarcode"]
        field.tap()
        field.typeText(code)
        try XCTSkipUnless(app.keyboards.element.waitForExistence(timeout: 5), "Hardware-Tastatur verbunden, keine Bildschirmtastatur")
        let done = app.buttons["keyboardDone"]
        if done.waitForExistence(timeout: 3) { done.tap() }
    }

    private func attach(_ element: XCUIElement, _ name: String, dark: Bool) {
        let a = XCTAttachment(screenshot: element.screenshot())
        a.name = "\(name)-\(dark ? "dunkel" : "hell")"
        a.lifetime = .keepAlways
        add(a)
    }

    private func attachScreen(_ app: XCUIApplication, _ name: String, dark: Bool) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "\(name)-\(dark ? "dunkel" : "hell")"
        a.lifetime = .keepAlways
        add(a)
    }

    private func check(dark: Bool) throws {
        let (app, lookup) = try openForm(dark: dark, delayMs: 20000)

        // 1. Ohne gültigen Barcode: deaktiviert und ausgegraut.
        XCTAssertFalse(lookup.isEnabled)
        attachScreen(app, "50-ausgrauen-1-ohne-code", dark: dark)
        attach(lookup, "50-ausgrauen-1-knopf-ohne-code", dark: dark)
        let off = try ink(of: lookup)

        // 2. Mit Barcode: aktiv, Gegenprobe (orange Symbol, kräftige Schrift).
        try typeCode(app)
        XCTAssertTrue(lookup.isEnabled)
        attachScreen(app, "50-ausgrauen-2-mit-code", dark: dark)
        attach(lookup, "50-ausgrauen-2-knopf-aktiv", dark: dark)
        let on = try ink(of: lookup)

        // 3. Während des Abrufs: wieder deaktiviert, wieder ausgegraut.
        lookup.tap()
        let loading = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Frage Katalog und Open Food Facts")).firstMatch
        XCTAssertTrue(loading.waitForExistence(timeout: 8), "Ladezustand fehlt")
        XCTAssertFalse(lookup.isEnabled)
        attachScreen(app, "50-ausgrauen-3-laedt", dark: dark)
        attach(lookup, "50-ausgrauen-3-knopf-laedt", dark: dark)
        let busy = try ink(of: lookup)

        // Gegenprobe: Das Messverfahren sieht den aktiven Knopf (farbiges Symbol).
        XCTAssertGreaterThan(on.saturation, 0.4, "Messung taugt nicht: aktiver Knopf ohne Farbe")
        XCTAssertGreaterThan(on.contrast, 0.3, "Messung taugt nicht: aktiver Knopf ohne Schrift")

        for (state, m) in [("ohne Barcode", off), ("beim Laden", busy)] {
            // Symbol: nicht mehr orange (grau), Text: deutlich blasser als beim aktiven Knopf.
            XCTAssertLessThan(m.saturation, 0.2, "Symbol \(state) noch farbig (\(m.saturation)), wirkt antippbar")
            XCTAssertLessThan(m.contrast, on.contrast - 0.1, "Text \(state) nicht ausgegraut (\(m.contrast) gegenüber aktiv \(on.contrast))")
            XCTAssertLessThan(m.contrast, 0.6, "Text \(state) in voller Schriftfarbe (\(m.contrast))")
            // Aber nicht unsichtbar.
            XCTAssertGreaterThan(m.contrast, 0.1, "Knopf \(state) nicht mehr zu sehen (\(m.contrast))")
        }
    }

    func testDisabledLookupButtonIsGreyedLight() throws { try check(dark: false) }
    func testDisabledLookupButtonIsGreyedDark() throws { try check(dark: true) }
}
