import CarbStockCore
import SwiftUI

/// How one product looks on the shelf: the shape of its category, the colour of the pack and of its flavour.
struct PackLook: Hashable, Sendable {
    var category: ProductCategory = .gel
    var pack: UInt32 = PackHue.orange.hex
    var flavor: UInt32 = PackHue.orange.hex
    var marks: [ProductMark] = []

    var style: PackStyle { PackStyle(hex: pack) }
    /// Ink of the print. A homemade bottle carries its print on a cream label, whatever colour it is.
    var printInk: UInt32 { category == .homemade ? PackArt.labelInk : style.inkHex }
    /// The big number wears the flavour colour where it reads.
    var numberInk: UInt32 { category == .homemade ? PackArt.labelInk : style.numberHex(flavor: flavor) }

    /// How far number and caption may run: on a drink the bottle stands to their right.
    var footWidth: CGFloat { category == .drink ? 54 : printArea.width }

    /// Where the print sits on the pack, in the drawing's 138 × 200 units: clear of seals, glare and decoration.
    var printArea: CGRect {
        switch category {
        case .gel: CGRect(x: 45, y: 64, width: 56, height: 110)
        case .drink: CGRect(x: 32, y: 58, width: 80, height: 104)
        case .bar: CGRect(x: 46, y: 84, width: 58, height: 92)
        case .jelly: CGRect(x: 50, y: 40, width: 51, height: 90)
        case .homemade: CGRect(x: 33, y: 90, width: 72, height: 82)
        case .supplement: CGRect(x: 34, y: 24, width: 70, height: 106)
        case .recovery: CGRect(x: 32, y: 52, width: 74, height: 110)
        }
    }
}

/// The drawn packs, one shape per category, on a 138 × 200 grid. No image files. `look == nil` is the empty
/// silhouette a sold-out product leaves behind.
struct PackArt: View {
    var look: PackLook?
    var category: ProductCategory
    /// Large packs carry the fine ribs of the seals and leave room for the print.
    var big = false
    var emptyFill: Color
    @Environment(\.colorScheme) private var colorScheme

    static let size = CGSize(width: 138, height: 200)
    static let labelInk: UInt32 = 0x15151a

    var body: some View {
        Canvas { context, size in
            var c = context
            c.scaleBy(x: size.width / Self.size.width, y: size.height / Self.size.height)
            guard let look else {
                for path in Self.silhouette(category, big: big) { c.fill(path, with: .color(emptyFill)) }
                return
            }
            let painter = Painter(style: look.style, base: Color(hex: look.pack), accent: Color(hex: look.flavor),
                                  plain: look.pack == look.flavor, accentHex: look.flavor, big: big)
            switch category {
            case .gel: painter.gel(c)
            case .drink: painter.drink(c)
            case .bar: painter.bar(c)
            case .jelly: painter.jelly(c)
            case .homemade: painter.homemade(c)
            case .supplement: painter.supplement(c)
            case .recovery: painter.recovery(c)
            }
            // A dark pack on the dark panel, a white one on the white panel: a fine edge keeps the outline.
            let dark = colorScheme == .dark
            if look.style.needsOutline(onDark: dark) {
                let line = dark ? Color.white.opacity(0.45) : Color.black.opacity(0.35)
                // The chocolate reads on every ground, and its line would run across the wrapper.
                let outline = Self.silhouette(category, big: big).dropFirst(category == .bar ? 1 : 0)
                for path in outline { c.stroke(path, with: .color(line), lineWidth: 1.6) }
            }
        }
    }

    // MARK: Outlines

