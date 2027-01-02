import CarbStockCore
import SwiftUI

/// One product as a tile, three side by side. Tapping the pack opens the product, tapping the amount changes it.
struct ProductTile: View {
    @Environment(\.packShelf) private var shelf
    let summary: ProductSummary
    let today: CalendarDay
    let grouping: InventoryGrouping
    let zoom: Namespace.ID
    let onOpen: () -> Void
    let onQuantity: () -> Void

    /// The flavour names the tile; without one the product does.
    private var title: String { Flavor.normalised(summary.flavor) ?? summary.name }
    /// The group header already names the product, so the tile does not repeat it.
    private var caption: String? {
        Flavor.normalised(summary.flavor) != nil && grouping != .product ? summary.name : nil
    }

    var body: some View {
        VStack(spacing: 4) {
            Button(action: onOpen) {
                VStack(spacing: 4) {
                    FoilMark(look: shelf.look(summary.id), empty: summary.stock <= 0, width: 62)
                        .matchedTransitionSource(id: summary.id, in: zoom)
                    Text(title).font(.foil(.subheadline))
                    if let caption { Text(caption).font(.foil(.caption)).foregroundStyle(Color.muted) }
                    if let rating = summary.rating {
                        RatingText.badge(rating).font(.foil(.caption))
                            .accessibilityIdentifier("tileRating.\(summary.name)")
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
            }
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("product.\(summary.name)")
            Spacer(minLength: 2)
            Button(action: onQuantity) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    if summary.isConflict {
                        Image(systemName: "exclamationmark.triangle.fill").font(.footnote)
                    }
                    Text(summary.stock.formatted()).font(.foilDisplay(21, relativeTo: .title3)).monospacedDigit()
                    Text(summary.baseUnit == .gram ? "g" : "Stk").font(.foil(.caption)).foregroundStyle(Color.muted)
                }
                .foregroundStyle(summary.isConflict ? Color.danger : Color.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
            }
            .disabled(summary.isArchived)
            .accessibilityLabel("Menge ändern, \(title), \(Fmt.quantity(summary.stock, unit: summary.baseUnit))")
            .accessibilityIdentifier("amount.\(summary.name)")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6).padding(.top, 10).padding(.bottom, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.panel, in: RoundedRectangle(cornerRadius: 18))
    }

    private var spoken: String {
        var parts = [title, caption, summary.category.title, summary.rating.map(RatingText.stars)]
        if summary.isConflict { parts.append("Bestand im Konflikt") }
        if summary.hasStock { parts.append(ExpiryBadge.of(summary.earliestExpiry, today: today).text) }
        return parts.compactMap { $0 }.joined(separator: ", ")
    }
}

/// Header of a group: tapping it folds the group away.
struct InventoryGroupHeader: View {
    let group: InventoryGroup
    let isCollapsed: Bool
    let toggle: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                layout {
                    Text(group.title ?? "").font(.foil(.headline)).frame(maxWidth: .infinity, alignment: .leading)
                    Text(group.subtitle).font(.foil(.caption)).foregroundStyle(Color.muted)
                }
                Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
                    .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(group.title ?? ""), \(group.subtitle)")
        .accessibilityValue(isCollapsed ? "zugeklappt" : "aufgeklappt")
        .accessibilityAddTraits([.isButton, .isHeader])
        .accessibilityAction { toggle() }
        .accessibilityIdentifier("group.\(group.title ?? "")")
    }
}
