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

/// The foil itself: base colour, sheen near the left edge, fold towards the right. `color == nil` is the empty shape
/// a sold-out product leaves behind.
struct FoilSurface: View {
    var color: FoilColor?

    var body: some View {
        if let color {
            let sheen = Color.white.opacity(color.sheen)
            let shade = Color.black.opacity(FoilColor.shade)
            Color(hex: color.baseHex).overlay {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0.06), .init(color: sheen, location: 0.15), .init(color: .clear, location: 0.26),
                    .init(color: .clear, location: 0.58), .init(color: shade, location: 0.73), .init(color: sheen.opacity(0.6), location: 0.85),
                    .init(color: shade.opacity(0.6), location: 0.96),
                ], startPoint: .leading, endPoint: .trailing)
            }
        } else {
            Color.fill
        }
    }
}

/// Small pack as a row mark.
struct FoilMark: View {
    var color: FoilColor?
    /// 1 = full colour, lower as the best-before date nears.
    var fade = 1.0
    var width: CGFloat = 36

    var body: some View {
        FoilSurface(color: color)
            .saturation(fade)
            .clipShape(Serrated())
            .frame(width: width, height: width * 1.45)
            .shadow(color: .black.opacity(0.3), radius: 3, y: 3)
            .accessibilityHidden(true)
    }
}

/// Large pack with its print: name on top, carbs at the bottom. Decoration; the same facts stand next to it as text.
struct FoilPack: View {
    var color: FoilColor?
    let name: String
    let number: String
    let caption: String

    var body: some View {
        let ink = color.map { Color(hex: $0.inkHex) } ?? Color.muted
        ZStack {
            FoilSurface(color: color)
            VStack(spacing: 0) { crimp; Spacer(); crimp }
            VStack(alignment: .leading) {
                Text(name).font(.custom(Kanit.display, fixedSize: 22)).lineLimit(3).minimumScaleFactor(0.6)
                Spacer(minLength: 4)
                Text(number).font(.custom(Kanit.display, fixedSize: 44)).lineLimit(1).minimumScaleFactor(0.5)
                Text(caption).font(.custom(Kanit.medium, fixedSize: 14))
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 12).padding(.top, 28).padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 138, height: 214)
        .clipShape(Serrated(teeth: 15, depth: 5))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 8)
        .accessibilityHidden(true)
    }

    private var crimp: some View {
        Canvas { context, size in
            var x: CGFloat = 0
            while x < size.width {
                context.fill(Path(CGRect(x: x, y: 0, width: 1.5, height: size.height)), with: .color(.black.opacity(0.22)))
                context.fill(Path(CGRect(x: x + 1.5, y: 0, width: 1.5, height: size.height)), with: .color(.white.opacity(0.3)))
                x += 5
            }
        }
        .frame(height: 14)
    }
}

/// Empty state: title and symbol of the reason, with the empty foil shape instead of a system illustration.
struct FoilEmptyLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        VStack(spacing: 14) {
            FoilMark(color: nil, width: 54)
            Text(title).font(.foil(.title2)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Stock as stripes of foil, one per portion (capped).
struct FoilStripes: View {
    let colors: [FoilColor]

    var body: some View {
        // Wraps like text: as many stripes per line as fit.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 7, maximum: 9), spacing: 3, alignment: .leading)], alignment: .leading, spacing: 3) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                FoilSurface(color: color).frame(height: 22)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Jersey pockets: the packs of a pack list, spread over three pockets with the carbs each one holds.
struct JerseyPockets: View {
    struct Unit: Identifiable, Equatable {
        let id: String
        let color: FoilColor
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
                            FoilMark(color: unit.color, width: 34)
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
