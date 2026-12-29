import CarbStockCore
import SwiftData
import SwiftUI

/// Gliederung der Verbrauch-zuerst-Liste (reine Logik, getestet): abgelaufen · läuft bald ab · weitere.
struct UseFirstSections: Equatable {
    /// "Läuft bald ab" gilt bis einschließlich 60 Tage vor MHD (wie Filter und Erinnerungen).
    static let soonDays = 60

    var expired: [UseFirstEntry]
    var soon: [UseFirstEntry]
    var rest: [UseFirstEntry]

    init(_ entries: [UseFirstEntry]) {
        expired = entries.filter { $0.status == .expired }
        soon = entries.filter { $0.status != .expired && ($0.remainingDays.map { $0 <= Self.soonDays } ?? false) }
        let handled = Set((expired + soon).map(\.id))
        rest = entries.filter { !handled.contains($0.id) }
    }

    /// Number shown as the tab badge: everything that needs a decision soon.
    var attentionCount: Int { expired.count + soon.count }
}

struct UseFirstView: View {
    @Environment(\.packShelf) private var shelf
    @Environment(\.modelContext) private var context
    // Observing these makes the list refresh after every booking or batch change.
    @Query private var products: [Product]
    @Query private var movements: [StockMovement]

    @State private var pendingDisposal: Batch?
    @State private var errorText: String?
    @State private var crushed = 0
    @State private var crushedLook = PackLook()

    private var service: InventoryService { InventoryService(context: context) }

    var body: some View {
        let entries = service.useFirst()
        let sections = UseFirstSections(entries)
        NavigationStack {
            Group {
                if entries.isEmpty {
                    ContentUnavailableView { FoilEmptyLabel("Nichts zu verbrauchen") } description: { Text("Es gibt keine Charge mit Restmenge.").font(.foil(.subheadline)) }
                } else {
                    List {
                        if sections.attentionCount > 0 { banner(sections) }
                        if !sections.expired.isEmpty {
                            FoilSection("Abgelaufen") { ForEach(sections.expired) { row($0) } }
                        }
                        if !sections.soon.isEmpty {
                            FoilSection("Läuft bald ab") { ForEach(sections.soon) { row($0) } }
                        }
                        if !sections.rest.isEmpty {
                            FoilSection("Danach") { ForEach(sections.rest) { row($0) } }
                        }
                        if let errorText { FoilSection { Text(errorText).foregroundStyle(Color.danger) } }
                    }
                }
            }
            .overlay { CrushedPack(trigger: crushed, look: crushedLook) }
            .foilScreen()
            .navigationTitle("Verbrauch zuerst")
            .confirmationDialog("Charge entsorgen?", isPresented: Binding(get: { pendingDisposal != nil },
                                                                         set: { if !$0 { pendingDisposal = nil } }),
                                titleVisibility: .visible, presenting: pendingDisposal) { batch in
                Button("Entsorgen", role: .destructive) { dispose(batch) }
                Button("Abbrechen", role: .cancel) {}
            } message: { batch in
                Text("Die Restmenge (\(Fmt.quantity(service.stock(of: batch), unit: batch.product?.baseUnit ?? .piece))) wird als „abgelaufen“ abgebucht. Das lässt sich nur per Korrekturbuchung rückgängig machen.")
            }
        }
    }

    private func banner(_ s: UseFirstSections) -> some View {
        FoilSection {
            var parts: [String] = []
            if !s.expired.isEmpty { parts.append("\(s.expired.count) abgelaufen") }
            if !s.soon.isEmpty { parts.append(CountText.expiringSoon(s.soon.count, days: UseFirstSections.soonDays)) }
            return Label(parts.joined(separator: ", ") + " – Chargen prüfen", systemImage: "bell.badge")
                .font(.foil(.subheadline))
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// Quantity and content of a batch row.
    static func rowText(product: ProductInfo, quantity: Int, carbsG: Double) -> String {
        let sodium = product.sodiumPerPortionMg.map { Double(quantity) * $0 / product.portionAmount }
        let content = Fmt.content(carbsG: carbsG, sodiumMg: sodium, carbFree: product.carbsPerPortionG == 0)
        // In words what the marks on the pack show: they are hidden from VoiceOver.
        return ([Fmt.quantity(quantity, unit: product.baseUnit), content]
            + ProductSummary.sodiumNotes(product.sodiumPerPortionMg, hasBicarbonate: product.hasBicarbonate))
            .joined(separator: " · ")
    }

    private func row(_ e: UseFirstEntry) -> some View {
        let badge = ExpiryBadge(status: e.status, days: e.remainingDays)
        let batch = products.lazy.flatMap { $0.batches ?? [] }.first { $0.id == e.batch.id }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                FoilMark(look: shelf.look(e.product.id), fade: badge.fade)
                VStack(alignment: .leading, spacing: 4) {
                    Text(e.product.displayName).font(.foil(.headline))
                    Text(Self.rowText(product: e.product, quantity: e.remainingQuantity, carbsG: e.carbsG))
                        .font(.foil(.subheadline))
                    StatusLabel(status: badge)
                    if let d = e.batch.expiryDate { Text("MHD \(Fmt.date(d))").font(.foil(.footnote)).foregroundStyle(Color.muted) }
                }
                Spacer(minLength: 4)
                Text(e.remainingQuantity.formatted()).font(.foilDisplay(32, relativeTo: .title)).accessibilityHidden(true)
            }
            if e.status == .expired, let batch {
                if batch.useDespiteExpiry {
                    Label("Wird trotzdem genutzt", systemImage: "hand.thumbsup").font(.foil(.footnote))
                    Button("Nicht mehr nutzen") { setDespite(false, batch) }.buttonStyle(.foilSecondary)
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { expiredButtons(batch) }
                        VStack(spacing: 8) { expiredButtons(batch) }
                    }
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func expiredButtons(_ batch: Batch) -> some View {
        Button("Entsorgen", role: .destructive) { pendingDisposal = batch }
            .buttonStyle(FoilButtonStyle(kind: .destructive, small: true, wide: true))
        Button("Trotzdem nutzen") { setDespite(true, batch) }
            .buttonStyle(FoilButtonStyle(kind: .secondary, small: true, wide: true))
    }

    private func dispose(_ batch: Batch) {
        crushedLook = shelf.look(batch.product?.id)
        do { try service.dispose(batch); errorText = nil; crushed += 1 } catch { errorText = "Entsorgen fehlgeschlagen." }
    }

    private func setDespite(_ value: Bool, _ batch: Batch) {
        do { try service.setUseDespiteExpiry(value, on: batch); errorText = nil } catch { errorText = "Aktion fehlgeschlagen." }
    }
}
