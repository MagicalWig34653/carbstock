import CarbStockCore
import SwiftData
import SwiftUI

/// "Produkt anlegen": product + first batch in one go (spec 4.1).
struct ProductFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var brand = ""
    @State private var flavor = ""
    @State private var hasCaffeine = false
    @State private var hasLactate = false
    @State private var category: ProductCategory = .gel
    @State private var baseUnit: BaseUnit = .piece
    @State private var portion: Double?
    @State private var carbs: Double?
    @State private var ratio: Double?
    @State private var batch = BatchInput()
    @State private var saveError: String?
    @State private var barcode: String
    @State private var saving = false
    /// Nach dem Sichern: Angebot, das neue Produkt zum gemeinsamen Katalog beizutragen.
    @State private var offered: Product?
    private let unknownBarcode: Bool

    /// `barcode` kommt vorbelegt, wenn das Formular aus einem Scan geöffnet wird.
    init(barcode: String = "", unknownBarcode: Bool = false) {
        _barcode = State(initialValue: barcode)
        self.unknownBarcode = unknownBarcode
    }

    private var draft: ProductDraft {
        var d = ProductDraft()
        d.name = name; d.brand = brand; d.flavor = flavor; d.hasCaffeine = hasCaffeine; d.hasLactate = hasLactate; d.category = category; d.baseUnit = baseUnit
        d.portionAmount = portion ?? 0
        d.carbsPerPortionG = carbs ?? 0
        d.glucoseFructoseRatio = ratio
        d.quantity = batch.quantity ?? 0
        d.totalPriceCents = batch.priceCents
        d.expiry = batch.expiryDay
        d.purchaseDay = batch.purchaseDay
        d.source = batch.source
        d.barcode = barcode
        return d
    }

    var body: some View {
        NavigationStack {
            if let offered, let submitter = CatalogAccess.submitter {
                savedOffer(offered, submitter)
            } else {
                form
            }
        }
    }

    /// Angebot nach dem Sichern (nur mit Barcode und nutzbarem iCloud-Konto): freiwillig, „Fertig“ schließt ohne Senden.
    private func savedOffer(_ product: Product, _ submitter: any CatalogSubmitting) -> some View {
        Form {
            FoilSection { Label("„\(product.name)“ ist gesichert.", systemImage: "checkmark.circle.fill") }
            CatalogContributionSection(
                product: product.info, submitter: submitter,
                intro: "Magst du die Produktdaten mit anderen teilen? Dann finden sie das Produkt beim Scannen schneller.",
                record: { sent in try InventoryService(context: context).recordCatalogContribution(sent, on: product) })
        }
        .foilScreen()
        .navigationTitle("Gesichert")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
        }
    }

    private var form: some View {
        Form {
            ProductBarcodeSection(
                barcode: $barcode, unknownBarcode: unknownBarcode,
                owners: InventoryService(context: context).barcodeOwners(barcode, except: nil).map(\.displayName),
                baseUnit: baseUnit, apply: apply)
            FoilSection("Produkt") {
                TextField("Name (Pflicht)", text: $name).seamField(missing: name.isEmpty)
                TextField("Marke (optional)", text: $brand).seamField()
                TextField("Geschmack (optional)", text: $flavor).seamField()
                Picker("Kategorie", selection: $category) {
                    ForEach(ProductCategory.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if category == .gel {
                    Toggle("Mit Koffein", isOn: $hasCaffeine)
                    Toggle("Mit Laktat", isOn: $hasLactate)
                }
                Picker("Basiseinheit", selection: $baseUnit) {
                    ForEach(BaseUnit.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if baseUnit == .gram {
                    LabeledContent("Portionsgröße (g)") {
                        TextField("z. B. 40", value: $portion, format: .number).seamField()
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                }
                LabeledContent(baseUnit == .gram ? "Carbs je Portion (g)" : "Carbs je Stück (g)") {
                    TextField("z. B. 25", value: $carbs, format: .number).seamField()
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                LabeledContent("Fruktose je 1 Glukose") {
                    TextField("optional, z. B. 0,8", value: $ratio, format: .number).seamField()
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
            }
            BatchFieldsSection(input: $batch, unit: baseUnit, quantityRequired: false)
            let problems = draft.problems
            if !problems.isEmpty, hasInput {
                FoilSection("Noch nötig") {
                    ForEach(problems, id: \.self) { Label($0.message, systemImage: "exclamationmark.circle") }
                }
            }
            if let saveError { FoilSection { Text(saveError).foregroundStyle(Color.danger) } }
        }
        .keyboardDoneToolbar()
        .foilScreen()
        .navigationTitle("Produkt anlegen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Als Symbol (iOS-Standard für Blätter), sonst bleibt für „Produkt anlegen“ zu wenig Platz und der Titel wird gekürzt.
            ToolbarItem(placement: .cancellationAction) {
                Button("Abbrechen", systemImage: "xmark", role: .cancel) { dismiss() }.labelStyle(.iconOnly)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern") { save() }.disabled(!draft.problems.isEmpty || saving)
            }
        }
    }

    private var hasInput: Bool { !name.isEmpty || !barcode.isEmpty || carbs != nil || batch.quantity != nil }

    /// Bestätigter Vorschlag: nur die Felder, zu denen der Eintrag etwas sagt.
    private func apply(_ fill: SuggestionFill) {
        if let value = fill.name { name = value }
        if let value = fill.brand { brand = value }
        if let value = fill.portion { portion = value }
        if let value = fill.carbs { carbs = value }
    }

    private func save() {
        do {
            let product = try InventoryService(context: context).createProduct(draft)
            guard product.barcode != nil, let submitter = CatalogAccess.submitter else { return dismiss() }
            saving = true
            Task {
                // Nur anbieten, wenn Beitragen gerade gehen würde; sonst wie bisher zurück zum Bestand.
                if await submitter.account() == .available { offered = product } else { dismiss() }
            }
        } catch {
            saveError = "Das Produkt konnte nicht gesichert werden."
        }
    }
}
