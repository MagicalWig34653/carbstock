import CarbStockCore
import SwiftData
import SwiftUI

struct ProductDetailView: View {
    @Environment(\.packShelf) private var shelf
    @State private var torn = 0
    @State private var dropped = 0
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let product: Product

    @State private var addingBatch = false
    @State private var bookingBatch: Batch?
    @State private var confirmArchive = false
    @State private var errorText: String?
    @State private var editing = false
    @State private var editingBatch: Batch?

    private var service: InventoryService { InventoryService(context: context) }
    private var today: CalendarDay { Fmt.today() }

    var body: some View {
        let service = service
        let ledger = service.ledger()
        let summary = service.summary(of: product, ledger: ledger)
        let batches = sortedBatches()
        let booked = service.hasBookings(product)
        List {
            header(summary)
            RatingSection(product: product,
                          onRate: { star in run { try service.rate(product, tapping: star) } },
                          onNote: { note in run { try service.setRatingNote(note, on: product) } })
            FoilSection("Angaben") {
                if summary.isConflict {
                    Label("Bestand \(summary.stock.formatted()) (Konflikt)", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.danger)
                }
                LabeledContent(product.baseUnit == .gram ? "Carbs je Portion (\(Fmt.grams(product.portionAmount)))" : "Carbs je Stück",
                               value: Fmt.grams(product.carbsPerPortionG))
                LabeledContent(product.baseUnit == .gram ? "Natrium je Portion" : "Natrium je Stück",
                               value: Self.sodiumText(product.sodiumPerPortionMg))
                    .accessibilityElement(children: .combine)
                if product.hasBicarbonate { LabeledContent("Bicarb", value: "Ja") }
                LabeledContent("Geschmack", value: product.flavor ?? "Keiner")
                LabeledContent("Barcode", value: product.barcode ?? "Keiner")
                    .accessibilityElement(children: .combine)
                let others = service.barcodeOwners(product.barcode ?? "", except: product)
                if !others.isEmpty {
                    HintLabel("Barcode auch bei \(ProductBarcodeSection.list(others.map(\.displayName)))",
                              systemImage: "square.on.square")
                }
                if product.category == .gel || (product.caffeinePerPortionMg ?? 0) > 0 {
                    LabeledContent("Koffein", value: Self.caffeineText(product))
                        .accessibilityElement(children: .combine)
                }
                if product.category == .gel {
                    LabeledContent("Laktat", value: product.hasLactate ? "Ja" : "Nein")
                }
                if let r = product.glucoseFructoseRatio {
                    LabeledContent("Glukose : Fruktose", value: "1 : \(r.formatted())")
                }
                if product.isArchived {
                    Label("Archiviert", systemImage: "archivebox").foregroundStyle(Color.muted)
                }
            }
            if product.barcode != nil, let submitter = CatalogAccess.submitter {
                CatalogContributionSection(product: product.info, submitter: submitter,
                                           previous: product.catalogContribution) { sent in
                    try service.recordCatalogContribution(sent, on: product)
                }
            }
            FoilSection("Chargen") {
                if batches.isEmpty { Text("Noch keine Charge.").foregroundStyle(Color.muted) }
                ForEach(batches) { batch in
                    BatchRow(batch: batch, product: product, stock: ledger.quantity(ofBatch: batch.id), today: today,
                             onTap: { bookingBatch = batch },
                             onCorrect: { run { try service.correctNegative(batch) } },
                             onEdit: { editingBatch = batch },
                             onArchive: { run { try service.setArchived(!batch.isArchived, batch: batch) } })
                        .swipeActions {
                            Button(batch.isArchived ? "Wiederherstellen" : "Archivieren",
                                   systemImage: batch.isArchived ? "arrow.uturn.backward" : "archivebox") {
                                run { try service.setArchived(!batch.isArchived, batch: batch) }
                            }.tint(.gray)
                        }
                }
                Button("Charge hinzufügen", systemImage: "plus.circle") { addingBatch = true }
            }
            if let errorText { FoilSection { Text(errorText).foregroundStyle(Color.danger) } }
            FoilSection {
                if product.isArchived {
                    Button("Wiederherstellen", systemImage: "arrow.uturn.backward") { run { try service.restore(product) } }
                } else if booked {
                    Button("Archivieren", systemImage: "archivebox", role: .destructive) { confirmArchive = true }
                        .foregroundStyle(Color.danger)
                } else {
                    Button("Löschen", systemImage: "trash", role: .destructive) { confirmArchive = true }
                        .foregroundStyle(Color.danger)
                }
            }
        }
        .foilScreen()
        .keyboardDoneToolbar()
        .navigationTitle(product.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Bearbeiten") { editing = true } }
        }
        .sheet(isPresented: $editing) { ProductFormView(editing: product) }
        .sheet(item: $editingBatch) { AddBatchView(product: product, editing: $0) }
        .sheet(isPresented: $addingBatch) { AddBatchView(product: product) }
        .sheet(item: $bookingBatch) { BookingSheet(batch: $0, product: product) }
        .confirmationDialog(booked ? "Produkt archivieren?" : "Produkt endgültig löschen?",
                            isPresented: $confirmArchive, titleVisibility: .visible) {
            Button(booked ? "Archivieren" : "Endgültig löschen", role: .destructive) {
                run { try service.remove(product) }
                dismiss()
            }
        } message: {
            Text(booked ? "Buchungen bleiben erhalten. Im Filter „Archiv“ lässt sich das Produkt wiederherstellen."
                        : "Für dieses Produkt wurde nie etwas gebucht. Es wird gelöscht und lässt sich nicht wiederherstellen.")
        }
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The pack as it looks on the shelf, next to the big count.
    private func header(_ summary: ProductSummary) -> some View {
        let unit = product.baseUnit
        let pack = Self.packPrint(baseUnit: unit, carbsPerPortionG: product.carbsPerPortionG,
                                   sodiumPerPortionMg: product.sodiumPerPortionMg)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 18))
        return layout {
            FoilPack(look: shelf.look(product.id), empty: summary.stock <= 0, name: product.name,
                     number: pack.number, caption: pack.caption)
                .tearOff(torn, look: shelf.look(product.id), width: 138)
                .dropIn(dropped, look: shelf.look(product.id), width: 138)
            VStack(alignment: .leading, spacing: 4) {
                // The bar cuts long names off; here the whole name stands.
                Text(product.displayName)
                    .font(.foil(.headline))
                    .accessibilityIdentifier("detailName")
                Text(summary.stock.formatted())
                    .font(.foilDisplay(62, relativeTo: .largeTitle))
                    .lineLimit(1).minimumScaleFactor(0.4)
                    .contentTransition(.numericText(value: Double(summary.stock)))
                    .animation(reduceMotion ? nil : .snappy(duration: 0.19), value: summary.stock)
                    .accessibilityLabel("Bestand \(Fmt.quantity(summary.stock, unit: unit))")
                Group {
                    Text(unit == .gram ? "Gramm da" : "Stück da")
                    Text("\(Fmt.content(carbsG: summary.carbsTotalG, sodiumMg: summary.sodiumTotalMg, carbFree: summary.isCarbFree)) gesamt")
                    if let brand = product.brand { Text(brand) }
                }
                .foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
        }
        .onChange(of: summary.stock) { old, new in
            if new < old { torn += 1 } else { dropped += 1 }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 12, leading: 14, bottom: 26, trailing: 8))
    }

    /// The big number on the pack and the line under it.
    static func packPrint(baseUnit: BaseUnit, carbsPerPortionG: Double,
                          sodiumPerPortionMg: Double?) -> (number: String, caption: String) {
        let perPortion = baseUnit == .gram ? " je Portion" : ""
        func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }
        if carbsPerPortionG != 0 { return (whole(carbsPerPortionG), baseUnit == .gram ? "g je Portion" : "g Carbs") }
        guard let sodiumPerPortionMg else { return ("?", "Natrium unbekannt") }
        return (whole(sodiumPerPortionMg), "mg Natrium" + perPortion)
    }

    /// The amount where one is stored, otherwise what the switch says.
    static func caffeineText(_ product: Product) -> String {
        // Only gels have the switch; elsewhere the amount speaks for itself.
        let counts = product.hasCaffeine || product.category != .gel
        guard counts, let mg = product.caffeinePerPortionMg, mg > 0 else { return product.hasCaffeine ? "Ja" : "Nein" }
        return "\(ProductBarcodeSection.milligrams(mg)) je \(product.baseUnit == .piece ? "Stück" : "Portion")"
    }

    static func sodiumText(_ mg: Double?) -> String {
        guard let mg else { return "Unbekannt" }
        return mg == 0 ? "0 mg (ohne Elektrolyte)" : Fmt.milligrams(mg)
    }

    /// Active batches in Core FEFO order, then archived ones.
    private func sortedBatches() -> [Batch] {
        let all = product.batches ?? []
        let active = all.filter { !$0.isArchived }.compactMap { b in b.info.map { (b, $0) } }
            .sorted { BatchInfo.fefoPrecedes($0.1, $1.1) }.map(\.0)
        return active + all.filter(\.isArchived)
    }

    private func run(_ action: () throws -> some Any) {
        do { _ = try action(); errorText = nil } catch { errorText = "Aktion fehlgeschlagen." }
    }
}

