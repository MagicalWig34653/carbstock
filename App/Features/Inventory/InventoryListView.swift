import CarbStockCore
import SwiftData
import SwiftUI

struct InventoryListView: View {
    let syncMode: Stores.SyncMode
    @Environment(\.modelContext) private var context
    @Query(sort: \Product.name) private var products: [Product]

    @State private var filter = InventoryFilter()
    @State private var newProduct: NewProduct?
    @State private var browsing = false
    /// What the catalog was left with; the form opens once its sheet is gone.
    @State private var afterBrowsing: NewProduct?
    @State private var showingHelper = false
    @State private var showingSettings = false
    @State private var errorText: String?
    @State private var scanning = false
    /// Ergebnis eines Scans; geöffnet, sobald das Blatt zu ist.
    @State private var scannedProduct: Product?
    @State private var openedProduct: Product?
    @Namespace private var zoom
    @Namespace private var chipSpace
    @AppStorage(InventoryLayout.key) private var layout = InventoryLayout.tiles
    @AppStorage(InventoryGrouping.key) private var grouping = InventoryGrouping.category
    @State private var collapsed: Set<String> = []
    @State private var adjusting: Product?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The line above the list: how much is in the products shown.
    static func headline(for rows: [ProductSummary]) -> String {
        let count = CountText.products(rows.count)
        // Non-breaking space: number and unit stay together at large text sizes.
        func joined(_ amount: String) -> String { amount.replacingOccurrences(of: " ", with: "\u{00a0}") }
        guard !rows.isEmpty, rows.allSatisfy(\.isCarbFree) else {
            return "\(count) mit \(joined(Fmt.grams(rows.reduce(0) { $0 + $1.carbsTotalG }))) Carbs"
        }
        let known = rows.compactMap(\.sodiumTotalMg)
        if known.isEmpty { return "\(count), Natrium unbekannt" }
        let atLeast = known.count < rows.count ? "mindestens " : ""
        return "\(count) mit \(atLeast)\(joined(Fmt.milligrams(known.reduce(0, +)))) Natrium"
    }

