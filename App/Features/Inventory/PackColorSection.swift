import CarbStockCore
import SwiftUI
import UIKit

/// "Farbe" in the product form: the pack as it will look, and one row each for the colour of the pack and of the
/// flavour.
struct PackColorSection: View {
    @Binding var packColor: PackColorChoice
    @Binding var flavorColor: PackColorChoice
    let category: ProductCategory
    let flavor: String?
    /// What the product stores today, `nil` for a new one.
    let current: (pack: String?, flavor: String?)
    /// Place of the product on the shelf; decides the automatic colour.
    let index: Int

    private var look: PackLook {
        PackShelf.look(category: category, packColor: packColor.storage(flavor: flavor, current: current.pack),
                       flavorColor: flavorColor.storage(flavor: flavor, current: current.flavor), index: index)
    }

    var body: some View {
        FoilSection {
            FoilMark(look: look, width: 72)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            row("Packungsfarbe", $packColor, isFlavor: false)
            row("Geschmacksfarbe", $flavorColor, isFlavor: true)
        } header: {
            SectionTitle("Farbe")
        } footer: {
            Text("Ein neues Produkt bekommt die Farbe passend zum Geschmack. Bei „Automatisch“ wählt CarbStock die Packungsfarbe, und die Geschmacksfarbe ist dieselbe.")
        }
    }

    private func row(_ title: String, _ choice: Binding<PackColorChoice>, isFlavor: Bool) -> some View {
        NavigationLink {
            PackColorPicker(title: title, choice: choice, isFlavor: isFlavor, flavor: flavor,
                            preview: { look })
        } label: {
            let value = Self.name(of: choice.wrappedValue, flavor: flavor)
            let hex = isFlavor ? look.flavor : look.pack
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    // A soft hyphen: with large text the word is wider than the row.
                    Text(isFlavor ? "Geschmacks\u{AD}farbe" : "Packungs\u{AD}farbe")
                    Text(value).font(.foil(.footnote)).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 4)
                Swatch(hex: hex, size: 28)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(Self.spokenValue(of: choice.wrappedValue, flavor: flavor, shownHex: hex))
        }
    }

    /// What VoiceOver reads: the swatch is hidden from it, so where the choice names no colour, the one shown is added.
    static func spokenValue(of choice: PackColorChoice, flavor: String?, shownHex: UInt32) -> String {
        let value = name(of: choice, flavor: flavor)
        switch choice {
        case .picked: return value
        case .suggested where PackHue.suggested(forFlavor: flavor) != nil: return value
        default: return "\(value), \(PackHue.named(hex: shownHex)?.title ?? "Eigene Farbe")"
        }
    }

    /// What VoiceOver adds to "Automatisch": the colour it stands for.
    static func automaticValue(isAutomatic: Bool, shownHex: UInt32) -> String {
        isAutomatic ? PackHue.named(hex: shownHex)?.title ?? "Eigene Farbe" : ""
    }

    static func name(of choice: PackColorChoice, flavor: String?) -> String {
        switch choice {
        case .suggested: PackHue.suggested(forFlavor: flavor).map { "\($0.title), passend zum Geschmack" } ?? "Automatisch"
        case .automatic: "Automatisch"
        case .picked(.hue(let hue)): hue.title
        case .picked(.custom): "Eigene Farbe"
        case .kept: "Aus einer neueren Version"
        }
    }
}

private struct Swatch: View {
    let hex: UInt32
    var size: CGFloat = 40

    var body: some View {
        Circle().fill(Color(hex: hex))
            .overlay { Circle().strokeBorder(Color.muted.opacity(0.6), lineWidth: 1) }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// "Automatisch", the 24 named colours and the system's picker for an own one. The pack on top follows at once.
private struct PackColorPicker: View {
    let title: String
    @Binding var choice: PackColorChoice
    let isFlavor: Bool
    let flavor: String?
    /// Read on every render, so the preview follows the choice.
    let preview: () -> PackLook
    /// Fewer, wider cells with larger text, so the names don't break inside a word.
    @ScaledMetric(relativeTo: .caption) private var cellWidth: CGFloat = 76

    /// The hue that is in effect, whether picked or suggested.
    private var selected: PackHue? {
        switch choice {
        case .picked(.hue(let hue)): hue
        case .suggested: PackHue.suggested(forFlavor: flavor)
        default: nil
        }
    }

    private var isAutomatic: Bool {
        choice == .automatic || (choice == .suggested && selected == nil)
    }

    private var isCustom: Bool {
        if case .picked(.custom) = choice { return true }
        return false
    }

    var body: some View {
        Form {
            FoilSection {
                FoilMark(look: preview(), width: 96)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                Button { choice = .automatic } label: {
                    HStack {
                        Text("Automatisch").foregroundStyle(Color.ink)
                        Spacer()
                        if isAutomatic { Image(systemName: "checkmark").foregroundStyle(Color.ink) }
                    }
                }
                .accessibilityValue(PackColorSection.automaticValue(
                    isAutomatic: isAutomatic, shownHex: isFlavor ? preview().flavor : preview().pack))
                .accessibilityAddTraits(isAutomatic ? .isSelected : [])
            }
            FoilSection {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: cellWidth), spacing: 6, alignment: .top)], spacing: 12) {
                    ForEach(PackHue.allCases, id: \.self) { hue in
                        cell(hue)
                    }
                }
                .padding(.vertical, 6)
                ColorPicker(selection: custom, supportsOpacity: false) {
                    HStack {
                        Text("Eigene Farbe")
                        // The colour well always shows a colour, so the choice needs its own sign.
                        if isCustom { Image(systemName: "checkmark").accessibilityLabel("ausgewählt") }
                    }
                }
            }
        }
        .foilScreen()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func cell(_ hue: PackHue) -> some View {
        let on = selected == hue
        return Button { choice = .picked(.hue(hue)) } label: {
            VStack(spacing: 4) {
                Swatch(hex: hue.hex)
                    .overlay {
                        if on {
                            Image(systemName: "checkmark").font(.headline)
                                .foregroundStyle(Color(hex: PackStyle(hex: hue.hex).inkHex))
                        }
                    }
                    .padding(3)
                    .overlay { if on { Circle().strokeBorder(Color.ink, lineWidth: 2) } }
                // A soft hyphen for the one name that is wider than its cell.
                Text(hue == .currant ? "Johannis\u{AD}beere" : hue.title).font(.foil(.caption)).foregroundStyle(Color.ink)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        // Plain, so that every cell of the list row is its own button.
        .buttonStyle(.plain)
        .accessibilityLabel(hue.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var custom: Binding<Color> {
        let shown = isFlavor ? preview().flavor : preview().pack
        return Binding(
            get: { Color(hex: shown) },
            set: { color in
                let hex = Self.hex(color)
                if hex != shown { choice = .picked(.custom(hex)) }
            })
    }

    private static func hex(_ color: Color) -> UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        // Wide-gamut colours come back outside 0…1.
        return [r, g, b].reduce(0) { $0 << 8 | UInt32((min(max($1, 0), 1) * 255).rounded()) }
    }
}
