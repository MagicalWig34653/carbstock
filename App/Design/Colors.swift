import SwiftUI

/// Colours with text on or in them meet WCAG AA (4.5:1), measured in `ContrastTests`.
extension Color {
    /// Hint and warning text: dark tone on light ground, light tone on dark ground.
    static let warning = Color("Warning")
    /// Fill carrying white text (swipe actions), the same in both appearances.
    static let actionFill = Color("ActionFill")
}
