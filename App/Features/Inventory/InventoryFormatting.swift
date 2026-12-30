import CarbStockCore
import SwiftUI

/// Locale-aware display helpers. Internally everything stays Int (base unit, cents) or Double (carbs).
enum Fmt {
    static func quantity(_ n: Int, unit: BaseUnit) -> String {
        "\(n.formatted()) \(unit == .gram ? "g" : "Stk")"
    }

    /// "¼ Portion", "1½ Portionen": the stock of a powder in quarter portions.
    static func portions(quarters: Int) -> String {
        "\(portionNumber(quarters: quarters)) \((1...4).contains(quarters) ? "Portion" : "Portionen")"
    }

    static func portionNumber(quarters: Int) -> String {
        let whole = quarters / 4, part = ["", "¼", "½", "¾"][quarters % 4]
        return quarters == 0 ? "0" : "\(whole > 0 ? whole.formatted() : "")\(part)"
    }

    static func grams(_ g: Double) -> String { "\(g.formatted(.number.precision(.fractionLength(0)))) g" }
    static func milligrams(_ mg: Double) -> String { "\(mg.formatted(.number.precision(.fractionLength(0)))) mg" }
    /// What is in an amount of a product: carbohydrates, or the sodium of a product without any.
    static func content(carbsG: Double, sodiumMg: Double?, carbFree: Bool) -> String {
        guard carbFree else { return "\(grams(carbsG)) Carbs" }
        return sodiumMg.map { "\(milligrams($0)) Natrium" } ?? "Natrium unbekannt"
    }

    static func euro(_ value: Double) -> String { value.formatted(.currency(code: "EUR")) }

    static func euro(cents: Int) -> String { euro(Double(cents) / 100) }

    static func date(_ day: CalendarDay) -> String { date(from: day).formatted(date: .abbreviated, time: .omitted) }

    static func date(from day: CalendarDay) -> Date {
        Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .now
    }

    static func today() -> CalendarDay { CalendarDay(Date.now, in: .current) }
}

extension ProductCategory {
    var title: String {
        switch self {
        case .gel: "Gel"
        case .drink: "Drink"
        case .bar: "Riegel"
        case .jelly: "Jelly"
        case .homemade: "Selbstgemacht"
        case .supplement: "Nahrungsergänzung"
        case .recovery: "Recovery"
        }
    }

    var symbol: String {
        switch self {
        case .gel: "drop.fill"
        case .drink: "waterbottle.fill"
        case .bar: "rectangle.fill"
        case .jelly: "circle.hexagongrid.fill"
        case .homemade: "house.fill"
        case .supplement: "pills.fill"
        case .recovery: "bolt.heart.fill"
        }
    }
}

extension BaseUnit {
    var title: String { self == .gram ? "Gramm (Pulver)" : "Stück" }
}

extension ExpiryBadge {
    /// Color is never the only signal: every status also has a symbol and text.
    var color: Color {
        switch status {
        case .expired, .red: Color.danger
        case .yellow: Color.warning
        case .green: Color.positive
        case .noExpiry: Color.muted
        }
    }
}

struct StatusLabel: View {
    let status: ExpiryBadge
    var body: some View {
        Label(status.text, systemImage: status.symbol)
            .foregroundStyle(status.color)
            .font(.foil(.subheadline))
    }
}

/// Form state shared by "Produkt anlegen" and "Charge hinzufügen".
struct BatchInput: Equatable {
    var quantity: Int?
    var priceEuro: Double?
    var hasExpiry = false
    var expiry = Calendar.current.date(byAdding: .month, value: 6, to: .now) ?? .now
    var purchase = Date.now
    var source = ""

    init() {}

    /// The stored values of a batch, to edit them (quantity stays empty: it comes from bookings).
    init(_ batch: Batch) {
        priceEuro = batch.totalPriceCents.map { Double($0) / 100 }
        if let day = batch.expiryDay.flatMap(CalendarDay.init(isoString:)) { hasExpiry = true; expiry = Fmt.date(from: day) }
        if let day = CalendarDay(isoString: batch.purchaseDay) { purchase = Fmt.date(from: day) }
        source = batch.source ?? ""
    }

    var priceCents: Int? { priceEuro.map { Int(($0 * 100).rounded()) } }
    var expiryDay: CalendarDay? { hasExpiry ? CalendarDay(expiry, in: .current) : nil }
    var purchaseDay: CalendarDay { CalendarDay(purchase, in: .current) }
}

struct BatchFieldsSection: View {
    @Binding var input: BatchInput
    let unit: BaseUnit
    var quantityRequired = true
    /// Editing a batch: no quantity field, the quantity is booked.
    var showsQuantity = true

    private var title: String {
        !showsQuantity ? "Kauf" : quantityRequired ? "Menge und Kauf" : "Erste Charge (optional)"
    }

    var body: some View {
        FoilSection(title) {
            if showsQuantity {
                let label = unit == .gram ? "Menge (g)" : "Menge (Stück)"
                LabeledContent(label) {
                    NumberField(label, prompt: quantityRequired ? "Pflicht" : "optional", value: $input.quantity)
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                }
            }
            LabeledContent("Gesamtpreis (€)") {
                NumberField("Gesamtpreis (€)", prompt: "optional", value: $input.priceEuro, fraction: 0...2)
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
            Toggle("Mit MHD", isOn: $input.hasExpiry)
            if input.hasExpiry { DatePicker("MHD", selection: $input.expiry, displayedComponents: .date).foilControl() }
            DatePicker("Kaufdatum", selection: $input.purchase, displayedComponents: .date).foilControl()
            LabeledTextField("Quelle", prompt: "z. B. Shop, Aktion", text: $input.source)
        }
    }
}