    private static let gelOutline = "M42 8Q42 3 47 3H91Q96 3 96 8V20Q96 24 92 24Q86 28 92 32L109 39Q111 40 111 42V58"
        + "C107 76 105 96 105 116C105 140 107 160 109 178L111 181V193Q111 197 107 197H31Q27 197 27 193V181L29 178"
        + "C31 160 33 140 33 116C33 96 31 76 27 58V42Q27 40 29 39L46 32Q52 28 46 24Q42 24 42 20Z"
    private static let drinkOutline = "M12 6Q12 3 15 3H123Q126 3 126 6V34Q121 36.5 126 39V168Q130 184 130 191"
        + "Q130 197 123 197H15Q8 197 8 191Q8 184 12 168V39Q17 36.5 12 34Z"
    private static let chocolateOutline = "M37 90V16Q37 5 48 5H64Q67 13 75 12Q78 21 88 19Q91 26 101 26V90Z"
    private static let tornEdge = "M30 62L38 55L46 63L55 53L64 61L74 52L84 62L93 54L101 60L108 55"
    private static let capOutline = "M33 4H105Q112 4 112 11V34Q112 40 106 40H32Q26 40 26 34V11Q26 4 33 4Z"
    private static let bottleOutline = "M32 44H106Q110 54 118 60Q126 66 126 78V180Q126 197 108 197H30Q12 197 12 180"
        + "V78Q12 66 20 60Q28 54 32 44Z"

    /// A blister card with its capsules.
    private static let blisterOutline = "M30 8H108Q118 8 118 18V186Q118 196 108 196H30Q20 196 20 186V18Q20 8 30 8Z"

    /// A flat stand-up pouch.
    private static let pouchOutline = "M10 6Q10 2 14 2H124Q128 2 128 6V170Q134 184 134 192Q134 198 126 198H12Q4 198 4 192Q4 184 10 170Z"

    /// Teeth of a torn or sealed edge from `from` to `to`.
    private static func teeth(from: Double, to: Double, y: Double, count: Int, depth: Double) -> String {
        let step = (to - from) / Double(count * 2)
        return (0...count * 2).map { "L\(from + step * Double($0)) \(y + ($0.isMultiple(of: 2) ? 0 : depth))" }.joined()
    }

    private static func jellyOutline(big: Bool) -> String {
        let count = big ? 11 : 6, depth: Double = big ? 3 : 6
        return "M34 2" + teeth(from: 34, to: 104, y: 2, count: count, depth: depth) + "L104 16C108 90 108 150 104 181L104 198"
            + teeth(from: 104, to: 34, y: 198, count: count, depth: -depth) + "L34 181C30 150 30 90 34 16Z"
    }

    private static func wrapperOutline(big: Bool) -> String {
        tornEdge + "L108 69C112 90 112 150 108 181L108 198"
            + teeth(from: 108, to: 30, y: 198, count: big ? 12 : 6, depth: big ? -3 : -6) + "L30 181C26 150 26 90 30 76Z"
    }

    static func silhouette(_ category: ProductCategory, big: Bool) -> [Path] {
        let data: [String] = switch category {
        case .gel: [gelOutline]
        case .drink: [drinkOutline]
        case .bar: [chocolateOutline, wrapperOutline(big: big)]
        case .jelly: [jellyOutline(big: big)]
        case .homemade: [capOutline, bottleOutline]
        case .supplement: [blisterOutline]
        case .recovery: [pouchOutline]
        }
        return data.map(Path.init(packData:))
    }

    // MARK: Painting

    private struct Painter {
        let style: PackStyle
        let base: Color
        let accent: Color
        let plain: Bool
        let accentHex: UInt32
        let big: Bool

        private var whiteInk: Bool { style.inkHex == 0xffffff }
        /// Light over the print is capped under white ink, shadow under dark ink: the print stays readable.
        private func light(_ a: Double) -> Color { .white.opacity(whiteInk ? min(a, style.sheen) : a) }
        private func dim(_ a: Double) -> Color { .black.opacity(whiteInk ? a : min(a, style.shade)) }

        private func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, radius: Double = 0) -> Path {
            Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
        }

        private func fill(_ c: GraphicsContext, _ data: String, _ color: Color) {
            c.fill(Path(packData: data), with: .color(color))
        }

