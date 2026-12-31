import CarbStockCore
import SwiftUI

enum RatingText {
    static func stars(_ n: Int) -> String { n == 1 ? "1 Stern" : "\(n) Sterne" }
    /// The small "★4" beside a name. VoiceOver reads the words instead, so set an accessibility label as well.
    static func badge(_ n: Int) -> Text {
        // Template: in the ink colour, not the yellow of the symbol. Word joiner: star and number never wrap apart.
        Text("\(Image(systemName: "star.fill").renderingMode(.template))\u{2060}\(n.formatted())").foregroundStyle(Color.ink)
    }
}

/// "Deine Bewertung" on the product page: five stars to tap and a short note. Private, stays in the user's iCloud.
struct RatingSection: View {
    let product: Product
    let onRate: (Int) -> Void
    let onNote: (String) -> Void

    var body: some View {
        FoilSection("Deine Bewertung") {
            HStack(spacing: 0) {
                ForEach(Array(ProductRating.range), id: \.self) { star in
                    let chosen = product.rating == star
                    let filled = star <= (product.ownRating.stars ?? 0)
                    Button { onRate(star) } label: {
                        Image(systemName: filled ? "star.fill" : "star")
                            .font(.title)
                            .foregroundStyle(filled ? Color.ink : Color.muted)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.rect)
                    }
                    // Without a button style a row of a list is one single button.
                    .buttonStyle(.borderless)
                    .accessibilityLabel(RatingText.stars(star))
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                    .accessibilityHint(chosen ? "Löscht die Bewertung" : "Bewertet das Produkt")
                    .accessibilityIdentifier("rating.\(star)")
                }
            }
            .frame(maxWidth: 320)
            .frame(maxWidth: .infinity)
            TextField("Notiz (freiwillig)", text: Binding(get: { product.ratingNote ?? "" }, set: onNote), axis: .vertical)
                .lineLimit(1...4)
                .accessibilityLabel("Notiz zur Bewertung")
                .accessibilityIdentifier("ratingNote")
        }
    }
}
