import CarbStockCore
import SwiftData
import SwiftUI

/// "Produkt anlegen": product + first batch in one go (spec 4.1). "Produkt bearbeiten" is the same form without
/// the batch; batches are edited on their row in the product.
struct ProductFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var name = ""
    @State private var brand = ""
    @State private var flavor = ""
    @State private var packColor: PackColorChoice = .suggested
    @State private var flavorColor: PackColorChoice = .suggested
    /// Colours the last suggestion put in, so that the next one may replace them.
    @State private var suggestedColors: (pack: PackColor?, flavor: PackColor?)
    @Query(sort: [SortDescriptor(\Product.createdAt), SortDescriptor(\Product.name)]) private var products: [Product]
    @State private var hasCaffeine = false
    @State private var caffeine: Double?
    @State private var hasLactate = false
    @State private var category: ProductCategory = .gel
    /// A catalog entry without a known category was taken over: nothing is chosen yet.
    @State private var categoryMissing = false
    /// Something other than a gel that came with an amount keeps its field while it is edited.
    @State private var caffeineListed = false
    @State private var baseUnit: BaseUnit = .piece
    @State private var portion: Double?
    @State private var carbs: Double?
    @State private var sodium: Double?
    @State private var hasBicarbonate = false
    @State private var ratio: Double?
    @State private var batch = BatchInput()
    @State private var saveError: String?
    @State private var barcode: String
    @State private var saving = false
    /// After saving: the offer to contribute the new product to the shared catalog.
    @State private var offered: Product?
    private let unknownBarcode: Bool
    /// Picked in the catalog before the form opened.
    private let proposal: CatalogItem?
    private let editing: Product?
    /// What the form showed when it opened; anything else is input that must not get lost.
    @State private var initial: ProductDraft?
    @State private var askDiscard = false

    /// `barcode` is filled in when a scan opens the form.
    init(barcode: String = "", unknownBarcode: Bool = false, proposal: CatalogItem? = nil) {
        _barcode = State(initialValue: barcode)
        self.unknownBarcode = unknownBarcode
        self.proposal = proposal
        editing = nil
    }

    init(editing product: Product) {
        let d = ProductDraft(product)
        _name = State(initialValue: d.name)
        _brand = State(initialValue: d.brand)
        _flavor = State(initialValue: d.flavor)
        _packColor = State(initialValue: d.packColor)
        _flavorColor = State(initialValue: d.flavorColor)
        _hasCaffeine = State(initialValue: d.hasCaffeine)
        _caffeine = State(initialValue: d.caffeinePerPortionMg)
        _hasLactate = State(initialValue: d.hasLactate)
        _category = State(initialValue: d.category)
        _caffeineListed = State(initialValue: d.caffeinePerPortionMg != nil)
        _baseUnit = State(initialValue: d.baseUnit)
        _portion = State(initialValue: d.baseUnit == .gram ? d.portionAmount : nil)
        _carbs = State(initialValue: d.carbsPerPortionG)
        _sodium = State(initialValue: d.sodiumPerPortionMg)
        _hasBicarbonate = State(initialValue: d.hasBicarbonate)
        _ratio = State(initialValue: d.glucoseFructoseRatio)
        _barcode = State(initialValue: d.barcode)
        unknownBarcode = false
        proposal = nil
        editing = product
    }

    private var hasChanges: Bool { initial.map { $0 != draft } ?? false }

    private var draft: ProductDraft {
        var d = ProductDraft()
        d.name = name; d.brand = brand; d.flavor = flavor; d.hasCaffeine = hasCaffeine; d.caffeinePerPortionMg = caffeine; d.hasLactate = hasLactate; d.category = category; d.baseUnit = baseUnit
        d.categoryMissing = categoryMissing
        d.portionAmount = portion ?? 0
        d.carbsPerPortionG = carbs
        d.sodiumPerPortionMg = sodium
        d.hasBicarbonate = hasBicarbonate
        d.glucoseFructoseRatio = ratio
        d.quantity = batch.quantity ?? 0
        d.totalPriceCents = batch.priceCents
        d.expiry = batch.expiryDay
        d.purchaseDay = batch.purchaseDay
        d.source = batch.source
        d.barcode = barcode
        d.packColor = packColor
        d.flavorColor = flavorColor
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

    /// The offer after saving (only with a barcode and a usable iCloud account): voluntary, "Fertig" closes without sending.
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
        let unitLocked = editing.map { InventoryService(context: context).hasBookings($0) } ?? false
        return ScrollViewReader { proxy in Form {
            ProductBarcodeSection(
                barcode: $barcode, unknownBarcode: unknownBarcode,
                owners: InventoryService(context: context).barcodeOwners(barcode, except: editing).map(\.displayName),
                baseUnit: baseUnit,
                canChangeUnit: !unitLocked,
                apply: { fill in
                    apply(fill)
                    // The confirmation stands in the barcode section, above the suggestion that was just tapped: bring it
                    // into view. After this update, when the suggestion has left the list.
                    Task { @MainActor in withAnimation { proxy.scrollTo(ProductBarcodeSection.topID, anchor: .top) } }
                },
                proposal: proposal,
                suggestionArrived: {
                    // The suggestion stands below the fold, with its button: bring it into view once the catalog sheet
                    // has left and the new rows are there.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(400))
                        withAnimation(reduceMotion ? nil : .default) {
                            proxy.scrollTo(ProductBarcodeSection.suggestionEndID, anchor: .bottom)
                        }
                    }
                })
            FoilSection("Produkt") {
                LabeledTextField("Name", prompt: "Pflicht", text: $name, missing: name.isEmpty)
                LabeledTextField("Marke", prompt: "optional", text: $brand)
                LabeledTextField("Geschmack", prompt: "optional", text: $flavor)
                Picker("Kategorie", selection: Binding<ProductCategory?>(
                    get: { categoryMissing ? nil : category },
                    set: {
                        guard let chosen = $0 else { return }
                        (category, categoryMissing) = (chosen, false)
                        if caffeine != nil { caffeineListed = true }
                    })) {
                    if categoryMissing { Text("Bitte wählen").tag(ProductCategory?.none) }
                    ForEach(ProductCategory.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                }
                CaffeineFields(category: categoryMissing ? nil : category, hasCaffeine: $hasCaffeine, amount: $caffeine,
                               listed: caffeineListed)
                if category == .gel && !categoryMissing {
                    Toggle("Mit Laktat", isOn: $hasLactate)
                }
                Picker("Basiseinheit", selection: $baseUnit) {
                    ForEach(BaseUnit.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .disabled(unitLocked)
                if unitLocked {
                    Text("Die Basiseinheit steht fest, weil schon Mengen gebucht sind.")
                        .font(.foil(.footnote)).foregroundStyle(Color.muted)
                }
                if baseUnit == .gram {
                    LabeledContent("Portionsgröße (g)") {
                        NumberField("Portionsgröße (g)", prompt: "z. B. 40", value: $portion)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                }
                let carbsLabel = baseUnit == .gram ? "Carbs je Portion (g)" : "Carbs je Stück (g)"
                LabeledContent(carbsLabel) {
                    NumberField(carbsLabel, prompt: "z. B. 25", value: $carbs)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                SodiumFields(sodium: $sodium, hasBicarbonate: $hasBicarbonate, unit: baseUnit)
                LabeledContent("Fruktose je 1 Glukose") {
                    NumberField("Fruktose je 1 Glukose", prompt: "optional, z. B. 0,8", value: $ratio)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
            }
            PackColorSection(
                packColor: $packColor, flavorColor: $flavorColor, category: category, flavor: Flavor.normalised(flavor),
                current: (editing?.packColor, editing?.flavorColor),
                index: editing.flatMap { product in products.firstIndex { $0.id == product.id } } ?? products.count)
            if editing == nil { BatchFieldsSection(input: $batch, unit: baseUnit, quantityRequired: false) }
            let problems = draft.problems
            if !problems.isEmpty, hasChanges {
                FoilSection("Noch nötig") {
                    ForEach(problems, id: \.self) { Label($0.message, systemImage: "exclamationmark.circle") }
                }
            }
            if let saveError { FoilSection { Text(saveError).foregroundStyle(Color.danger) } }
        } }
        .keyboardDoneToolbar()
        .foilScreen()
        .navigationTitle(editing == nil ? "Produkt anlegen" : "Produkt bearbeiten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // A symbol, as usual for sheets in iOS; a text button leaves too little room and the title "Produkt anlegen" is cut off.
            ToolbarItem(placement: .cancellationAction) {
                Button("Abbrechen", systemImage: "xmark", role: .cancel) {
                    if hasChanges { askDiscard = true } else { dismiss() }
                }.labelStyle(.iconOnly)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern") { save() }.disabled(!draft.problems.isEmpty || saving)
            }
        }
        .onAppear { if initial == nil { initial = draft } }
        .discardGuard(hasChanges, asking: $askDiscard) { dismiss() }
    }

    /// A confirmed suggestion: only the fields the entry says something about.
    private func apply(_ fill: SuggestionFill) {
        if let value = fill.name { name = value }
        if let value = fill.brand { brand = value }
        if let value = fill.flavor { flavor = value }
        if let value = fill.portion { portion = value }
        if let value = fill.carbs { carbs = value }
        if let value = fill.sodium { sodium = value }
        if let value = fill.bicarbonate { hasBicarbonate = value }
        if let value = fill.category { (category, categoryMissing) = (value, false) }
        if fill.categoryOpen { categoryMissing = true }
        if let value = fill.baseUnit { baseUnit = value }
        if let value = fill.hasCaffeine { hasCaffeine = value }
        if let value = fill.caffeine { (caffeine, caffeineListed) = (value, value > 0) }
        if let value = fill.barcode, barcode.isEmpty { barcode = value }
        packColor = packColor.takingOver(fill.packColor, previous: suggestedColors.pack,
                                         unset: initial?.packColor ?? .suggested)
        flavorColor = flavorColor.takingOver(fill.flavorColor, previous: suggestedColors.flavor,
                                             unset: initial?.flavorColor ?? .suggested)
        suggestedColors = (fill.packColor, fill.flavorColor)
    }

    private func save() {
        do {
            if let editing {
                try InventoryService(context: context).update(editing, with: draft)
                return dismiss()
            }
            let product = try InventoryService(context: context).createProduct(draft)
            guard product.barcode != nil, let submitter = CatalogAccess.submitter else { return dismiss() }
            saving = true
            Task {
                // Only offered when contributing would work right now; otherwise back to the inventory as before.
                if await submitter.account() == .available { offered = product } else { dismiss() }
            }
        } catch {
            saveError = "Das Produkt konnte nicht gesichert werden."
        }
    }
}

/// The caffeine switch of a gel and the amount, in the product form and for a new product at the purchase. Other
/// categories have no switch; their field shows when there is an amount to see or correct.
struct CaffeineFields: View {
    /// `nil` = not chosen yet.
    let category: ProductCategory?
    @Binding var hasCaffeine: Bool
    @Binding var amount: Double?
    var listed = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if category == .gel { Toggle("Mit Koffein", isOn: $hasCaffeine) }
        if category == .gel ? hasCaffeine : listed || (amount ?? 0) > 0 {
            let label = "Koffein je Portion (mg)"
            let field = NumberField(label, prompt: "optional", value: $amount).keyboardType(.decimalPad)
            if typeSize.isAccessibilitySize {
                // Large type: the field gets its own line, beside the label it has no room.
                VStack(alignment: .leading) {
                    Text(label)
                    field
                }
            } else {
                // The field takes only the width of its value, so the label is not cut off.
                LabeledContent {
                    field.multilineTextAlignment(.trailing).frame(maxWidth: 100)
                } label: {
                    Text(label)
                }
            }
        }
    }
}

/// Sodium and bicarbonate, in the product form and for a new product at the purchase.
struct SodiumFields: View {
    @Binding var sodium: Double?
    @Binding var hasBicarbonate: Bool
    let unit: BaseUnit

    var body: some View {
        // Short: a longer label is cut off next to the value.
        let label = "Natrium (mg)"
        LabeledContent(label) {
            NumberField(label, prompt: "optional", value: $sodium)
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
        }
        Toggle("Natriumbikarbonat (Bicarb)", isOn: $hasBicarbonate)
        Text("Natrium je \(unit == .gram ? "Portion" : "Stück"): leer heißt unbekannt, 0 mg heißt ohne Elektrolyte. Kapseln ohne Kohlenhydrate bekommen bei Carbs eine 0.")
            .font(.foil(.footnote)).foregroundStyle(Color.muted)
    }
}
