import SwiftData
import SwiftUI

enum ShoppingSection: String, CaseIterable, Identifiable {
    case decide, list, history
    var id: String { rawValue }
    var title: String {
        switch self {
        case .decide: "Entscheiden"
        case .list: "Liste"
        case .history: "Verlauf"
        }
    }
}

/// What the user asked to take out of the shopping list or the history.
enum ShoppingRemoval {
    case drop(ShoppingListItem, name: String)
    case remove(ShoppingListItem, name: String)
    case evaluation(PurchaseEvaluation, name: String)

    var title: String {
        switch self {
        case .drop: "Eintrag verwerfen?"
        case .remove: "Eintrag entfernen?"
        case .evaluation: "Verlaufseintrag löschen?"
        }
    }

    var button: String {
        switch self {
        case .drop: "Verwerfen"
        case .remove: "Entfernen"
        case .evaluation: "Löschen"
        }
    }

    var message: String {
        switch self {
        case .drop(_, let name): "„\(name)“ gilt dann als nicht gekauft. Das lässt sich nicht rückgängig machen."
        case .remove(_, let name): "„\(name)“ verschwindet aus der Liste. Bestand und Verlauf bleiben, wie sie sind."
        case .evaluation(_, let name): "Der Eintrag zu „\(name)“ wird gelöscht. Der Bestand bleibt, wie er ist."
        }
    }
}

/// Tab „Einkauf“ (Spec 4.4): Kauf-Entscheider, Einkaufsliste und Verlauf.
struct ShoppingView: View {
    @State private var section: ShoppingSection = .decide
    @State private var addingEntry = false
    @State private var offer = OfferDeciderView.Input()
    @State private var removal: ShoppingRemoval?
    @State private var errorText: String?
    @State private var buying: ShoppingListItem?
    @State private var lastBought: UUID?
    @Query private var products: [Product]
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            List {
                FoilSection {
                    Picker("Bereich", selection: $section) {
                        ForEach(ShoppingSection.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                switch section {
                case .decide: OfferDeciderView(input: $offer)
                case .list:
                    ShoppingListView(adding: $addingEntry, lastBought: lastBought, askRemoval: { removal = $0 }, buy: { buying = $0 })
                case .history: PurchaseHistoryView { removal = $0 }
                }
            }
            .keyboardDoneToolbar()
            .foilScreen()
            .navigationTitle("Einkauf")
            .toolbar {
                if section == .list {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Eintrag hinzufügen", systemImage: "plus") { addingEntry = true }
                    }
                }
            }
            .sheet(isPresented: $addingEntry) { ShoppingEntryFormView() }
            // On the `List`: a sheet inside its sections is presented once per row and can fail to open.
            .sheet(item: $buying) { item in
                BoughtSheet(title: "Gekauft", initial: BoughtDraft(item: item), products: products.selectable) { draft in
                    try PurchaseService(context: context).markBought(item, with: draft)
                    lastBought = item.productID
                }
            }
            .removalAlert($removal, title: \.title, button: \.button, message: \.message, remove: remove)
            .alert("Aktion nicht möglich", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(errorText ?? "") }
        }
    }

    private func remove(_ removal: ShoppingRemoval) {
        let service = PurchaseService(context: context)
        do {
            switch removal {
            case .drop(let item, _): try service.drop(item)
            case .remove(let item, _): try service.remove(item)
            case .evaluation(let evaluation, _): try service.remove(evaluation)
            }
        } catch {
            errorText = "Das hat nicht geklappt. Bitte versuche es noch einmal."
        }
    }
}
