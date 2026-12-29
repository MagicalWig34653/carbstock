import CarbStockCore
import SwiftData
import SwiftUI

/// Purchase decider (spec 4.4): enter an offer, read the verdict with its reasons. The verdict is only a thought experiment
/// and never changes the stock. Only "Gekauft" (after confirming) creates the batch and the purchase booking.
struct OfferDeciderView: View {
    enum Done: Equatable { case saved, listed, bought, skipped }

    /// Lives in `ShoppingView`: a half-typed offer survives switching to "Liste" or "Verlauf".
    struct Input {
        var draft = OfferDraft()
        var evaluationID = UUID()
        var done: Done?
    }

    @Environment(\.modelContext) private var context
    // Observed so the verdict follows bookings, sessions and rates.
    @Query private var products: [Product]
    @Query private var movements: [StockMovement]
    @Query private var sessions: [TrainingSession]
    @Query private var templates: [WeeklyTemplateRecord]
    @Query private var rates: [CarbRateOverride]

    @Binding var input: Input
    @State private var boughtDraft: BoughtDraft?
    @State private var errorText: String?

    private var service: PurchaseService { PurchaseService(context: context) }
    private var selectable: [Product] {
        products.filter { !$0.isArchived }.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }
    private var selected: Product? { input.draft.existingProductID.flatMap { id in products.first { $0.id == id } } }
    private var unit: BaseUnit { selected?.baseUnit ?? input.draft.newProduct.baseUnit }
    private var hasInput: Bool { input.draft.existingProductID != nil || !input.draft.newProduct.name.isEmpty || input.draft.quantity != nil }

