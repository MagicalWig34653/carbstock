import CarbStockCore
import SwiftData
import SwiftUI

/// Inventarisierungshelfer (Spec 4.6): „Erstaufnahme“ für Neues (Produkt, Menge, MHD, mehrere Chargen am Stück) und
/// „Zählen“ für Vorhandenes (gezählter Ist-Bestand gegen Soll, gebucht wird nur die Differenz als Korrektur).
/// Beides nutzt die vorhandenen Buchungen (`addBatch`, `adjust`); es gibt kein neues Datenfeld.
struct InventoryHelperView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case intake = "Erstaufnahme", count = "Zählen"
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .count
    // Kept here, not in the two modes, so that switching "Zählen"/"Erstaufnahme" loses nothing.
    @State private var intake = Intake()
    @State private var count = Count()
    @State private var askClose = false

    private var hasBegunBatch: Bool { intake.quantity != nil || (intake.hasExpiry && intake.recorded.isEmpty) }
    private var hasInput: Bool { !count.counts.isEmpty || hasBegunBatch }

    /// Names only what would be lost.
    private var closeMessage: String {
        if count.counts.isEmpty { "Die angefangene Charge ist noch nicht gebucht." }
        else if hasBegunBatch { "Gezählte Werte und eine angefangene Charge sind noch nicht gebucht." }
        else { "Die gezählten Werte sind noch nicht gebucht." }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Modus", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding([.horizontal, .top])
                switch mode {
                case .intake: IntakeView(input: $intake)
                case .count: CountView(input: $count)
                }
            }
            .keyboardDoneToolbar()
            .foilScreen()
            .navigationTitle("Inventur")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Schließen") { if hasInput { askClose = true } else { dismiss() } }
                }
            }
            .discardGuard(hasInput, asking: $askClose, title: "Inventur schließen?",
                          message: closeMessage) { dismiss() }
        }
    }
}

// MARK: Erstaufnahme

private struct Intake {
    var selected: UUID?
    var quantity: Int?
    var hasExpiry = false
    var expiry = Calendar.current.date(byAdding: .month, value: 6, to: .now) ?? .now
    var recorded: [String] = []
}

private struct IntakeView: View {
    @Binding var input: Intake
    @Environment(\.modelContext) private var context
    @Query(sort: \Product.name) private var allProducts: [Product]

    @State private var showingNewProduct = false
    @State private var idsBeforeNew: Set<UUID> = []
    @State private var errorText: String?

    private var products: [Product] { allProducts.filter { !$0.isArchived } }
    private var product: Product? { products.first { $0.id == input.selected } }

    var body: some View {
        Form {
            FoilSection {
                Picker("Produkt", selection: $input.selected) {
                    Text("Wählen").tag(UUID?.none)
                    ForEach(products) { Text($0.displayName).tag(UUID?.some($0.id)) }
                }
                Button("Neues Produkt anlegen", systemImage: "plus") {
                    idsBeforeNew = Set(allProducts.map(\.id))
                    showingNewProduct = true
                }
            } footer: {
                Text("Für Vorrat, den CarbStock noch nicht kennt. Pro Charge ein Eintrag; das Produkt bleibt danach gewählt.")
            }

            if let product {
                FoilSection("Charge") {
                    let label = product.baseUnit == .gram ? "Menge (g)" : "Menge (Stück)"
                    LabeledContent(label) {
                        NumberField(label, prompt: "Pflicht", value: $input.quantity)
                            .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                    Toggle("Mit MHD", isOn: $input.hasExpiry)
                    if input.hasExpiry { DatePicker("MHD", selection: $input.expiry, displayedComponents: .date).foilControl() }
                    Button("Charge erfassen", systemImage: "checkmark") { record(product) }
                        .disabled((input.quantity ?? 0) <= 0)
                    if let errorText { Text(errorText).foregroundStyle(Color.danger).font(.foil(.footnote)) }
                }
            }

            if !input.recorded.isEmpty {
                FoilSection("Gerade erfasst") {
                    ForEach(Array(input.recorded.enumerated()), id: \.offset) { _, line in Text(line) }
                }
            }
        }
        .sheet(isPresented: $showingNewProduct, onDismiss: selectNewProduct) { ProductFormView() }
    }

    private func record(_ product: Product) {
        let day = input.hasExpiry ? CalendarDay(input.expiry, in: .current) : nil
        let quantity = input.quantity ?? 0
        do {
            try InventoryService(context: context).addBatch(to: product, quantity: quantity, expiry: day)
            input.recorded.insert("\(product.displayName): \(Fmt.quantity(quantity, unit: product.baseUnit)) · "
                            + (day.map { "MHD \(Fmt.date($0))" } ?? "ohne MHD"), at: 0)
            input.quantity = nil
            errorText = nil
        } catch {
            errorText = "Das hat nicht geklappt. Bitte versuche es noch einmal."
        }
    }

    private func selectNewProduct() {
        if let new = allProducts.first(where: { !idsBeforeNew.contains($0.id) }) { input.selected = new.id }
    }
}

// MARK: Zählen

private struct CountSummary {
    var adjusted: [(name: String, delta: Int, unit: BaseUnit)]
    var unchanged: Int
    var notCounted: Int
}

private struct Count {
    var counts: [UUID: Int] = [:]
    var summary: CountSummary?
}

private struct CountView: View {
    @Binding var input: Count
    @Environment(\.modelContext) private var context
    @Query(sort: \Product.name) private var allProducts: [Product]

