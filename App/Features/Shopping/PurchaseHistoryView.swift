import CarbStockCore
import SwiftData
import SwiftUI

/// Verlauf der bewerteten Angebote (`PurchaseEvaluation`, Spec 5.7): Snapshot mit Urteil und Begründungszeilen.
struct PurchaseHistoryView: View {
    @Query(sort: \PurchaseEvaluation.createdAt, order: .reverse) private var evaluations: [PurchaseEvaluation]
    let askRemoval: (ShoppingRemoval) -> Void

    var body: some View {
        Group {
            if evaluations.isEmpty {
                FoilSection {
                    ContentUnavailableView { FoilEmptyLabel("Noch kein Verlauf") } description: { Text("Bewertete Angebote erscheinen hier, sobald du sie sicherst, kaufst oder verwirfst.").font(.foil(.subheadline)) }
                }
            } else {
                FoilSection {
                    ForEach(evaluations) { e in
                        NavigationLink { PurchaseEvaluationDetailView(evaluation: e) } label: { HistoryRow(evaluation: e) }
                            .swipeActions {
                                Button("Löschen", systemImage: "trash") {
                                    askRemoval(.evaluation(e, name: e.offer?.productName ?? "Angebot"))
                                }.tint(Color.dangerFill)
                            }
                    }
                } footer: {
                    Text("Der Verlauf hält fest, was du bei einem Angebot wusstest. Er ändert den Bestand nicht.")
                }
            }
        }
    }
}

private struct HistoryRow: View {
    let evaluation: PurchaseEvaluation

    var body: some View {
        let offer = evaluation.offer
        let unit = offer?.baseUnit ?? .piece
        let outcome = PurchaseOutcome(evaluation.assessment, unit: unit, offeredQuantity: offer?.quantity)
        let decision = evaluation.userDecision
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(offer?.productName ?? "Angebot").font(.foil(.headline))
                Spacer()
                Text(evaluation.createdAt.formatted(date: .abbreviated, time: .omitted)).font(.foil(.footnote)).foregroundStyle(Color.muted)
            }
            Label(outcome.title, systemImage: outcome.symbol).font(.foil(.subheadline)).foregroundStyle(outcome.tone.color)
            HStack(spacing: 8) {
                if let offer { Text(Fmt.quantity(offer.quantity, unit: unit)) }
                if let p = evaluation.assessment.pricePer100gCarbs { Text("\(Fmt.euro(p)) je 100 g Carbs") }
            }
            .font(.foil(.footnote)).foregroundStyle(Color.muted)
            Label(decision.title, systemImage: decision.symbol).font(.foil(.footnote)).foregroundStyle(decision.color)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct PurchaseEvaluationDetailView: View {
    @Environment(\.modelContext) private var context
    let evaluation: PurchaseEvaluation
    @Environment(\.dismiss) private var dismiss
    @State private var errorText: String?
    @State private var confirmDelete = false

    var body: some View {
        let offer = evaluation.offer
        let unit = offer?.baseUnit ?? .piece
        let outcome = PurchaseOutcome(evaluation.assessment, unit: unit, offeredQuantity: offer?.quantity)
        List {
            if let offer {
                FoilSection("Angebot") {
                    LabeledContent("Produkt", value: offer.productName + (offer.isNewProduct ? " (neu)" : ""))
                    LabeledContent("Menge", value: Fmt.quantity(offer.quantity, unit: unit))
                    if let cents = offer.totalPriceCents { LabeledContent("Preis", value: Fmt.euro(cents: cents)) }
                    if let c = offer.discountCents, c > 0 { LabeledContent("davon Rabatt", value: Fmt.euro(cents: c)) }
                    if let c = offer.shippingCents, c > 0 { LabeledContent("davon Versand", value: Fmt.euro(cents: c)) }
                    if let e = offer.expiry { LabeledContent("MHD", value: Fmt.date(e)) }
                    LabeledContent("Kaufhorizont", value: CountText.weeks(offer.horizonDays / 7))
                    if offer.bargainRule { LabeledContent("Schnäppchenregel", value: "an") }
                }
            }
            OutcomeSections(outcome: outcome, pricePer100g: evaluation.assessment.pricePer100gCarbs)
            FoilSection {
                Label(evaluation.userDecision.title, systemImage: evaluation.userDecision.symbol)
                    .foregroundStyle(evaluation.userDecision.color)
                if evaluation.userDecision == .none {
                    Button("Als nicht gekauft merken", systemImage: "xmark.circle") { skip() }
                }
            } header: { SectionTitle("Deine Entscheidung") } footer: {
                Text("Die Entscheidung setzt nur du. „Gekauft“ entsteht über die Einkaufsliste oder den Entscheider und bucht den Bestand.")
            }
            FoilSection {
                Button("Eintrag löschen", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    .foregroundStyle(Color.danger)
            }
            FoilSection {
                Text("Stand vom \(evaluation.createdAt.formatted(date: .abbreviated, time: .shortened)). Spätere Änderungen an Bestand oder Training ändern diesen Verlaufseintrag nicht.")
                    .font(.foil(.footnote)).foregroundStyle(Color.muted)
            }
        }
        .foilScreen()
        .navigationTitle(offer?.productName ?? "Angebot")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Verlaufseintrag löschen?", isPresented: $confirmDelete) {
            Button("Löschen", role: .destructive) { delete() }
            Button("Abbrechen", role: .cancel) {}
        } message: { Text("Der Eintrag wird gelöscht. Der Bestand bleibt, wie er ist.") }
        .alert("Aktion nicht möglich", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorText ?? "") }
    }

    private func delete() {
        do {
            try PurchaseService(context: context).remove(evaluation)
            dismiss()
        } catch { errorText = "Löschen hat nicht geklappt." }
    }

    private func skip() {
        do { try PurchaseService(context: context).markSkipped(evaluation) } catch { errorText = "Das hat nicht geklappt." }
    }
}
