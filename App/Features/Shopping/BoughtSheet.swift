import CarbStockCore
import SwiftUI

/// Bestätigung „Gekauft“: legt Charge + Kaufbuchung an (AC-K5). Menge, Preis und MHD sind vorbelegt.
struct BoughtSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let products: [Product]
    let onConfirm: (BoughtDraft) throws -> Void

    @State private var draft: BoughtDraft
    @State private var priceEuro: Double?
    @State private var confirming = false
    @State private var errorText: String?
    @State private var askDiscard = false
    private let initial: BoughtDraft

    init(title: String, initial: BoughtDraft, products: [Product], onConfirm: @escaping (BoughtDraft) throws -> Void) {
        self.title = title
        self.products = products
        self.onConfirm = onConfirm
        self.initial = initial
        _draft = State(initialValue: initial)
        _priceEuro = State(initialValue: initial.totalPriceCents.map { Double($0) / 100 })
    }

    private var current: BoughtDraft {
        var d = draft
        d.totalPriceCents = Money.cents(fromEuro: priceEuro)
        return d
    }

    private var hasInput: Bool { draft != initial || priceEuro != initial.totalPriceCents.map { Double($0) / 100 } }

    private var unit: BaseUnit {
        draft.productID.flatMap { id in products.first { $0.id == id }?.baseUnit } ?? draft.newProduct.baseUnit
    }

    var body: some View {
        NavigationStack {
            Form {
                FoilSection("Produkt") {
                    Picker("Produkt", selection: $draft.productID) {
                        Text("Neues Produkt").tag(UUID?.none)
                        ForEach(products) { Text($0.displayName).tag(UUID?.some($0.id)) }
                    }
                    if draft.productID == nil { NewProductFields(draft: $draft.newProduct) }
                }
                FoilSection("Kauf") {
                    let quantityLabel = unit == .gram ? "Menge (g)" : "Menge (Stück)"
                    LabeledContent(quantityLabel) {
                        NumberField(quantityLabel, prompt: "Pflicht",
                                    value: Binding(get: { draft.quantity > 0 ? draft.quantity : nil },
                                                   set: { draft.quantity = $0 ?? 0 }))
                            .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Gesamtpreis (€)") {
                        NumberField("Gesamtpreis (€)", prompt: "optional", value: $priceEuro, fraction: 0...2)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    ExpiryFields(expiry: $draft.expiry)
                }
                let problems = current.problems
                if !problems.isEmpty {
                    FoilSection("Noch nötig") {
                        ForEach(problems, id: \.self) { Label($0.message, systemImage: "exclamationmark.circle") }
                    }
                }
                FoilSection {
                    Text("Beim Bestätigen entsteht eine Charge mit Zugangsbuchung. Buchungen lassen sich nicht ändern, nur per Storno oder Korrektur ausgleichen.")
                        .font(.foil(.footnote)).foregroundStyle(Color.muted)
                }
                if let errorText { FoilSection { Text(errorText).foregroundStyle(Color.danger) } }
            }
            .keyboardDoneToolbar()
            .foilScreen()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { if hasInput { askDiscard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gekauft") { confirming = true }.disabled(!current.problems.isEmpty)
                }
            }
            .discardGuard(hasInput, asking: $askDiscard) { dismiss() }
            .confirmationDialog("Kauf buchen?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Ja, gekauft und einbuchen") { confirm() }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("\(Fmt.quantity(current.quantity, unit: unit)) kommen in den Bestand.")
            }
        }
    }

    private func confirm() {
        do {
            try onConfirm(current)
            dismiss()
        } catch {
            errorText = "Der Kauf konnte nicht gebucht werden."
        }
    }
}
