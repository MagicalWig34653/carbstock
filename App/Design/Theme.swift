import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) })
    }

    static let ground = adaptive(light: 0xeceef3, dark: 0x15151a)
    static let panel = adaptive(light: 0xffffff, dark: 0x25252d)
    static let fill = adaptive(light: 0xdcdfe7, dark: 0x3a3a44)
    static let ink = adaptive(light: 0x15151a, dark: 0xffffff)
    static let inkInverse = adaptive(light: 0xffffff, dark: 0x15151a)
    static let muted = adaptive(light: 0x5b5b68, dark: 0xc0c0cb)
    static let danger = adaptive(light: 0xc2002f, dark: 0xff7d92)
    static let positive = adaptive(light: 0x0b7a3e, dark: 0x3fe08a)
    /// Green fill carrying white text (swipe actions, switches).
    static let positiveFill = Color(hex: 0x0a6b36)
    /// Red fill carrying white text (destructive swipe actions, which would otherwise take the ink tint).
    static let dangerFill = Color(hex: 0xc2002f)
}

enum Kanit {
    static let medium = "Kanit-Medium"
    static let display = "Kanit-ExtraBoldItalic"
}

extension Font {
    /// The two cuts of the design language, scaled with Dynamic Type: heavy italic for names, numbers and titles,
    /// medium for everything that is read.
    static func foil(_ style: TextStyle) -> Font {
        let (name, size): (String, CGFloat) = switch style {
        case .largeTitle: (Kanit.display, 40)
        case .title: (Kanit.display, 32)
        case .title2: (Kanit.display, 27)
        case .title3: (Kanit.display, 22)
        case .headline: (Kanit.display, 19)
        case .subheadline: (Kanit.medium, 15)
        case .footnote: (Kanit.medium, 14)
        case .caption: (Kanit.medium, 13)
        default: (Kanit.medium, 17)
        }
        return .custom(name, size: size, relativeTo: style)
    }

    static func foilDisplay(_ size: CGFloat, relativeTo style: TextStyle = .body) -> Font {
        .custom(Kanit.display, size: size, relativeTo: style)
    }
}

/// UIKit chrome that SwiftUI cannot style: navigation titles, segmented controls, switches, tab labels.
@MainActor
enum FoilAppearance {
    static func apply() {
        func font(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle, max: CGFloat) -> UIFont {
            let base = UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: .bold)
            return UIFontMetrics(forTextStyle: style).scaledFont(for: base, maximumPointSize: max)
        }
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: font(Kanit.display, 36, .largeTitle, max: 44)]
        bar.titleTextAttributes = [.font: font(Kanit.display, 17, .headline, max: 21)]

        let segmented = UISegmentedControl.appearance()
        segmented.backgroundColor = UIColor(Color.fill)
        segmented.selectedSegmentTintColor = UIColor(Color.ink)
        let medium = font(Kanit.medium, 15, .subheadline, max: 20)
        segmented.setTitleTextAttributes([.font: medium, .foregroundColor: UIColor(Color.ink)], for: .normal)
        segmented.setTitleTextAttributes([.font: medium, .foregroundColor: UIColor(Color.inkInverse)], for: .selected)

        UITabBarItem.appearance().setTitleTextAttributes([.font: UIFont(name: Kanit.medium, size: 11) ?? .systemFont(ofSize: 11)],
                                                         for: .normal)
    }
}

extension EnvironmentValues {
    /// Shape and colours per product, set once at the root.
    @Entry var packShelf: [UUID: PackLook] = [:]
}

extension Dictionary where Key == UUID, Value == PackLook {
    func look(_ id: UUID?) -> PackLook { id.flatMap { self[$0] } ?? PackLook() }
}

// MARK: Lists and forms

extension View {
    /// Steppers and date capsules paint their surface with the second foreground style and their glyphs with the
    /// first. With muted as second style the glyphs nearly vanished.
    func foilControl() -> some View { foregroundStyle(Color.ink, Color.fill) }

    /// For a `Stepper` row at its lower bound. The system dims the locked minus key until its glyph cannot be seen
    /// on the fill, and no style reaches that state. Draws it muted on top; the locked key stays the system's.
    func lockedMinus(_ locked: Bool) -> some View {
        overlay(alignment: .trailing) {
            if locked {
                Image(systemName: "minus").font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Color.muted.opacity(0.55))
                    .frame(width: 40).padding(.trailing, 48)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}

extension View {
    /// Ground, typeface and colours of a whole screen or sheet.
    func foilScreen() -> some View {
        scrollContentBackground(.hidden)
            // Kanit runs tall: compact sections keep forms about as long as with the system face.
            .listSectionSpacing(.compact)
            .background(Color.ground.ignoresSafeArea())
            .font(.foil(.body))
            .foregroundStyle(Color.ink, Color.muted)
    }
}

/// Section title: heavy italic, in ink.
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.foil(.headline)).foregroundStyle(Color.ink).textCase(nil)
    }
}

/// A list section as a panel card. All rows of the app's lists go through this.
struct FoilSection<Content: View, Header: View, Footer: View>: View {
    private let content: Content
    private let header: Header
    private let footer: Footer

    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
        self.content = content()
        self.header = header()
        self.footer = footer()
    }

    var body: some View {
        Section {
            content.listRowBackground(Color.panel).listRowSeparatorTint(Color.ink.opacity(0.14))
        } header: {
            header
        } footer: {
            footer.font(.foil(.footnote)).foregroundStyle(Color.muted)
        }
    }
}

extension FoilSection where Header == EmptyView, Footer == EmptyView {
    init(@ViewBuilder content: () -> Content) { self.init(content: content, header: { EmptyView() }, footer: { EmptyView() }) }
}

extension FoilSection where Footer == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.init(content: content, header: header, footer: { EmptyView() })
    }
}

extension FoilSection where Header == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(content: content, header: { EmptyView() }, footer: footer)
    }
}

extension FoilSection where Header == SectionTitle, Footer == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { SectionTitle(title) }, footer: { EmptyView() })
    }
}