    var body: some View {
        let problems = input.draft.problems()
        let assessed = problems.isEmpty ? (try? service.assess(input.draft, id: input.evaluationID)) : nil
        Group {
            productSection
            offerSection
            horizonSection
            if !problems.isEmpty, hasInput {
                FoilSection("Noch nötig") {
                    ForEach(problems, id: \.self) { Label($0.message, systemImage: "exclamationmark.circle") }
                }
            }
            if let assessed {
                priceSection(assessed)
                OutcomeSections(outcome: assessed.outcome, pricePer100g: assessed.assessment.offerPricePer100gCarbs)
                actionsSection(assessed)
            } else if problems.isEmpty {
                FoilSection { Text("Für dieses Angebot konnte kein Urteil berechnet werden.").foregroundStyle(Color.muted) }
            }
        }
        .onChange(of: input.draft) { _, _ in
            // New input, new verdict: the old feedback goes, the next save makes a new history entry.
            input.evaluationID = UUID()
            input.done = nil
        }
        .sheet(item: Binding(get: { boughtDraft.map(BoughtTarget.init) }, set: { if $0 == nil { boughtDraft = nil } })) { target in
            BoughtSheet(title: "Gekauft", initial: target.draft, products: selectable) { confirmed in
                guard let assessed = try? service.assess(input.draft, id: input.evaluationID) else { throw PurchaseService.Failure.notBuyable }
                try service.markBought(assessed, with: confirmed)
                input.done = .bought
            }
        }
        .alert("Aktion nicht möglich", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorText ?? "") }
    }

    private struct BoughtTarget: Identifiable {
        let id = UUID()
        let draft: BoughtDraft
        init(_ draft: BoughtDraft) { self.draft = draft }
    }

    /// What is shown about a product already in stock.
    static func facts(of product: ProductInfo) -> [(label: String, value: String)] {
        let per = "je \(product.baseUnit == .gram ? "Portion" : "Stück")"
        var facts = [(label: "Carbs", value: "\(product.carbsPerPortionG.formatted()) g \(per)")]
        if let sodium = product.sodiumPerPortionMg {
            let none = sodium == 0 ? " (ohne Elektrolyte)" : ""
            facts.append((label: "Natrium", value: "\(Fmt.milligrams(sodium)) \(per)\(none)"))
        }
        if product.hasBicarbonate { facts.append((label: "Bicarb", value: "Ja")) }
        return facts
    }

    // MARK: Input

    private var productSection: some View {
        FoilSection {
            Picker("Produkt", selection: $input.draft.existingProductID) {
                Text("Neues Produkt").tag(UUID?.none)
                ForEach(selectable) { Text($0.displayName).tag(UUID?.some($0.id)) }
            }
            if let selected {
                ForEach(Self.facts(of: selected.info), id: \.label) { LabeledContent($0.label, value: $0.value) }
            } else {
                NewProductFields(draft: $input.draft.newProduct)
            }
        } header: { SectionTitle("Produkt") } footer: {
            Text("Wähle ein Produkt aus deinem Bestand oder gib ein neues ein. Es wird erst beim Kauf angelegt.")
        }
    }

    private var offerSection: some View {
        FoilSection("Angebot") {
            let quantityLabel = unit == .gram ? "Menge (g)" : "Menge (Stück)"
            LabeledContent(quantityLabel) {
                NumberField(quantityLabel, prompt: "Pflicht", value: $input.draft.quantity)
                    .keyboardType(.numberPad).multilineTextAlignment(.trailing)
            }
            Picker("Preis als", selection: $input.draft.priceMode) {
                Text("Gesamtpreis").tag(OfferPriceMode.total)
                Text(unit == .gram ? "Preis je kg" : "Stückpreis").tag(OfferPriceMode.perUnit)
            }
            .pickerStyle(.segmented)
            let priceLabel = input.draft.priceMode == .total ? "Preis (€)" : (unit == .gram ? "Preis je kg (€)" : "Preis je Stück (€)")
            LabeledContent(priceLabel) {
                NumberField(priceLabel, prompt: "optional", value: $input.draft.priceEuro, fraction: 0...3)
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
            LabeledContent("Versand (€)") {
                NumberField("Versand (€)", prompt: "optional", value: $input.draft.shippingEuro, fraction: 0...2)
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
            LabeledContent("Rabatt") {
                HStack {
                    NumberField("Rabatt", prompt: "optional", value: $input.draft.discountValue, fraction: 0...2)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    Picker("Rabattart", selection: $input.draft.discountKind) {
                        Text("%").tag(OfferDiscountKind.percent)
                        Text("€").tag(OfferDiscountKind.euro)
                    }
                    .labelsHidden().pickerStyle(.menu)
                }
            }
            ExpiryFields(expiry: $input.draft.expiry, title: "MHD des Angebots")
        }
    }

    private var horizonSection: some View {
        FoilSection {
            Stepper(value: $input.draft.horizonWeeks, in: OfferLimits.horizonWeeks) {
                Text("Kaufhorizont: \(CountText.weeks(input.draft.horizonWeeks))")
            }.foilControl()
            Toggle("Schnäppchenregel", isOn: $input.draft.bargainRule)
        } header: { SectionTitle("Bewertung") } footer: {
            Text("Der Bestand soll für den Kaufhorizont reichen. Mit der Schnäppchenregel kann ein Preis weit unter deinem Median auch dann zum Kauf raten, wenn der Bestand reicht. Sie ist standardmäßig aus.")
        }
    }

    // MARK: Result

    private func priceSection(_ a: PurchaseService.Assessed) -> some View {
        Group {
            if let p = a.price {
                FoilSection("Preisrechnung") {
                    LabeledContent("Ware", value: Fmt.euro(cents: p.goodsCents))
                    if p.discountCents > 0 { LabeledContent("Rabatt", value: "− " + Fmt.euro(cents: p.discountCents)) }
                    if p.shippingCents > 0 { LabeledContent("Versand", value: "+ " + Fmt.euro(cents: p.shippingCents)) }
                    LabeledContent("Du zahlst", value: Fmt.euro(cents: p.totalCents)).fontWeight(.semibold)
                    LabeledContent(unit == .gram ? "Je kg" : "Je Stück",
                                   value: Fmt.euro(p.perUnitCents * (unit == .gram ? 1000 : 1) / 100))
                }
            }
        }
    }

    private func actionsSection(_ a: PurchaseService.Assessed) -> some View {
        FoilSection {
            if let done = input.done {
                Label(doneText(done), systemImage: "checkmark.circle.fill").foregroundStyle(Color.positive)
            } else {
                if a.recommendedQuantity != nil {
                    Button("Auf die Einkaufsliste", systemImage: "cart.badge.plus") { perform { _ = try service.addToList(a); return .listed } }
                        .buttonStyle(FoilButtonStyle(kind: .primary, wide: true))
                    Button("Gekauft …", systemImage: "checkmark.circle") { boughtDraft = a.boughtDraft(existingProductID: input.draft.existingProductID) }
                        .buttonStyle(FoilButtonStyle(kind: .secondary, wide: true))
                }
                Button("Im Verlauf sichern", systemImage: "clock.arrow.circlepath") { perform { try service.saveEvaluation(a); return .saved } }
                    .buttonStyle(FoilButtonStyle(kind: .secondary, wide: true))
                Button("Nicht kaufen (verwerfen)", systemImage: "xmark.circle", role: .destructive) { perform { try service.skip(a); return .skipped } }
                    .buttonStyle(FoilButtonStyle(kind: .destructive, wide: true))
            }
        } header: { SectionTitle("Und jetzt?") } footer: {
            Text("Das Urteil ändert nichts am Bestand. Im Verlauf landet ein Angebot nur, wenn du es sicherst, kaufst oder verwirfst.")
        }
    }

    private func doneText(_ d: Done) -> String {
        switch d {
        case .saved: "Im Verlauf gesichert."
        case .listed: "Auf der Einkaufsliste."
        case .bought: "Gekauft und eingebucht."
        case .skipped: "Verworfen und im Verlauf vermerkt."
        }
    }

    private func perform(_ action: () throws -> Done) {
        do { input.done = try action() } catch { errorText = "Das hat nicht geklappt. Bitte versuche es noch einmal." }
    }
}
