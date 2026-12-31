import CarbStockCore
import SwiftData
import SwiftUI

/// "Menge": take out or add a chosen number of portions or grams (piece goods: pieces). Stays open after booking.
struct QuantitySheet: View {
    let product: Product
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.packShelf) private var shelf
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var movements: [StockMovement]
    @State private var adding = false
    @State private var errorText: String?

    var body: some View {
        let service = InventoryService(context: context)
        let ledger = Ledger(movements.compactMap(\.info))
        let summary = service.summary(of: product, ledger: ledger)
        let usable = service.usableStock(of: product, ledger: ledger)
        let hasBatch = !service.activeBatches(of: product).isEmpty
        let powder = summary.baseUnit == .gram
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header(summary)
                    Picker("Richtung", selection: $adding) {
                        Text("Abziehen").tag(false)
                        Text("Dazu").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if powder {
                        grid(columns: typeSize.isAccessibilitySize ? 2 : 5) {
                            ForEach([0.25, 0.5, 0.75, 1, 2], id: \.self) { portions in
                                let grams = QuickBooking.amount(portions: portions, portion: summary.portionAmount)
                                let quarters = Int(portions * 4)
                                key(title: Fmt.portionNumber(quarters: quarters), detail: "\(grams) g",
                                    spoken: "\(Fmt.portions(quarters: quarters)), \(grams) Gramm",
                                    amount: grams, usable: usable, hasBatch: hasBatch, summary: summary)
                            }
                        }
                        Text("1 Portion = \(Int(summary.portionAmount.rounded())) g")
                            .font(.foil(.footnote)).foregroundStyle(Color.muted)
                        grid(columns: typeSize.isAccessibilitySize ? 2 : 3) {
                            ForEach([1, 5, 10], id: \.self) { grams in
                                key(title: "\(grams) g", detail: nil, spoken: "\(grams) Gramm",
                                    amount: grams, usable: usable, hasBatch: hasBatch, summary: summary)
                            }
                        }
                    } else {
                        grid(columns: typeSize.isAccessibilitySize ? 2 : 5) {
                            ForEach([1, 2, 3, 5, 10], id: \.self) { count in
                                key(title: "\(count)", detail: "Stk", spoken: "\(count) Stück",
                                    amount: count, usable: usable, hasBatch: hasBatch, summary: summary)
                            }
                        }
                    }
                    if let note = note(summary, usable: usable, hasBatch: hasBatch) {
                        Text(note).font(.foil(.footnote)).foregroundStyle(Color.muted)
                    }
                    if let errorText { Text(errorText).font(.foil(.footnote)).foregroundStyle(Color.danger) }
                }
                .padding(16)
            }
            .foilScreen()
            .navigationTitle("Menge")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
            }
        }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
    }

    private func header(_ summary: ProductSummary) -> some View {
        HStack(spacing: 12) {
            FoilMark(look: shelf.look(summary.id), empty: summary.stock <= 0, width: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(Flavor.normalised(summary.flavor) ?? summary.name).font(.foil(.headline))
                if Flavor.normalised(summary.flavor) != nil {
                    Text(summary.name).font(.foil(.footnote)).foregroundStyle(Color.muted)
                }
                Text(stockLine(summary)).font(.foil(.subheadline)).foregroundStyle(Color.muted)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("quantityStock")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func stockLine(_ summary: ProductSummary) -> String {
        let stock = Fmt.quantity(summary.stock, unit: summary.baseUnit)
        guard summary.baseUnit == .gram else { return stock }
        return "\(stock) · \(Fmt.portions(quarters: QuickBooking.quarters(stock: summary.stock, portion: summary.portionAmount)))"
    }

    /// Why keys are locked, when the stock shown above does not explain it.
    private func note(_ summary: ProductSummary, usable: Int, hasBatch: Bool) -> String? {
        if adding { return hasBatch ? nil : "Ohne Charge lässt sich nichts dazugeben. Lege sie beim Produkt an." }
        guard summary.stock > usable else { return nil }
        return "\(Fmt.quantity(summary.stock - usable, unit: summary.baseUnit)) sind abgelaufen und werden hier nicht abgezogen."
    }

    private func grid<Keys: View>(columns: Int, @ViewBuilder keys: () -> Keys) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 6, content: keys)
    }

    private func key(title: String, detail: String?, spoken: String, amount: Int, usable: Int, hasBatch: Bool,
                     summary: ProductSummary) -> some View {
        Button {
            do {
                try InventoryService(context: context).move(adding ? amount : -amount, of: product)
                errorText = nil
                let stock = InventoryService(context: context).stock(of: product)
                AccessibilityNotification.Announcement("Bestand \(Fmt.quantity(stock, unit: summary.baseUnit))").post()
            } catch {
                errorText = "Buchung nicht möglich (kein nutzbarer Bestand?)."
            }
        } label: {
            VStack(spacing: 2) {
                Text(title).font(.foilDisplay(detail == nil ? 17 : 23, relativeTo: .title3))
                if let detail { Text(detail).font(.foil(.caption)).foregroundStyle(Color.muted) }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
        }
        .buttonStyle(AmountKeyStyle(minHeight: detail == nil ? 48 : 66))
        .disabled(adding ? !hasBatch : amount > usable)
        .accessibilityLabel("\(spoken) \(adding ? "dazugeben" : "abziehen")")
    }
}

private struct AmountKeyStyle: ButtonStyle {
    let minHeight: CGFloat
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(Color.panel, in: RoundedRectangle(cornerRadius: 16))
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
            .contentShape(.rect)
    }
}
