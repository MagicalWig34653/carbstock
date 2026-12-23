import CarbStockCore
import SwiftData
import SwiftUI

struct InventoryListView: View {
    let syncMode: Stores.SyncMode
    @Environment(\.modelContext) private var context
    @Query(sort: \Product.name) private var products: [Product]

    @State private var filter = InventoryFilter()
    @State private var showingForm = false
    @State private var showingHelper = false
    @State private var showingSettings = false
    @State private var errorText: String?
    @State private var scanning = false
    /// Ergebnis eines Scans; geöffnet, sobald das Blatt zu ist.
    @State private var scannedProduct: Product?
    @State private var openedProduct: Product?
    @Namespace private var zoom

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
                        Text("Lege dein erstes Gel, Pulver oder deinen ersten Riegel an.")
                    } actions: {
                        Button("Produkt anlegen") { showingForm = true }.buttonStyle(.foilPrimary)
                    }
                case .noSearchResults:
                    ContentUnavailableView.search(text: filter.search)
                case .allArchived:
                    ContentUnavailableView {
                        FoilEmptyLabel("Alle Produkte archiviert")
                    } description: {
                        Text("Archivierte Produkte stehen im Archiv und lassen sich wiederherstellen.")
                    } actions: {
                        Button("Archiv anzeigen") { filter.mode = .archive }.buttonStyle(.foilPrimary)
                    }
                case .filtered:
                    ContentUnavailableView {
                        FoilEmptyLabel("Keine passenden Produkte")
                    } description: {
                        Text("Der gewählte Filter blendet gerade alles aus.")
                    } actions: {
                        Button("Filter zurücksetzen") { filter.category = nil; filter.mode = .all }
                            .buttonStyle(.foilPrimary)
                    }
                case nil:
                    List {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("\(CountText.products(visible.count)) mit \(Fmt.grams(visible.reduce(0) { $0 + $1.carbsTotalG })) Carbs")
                                .foregroundStyle(Color.muted)
                            categoryChips
                        }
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
                                .listRowInsets(EdgeInsets(top: 14, leading: 24, bottom: 14, trailing: 24))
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
                    Button("Produkt anlegen", systemImage: "plus") { showingForm = true }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let errorText { Text(errorText).font(.foil(.footnote)).foregroundStyle(Color.danger).padding(8).background(Color.ground, in: .capsule) }
            }
            .sheet(isPresented: $showingForm) { ProductFormView() }
            .sheet(isPresented: $scanning, onDismiss: { (openedProduct, scannedProduct) = (scannedProduct, nil) }) {
                BarcodeFlowView { scannedProduct = $0 }
            }
            .sheet(isPresented: $showingHelper) { InventoryHelperView() }
            .sheet(isPresented: $showingSettings) {
                SettingsPlaceholderView(syncMode: syncMode, onClose: { showingSettings = false })
            }
        }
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
        return Button { filter.category = category } label: {
            Text(title)
                .padding(.horizontal, 15).frame(minHeight: 44)
                .background(Capsule().fill(on ? Color.ink : Color.panel))
                .foregroundStyle(on ? Color.inkInverse : Color.ink)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var filterMenu: some View {
        Menu("Filter", systemImage: filter.mode == .all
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
    let summary: ProductSummary
    let today: CalendarDay
    let onStep: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var torn = 0
    @State private var dropped = 0

    /// Bei den Bedienungshilfen-Stufen bleibt neben dem Text kein Platz für die Knöpfe: Sie rutschen unter den Text,
    /// damit der Name an Wortgrenzen umbricht statt Buchstabe für Buchstabe zu zerfallen.
    private var stacksControls: Bool { Self.stacksControls(at: typeSize) }

    nonisolated static func stacksControls(at size: DynamicTypeSize) -> Bool { size.isAccessibilitySize }

    var body: some View {
        HStack(alignment: stacksControls ? .top : .center, spacing: 12) {
            FoilMark(color: summary.stock > 0 ? summary.foilColor : nil)
                .tearOff(torn, color: summary.foilColor)
                .dropIn(dropped, color: summary.foilColor)
                .accessibilityElement()
                .accessibilityLabel(summary.category.title)
            if stacksControls {
                VStack(alignment: .leading, spacing: 8) {
                    texts
                    stepControls
                }
            } else {
                texts
                Spacer(minLength: 4)
                stepControls
            }
        }
        .accessibilityElement(children: .contain)
        .sensoryFeedback(.selection, trigger: summary.stock)
        .onChange(of: summary.stock) { old, new in
            if new < old { torn += 1 } else { dropped += 1 }
        }
    }

    private var texts: some View {
        let status = ExpiryBadge.of(summary.earliestExpiry, today: today)
        return VStack(alignment: .leading, spacing: 3) {
            Text(summary.name).font(.foil(.headline))
            if let detail = summary.detailLine {
                Text(detail).font(.foil(.subheadline)).foregroundStyle(Color.muted)
            }
            if summary.isConflict {
                Label("Bestand \(summary.stock.formatted()) (Konflikt)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.danger).font(.foil(.subheadline))
            } else {
                Text("\(Fmt.grams(summary.carbsTotalG)) Carbs").font(.foil(.subheadline))
            }
            if summary.hasStock { StatusLabel(status: status) }
        }
    }

    private var count: some View {
        VStack(spacing: 0) {
            Text(summary.stock.formatted())
                .font(.foilDisplay(32, relativeTo: .title))
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: Double(summary.stock)))
                .animation(.snappy(duration: 0.19), value: summary.stock)
            Text(summary.baseUnit == .gram ? "g" : "Stk").font(.foil(.caption)).foregroundStyle(Color.muted)
        }
        .frame(minWidth: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Fmt.quantity(summary.stock, unit: summary.baseUnit))
    }

    private var stepControls: some View {
        HStack(spacing: 6) {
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
    }
}
