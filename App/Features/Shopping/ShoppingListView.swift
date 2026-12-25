import CarbStockCore
import SwiftData
import SwiftUI

/// Einkaufsliste (Spec 4.4): geplante Käufe. „Gekauft“ legt nach Bestätigung Charge + Kaufbuchung an.
struct ShoppingListView: View {
    @Environment(\.foilShelf) private var shelf
    @Environment(\.modelContext) private var context
    @Query(sort: \ShoppingListItem.createdAt) private var items: [ShoppingListItem]
    @Query private var products: [Product]

    @Binding var adding: Bool
    /// The question before discarding or removing is asked by `ShoppingView`, which is always on screen.
    let askRemoval: (ShoppingRemoval) -> Void
    @State private var buying: ShoppingListItem?
    @State private var fallen = 0
    @State private var lastBought: UUID?

    private var service: PurchaseService { PurchaseService(context: context) }
    private var selectable: [Product] { products.filter { !$0.isArchived }.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending } }

    var body: some View {
        let open = items.filter { $0.state == .open }
        let closed = items.filter { $0.state != .open }.sorted { $0.createdAt > $1.createdAt }
        Group {
            if items.isEmpty {
                FoilSection {
                    ContentUnavailableView {
                        FoilEmptyLabel("Die Einkaufsliste ist leer")
                    } description: {
                        Text("Setz ein Angebot nach einem Urteil „kaufen“ auf die Liste oder trag etwas von Hand ein.").font(.foil(.subheadline))
                    } actions: {
                        Button("Eintrag hinzufügen") { adding = true }.buttonStyle(.foilPrimary)
                    }
                }
            }
            if !open.isEmpty {
                FoilSection("Offen") { ForEach(open) { row($0) } }
            }
            if !closed.isEmpty {
                FoilSection("Erledigt") { ForEach(closed) { row($0) } }
            }
        }
        .onChange(of: items.filter { $0.state == .bought }.count) { old, new in
            if new > old { fallen += 1 }
        }
        .overlay { FallingPack(trigger: fallen, color: shelf.foil(lastBought)) }
        .sheet(item: $buying) { item in
            BoughtSheet(title: "Gekauft", initial: BoughtDraft(item: item), products: selectable) { draft in
                try service.markBought(item, with: draft)
                lastBought = item.productID
            }
        }
    }

    private func name(_ item: ShoppingListItem) -> String {
        if let id = item.productID, let p = products.first(where: { $0.id == id }) { return p.displayName }
        return item.freeText ?? "Eintrag"
    }

    private func unit(_ item: ShoppingListItem) -> BaseUnit {
        if let id = item.productID, let p = products.first(where: { $0.id == id }) { return p.baseUnit }
        return item.savedOffer?.offer.baseUnit ?? .piece
    }

    @ViewBuilder
    private func row(_ item: ShoppingListItem) -> some View {
        let isOpen = item.state == .open
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name(item)).font(.foil(.headline))
                Spacer()
                Text(Fmt.quantity(item.plannedQuantity, unit: unit(item))).monospacedDigit()
            }
            HStack(spacing: 8) {
                if let cents = item.estimatedTotalPriceCents { Text("ca. \(Fmt.euro(cents: cents))") }
                if let e = item.expiry { Text("MHD \(Fmt.date(e))") }
                if item.savedOffer != nil { Label("aus Urteil", systemImage: "scalemass") }
            }
            .font(.foil(.footnote)).foregroundStyle(Color.muted)
            if !isOpen {
                Label(item.state == .bought ? "Gekauft" : "Verworfen",
                      systemImage: item.state == .bought ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.foil(.footnote)).foregroundStyle(item.state == .bought ? Color.positive : Color.warning)
                Button("Entfernen", systemImage: "trash") { askRemoval(.remove(item, name: name(item))) }
                    .buttonStyle(FoilButtonStyle(kind: .secondary, small: true))
            } else {
                HStack(spacing: 8) {
                    Button("Gekauft …", systemImage: "checkmark.circle") { buying = item }
                        .buttonStyle(FoilButtonStyle(kind: .secondary, small: true))
                    Button("Verwerfen", systemImage: "xmark") { askRemoval(.drop(item, name: name(item))) }
                        .buttonStyle(FoilButtonStyle(kind: .secondary, small: true))
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
        .swipeActions(edge: .trailing) {
            if isOpen {
                Button("Verwerfen", systemImage: "xmark") { askRemoval(.drop(item, name: name(item))) }.tint(Color.actionFill)
            } else {
                Button("Entfernen", systemImage: "trash") { askRemoval(.remove(item, name: name(item))) }.tint(Color.dangerFill)
            }
        }
        .swipeActions(edge: .leading) {
            if isOpen { Button("Gekauft", systemImage: "checkmark") { buying = item }.tint(Color.positiveFill) }
        }
    }
}

/// Manueller Eintrag: Produkt aus dem Bestand oder Freitext, Menge, geschätzter Preis.
struct ShoppingEntryFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var products: [Product]
    @State private var draft = ShoppingEntryDraft()
    @State private var errorText: String?
    @State private var askDiscard = false

    private var hasInput: Bool { draft != ShoppingEntryDraft() }

    private var selectable: [Product] { products.filter { !$0.isArchived }.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending } }
    private var unit: BaseUnit { draft.productID.flatMap { id in products.first { $0.id == id }?.baseUnit } ?? .piece }

    var body: some View {
        NavigationStack {
            Form {
                FoilSection("Was?") {
                    Picker("Produkt", selection: $draft.productID) {
                        Text("Freitext").tag(UUID?.none)
                        ForEach(selectable) { Text($0.displayName).tag(UUID?.some($0.id)) }
                    }
                    if draft.productID == nil { LabeledTextField("Text", prompt: "z. B. Gel Sorte X", text: $draft.freeText) }
                    let quantityLabel = unit == .gram ? "Menge (g)" : "Menge (Stück)"
                    LabeledContent(quantityLabel) {
                        NumberField(quantityLabel, prompt: "Pflicht", value: $draft.quantity)
                            .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Geschätzter Preis (€)") {
                        NumberField("Geschätzter Preis (€)", prompt: "optional", value: $draft.estimatedPriceEuro, fraction: 0...2)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                }
                let problems = draft.problems
                if !problems.isEmpty, draft.quantity != nil || !draft.trimmedText.isEmpty {
                    FoilSection("Noch nötig") {
                        ForEach(problems, id: \.self) { Label($0.message, systemImage: "exclamationmark.circle") }
                    }
                }
                if let errorText { FoilSection { Text(errorText).foregroundStyle(Color.danger) } }
            }
            .keyboardDoneToolbar()
            .foilScreen()
            .navigationTitle("Zur Einkaufsliste")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { if hasInput { askDiscard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hinzufügen") { save() }.disabled(!draft.problems.isEmpty)
                }
            }
            .discardGuard(hasInput, asking: $askDiscard) { dismiss() }
        }
    }

    private func save() {
        do {
            try PurchaseService(context: context).addManually(draft)
            dismiss()
        } catch {
            errorText = "Der Eintrag konnte nicht gesichert werden."
        }
    }
}
