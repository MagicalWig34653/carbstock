import XCTest

/// "Ink" of a control (text, symbol) measured on the real pixels of the running app.
struct Ink {
    /// Largest saturation (max - min of the RGB parts, 0...1) of any pixel: an accent red is about 0.8, ink and grey 0.
    var saturation = 0.0
    /// Largest luma distance of a pixel from the control's background (0...1): ink is about 0.9, greyed out far less.
    var contrast = 0.0
}

extension XCTestCase {
    func ink(of element: XCUIElement) throws -> Ink {
        let cg = try XCTUnwrap(element.screenshot().image.cgImage)
        let (w, h) = (cg.width, cg.height)
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = try XCTUnwrap(CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        func rgb(_ i: Int) -> (Double, Double, Double) { (Double(data[i]) / 255, Double(data[i + 1]) / 255, Double(data[i + 2]) / 255) }
        func luma(_ c: (Double, Double, Double)) -> Double { 0.299 * c.0 + 0.587 * c.1 + 0.114 * c.2 }
        // Background: a pixel in the middle of the left edge (nothing is printed there).
        let background = luma(rgb(((h / 2) * w + 4) * 4))
        var result = Ink()
        // Skip the edges (row borders, separators).
        for y in (h / 6)..<(h - h / 6) {
            for x in 8..<(w - 8) {
                let c = rgb((y * w + x) * 4)
                result.saturation = max(result.saturation, max(c.0, c.1, c.2) - min(c.0, c.1, c.2))
                result.contrast = max(result.contrast, abs(luma(c) - background))
            }
        }
        return result
    }
}