        private func stroke(_ c: GraphicsContext, _ data: String, _ color: Color, _ width: Double) {
            c.stroke(Path(packData: data), with: .color(color),
                     style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }

        private func clipped(_ c: GraphicsContext, _ data: String) -> GraphicsContext {
            var layer = c
            layer.clip(to: Path(packData: data))
            return layer
        }

        /// The rounded body of a filled pack: dark at both edges, light left of the middle.
        private func pillow(_ c: GraphicsContext, _ x: Double, _ y: Double, _ w: Double, _ h: Double) {
            let stops: [Gradient.Stop] = [
                .init(color: dim(0.3), location: 0.08), .init(color: dim(0.03), location: 0.2),
                .init(color: light(0.1), location: 0.36), .init(color: .white.opacity(0), location: 0.6),
                .init(color: dim(0.08), location: 0.82), .init(color: dim(0.3), location: 0.92),
            ]
            c.fill(rect(x, y, w, h), with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: x, y: y),
                                                           endPoint: CGPoint(x: x + w, y: y)))
        }

        /// The long highlight running down the pack, beside the print.
        private func glare(_ c: GraphicsContext, _ data: String) {
            let path = Path(packData: data)
            let box = path.boundingRect
            let strength = whiteInk ? 0.5 : 0.85
            let stops: [Gradient.Stop] = [
                .init(color: .white.opacity(strength), location: 0),
                .init(color: .white.opacity(strength * 0.55), location: 0.55),
                .init(color: .white.opacity(strength * 0.1), location: 1),
            ]
            c.fill(path, with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: box.minX, y: box.minY),
                                               endPoint: CGPoint(x: box.minX, y: box.maxY)))
        }

        /// Fine ribs of a welded seal.
        private func ribs(_ c: GraphicsContext, x: ClosedRange<Double>, y: ClosedRange<Double>, upright: Bool) {
            var p = upright ? x.lowerBound : y.lowerBound
            while p <= (upright ? x.upperBound : y.upperBound) {
                let dark = upright ? rect(p, y.lowerBound, 0.8, y.upperBound - y.lowerBound)
                    : rect(x.lowerBound, p, x.upperBound - x.lowerBound, 0.8)
                c.fill(dark, with: .color(.black.opacity(0.16)))
                c.fill(dark.offsetBy(dx: upright ? 0.9 : 0, dy: upright ? 0 : 0.9), with: .color(.white.opacity(0.19)))
                p += 2.6
            }
        }

        private func seam(_ c: GraphicsContext, from x0: Double, to x1: Double, y: Double) {
            c.fill(rect(x0, y - 0.6, x1 - x0, 1.2), with: .color(.black.opacity(0.32)))
            c.fill(rect(x0, y + 0.8, x1 - x0, 0.8), with: .color(.white.opacity(0.35)))
        }

        // MARK: Gel

        func gel(_ context: GraphicsContext) {
            let c = clipped(context, PackArt.gelOutline)
            c.fill(rect(0, 0, 138, 200), with: .color(base))
            if !plain {
                c.fill(rect(20, 0, 98, 62), with: .color(accent))
                c.fill(rect(20, 180, 98, 20), with: .color(accent))
            }
            if big {
                ribs(c, x: 20...118, y: 5...57, upright: false)
            } else {
                c.fill(rect(20, 0, 98, 62), with: .color(.black.opacity(0.12)))
            }
            // The embossed channel running to the opening.
            let channel = "M27 62C44 56 58 46 60 32V13Q60 8 69 8Q78 8 78 13V32C80 46 94 56 111 62Z"
            fill(c, channel, accent)
            let stops: [Gradient.Stop] = [
                .init(color: .white.opacity(0.08), location: 0.3), .init(color: .white.opacity(0.38), location: 0.44),
                .init(color: .black.opacity(0.02), location: 0.56), .init(color: .black.opacity(0.2), location: 0.72),
            ]
            c.fill(Path(packData: channel), with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: 27, y: 0),
                                                                  endPoint: CGPoint(x: 111, y: 0)))
            stroke(c, "M27 62C44 56 58 46 60 32V13Q60 8 69 8", .white.opacity(0.55), 1.1)
            stroke(c, "M69 8Q78 8 78 13V32C80 46 94 56 111 62", .black.opacity(0.28), 1.2)
            pillow(c, 20, 62, 98, 118)
            glare(c, "M31 64C35 84 37 100 37 118C37 142 35 158 33 174C41 156 43 138 42 116C41 96 38 78 31 64Z")
            fill(c, "M107 66C102 84 100 100 100 118C100 140 102 156 104 172C98 156 95 138 96 116C97 96 101 80 107 66Z",
                 whiteInk ? light(0.2) : .black.opacity(0.1))
            fill(c, "M33 179C46 170 54 164 69 164C84 164 92 170 105 179Z",
                 whiteInk ? .white.opacity(0.13) : .black.opacity(0.07))
            if big {
                seam(c, from: 27, to: 111, y: 180)
                ribs(c, x: 28...110, y: 183...197, upright: true)
            } else {
                c.fill(rect(20, 180, 98, 20), with: .color(.black.opacity(0.1)))
                var d = c
                d.translateBy(x: 69, y: 121)
                d.scaleBy(x: 2.2, y: 2.2)
                let shows = !plain && PackStyle.contrast(accentHex, style.baseHex) >= 2.4
                fill(d, "M0 -14C5 -6 10 -1 10 6C10 11.5 5.5 16 0 16C-5.5 16 -10 11.5 -10 6C-10 -1 -5 -6 0 -14Z",
                     shows ? accent : Color(hex: style.inkHex))
            }
        }

        // MARK: Drink

        func drink(_ context: GraphicsContext) {
            let c = clipped(context, PackArt.drinkOutline)
            c.fill(rect(0, 0, 138, 200), with: .color(base))
            c.fill(rect(0, 0, 138, 37), with: .color(accent))
            pillow(c, 8, 0, 122, 200)
            if big {
                ribs(c, x: 0...138, y: 5...13, upright: false)
            } else {
                c.fill(rect(0, 0, 138, 12), with: .color(.black.opacity(0.1)))
            }
            seam(c, from: 8, to: 130, y: 37)
            // The zip.
            for y in [47.0, 51.0] {
                c.fill(rect(8, y - 0.8, 122, 1.6), with: .color(.black.opacity(0.28)))
                c.fill(rect(8, y + 1.1, 122, 1), with: .color(.white.opacity(0.2)))
            }
            glare(c, "M17 56C21 78 22 102 22 114C22 128 20 152 18 172C26 152 29 128 28 114C27 98 25 72 17 56Z")
            fill(c, "M122 60C116 94 116 134 120 168C113 134 112 94 122 60Z", .white.opacity(0.2))
            fill(c, "M8 172C40 158 98 158 130 172V200H8Z", .black.opacity(0.2))
            stroke(c, "M8 172C40 158 98 158 130 172", .white.opacity(0.3), 1.2)
            if big {
                fill(c, "M12 56C24 62 30 72 33 86C25 76 18 70 12 68ZM126 58C114 64 108 74 106 88C113 78 120 73 126 71Z",
                     light(0.1))
            }
            var bottle = context
            bottle.translateBy(x: big ? 88 : 66, y: big ? 112 : 66)
            bottle.scaleBy(x: big ? 0.9 : 1.4, y: big ? 0.9 : 1.4)
            shaker(bottle)
        }

        private func shaker(_ c: GraphicsContext) {
            c.fill(rect(13, 0, 14, 10, radius: 3.5), with: .color(Color(hex: 0xf4f6f9)))
            fill(c, "M8 9H32L37 21H3Z", Color(hex: 0x2a2d36))
            fill(c, "M8 9H14L11 21H3Z", .white.opacity(0.22))
            let body = "M4 22Q0 25 0 31V44Q0 48 3 50Q0 52 0 56V84Q0 92 8 92H32Q40 92 40 84V56Q40 52 37 50Q40 48 40 44V31"
                + "Q40 25 36 22Z"
            let inside = clipped(c, body)
            inside.fill(rect(0, 20, 40, 74), with: .color(Color(hex: 0xe9edf3)))
            inside.fill(rect(0, 33, 40, 60), with: .color(accent))
            pillow(inside, 0, 20, 40, 74)
            stroke(inside, "M6 27V84", .white.opacity(0.75), 3.4)
            inside.fill(rect(0, 49, 40, 2.4), with: .color(.black.opacity(0.2)))
            stroke(c, body, .black.opacity(0.3), 1)
        }

        // MARK: Bar

        func bar(_ context: GraphicsContext) {
            let chocolate = clipped(context, PackArt.chocolateOutline)
            chocolate.fill(rect(30, 0, 84, 92), with: .color(Color(hex: 0x9a5b2c)))
            fill(chocolate, "M37 90V16Q37 5 48 5H54Q46 9 46 20V90Z", .white.opacity(0.22))
            chocolate.fill(rect(90, 0, 14, 92), with: .color(.black.opacity(0.2)))
            let chips: [(x: Double, y: Double, r: Double, light: Bool)] = [
                (54, 16, 5, true), (66, 27, 6, false), (50, 34, 4.5, false), (82, 32, 5.5, true),
                (60, 44, 5, true), (78, 48, 5, false), (94, 42, 4, true),
            ]
            for chip in chips {
                let oval = CGRect(x: chip.x - chip.r, y: chip.y - chip.r * 0.75, width: chip.r * 2, height: chip.r * 1.5)
                chocolate.fill(Path(ellipseIn: oval.offsetBy(dx: 0, dy: 1)), with: .color(.black.opacity(0.25)))
                chocolate.fill(Path(ellipseIn: oval), with: .color(Color(hex: chip.light ? 0xedc98a : 0x5a2d10)))
            }
            stroke(chocolate, "M64 5Q67 13 75 12Q78 21 88 19Q91 26 101 26", Color(hex: 0xe8b67c), 2.4)
            chocolate.fill(rect(30, 50, 84, 14), with: .color(.black.opacity(0.1)))

            let c = clipped(context, PackArt.wrapperOutline(big: big))
            c.fill(rect(20, 40, 98, 160), with: .color(base))
            c.fill(rect(20, 40, 98, 40), with: .color(accent))
            c.fill(rect(20, 181, 98, 20), with: .color(accent))
            pillow(c, 27, 40, 84, 142)
            glare(c, "M33 84C37 106 38 118 38 130C38 144 36 156 34 176C42 156 45 144 44 130C43 114 41 100 33 84Z")
            fill(c, "M106 88C100 110 100 150 104 172C97 150 96 110 106 88Z", .white.opacity(0.2))
            if big {
                ribs(c, x: 30...108, y: 182...200, upright: true)
            } else {
                c.fill(rect(20, 181, 98, 20), with: .color(.black.opacity(0.1)))
            }
            seam(c, from: 26, to: 112, y: 181)
            stroke(context, PackArt.tornEdge, .white.opacity(0.85), 2.2)
        }

        // MARK: Jelly

        func jelly(_ context: GraphicsContext) {
            let c = clipped(context, PackArt.jellyOutline(big: big))
            c.fill(rect(20, 0, 98, 200), with: .color(base))
            c.fill(rect(20, 0, 98, 34), with: .color(accent))
            c.fill(rect(20, 181, 98, 20), with: .color(accent))
            pillow(c, 31, 19, 76, 163)
            glare(c, "M37 38C41 60 42 95 42 107C42 121 40 156 38 176C46 156 49 121 48 107C47 91 45 54 37 38Z")
            fill(c, "M102 42C96 87 96 127 100 172C93 127 92 87 102 42Z", .white.opacity(0.2))
            if big {
                ribs(c, x: 34...104, y: 0...19, upright: true)
                ribs(c, x: 34...104, y: 182...200, upright: true)
            } else {
                c.fill(rect(20, 0, 98, 19), with: .color(.black.opacity(0.1)))
                c.fill(rect(20, 181, 98, 20), with: .color(.black.opacity(0.1)))
            }
            seam(c, from: 30, to: 108, y: 19)
            seam(c, from: 30, to: 108, y: 181)
            let pieces: [(x: Double, y: Double, angle: Double, scale: Double)] = big
                ? [(84, 132, 8, 1), (77, 164, -6, 1.1), (107, 163, 11, 1)]
                : [(74, 84, 9, 1.7), (18, 138, -7, 1.8), (80, 139, 6, 1.8)]
            for piece in pieces {
                var p = context
                p.translateBy(x: piece.x, y: piece.y)
                p.rotate(by: .degrees(piece.angle))
                p.scaleBy(x: piece.scale, y: piece.scale)
                jellyPiece(p)
            }
        }

        private func jellyPiece(_ c: GraphicsContext) {
            let cube = rect(0, 0, 30, 30, radius: 7)
            c.fill(cube, with: .color(accent))
            let stops: [Gradient.Stop] = [
                .init(color: .white.opacity(0.45), location: 0), .init(color: .white.opacity(0.05), location: 0.45),
                .init(color: .black.opacity(0.32), location: 1),
            ]
            c.fill(cube, with: .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: 30, y: 30)))
            // A dark and a light edge: a white piece and a black one both stand off whatever is behind them.
            c.stroke(cube, with: .color(.black.opacity(0.4)), lineWidth: 1.4)
            c.stroke(rect(1.2, 1.2, 27.6, 27.6, radius: 6), with: .color(.white.opacity(0.35)), lineWidth: 0.8)
            stroke(c, "M6 9Q6 6 9 6H20", .white.opacity(0.85), 3)
            for (x, y) in [(12.0, 14.0), (20, 12), (24, 19), (9, 21), (16, 22), (22, 25)] {
                c.fill(Path(ellipseIn: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2)), with: .color(.white.opacity(0.7)))
            }
        }

        // MARK: Supplement

        func supplement(_ context: GraphicsContext) {
            let c = clipped(context, PackArt.blisterOutline)
            c.fill(rect(20, 8, 98, 188), with: .color(base))
            pillow(c, 20, 8, 98, 188)
            glare(c, "M27 20C31 50 32 80 32 100C32 130 30 160 28 182C36 160 39 130 38 100C37 70 35 40 27 20Z")
            // The big pack keeps its upper part for the print, the small mark is all capsules.
            let places: [(x: Double, y: Double)] = big
                ? [(40, 160), (69, 160), (98, 160)]
                : [(48, 48), (90, 48), (48, 102), (90, 102), (48, 156), (90, 156)]
            for place in places {
                var p = context
                p.translateBy(x: place.x, y: place.y)
                p.rotate(by: .degrees(20))
                let scale = big ? 1.0 : 1.45
                p.scaleBy(x: scale, y: scale)
                capsule(p)
            }
        }

        /// One capsule in its blister dome: flavour colour above, white below.
        private func capsule(_ c: GraphicsContext) {
            c.fill(rect(-13, -24, 26, 48, radius: 13), with: .color(.black.opacity(0.22)))
            let shell = rect(-9, -20, 18, 40, radius: 9)
            var half = c
            half.clip(to: shell)
            half.fill(rect(-9, -20, 18, 20), with: .color(accent))
            half.fill(rect(-9, 0, 18, 20), with: .color(Color(hex: 0xf4f6f9)))
            c.stroke(shell, with: .color(.black.opacity(0.45)), lineWidth: 1.4)
            stroke(c, "M-4 -13V11", .white.opacity(0.7), 3)
        }

        // MARK: Recovery

        func recovery(_ context: GraphicsContext) {
            let c = clipped(context, PackArt.pouchOutline)
            c.fill(rect(0, 0, 138, 200), with: .color(base))
            c.fill(rect(0, 0, 138, 34), with: .color(accent))
            pillow(c, 4, 0, 130, 200)
            if big {
                ribs(c, x: 0...138, y: 5...18, upright: false)
            } else {
                c.fill(rect(0, 0, 138, 22), with: .color(.black.opacity(0.12)))
            }
            seam(c, from: 8, to: 130, y: 34)
            fill(c, "M4 180C40 164 98 164 134 180V200H4Z", .black.opacity(0.13))
            glare(c, "M20 46C16 80 16 130 20 160C25 130 25 80 20 46Z")
        }

        // MARK: Homemade

        func homemade(_ context: GraphicsContext) {
            // The pack colour is the cap, the flavour colour what is in the bottle.
            let cap = clipped(context, PackArt.capOutline)
            cap.fill(rect(26, 4, 86, 36), with: .color(base))
            if big { ribs(cap, x: 27...111, y: 12...38, upright: true) }
            pillow(cap, 26, 4, 86, 36)
            cap.fill(rect(26, 4, 86, 3), with: .color(.white.opacity(0.3)))

            let c = clipped(context, PackArt.bottleOutline)
            c.fill(rect(0, 40, 138, 160), with: .color(Color(hex: 0xdfe6ee)))
            fill(c, "M12 74Q40 68 69 73Q98 78 126 71V200H12Z", accent)
            pillow(c, 12, 40, 114, 160)
            c.fill(rect(12, 185, 114, 14), with: .color(.black.opacity(0.1)))
            stroke(c, "M20 74V178", .white.opacity(0.7), 4.5)
            let cream = Color(hex: 0xfffdf6)
            if big {
                context.fill(rect(28, 87, 84, 93, radius: 3), with: .color(.black.opacity(0.2)))
                context.fill(rect(27, 85, 84, 93, radius: 3), with: .color(cream))
            } else {
                context.fill(rect(30, 92, 80, 70, radius: 6), with: .color(cream))
                stroke(context, "M44 114H96M44 138H78", Color(hex: PackArt.labelInk), 9)
            }
        }
    }
}

