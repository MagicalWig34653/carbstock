import CarbStockCore
import SwiftUI

/// Barcode im Formular „Produkt anlegen“: Nummer, Scannen, Hinweis bei doppeltem Code und der Abruf bei
/// Open Food Facts. Der Abruf läuft nur auf Knopfdruck; ins Formular kommt erst, was bestätigt wurde.
struct ProductBarcodeSection: View {
    @Binding var barcode: String
    /// Der Code kam vom Scan und ist noch keinem Produkt zugeordnet.
    var unknownBarcode = false
    /// Namen der Produkte, die den Code schon tragen.
    let owners: [String]
    let baseUnit: BaseUnit
    var canChangeUnit = false
    let apply: (SuggestionFill) -> Void
    /// An entry picked on the inventory screen: shown like one picked here.
    var proposal: CatalogItem?
    /// An entry picked in the catalog stands below the fold; the form brings it into view.
    var suggestionArrived: () -> Void = {}

    /// The first row of the section, to scroll back to.
    static let topID = "barcodeSectionTop"
    /// The last button of a suggestion, to scroll down to.
    static let suggestionEndID = "suggestionEnd"

    @State private var lookup = ProductLookupModel()
    @State private var scanning = false
    @State private var applied: String?
    @State private var browsing = false
    @State private var proposalShown = false
    /// The suggestion came from the lookup button, not from browsing: only then that button carries a check afterwards.
    @State private var lookedUp = false
    /// The barcode a taken-over entry filled in: that change must not clear the confirmation again.
    @State private var filledBarcode: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var code: Barcode? { try? Barcode(barcode) }

    /// Searching, then a check or a cross; the running seam sits in the status row below.
    private var lookupSymbol: String {
        switch lookup.state {
        case .idle: applied != nil && lookedUp ? "checkmark" : "magnifyingglass"
        case .loading: "ellipsis"
        case .found: "checkmark"
        case .notFound, .unavailable, .openFoodFactsUnavailable: "xmark"
        }
    }
    private var canLookUp: Bool { code != nil && lookup.state != .loading }

