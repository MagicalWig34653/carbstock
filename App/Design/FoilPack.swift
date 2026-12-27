import CarbStockCore
import SwiftUI

/// A rectangle with a serrated top and bottom edge: the outline of a sealed pack.
struct Serrated: Shape {
    var teeth = 9
    var depth: CGFloat = 3

    func path(in r: CGRect) -> Path {
        var p = Path()
        let step = r.width / CGFloat(teeth * 2)
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        for i in 1...(teeth * 2) {
            p.addLine(to: CGPoint(x: r.minX + step * CGFloat(i), y: r.minY + (i.isMultiple(of: 2) ? 0 : depth)))
        }
        for i in (0...(teeth * 2)).reversed() {
            p.addLine(to: CGPoint(x: r.minX + step * CGFloat(i), y: r.maxY - (i.isMultiple(of: 2) ? 0 : depth)))
        }
        p.closeSubpath()
        return p
    }
}

/// A strip of foil in the colour of a pack: base colour, sheen near the left edge, fold towards the right.
struct FoilSurface: View {
    var look: PackLook
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let style = look.style
        let sheen = Color.white.opacity(style.sheen)
        let shade = Color.black.opacity(style.shade)
        Color(hex: look.pack).overlay {
            LinearGradient(stops: [
                .init(color: .clear, location: 0.06), .init(color: sheen, location: 0.15), .init(color: .clear, location: 0.26),
                .init(color: .clear, location: 0.58), .init(color: shade, location: 0.73), .init(color: sheen.opacity(0.6), location: 0.85),
                .init(color: shade.opacity(0.6), location: 0.96),
            ], startPoint: .leading, endPoint: .trailing)
        }
        .overlay {
            if style.needsOutline(onDark: colorScheme == .dark) { Rectangle().strokeBorder(Color.muted, lineWidth: 1) }
        }
    }
}

/// Small pack as a row mark, in the shape of its category.
struct FoilMark: View {
    var look: PackLook
    /// The silhouette a sold-out product leaves behind.
    var empty = false
    /// 1 = full colour, lower as the best-before date nears.
    var fade = 1.0
    var width: CGFloat = 36

    var body: some View {
        PackArt(look: empty ? nil : look, category: look.category, emptyFill: .fill)
            .saturation(fade)
            .frame(width: width, height: width * PackArt.size.height / PackArt.size.width)
            .shadow(color: .black.opacity(0.3), radius: 3, y: 3)
            .accessibilityHidden(true)
    }
}

/// Large pack with its print: name on top, carbs at the bottom. Decoration; the same facts stand next to it as text.
struct FoilPack: View {
    var look: PackLook
    var empty = false
    let name: String
    let number: String
    let caption: String

    var body: some View {
        let area = look.printArea
        PackArt(look: empty ? nil : look, category: look.category, big: true, emptyFill: .fill)
            .frame(width: PackArt.size.width, height: PackArt.size.height)
            // Before the print, so the letters cast no shadow of their own.
            .shadow(color: .black.opacity(0.35), radius: 8, y: 8)
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(.custom(Kanit.display, fixedSize: 16)).lineLimit(3).minimumScaleFactor(0.6)
                    Spacer(minLength: 2)
                    Text(number).font(.custom(Kanit.display, fixedSize: 34)).lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(empty ? Color.muted : Color(hex: look.numberInk))
                        .frame(maxWidth: look.footWidth, alignment: .leading)
                    Text(caption).font(.custom(Kanit.medium, fixedSize: 11)).lineLimit(2)
                        .frame(maxWidth: look.footWidth, alignment: .leading)
                }
                .foregroundStyle(empty ? Color.muted : Color(hex: look.printInk))
                .frame(width: area.width, height: area.height, alignment: .leading)
                .offset(x: area.minX, y: area.minY)
            }
            .accessibilityHidden(true)
    }
}

/// Empty state: title and symbol of the reason, with the empty foil shape instead of a system illustration.
struct FoilEmptyLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        VStack(spacing: 14) {
            FoilMark(look: PackLook(), empty: true, width: 54)
            Text(title).font(.foil(.title2)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Stock as stripes of foil, one per portion (capped).
struct FoilStripes: View {
    let looks: [PackLook]

    var body: some View {
        // Wraps like text: as many stripes per line as fit.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 7, maximum: 9), spacing: 3, alignment: .leading)], alignment: .leading, spacing: 3) {
            ForEach(Array(looks.enumerated()), id: \.offset) { _, look in
                FoilSurface(look: look).frame(height: 22)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Jersey pockets: the packs of a pack list, spread over three pockets with the carbs each one holds.
struct JerseyPockets: View {
    struct Unit: Identifiable, Equatable {
        let id: String
        let look: PackLook
        let carbsG: Double
    }

    let units: [Unit]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pockets = (0..<3).map { i in units.enumerated().filter { $0.offset % 3 == i }.map(\.element) }
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(0..<3, id: \.self) { i in
                ZStack(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: -6) {
                        ForEach(pockets[i].prefix(3)) { unit in
                            FoilMark(look: unit.look, width: 34)
                                .offset(y: -62)
                                .transition(reduceMotion ? .identity : .move(edge: .top).combined(with: .opacity))
                        }
                    }
                    Text("\(Fmt.grams(pockets[i].reduce(0) { $0 + $1.carbsG }))")
                        .font(.custom(Kanit.display, fixedSize: 24)).foregroundStyle(.white)
                        .contentTransition(.numericText())
                        .frame(maxWidth: .infinity).frame(height: 84)
                        .background(Color(hex: 0x383a45))
                        .overlay(alignment: .top) { Color(hex: 0x15151a).frame(height: 7) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 170)
        .background(Color(hex: 0x474955))
        .clipShape(.rect(cornerRadius: 18))
        .animation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.3), value: units)
        .accessibilityHidden(true)
    }
}
