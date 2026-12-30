import CarbStockCore
import SwiftUI

/// Browsing the shared catalog: brand, then product, then flavour, or a search over all three. Loading happens once
/// when the sheet opens (the button was the request); searching and grouping stay on the device.
struct CatalogBrowseView: View {
    let pick: (CatalogItem) -> Void
    /// The way on when the catalog has nothing to offer: closes it and leads to the form.
    let byHand: () -> Void
    var lookup: ProductLookup = .app

    enum Phase: Equatable { case loading, failed, loaded([CatalogItem]) }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var phase = Phase.loading
    @State private var search = ""

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .loading:
                    placeholders
                case .failed:
                    ContentUnavailableView {
                        FoilEmptyLabel("Katalog nicht erreichbar")
                    } description: {
                        Text("Prüfe die Internetverbindung. Du kannst das Produkt auch von Hand eintragen.")
                            .font(.foil(.subheadline))
                    } actions: {
                        Button("Erneut versuchen") { Task { await load() } }.buttonStyle(.foilPrimary)
                        Button("Von Hand eintragen", action: byHand).buttonStyle(.foilSecondary)
                    }
                case .loaded(let items):
                    list(items)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Katalog")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .foilScreen()
        }
        .task { await load() }
    }

    private func load() async {
        phase = .loading
        do { phase = .loaded(try await lookup.catalog.all()) } catch { phase = .failed }
    }

    /// The list that is about to appear, as grey shapes of the same build; VoiceOver hears what is going on.
    private var placeholders: some View {
        List {
            FoilSection("Marken") {
                ForEach([14, 9, 19, 11, 16], id: \.self) { length in
                    groupRow(String(repeating: "n", count: length), 8)
                }
            }
        }
        .redacted(reason: .placeholder)
        .disabled(true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lade den Katalog")
        .accessibilityIdentifier("catalogSkeleton")
        // Already here, so nothing jumps when the entries arrive.
        .modifier(CatalogSearch(text: $search))
    }

    @ViewBuilder private func list(_ items: [CatalogItem]) -> some View {
        if items.isEmpty {
            ContentUnavailableView {
                FoilEmptyLabel("Der Katalog ist noch leer")
            } description: {
                Text("Trag das Produkt von Hand ein. Du kannst es danach beitragen.").font(.foil(.subheadline))
            } actions: {
                Button("Von Hand eintragen", action: byHand).buttonStyle(.foilPrimary)
            }
        } else {
            let hits = CatalogBrowser.search(search, in: items)
            List {
                if search.trimmingCharacters(in: .whitespaces).isEmpty {
                    FoilSection("Marken") {
                        ForEach(CatalogBrowser.brands(items)) { brand in
                            NavigationLink {
                                products(of: brand.name, in: items)
                            } label: {
                                groupRow(brand.name, CatalogBrowser.products(of: brand.name, in: items).count)
                            }
                        }
                    }
                } else if !hits.isEmpty {
                    FoilSection("Treffer") {
                        ForEach(hits) { item in
                            itemRow(item, title: [item.name, item.flavor].compactMap { $0 }.joined(separator: " · "),
                                    subtitle: item.brand)
                        }
                    }
                }
            }
            .overlay {
                if !search.trimmingCharacters(in: .whitespaces).isEmpty, hits.isEmpty { ContentUnavailableView.search(text: search) }
            }
            .modifier(CatalogSearch(text: $search))
        }
    }

    private func products(of brand: String, in items: [CatalogItem]) -> some View {
        List {
            FoilSection(heading("Produkte", of: brand)) {
                ForEach(CatalogBrowser.products(of: brand, in: items)) { product in
                    NavigationLink {
                        flavours(product)
                    } label: {
                        groupRow(product.name, product.items.count)
                    }
                }
            }
        }
        .foilScreen()
        .navigationTitle(brand)
    }

    private func flavours(_ product: CatalogBrowser.Group) -> some View {
        List {
            FoilSection(heading(product.items.count > 1 ? "Geschmack wählen" : "Auswählen", of: product.name)) {
                ForEach(product.items) { item in
                    itemRow(item, title: item.flavor ?? item.name, subtitle: nil)
                }
            }
        }
        .foilScreen()
        .navigationTitle(product.name)
    }

    /// At the largest text sizes the navigation title is cut off: the section then says the whole name.
    private func heading(_ title: String, of name: String) -> String {
        typeSize.isAccessibilitySize ? "\(name): \(title)" : title
    }

    private func groupRow(_ name: String, _ count: Int) -> some View {
        LabeledContent(name) { Text("\(count)").accessibilityLabel(count == 1 ? "1 Eintrag" : "\(count) Einträge") }
    }

    private func itemRow(_ item: CatalogItem, title: String, subtitle: String?) -> some View {
        Button { pick(item) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text([subtitle, Self.facts(item)].compactMap { $0 }.joined(separator: " · "))
                    .font(.foil(.footnote)).foregroundStyle(Color.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// "30 g Kohlenhydrate je Stück · 75 mg Koffein"; what is missing is not invented. The same word as in the suggestion.
    static func facts(_ item: CatalogItem) -> String {
        var parts: [String] = []
        if let carbs = item.carbsPerPortionG {
            let per = item.baseUnit == .piece ? "je Stück"
                : item.portionAmount.map { "je \(ProductBarcodeSection.grams($0))" } ?? "je Portion"
            parts.append("\(ProductBarcodeSection.grams(carbs)) Kohlenhydrate \(per)")
        } else {
            parts.append(item.category.title)
        }
        if let caffeine = item.caffeinePerPortionMg, caffeine > 0 { parts.append("\(ProductBarcodeSection.milligrams(caffeine)) Koffein") }
        return parts.joined(separator: " · ")
    }
}

private struct CatalogSearch: ViewModifier {
    @Binding var text: String

    func body(content: Content) -> some View {
        content
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Marke, Produkt oder Geschmack")
            .autocorrectionDisabled()
    }
}