    var body: some View {
        FoilSection {
            LabeledTextField("Barcode", prompt: "optional", text: $barcode)
                .keyboardType(.numberPad)
                .accessibilityIdentifier("productBarcode")
                .id(Self.topID)
                .onAppear {
                    guard let proposal, !proposalShown else { return }
                    proposalShown = true
                    lookup.propose(proposal)
                    suggestionArrived()
                }
                .onChange(of: barcode) {
                    if barcode == filledBarcode {
                        filledBarcode = nil
                        return
                    }
                    lookup.reset()
                    applied = nil
                }
            Button("Mit der Kamera scannen", systemImage: "barcode.viewfinder") { scanning = true }
                // On the button: on the section a sheet would hang on every row and close the form.
                .sheet(isPresented: $scanning) {
                    BarcodeScanView(submitLabel: "Übernehmen") { found in
                        barcode = found.digits
                        scanning = false
                    }
                }
            Button("Im Katalog stöbern", systemImage: "books.vertical") {
                KeyboardDismiss.now()
                browsing = true
            }
            .accessibilityIdentifier("formBrowseCatalog")
            .sheet(isPresented: $browsing) {
                CatalogBrowseView(pick: { item in
                    lookup.propose(item)
                    applied = nil
                    lookedUp = false
                    browsing = false
                    suggestionArrived()
                }, byHand: { browsing = false })
            }
            if !owners.isEmpty {
                HintLabel("Dieser Barcode steht schon an \(Self.list(owners)). Du kannst trotzdem sichern.",
                          systemImage: "square.on.square")
            } else if unknownBarcode, code != nil {
                Text("Noch kein Produkt mit diesem Barcode.").foregroundStyle(Color.muted)
            }
            Button {
                guard let code else { return }
                KeyboardDismiss.now()
                applied = nil
                lookedUp = true
                Task { await lookup.lookUp(code) }
            } label: {
                Label {
                    Text("Im Katalog und bei Open Food Facts nachschlagen")
                } icon: {
                    Image(systemName: lookupSymbol)
                        .contentTransition(.symbolEffect(.replace))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: lookupSymbol)
                }
            }
            .disabled(!canLookUp)
            // In ink like the other controls. Disabled (no valid barcode, while loading) text and symbol are greyed
            // explicitly, else the button looks tappable.
            .foregroundStyle(canLookUp ? AnyShapeStyle(Color.ink) : AnyShapeStyle(Color(.tertiaryLabel)))
            status
        } header: {
            SectionTitle("Barcode")
        } footer: {
            Text("Nur auf Knopfdruck. Beim Stöbern lädt die App den gemeinsamen Katalog und sucht auf deinem iPhone. Beim Nachschlagen fragt sie ihn und dann openfoodfacts.org, dabei geht allein die Barcode-Nummer hinaus.")
        }
        if case .found(let suggestion) = lookup.state { suggestionSection(suggestion) }
    }

    @ViewBuilder private var status: some View {
        switch lookup.state {
        case .loading:
            HStack(spacing: 8) {
                SeamProgress()
                Text("Frage Katalog und Open Food Facts …")
            }
        case .notFound:
            Label("Nicht gefunden. Trag die Werte von Hand ein.", systemImage: "questionmark.circle")
        case .unavailable:
            HintLabel("Katalog und Open Food Facts sind gerade nicht erreichbar. Trag die Werte von Hand ein oder versuch es später noch einmal.",
                      systemImage: "wifi.exclamationmark")
        case .openFoodFactsUnavailable:
            HintLabel("Nicht im Katalog, und Open Food Facts ist gerade nicht erreichbar. Trag die Werte von Hand ein oder versuch es später noch einmal.",
                      systemImage: "wifi.exclamationmark")
        case .idle:
            if let applied { Label(applied, systemImage: "checkmark.circle") }
        case .found:
            EmptyView()
        }
    }

    private func suggestionSection(_ suggestion: ProductSuggestion) -> some View {
        let fromCatalog = lookup.origin == .catalog
        var taken = SuggestionFill(suggestion, baseUnit: baseUnit, canChangeUnit: canChangeUnit)
        taken.categoryOpen = fromCatalog && taken.category == nil
        let fill = taken
        return FoilSection {
            if let name = suggestion.name { row("Name", name) }
            if let brand = suggestion.brand { row("Marke", brand) }
            if let flavor = suggestion.flavor { row("Geschmack", flavor) }
            if let size = suggestion.sizeText { row("Packung", size) }
            row("Kohlenhydrate", Self.carbsText(suggestion))
            if let protein = suggestion.proteinPerPortionG { row("Eiweiß", Self.grams(protein)) }
            if let caffeine = suggestion.caffeinePerPortionMg { row("Koffein", caffeine > 0 ? Self.milligrams(caffeine) : "ohne") }
            if let sodium = suggestion.sodiumPerPortionMg { row("Natrium", Self.milligrams(sodium)) }
            if let category = suggestion.category { row("Kategorie", category.title) }
            // An entry without a category this version knows is not passed off as a gel.
            else if fromCatalog { row("Kategorie", "Unbekannt, bitte selbst wählen") }
            if suggestion.hasBicarbonate == true { row("Bicarb", "Ja") }
            // Herkunft und Bestätigungen vor den Knöpfen: Wer übernimmt, hat sie gesehen.
            if fromCatalog, suggestion.confirmations != nil {
                Label(Self.confirmationsText(suggestion), systemImage: "person.2")
                    .font(.foil(.footnote)).foregroundStyle(Color.muted)
            }
            Button("Vorschlag übernehmen", systemImage: "checkmark.circle.fill") {
                if barcode.isEmpty { filledBarcode = fill.barcode }
                apply(fill)
                lookup.reset()
                applied = Self.appliedText(fill)
            }
            Button("Verwerfen", systemImage: "xmark.circle") { lookup.reset() }
                .id(Self.suggestionEndID)
        } header: {
            SectionTitle(fromCatalog ? "Vorschlag aus dem gemeinsamen Katalog, noch nicht übernommen"
                             : "Vorschlag von Open Food Facts, noch nicht übernommen")
        } footer: {
            if lookup.origin == .catalog {
                Text("Aus dem gemeinsamen Katalog: vom Entwickler geprüft, trotzdem möglicherweise falsch. Bitte mit der Packung vergleichen.")
            } else {
                Text("Daten von Open Food Facts (openfoodfacts.org, ODbL), von Freiwilligen gepflegt und teils falsch. Bitte mit der Packung vergleichen.")
            }
        }
    }

    /// Titel über dem Wert: bleibt auch bei großer Schrift lesbar.
    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.foil(.footnote)).foregroundStyle(Color.muted)
            Text(value)
        }
        .accessibilityElement(children: .contain)
    }

    static func grams(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "de_DE"))) + " g"
    }

    static func milligrams(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "de_DE"))) + " mg"
    }

    static func carbsText(_ s: ProductSuggestion) -> String {
        let g = grams
        guard let portion = s.carbsPerPortionG else {
            return s.carbsPer100.map { "\(g($0)) je 100 g" } ?? "Keine Angabe, bitte von Hand eintragen"
        }
        if s.portionUnit == .piece { return "\(g(portion)) je Stück" }
        var text = "\(g(portion)) je Portion"
        if let size = s.portionAmount { text += " (\(g(size)))" }
        if s.carbsAreComputed, let per100 = s.carbsPer100 { text += ", berechnet aus \(g(per100)) je 100 g" }
        return text
    }

    /// Katalog: wie viele Personen die Angabe teilen. Veröffentlicht ist nur, was der Entwickler geprüft hat.
    static func confirmationsText(_ s: ProductSuggestion) -> String {
        let n = s.confirmations ?? 1
        return n == 1 ? "Vom Entwickler geprüft" : "Von \(n) Personen bestätigt, vom Entwickler geprüft"
    }

    /// Rückmeldung nach „Vorschlag übernehmen“ mit den übernommenen Werten.
    static func appliedText(_ fill: SuggestionFill) -> String {
        var values = [fill.name, fill.brand, fill.flavor].compactMap { $0 }.map { "„\($0)“" }
        if let portion = fill.portion { values.append("Portion \(grams(portion))") }
        if let carbs = fill.carbs { values.append("\(grams(carbs)) Kohlenhydrate") }
        if let sodium = fill.sodium { values.append("\(milligrams(sodium)) Natrium") }
        if fill.bicarbonate == true { values.append("Bicarb") }
        if let caffeine = fill.caffeine { values.append(caffeine > 0 ? "\(milligrams(caffeine)) Koffein" : "ohne Koffein") }
        let list = values.isEmpty ? "" : " " + values.joined(separator: ", ") + "."
        let next = fill.carbs == nil ? "Kohlenhydrate bitte von Hand eintragen." : "Bitte mit der Packung vergleichen."
        return "Vorschlag übernommen:\(list) \(next)" + (fill.categoryOpen ? " Bitte noch die Kategorie wählen." : "")
    }

    static func list(_ names: [String]) -> String {
        names.map { "„\($0)“" }.formatted(.list(type: .and).locale(Locale(identifier: "de_DE")))
    }
}

/// Hinweiszeile: farbiges Symbol, Text in Schriftfarbe (farbiger Text sähe in Formularen wie ein Knopf aus).
struct HintLabel: View {
    let text: String
    let systemImage: String

    init(_ text: String, systemImage: String) {
        self.text = text
        self.systemImage = systemImage
    }

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: systemImage).foregroundStyle(Color.warning) }
    }
}