    @State private var confirming = false
    @State private var errorText: String?

    private var service: InventoryService { InventoryService(context: context) }
    private var products: [Product] { allProducts.filter { !$0.isArchived && !service.activeBatches(of: $0).isEmpty } }

    var body: some View {
        let ledger = service.ledger()
        let rows = products.map { ($0, service.stock(of: $0, ledger: ledger)) }
        let differing = rows.filter { p, stock in input.counts[p.id].map { $0 != stock } ?? false }
        Form {
            if let summary = input.summary {
                summarySection(summary)
            } else {
                FoilSection {
                    if rows.isEmpty {
                        Text("Noch kein Vorrat zum Zählen. Neuen Vorrat legst du mit der Erstaufnahme an.")
                            .foregroundStyle(Color.muted)
                    }
                    ForEach(rows, id: \.0.id) { product, stock in
                        CountRow(product: product, stock: stock, counted: binding(product.id))
                    }
                } footer: {
                    Text("Zähle, was wirklich da ist. Gebucht wird nur die Differenz, als Korrektur mit der Notiz „Inventur“. Leere Felder bleiben unberührt.")
                }
                if !rows.isEmpty {
                    FoilSection {
                        Button(CountText.differencesToBook(differing.count), systemImage: "checkmark") { confirming = true }
                            .disabled(differing.isEmpty)
                        if let errorText { Text(errorText).foregroundStyle(Color.danger).font(.foil(.footnote)) }
                    }
                }
            }
        }
        .confirmationDialog(CountText.correctionsToBook(differing.count), isPresented: $confirming, titleVisibility: .visible) {
            Button("Buchen") { book(rows) }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Das lässt sich nur per Storno oder Korrektur rückgängig machen.")
        }
    }

    private func binding(_ id: UUID) -> Binding<Int?> {
        Binding(get: { input.counts[id] }, set: { input.counts[id] = $0 })
    }

    @ViewBuilder private func summarySection(_ s: CountSummary) -> some View {
        FoilSection("Zusammenfassung") {
            if s.adjusted.isEmpty { Text("Keine Abweichungen, nichts gebucht.") }
            ForEach(Array(s.adjusted.enumerated()), id: \.offset) { _, a in
                LabeledContent(a.name) { Text((a.delta > 0 ? "+" : "−") + Fmt.quantity(abs(a.delta), unit: a.unit)) }
            }
            if s.unchanged > 0 { Text("\(s.unchanged) ohne Abweichung") }
            if s.notCounted > 0 { Text("\(s.notCounted) nicht gezählt").foregroundStyle(Color.muted) }
        }
        FoilSection {
            Button("Weiter zählen", systemImage: "arrow.counterclockwise") { input.summary = nil }
        }
    }

    private func book(_ rows: [(Product, Int)]) {
        var adjusted: [(name: String, delta: Int, unit: BaseUnit)] = []
        var unchanged = 0
        do {
            for (product, stock) in rows {
                guard let counted = input.counts[product.id] else { continue }
                if counted == stock { unchanged += 1; continue }
                let booked = try service.applyCount(counted, to: product)
                if !booked.isEmpty { adjusted.append((product.displayName, counted - stock, product.baseUnit)) }
            }
        } catch {
            errorText = "Das hat nicht geklappt. Bitte versuche es noch einmal."
            return
        }
        input.summary = CountSummary(adjusted: adjusted, unchanged: unchanged, notCounted: rows.count - input.counts.count)
        input.counts = [:]
        errorText = nil
    }
}

private struct CountRow: View {
    @Environment(\.foilShelf) private var shelf
    let product: Product
    let stock: Int
    @Binding var counted: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                FoilMark(color: shelf.foil(product.id), width: 22)
                Text(product.displayName).font(.foil(.headline))
            }
            Text("Erwartet: \(Fmt.quantity(stock, unit: product.baseUnit))").font(.foil(.subheadline)).foregroundStyle(Color.muted)
            HStack(alignment: .firstTextBaseline) {
                Text("Gezählt")
                NumberField("Gezählt, \(product.displayName)", prompt: "Anzahl", value: $counted)
                    .accessibilityLabel("Gezählt, \(product.displayName)")
                    .keyboardType(.numberPad)
                if let counted {
                    Text(Self.differenceText(counted - stock)).font(.foil(.subheadline)).monospacedDigit()
                }
            }
        }
    }

    static func differenceText(_ diff: Int) -> String {
        diff == 0 ? "stimmt" : (diff > 0 ? "+\(diff)" : "−\(abs(diff))")
    }
}