private struct BatchRow: View {
    let batch: Batch
    let product: Product
    let stock: Int
    let today: CalendarDay
    let onTap: () -> Void
    let onCorrect: () -> Void
    let onEdit: () -> Void
    let onArchive: () -> Void

    var body: some View {
        let status = ExpiryBadge.of(batch.expiryDay.flatMap(CalendarDay.init(isoString:)), today: today)
        let per100 = batch.info.flatMap { PriceMetrics.pricePer100gCarbs(batch: $0, product: product.info) }
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 8) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(Fmt.quantity(stock, unit: product.baseUnit)).font(.foil(.headline))
                        Text("von \(Fmt.quantity(batch.quantityPurchased, unit: product.baseUnit))")
                            .font(.foil(.subheadline)).foregroundStyle(Color.muted)
                    }
                    StatusLabel(status: status)
                    if let expiry = batch.expiryDay.flatMap(CalendarDay.init(isoString:)) {
                        Text("MHD \(Fmt.date(expiry))").font(.foil(.footnote)).foregroundStyle(Color.muted)
                    }
                    if let per100 {
                        Text("\(Fmt.euro(per100)) je 100 g Carbs").font(.foil(.footnote)).foregroundStyle(Color.muted)
                    }
                    if batch.isArchived { Label("Archiviert", systemImage: "archivebox").font(.foil(.footnote)).foregroundStyle(Color.muted) }
                }
                // The whole row books, not only the text.
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Öffnet die Buchung für diese Charge")
            // The same actions without swiping.
            Menu {
                Button("Charge bearbeiten", systemImage: "pencil", action: onEdit)
                Button(batch.isArchived ? "Charge wiederherstellen" : "Charge archivieren",
                       systemImage: batch.isArchived ? "arrow.uturn.backward" : "archivebox", action: onArchive)
            } label: {
                Image(systemName: "ellipsis.circle").foregroundStyle(Color.ink)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Aktionen für Charge")
            .accessibilityIdentifier("batchActions")
            }
            if stock < 0 {
                Label("Bestand \(stock.formatted()) (Konflikt)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.danger).font(.foil(.subheadline))
                Button("Korrektur buchen", action: onCorrect).buttonStyle(.foilSecondary)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// "Neue Charge", or "Charge ändern" with everything but the quantity (that only changes by booking).
struct AddBatchView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let product: Product
    let editing: Batch?
    @State private var input: BatchInput
    @State private var initial: BatchInput
    @State private var failed = false
    @State private var askDiscard = false

    init(product: Product, editing: Batch? = nil) {
        self.product = product
        self.editing = editing
        let start = editing.map(BatchInput.init) ?? BatchInput()
        _input = State(initialValue: start)
        _initial = State(initialValue: start)
    }

    private var hasChanges: Bool { input != initial }

    var body: some View {
        NavigationStack {
            Form {
                BatchFieldsSection(input: $input, unit: product.baseUnit, showsQuantity: editing == nil)
                if failed { Text("Die Charge konnte nicht gesichert werden.").foregroundStyle(Color.danger) }
            }
            .keyboardDoneToolbar()
            .foilScreen()
            // "Charge bearbeiten" is cut off between the two buttons.
            .navigationTitle(editing == nil ? "Neue Charge" : "Charge ändern")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { if hasChanges { askDiscard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { save() }.disabled(editing == nil && (input.quantity ?? 0) <= 0)
                }
            }
            .discardGuard(hasChanges, asking: $askDiscard) { dismiss() }
        }
    }

    private func save() {
        let service = InventoryService(context: context)
        do {
            if let editing {
                try service.updateBatch(editing, totalPriceCents: input.priceCents, expiry: input.expiryDay,
                                        purchaseDay: input.purchaseDay, source: input.source)
            } else {
                try service.addBatch(to: product, quantity: input.quantity ?? 0, totalPriceCents: input.priceCents,
                                     purchaseDay: input.purchaseDay, expiry: input.expiryDay, source: input.source)
            }
            dismiss()
        } catch { failed = true }
    }
}

/// Targeted booking on one batch (outflow with reason, inflow).
struct BookingSheet: View {
    enum Kind: String, CaseIterable, Identifiable {
        case consume, discard, adjustDown, inflow, adjustUp
        var id: String { rawValue }
        var title: String {
            switch self {
            case .consume: "Verbraucht"
            case .discard: "Entsorgt"
            case .adjustDown: "Korrektur −"
            case .inflow: "Zugang"
            case .adjustUp: "Korrektur +"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let batch: Batch
    let product: Product
    @State private var kind: Kind = .consume
    @State private var quantity: Int? = 1
    @State private var failed = false
    @State private var askDiscard = false

    private var amount: Int { quantity ?? 0 }
    private var hasInput: Bool { quantity != 1 || kind != .consume }

    private var isOutflow: Bool { kind == .consume || kind == .discard || kind == .adjustDown }

    var body: some View {
        let available = max(0, InventoryService(context: context).stock(of: batch))
        let tooMuch = isOutflow && amount > available
        NavigationStack {
            Form {
                FoilSection {
                    Picker("Art", selection: $kind) {
                        ForEach(Kind.allCases) { Text($0.title).tag($0) }
                    }
                    QuantityRow(quantity: $quantity, range: 1...100_000, unit: product.baseUnit)
                    if tooMuch {
                        HintLabel("In dieser Charge sind nur \(Fmt.quantity(available, unit: product.baseUnit)).",
                                  systemImage: "exclamationmark.circle")
                    }
                    if failed { Text("Das Buchen hat nicht geklappt. Bitte versuche es noch einmal.").foregroundStyle(Color.danger) }
                
                }
            }
            .foilScreen()
            .navigationTitle("Buchen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { if hasInput { askDiscard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Buchen") { book() }.disabled(tooMuch || amount < 1) }
            }
            .keyboardDoneToolbar()
            .discardGuard(hasInput, asking: $askDiscard) { dismiss() }
        }
        .presentationDetents([.medium])
    }

    private func book() {
        let service = InventoryService(context: context)
        do {
            switch kind {
            case .consume: try service.book(.consume, quantity: amount, on: batch)
            case .discard: try service.book(.discard, quantity: amount, on: batch)
            case .inflow: try service.book(.return, quantity: amount, on: batch)
            case .adjustDown: try service.adjust(by: -amount, on: batch)
            case .adjustUp: try service.adjust(by: amount, on: batch)
            }
            dismiss()
        } catch { failed = true }
    }
}