    var body: some View {
        let service = InventoryService(context: context)
        let ledger = service.ledger()
        let summaries = products.map { ($0, service.summary(of: $0, ledger: ledger)) }
        let today = Fmt.today()
        let visible = InventoryList.apply(filter, to: summaries.map(\.1), today: today)
        let byID = Dictionary(uniqueKeysWithValues: summaries.map { ($0.1.id, $0.0) })
        NavigationStack {
            Group {
                switch InventoryList.emptyState(filter, in: summaries.map(\.1), today: today) {
                case .noStock:
                    ContentUnavailableView {
                        FoilEmptyLabel("Noch kein Vorrat")
                    } description: {
                        Text("Lege dein erstes Gel, Pulver oder deinen ersten Riegel an.").font(.foil(.subheadline))
                    } actions: {
                        Button("Produkt anlegen") { newProduct = NewProduct() }.buttonStyle(.foilPrimary)
                        catalogButton
                    }
                case .noSearchResults:
                    ScrollingState {
                        ContentUnavailableView {
                            FoilEmptyLabel("Keine Treffer für „\(filter.search)“")
                        } description: {
                            Text("Prüfe die Schreibweise, die Kategorie oben oder such etwas anderes.").font(.foil(.subheadline))
                        }
                    }
                case .allArchived:
                    ScrollingState {
                        ContentUnavailableView {
                            FoilEmptyLabel("Alle Produkte archiviert")
                        } description: {
                            Text("Archivierte Produkte stehen im Archiv und lassen sich wiederherstellen.").font(.foil(.subheadline))
                        } actions: {
                            Button("Archiv anzeigen") { filter.mode = .archive }.buttonStyle(.foilPrimary)
                        }
                    }
                case .filtered:
                    ScrollingState {
                        ContentUnavailableView {
                            FoilEmptyLabel("Keine passenden Produkte")
                        } description: {
                            Text("Der gewählte Filter blendet gerade alles aus.").font(.foil(.subheadline))
                        } actions: {
                            Button("Filter zurücksetzen") { filter.category = nil; filter.mode = .all }
                                .buttonStyle(.foilPrimary)
                        }
                    }
                case nil:
                    List {
                        VStack(alignment: .leading) {
                            Text(Self.headline(for: visible))
                                .foregroundStyle(Color.muted)
                        }
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        catalogButton
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        ForEach(grouping.groups(visible)) { group in
                            // A search shows its hits, also those of folded groups.
                            let folded = collapsed.contains(group.id) && filter.search.isEmpty
                            if group.title != nil {
                                InventoryGroupHeader(group: group, isCollapsed: folded) {
                                    withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) {
                                        collapsed.formSymmetricDifference([group.id])
                                    }
                                }
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 0, trailing: 16))
                            }
                            if !folded {
                                if layout == .tiles {
                                    tiles(group.rows, byID: byID, today: today)
                                } else {
                                    ForEach(group.rows) { row in
                                        if let product = byID[row.id] { listRow(row, product, service, today: today) }
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .animation(reduceMotion ? nil : .spring(duration: 0.34), value: visible.map(\.id))
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if InventoryList.emptyState(filter, in: summaries.map(\.1), today: today) != .noStock {
                    categoryChips.padding(.horizontal, 16).padding(.vertical, 6).background(Color.ground, ignoresSafeAreaEdges: [])
                }
            }
            .navigationDestination(item: $openedProduct) { product in
                ProductDetailView(product: product)
                    .navigationTransition(.zoom(sourceID: product.id, in: zoom))
            }
            .onChange(of: grouping) { collapsed = [] }
            .sheet(item: $adjusting) { QuantitySheet(product: $0) }
            .foilScreen()
            .navigationTitle("Bestand")
            .searchable(text: $filter.search, prompt: "Name oder Marke")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Einstellungen", systemImage: "gearshape") { showingSettings = true }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    filterMenu
                    Button("Barcode scannen", systemImage: "barcode.viewfinder") { scanning = true }
                    Button("Inventur", systemImage: "checklist") { showingHelper = true }
                    Button("Produkt anlegen", systemImage: "plus") { newProduct = NewProduct() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let errorText { Text(errorText).font(.foil(.footnote)).foregroundStyle(Color.danger).padding(8).background(Color.ground, in: .capsule) }
            }
            .sheet(item: $newProduct) { ProductFormView(proposal: $0.proposal) }
            .sheet(isPresented: $browsing, onDismiss: { (newProduct, afterBrowsing) = (afterBrowsing, nil) }) {
                CatalogBrowseView(pick: { item in
                    afterBrowsing = NewProduct(proposal: item)
                    browsing = false
                }, byHand: {
                    afterBrowsing = NewProduct()
                    browsing = false
                })
            }
            .sheet(isPresented: $scanning, onDismiss: { (openedProduct, scannedProduct) = (scannedProduct, nil) }) {
                BarcodeFlowView { scannedProduct = $0 }
            }
            .sheet(isPresented: $showingHelper) { InventoryHelperView() }
            .sheet(isPresented: $showingSettings) {
                SettingsPlaceholderView(syncMode: syncMode, onClose: { showingSettings = false })
            }
        }
    }

    private func listRow(_ row: ProductSummary, _ product: Product, _ service: InventoryService,
                         today: CalendarDay) -> some View {
        let step = QuickBooking.step(unit: row.baseUnit, portion: row.portionAmount)
        let amount = row.baseUnit == .gram ? "\(step) g" : "1"
        return NavigationLink {
            ProductDetailView(product: product)
                .navigationTransition(.zoom(sourceID: product.id, in: zoom))
        } label: {
            ProductRowView(summary: row, today: today, namedByFlavor: grouping == .product,
                           onStep: { self.step($0, product, service) }, onQuantity: { adjusting = product })
                .matchedTransitionSource(id: product.id, in: zoom)
        }
        .listRowSeparator(.hidden)
        .listRowBackground(RoundedRectangle(cornerRadius: 18).fill(Color.panel)
            .padding(.horizontal, 12).padding(.vertical, 4))
        .listRowInsets(EdgeInsets(top: 10, leading: 24, bottom: 10, trailing: 20))
        .navigationLinkIndicatorVisibility(.hidden)
        .swipeActions(edge: .trailing) {
            if !row.isArchived {
                Button("−\(amount)", systemImage: "minus.circle") { self.step(-1, product, service) }.tint(Color.actionFill)
            }
        }
        .swipeActions(edge: .leading) {
            if !row.isArchived {
                Button("+\(amount)", systemImage: "plus.circle") { self.step(+1, product, service) }.tint(Color.positiveFill)
            }
        }
    }

    /// Three tiles side by side; fewer when large text needs the width.
    private func tiles(_ rows: [ProductSummary], byID: [UUID: Product], today: CalendarDay) -> some View {
        let columns = typeSize.isAccessibilitySize ? 1 : typeSize >= .xxLarge ? 2 : 3
        let lines = stride(from: 0, to: rows.count, by: columns).map { Array(rows[$0..<min($0 + columns, rows.count)]) }
        return ForEach(lines, id: \.first?.id) { line in
            HStack(alignment: .top, spacing: 8) {
                ForEach(line) { row in
                    if let product = byID[row.id] {
                        ProductTile(summary: row, today: today, grouping: grouping, zoom: zoom,
                                    onOpen: { openedProduct = product }, onQuantity: { adjusting = product })
                    }
                }
                ForEach(line.count..<columns, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 0) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        }
    }

    private struct NewProduct: Identifiable {
        let id = UUID()
        var proposal: CatalogItem?
    }

    /// The catalog is looked for on this screen, not inside the form.
    private var catalogButton: some View {
        Button { browsing = true } label: {
            // At accessibility sizes the list lets the symbol run into the wrapped text, so the words stand alone.
            if typeSize.isAccessibilitySize { Text("Im Katalog stöbern") } else { Label("Im Katalog stöbern", systemImage: "books.vertical") }
        }
            .buttonStyle(.foilSecondary)
            .accessibilityIdentifier("browseCatalog")
    }

    /// The category filter as chips above the list.
    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("Alle", nil)
                ForEach(ProductCategory.allCases, id: \.self) { chip($0.title, $0) }
            }
        }
    }

    private func chip(_ title: String, _ category: ProductCategory?) -> some View {
        let on = filter.category == category
        return Button { withAnimation(reduceMotion ? nil : .spring(duration: 0.26)) { filter.category = category } } label: {
            Text(title)
                .padding(.horizontal, 15).frame(minHeight: 44)
                .background {
                    Capsule().fill(Color.panel)
                    if on { Capsule().fill(Color.ink).matchedGeometryEffect(id: "chip", in: chipSpace) }
                }
                .foregroundStyle(on ? Color.inkInverse : Color.ink)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var filterMenu: some View {
        Menu("Filter", systemImage: filter.mode == .all && filter.category == nil
             ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") {
            // Toggles, not inline pickers: a menu drops the section heading above a picker.
            Section("Darstellung") { choices(InventoryLayout.allCases, $layout, \.title) }
            Section("Gruppieren nach") { choices(InventoryGrouping.allCases, $grouping, \.title) }
            Section("Anzeigen") { choices(InventoryFilterMode.allCases, $filter.mode, \.title) }
        }
        // The app-wide switch style greys menu entries out; the menu needs the system's own.
        .toggleStyle(.automatic)
    }

    /// Single choice in a menu: the chosen entry carries the system checkmark.
    private func choices<Value: Identifiable & Equatable & Sendable>(_ values: [Value], _ selection: Binding<Value>,
                                                          _ title: KeyPath<Value, String>) -> some View {
        ForEach(values) { value in
            Toggle(value[keyPath: title], isOn: Binding(get: { selection.wrappedValue == value },
                                                       set: { if $0 { selection.wrappedValue = value } }))
        }
    }

    private func step(_ direction: Int, _ product: Product, _ service: InventoryService) {
        do { try service.quickBook(direction, on: product); errorText = nil } catch { errorText = "Buchung nicht möglich (kein nutzbarer Bestand?)." }
    }
}

struct ProductRowView: View {
    @Environment(\.packShelf) private var shelf
    let summary: ProductSummary
    let today: CalendarDay
    /// Grouped by product the header names it, so the row is named by its flavour.
    var namedByFlavor = false
    let onStep: (Int) -> Void
    let onQuantity: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var torn = 0
    @State private var dropped = 0

    /// Bei den Bedienungshilfen-Stufen bleibt neben dem Text kein Platz für die Knöpfe: Sie rutschen unter den Text,
    /// damit der Name an Wortgrenzen umbricht statt Buchstabe für Buchstabe zu zerfallen.
    private var stacksControls: Bool { Self.stacksControls(at: typeSize) }

    nonisolated static func stacksControls(at size: DynamicTypeSize) -> Bool { size.isAccessibilitySize }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            FoilMark(look: shelf.look(summary.id), empty: summary.stock <= 0)
                .tearOff(torn, look: shelf.look(summary.id))
                .dropIn(dropped, look: shelf.look(summary.id))
                .accessibilityElement()
                .accessibilityLabel(summary.category.title)
            VStack(alignment: .leading, spacing: 2) {
                if stacksControls {
                    names
                    stepControls
                } else {
                    HStack(spacing: 4) {
                        names
                        Spacer(minLength: 4)
                        stepControls
                    }
                }
                facts
            }
        }
        .accessibilityElement(children: .contain)
        .onChange(of: summary.stock) { old, new in
            if new < old { torn += 1 } else { dropped += 1 }
        }
    }

    private var status: ExpiryBadge { ExpiryBadge.of(summary.earliestExpiry, today: today) }

    private var title: String { namedByFlavor ? Flavor.normalised(summary.flavor) ?? summary.name : summary.name }

    private var detail: String? {
        var shown = summary
        if namedByFlavor, Flavor.normalised(summary.flavor) != nil { shown.flavor = nil }
        return shown.detailLine
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.foil(.headline))
                .accessibilityIdentifier("product.\(summary.name)")
            // The foil colour tells products apart, not categories, so the category is written out.
            brandLine([detail, summary.category.title].compactMap { $0 })
            if summary.baseUnit == .gram, summary.hasStock {
                Text(Fmt.portions(quarters: QuickBooking.quarters(stock: summary.stock, portion: summary.portionAmount)))
                    .font(.foil(.subheadline)).foregroundStyle(Color.muted)
            }
        }
    }

    /// Brand, flavour and category; the own rating stands small right after the brand.
    private func brandLine(_ line: [String]) -> some View {
        let joined = line.joined(separator: "\u{00a0}· ")
        guard let rating = summary.rating else {
            return Text(joined).font(.foil(.subheadline)).foregroundStyle(Color.muted)
                .accessibilityLabel(joined)
        }
        let brand = Flavor.normalised(summary.brand)
        let shown = brand.flatMap { joined.hasPrefix($0) ? $0 : nil }
        let rest = String(joined.dropFirst(shown?.count ?? 0))
        let badge = RatingText.badge(rating)
        let text = shown.map { Text("\($0)\u{00a0}\(badge)\(rest)") } ?? Text("\(badge)\u{00a0}· \(rest)")
        return text.font(.foil(.subheadline)).foregroundStyle(Color.muted)
            .accessibilityLabel([shown, RatingText.stars(rating), rest.trimmingCharacters(in: CharacterSet(charactersIn: "·\u{00a0} "))]
                .compactMap { $0 }.joined(separator: ", "))
    }

    /// Carbs and best-before across the full width below, so neither breaks into a narrow column.
    private var facts: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { factItems }
            VStack(alignment: .leading, spacing: 3) { factItems }
        }
    }

    @ViewBuilder private var factItems: some View {
        if summary.isConflict {
            Label("Bestand \(summary.stock.formatted()) (Konflikt)", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.danger).font(.foil(.subheadline))
        } else {
            Text(Fmt.content(carbsG: summary.carbsTotalG, sodiumMg: summary.sodiumTotalMg, carbFree: summary.isCarbFree))
                .font(.foil(.subheadline))
        }
        if summary.hasStock {
            HStack(spacing: 4) {
                Image(systemName: status.symbol).accessibilityHidden(true)
                Text(status.text)
            }
            .font(.foil(.subheadline))
            .foregroundStyle(status.color)
        }
    }

    private var count: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(summary.stock.formatted())
                .font(.foilDisplay(28, relativeTo: .title))
                .monospacedDigit()
                .lineLimit(1).fixedSize()
                .contentTransition(.numericText(value: Double(summary.stock)))
                .animation(reduceMotion ? nil : .snappy(duration: 0.19), value: summary.stock)
            Text(summary.baseUnit == .gram ? "g" : "Stk").font(.foil(.caption)).foregroundStyle(Color.muted)
        }
        .frame(minWidth: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Fmt.quantity(summary.stock, unit: summary.baseUnit))
    }

    private var stepGrams: Int? {
        summary.baseUnit == .gram ? QuickBooking.step(unit: .gram, portion: summary.portionAmount) : nil
    }
    private var minusLabel: String { stepGrams.map { "Viertelportion abbuchen, \($0) Gramm" } ?? "Eins abbuchen" }
    private var plusLabel: String { stepGrams.map { "Viertelportion zubuchen, \($0) Gramm" } ?? "Eins zubuchen" }

    private var stepControls: some View {
        HStack(spacing: 2) {
            if !summary.isArchived {
                Button { onStep(-1) } label: { Text(verbatim: "−") }
                    .accessibilityLabel(minusLabel)
            }
            if summary.isArchived {
                count
            } else {
                Button(action: onQuantity) { count.frame(minWidth: 44, minHeight: 44).contentShape(.rect) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Menge ändern, \(Fmt.quantity(summary.stock, unit: summary.baseUnit))")
                    .accessibilityIdentifier("amount.\(summary.name)")
            }
            if !summary.isArchived {
                Button { onStep(+1) } label: { Text(verbatim: "+") }
                    .accessibilityLabel(plusLabel)
            }
        }
        .buttonStyle(FoilRoundButtonStyle())
        // Never squeezed: the number keeps its full width, the name wraps instead.
        .fixedSize()
    }
}

/// A scrollable empty state: a non-scrolling view under the category chips loses the large title.
private struct ScrollingState<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView { content.containerRelativeFrame(.vertical) }
    }
}
