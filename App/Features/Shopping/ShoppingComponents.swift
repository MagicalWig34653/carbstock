import CarbStockCore
import SwiftUI

// Gemeinsame Bausteine des Tabs „Einkauf“: Produktfelder, MHD-Feld, Urteil und Begründungszeilen.

extension VerdictTone {
    /// Farbe unterstützt nur; Titel und Symbol tragen das Urteil.
    /// Stamp foil behind dark print, the same in both appearances.
    var stampFill: Color {
        switch self {
        case .buy: Color(hex: 0x3fe08a)
        case .partial: Color(hex: 0xffa24d)
        case .dontBuy: Color(hex: 0xff7d92)
        case .unknown: Color(hex: 0xc0c0cb)
        }
    }

    var color: Color {
        switch self {
        case .buy: Color.positive
        case .partial: Color.warning
        case .dontBuy: Color.danger
        case .unknown: Color.muted
        }
    }
}

extension UserDecision {
    var color: Color {
        switch self {
        case .none: Color.muted
        case .bought: Color.positive
        case .skipped: Color.warning
        }
    }
}

/// Eingabefelder „Neues Produkt“ (Name, Kategorie, Einheit, Carbs je Portion …) für Entscheider und Gekauft-Dialog.
struct NewProductFields: View {
    @Binding var draft: ProductDraft

    var body: some View {
        LabeledTextField("Name", prompt: "Pflicht", text: $draft.name, missing: draft.name.isEmpty)
        LabeledTextField("Marke", prompt: "optional", text: $draft.brand)
        LabeledTextField("Geschmack", prompt: "optional", text: $draft.flavor)
        Picker("Kategorie", selection: $draft.category) {
            ForEach(ProductCategory.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        if draft.category == .gel {
            Toggle("Mit Koffein", isOn: $draft.hasCaffeine)
            Toggle("Mit Laktat", isOn: $draft.hasLactate)
        }
        Picker("Basiseinheit", selection: $draft.baseUnit) {
            ForEach(BaseUnit.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        if draft.baseUnit == .gram {
            LabeledContent("Portionsgröße (g)") {
                NumberField("Portionsgröße (g)", prompt: "z. B. 40", value: positive($draft.portionAmount))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
        }
        let carbsLabel = draft.baseUnit == .gram ? "Carbs je Portion (g)" : "Carbs je Stück (g)"
        LabeledContent(carbsLabel) {
            NumberField(carbsLabel, prompt: "z. B. 25", value: $draft.carbsPerPortionG)
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
        }
        SodiumFields(sodium: $draft.sodiumPerPortionMg, hasBicarbonate: $draft.hasBicarbonate, unit: draft.baseUnit)
        LabeledContent("Fruktose je 1 Glukose") {
            NumberField("Fruktose je 1 Glukose", prompt: "optional, z. B. 0,8", value: $draft.glucoseFructoseRatio)
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
        }
    }

    /// Das Formular arbeitet mit „leer = 0“, die Felder zeigen dann den Platzhalter.
    private func positive(_ b: Binding<Double>) -> Binding<Double?> {
        Binding(get: { b.wrappedValue > 0 ? b.wrappedValue : nil }, set: { b.wrappedValue = $0 ?? 0 })
    }
}

/// „Mit MHD“ + Datum, gebunden an einen optionalen Kalendertag.
struct ExpiryFields: View {
    @Binding var expiry: CalendarDay?
    var title = "Mit MHD"

    var body: some View {
        Toggle(title, isOn: Binding(
            get: { expiry != nil },
            set: { expiry = $0 ? (expiry ?? Fmt.today().adding(months: 12)) : nil }))
        if let current = expiry {
            DatePicker("MHD", selection: Binding(
                get: { Fmt.date(from: current) },
                set: { expiry = CalendarDay($0, in: .current) }), displayedComponents: .date).foilControl()
        }
    }
}

/// Urteil mit Titel, Symbol und Begründungszeilen (je Zeile Regelnummer und Zahlen, AC-K7).
struct OutcomeSections: View {
    let outcome: PurchaseOutcome
    var pricePer100g: Double?

    var body: some View {
        FoilSection {
            VStack(alignment: .leading, spacing: 6) {
                Label(outcome.title, systemImage: outcome.symbol)
                    .font(.foil(.title))
                    .foregroundStyle(Color(hex: 0x15151a))
                    .padding(.horizontal, 18).padding(.vertical, 14)
                    .background(outcome.tone.stampFill)
                    .clipShape(Serrated(teeth: 15, depth: 5))
                    .stamp(outcome.title)
                    .padding(.vertical, 6)
                if let detail = outcome.detail { Text(detail).font(.foil(.subheadline)).foregroundStyle(Color.muted) }
                if let pricePer100g {
                    Text("\(Fmt.euro(pricePer100g)) je 100 g Carbs").font(.foil(.headline)).monospacedDigit()
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        } header: { SectionTitle("Urteil") }
        FoilSection("Begründung") {
            ForEach(outcome.lines) { ReasonRow(line: $0) }
        }
    }
}

struct ReasonRow: View {
    let line: ReasonLine

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(line.rule).font(.foil(.caption))
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Color.fill, in: .capsule)
                Text(line.title).font(.foil(.subheadline))
            }
            Text(line.text).font(.foil(.subheadline)).foregroundStyle(Color.muted)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Regel \(line.rule), \(line.title). \(line.text)")
    }
}