extension Path {
    /// The few path commands the pack drawings use, all with absolute coordinates: M, L, H, V, Q, C and Z.
    init(packData data: String) {
        self.init()
        var command: Character = "M"
        var numbers: [Double] = []
        var token = ""

        func flushNumber() {
            if let value = Double(token) { numbers.append(value) }
            token = ""
            switch command {
            case "M" where numbers.count == 2: move(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "L" where numbers.count == 2: addLine(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "H" where numbers.count == 1: addLine(to: CGPoint(x: numbers[0], y: currentPoint?.y ?? 0))
            case "V" where numbers.count == 1: addLine(to: CGPoint(x: currentPoint?.x ?? 0, y: numbers[0]))
            case "Q" where numbers.count == 4:
                addQuadCurve(to: CGPoint(x: numbers[2], y: numbers[3]), control: CGPoint(x: numbers[0], y: numbers[1]))
            case "C" where numbers.count == 6:
                addCurve(to: CGPoint(x: numbers[4], y: numbers[5]), control1: CGPoint(x: numbers[0], y: numbers[1]),
                         control2: CGPoint(x: numbers[2], y: numbers[3]))
            default: return
            }
            numbers = []
        }

        for character in data {
            switch character {
            case "0"..."9", ".": token.append(character)
            case "-": flushNumber(); token = "-"
            case " ", ",": flushNumber()
            default:
                flushNumber()
                command = character
                if character == "Z" { closeSubpath() }
            }
        }
        flushNumber()
    }
}
