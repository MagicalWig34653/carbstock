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
                        ForEach(visible) { row in
                            if let product = byID[row.id] {
                                NavigationLink {
                                    ProductDetailView(product: product)
                                        .navigationTransition(.zoom(sourceID: product.id, in: zoom))
                                } label: {
                                    ProductRowView(summary: row, today: today,
                                                   onStep: { step($0, product, service) })
                                        .matchedTransitionSource(id: product.id, in: zoom)
                                }
                                .listRowSeparator(.hidden)
                                .listRowBackground(RoundedRectangle(cornerRadius: 18).fill(Color.panel)
                                    .padding(.horizontal, 12).padding(.vertical, 4))
                                .listRowInsets(EdgeInsets(top: 10, leading: 24, bottom: 10, trailing: 20))
                                .navigationLinkIndicatorVisibility(.hidden)
                                .swipeActions(edge: .trailing) {
                                    Button("−1", systemImage: "minus.circle") { step(-1, product, service) }.tint(Color.actionFill)
                                }
                                .swipeActions(edge: .leading) {
                                    Button("+1", systemImage: "plus.circle") { step(+1, product, service) }.tint(Color.positiveFill)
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
            .navigationDestination(item: $openedProduct) { ProductDetailView(product: $0) }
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

    private struct NewProduct: Identifiable {
        let id = UUID()
        var proposal: CatalogItem?
    }

    /// The catalog is looked for on this screen, not inside the form.
    private var catalogButton: some View {
        Button("Im Katalog stöbern", systemImage: "books.vertical") { browsing = true }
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
            Picker("Ansicht", selection: $filter.mode) {
                ForEach(InventoryFilterMode.allCases) { Text($0.title).tag($0) }
            }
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
    let onStep: (Int) -> Void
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
            FoilMark(look: shelf.look(summary.id), empty: summary.stock <= 0, fade: status.fade)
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

    private var names: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(summary.name).font(.foil(.headline))
            // The foil colour tells products apart, not categories, so the category is written out.
            Text([summary.detailLine, summary.category.title].compactMap { $0 }.joined(separator: " · "))
                .font(.foil(.subheadline)).foregroundStyle(Color.muted)
        }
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

    private var stepControls: some View {
        HStack(spacing: 2) {
            if !summary.isArchived {
                Button { onStep(-1) } label: { Text(verbatim: "−") }
                    .accessibilityLabel("Eins abbuchen")
            }
            count
            if !summary.isArchived {
                Button { onStep(+1) } label: { Text(verbatim: "+") }
                    .accessibilityLabel("Eins zubuchen")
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
