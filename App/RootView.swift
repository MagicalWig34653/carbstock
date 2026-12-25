import SwiftData
import SwiftUI

/// The five main tabs; settings sit behind the gear button of the inventory.
struct RootView: View {
    @Query(sort: [SortDescriptor(\Product.createdAt), SortDescriptor(\Product.name)]) private var products: [Product]
    @Environment(\.modelContext) private var context
    // Observed so the badge follows every booking.
    @Query private var movements: [StockMovement]
    @Query private var batches: [Batch]
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = AppRouter.shared
    /// Per device: the first-start setup of the carbs/h values (M4b) is shown once and can be skipped.
    @AppStorage("rateSetupDone") private var rateSetupDone = false
    private let scheduler = ReminderScheduler()

    var body: some View {
        let attention = UseFirstSections(InventoryService(context: context).useFirst()).attentionCount
        TabView(selection: $router.selectedTab) {
            Tab("Bestand", systemImage: "archivebox.fill", value: AppTab.inventory) { InventoryListView() }
            Tab("Zuerst", systemImage: "clock.fill", value: AppTab.useFirst) { UseFirstView() }
                .badge(attention)
            Tab("Bedarf", systemImage: "chart.bar.fill", value: AppTab.demand) { DemandView() }
            Tab("Einkauf", systemImage: "cart.fill", value: AppTab.shopping) { ShoppingView() }
            Tab("Training", systemImage: "bolt.fill", value: AppTab.training) { TrainingView() }
        }
        // Chrome in ink, as in the template; switches keep the green.
        .tint(Color.ink)
        .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x1fb866)))
        .environment(\.foilShelf, FoilShelf.assign(products.map(\.id)))
        .sheet(isPresented: Binding(get: { !rateSetupDone && !Self.suppressSetup }, set: { _ in })) {
            RateSetupView { rateSetupDone = true }
        }
        // Rebuild the reminders at launch, on return to the foreground and after booking/batch changes (8.3).
        .task { await scheduler.rebuild(context: context) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await scheduler.rebuild(context: context) } }
        }
        .onChange(of: changeToken) { _, _ in Task { await scheduler.rebuild(context: context) } }
    }

    /// Tests and sample-data runs start without the setup sheet (`-CarbStockShowSetup` shows it anyway, for UI tests).
    private static var suppressSetup: Bool {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-CarbStockShowSetup") { return false }
        return args.contains("-CarbStockInMemory") || args.contains("-CarbStockSampleData")
    }

    /// Changes whenever a movement, a batch's expiry/archive state or the product's name/archive state changes.
    private var changeToken: Int { Self.reminderToken(movementCount: movements.count, batches: batches) }

    static func reminderToken(movementCount: Int, batches: [Batch]) -> Int {
        var h = Hasher()
        h.combine(movementCount)
        for b in batches { h.combine(b.id); h.combine(b.expiryDay); h.combine(b.isArchived)
            // Reminders name the product and skip archived ones.
            h.combine(b.product?.name); h.combine(b.product?.isArchived) }
        return h.finalize()
    }
}

struct PlaceholderView: View {
    let title: String
    var body: some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: "hammer", description: Text("Kommt in einer der nächsten Stufen."))
                .foilScreen()
                .navigationTitle(title)
        }
    }
}

struct SettingsPlaceholderView: View {
    var onClose: (() -> Void)?
    /// Result of export, import or delete. Shown by the list, so it does not depend on a row being on screen.
    @State private var message: String?
    var body: some View {
        NavigationStack {
            List {
                DataSettingsSection(message: $message)
                ReminderSettingsSection()
                FoilSection("Hinweis") {
                    Text("Carbs/h-Werte sind Planungs-Voreinstellungen, keine medizinische oder ernährungsberatende Empfehlung.")
                        .font(.foil(.footnote))
                }
            }
            .foilScreen()
            .navigationTitle("Einstellungen")
            .alert("Hinweis", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(message ?? "") }
            .toolbar {
                if let onClose { ToolbarItem(placement: .confirmationAction) { Button("Fertig", action: onClose) } }
            }
        }
    }
}
