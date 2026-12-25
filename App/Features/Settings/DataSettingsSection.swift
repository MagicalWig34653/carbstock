import CarbStockCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Die Sicherung als Datei für den Dateien-Dialog.
struct BackupFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

extension BackupService.Failure {
    var message: String {
        switch self {
        case .notABackup: "Das ist keine CarbStock-Sicherung."
        case .newerVersion: "Diese Sicherung stammt aus einer neueren Version der App. Bitte aktualisiere CarbStock."
        case .brokenReferences: "Die Sicherung ist unvollständig oder beschädigt. Es wurde nichts importiert."
        case .cannotMerge: "Diese Produkte lassen sich nicht zusammenführen: Einheit und Kohlenhydrate müssen gleich sein."
        }
    }
}

/// Einstellungen: Abgleichstatus, Sicherung, doppelte Produkte, alles löschen.
struct DataSettingsSection: View {
    @Binding var message: String?
    @Environment(\.modelContext) private var context
    @Environment(SyncMonitor.self) private var monitor
    @State private var exportFile: BackupFile?
    @State private var exporting = false
    @State private var importing = false
    @State private var confirmDelete = false

    private var service: BackupService { BackupService(context: context) }

    var body: some View {
        let sync = monitor.presentation
        FoilSection {
            Label(sync.title, systemImage: sync.symbol).foregroundStyle(sync.isProblem ? Color.warning : Color.ink)
                .task { await monitor.refreshAccount() }
            if let detail = sync.detail { Text(detail).font(.foil(.footnote)).foregroundStyle(Color.muted) }
            Text("Trainingsdaten (Sessions, Wochenvorlage, Packlisten) bleiben auf diesem Gerät.")
                .font(.foil(.footnote)).foregroundStyle(Color.muted)
        } header: { SectionTitle("iCloud") }

        FoilSection {
            Button("Sicherung exportieren", systemImage: "square.and.arrow.up") {
                do { exportFile = BackupFile(data: try service.exportData()); exporting = true } catch {
                    message = "Die Sicherung konnte nicht erstellt werden. Deine Daten sind unverändert. Beende CarbStock, öffne die App neu und exportiere noch einmal."
                }
            }
            .fileExporter(isPresented: $exporting, document: exportFile, contentType: .json, defaultFilename: "CarbStock-Sicherung") { result in
                switch result {
                case .success: message = "Die Sicherung wurde gespeichert."
                case .failure: message = "Die Sicherung wurde nicht gespeichert. Exportiere noch einmal und wähle einen anderen Speicherort, zum Beispiel „Auf meinem iPhone“."
                }
            }
            Button("Sicherung importieren", systemImage: "square.and.arrow.down") { importing = true }
                .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { importBackup($0) }
            NavigationLink { DuplicateProductsView() } label: { Label("Doppelte Produkte", systemImage: "square.on.square") }
        } header: { SectionTitle("Daten") } footer: {
            Text("Die Sicherung ist eine JSON-Datei mit Vorrat, Buchungen, Einkaufsliste, Einkaufsverlauf, Sessions, Wochenvorlage und Packlisten. Ein Import fügt nur hinzu, was fehlt.")
        }

        FoilSection {
            Button("Alle Daten löschen", systemImage: "trash", role: .destructive) { confirmDelete = true }
                .foregroundStyle(Color.danger)
                .confirmationDialog("Wirklich alle Daten löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Alle Daten löschen", role: .destructive) {
                        do { try service.deleteAllData(); message = "Alle Daten wurden gelöscht." } catch {
                            message = "Das Löschen wurde nicht abgeschlossen. Ein Teil der Daten kann schon gelöscht sein. Beende CarbStock, öffne die App neu und tippe noch einmal auf „Alle Daten löschen“."
                        }
                    }
                    Button("Abbrechen", role: .cancel) {}
                } message: {
                    Text("Exportiere vorher eine Sicherung, wenn du die Daten behalten willst.")
                }
        } footer: {
            Text(monitor.deleteHint)
        }
    }

    private func importBackup(_ result: Result<URL, Error>) {
        let unreadable = "Die Datei konnte nicht gelesen werden. Lade sie in der Dateien-App auf dieses iPhone und importiere sie noch einmal."
        guard case .success(let url) = result else { message = unreadable; return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { message = unreadable; return }
        do {
            message = CountText.importSummary(try service.importBackup(data))
        } catch let f as BackupService.Failure {
            message = f.message
        } catch {
            message = "Der Import hat nicht geklappt. Es wurde nichts übernommen. Beende CarbStock, öffne die App neu und importiere die Datei noch einmal."
        }
    }
}

/// Doppelte Produkte zusammenführen (AC-S4): Bestand wandert in das gewählte Produkt, das andere wird archiviert.
struct DuplicateProductsView: View {
    @Environment(\.modelContext) private var context
    @Query private var products: [Product]
    @State private var errorText: String?
    @State private var pending: UUID?

    var body: some View {
        let service = BackupService(context: context)
        let groups = products.isEmpty ? [] : service.duplicateGroups()
        List {
            if groups.isEmpty {
                ContentUnavailableView { FoilEmptyLabel("Keine Doppelten") } description: { Text("Produkte mit gleichem Namen und gleicher Marke erscheinen hier.").font(.foil(.subheadline)) }
            }
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                FoilSection([group.first?.displayName, group.first?.brand].compactMap { $0 }.joined(separator: ", ")) {
                    ForEach(group.dropFirst()) { source in
                        let target = group[0]
                        Button {
                            pending = source.id
                        } label: {
                            Label("\(detail(target)) + \(detail(source)) zusammenführen", systemImage: "arrow.triangle.merge")
                        }
                        // On the row, so that the popover points at the pair that was tapped.
                        .confirmationDialog("Produkte zusammenführen?",
                                            isPresented: Binding(get: { pending == source.id }, set: { if !$0 { pending = nil } }),
                                            titleVisibility: .visible) {
                            Button("Zusammenführen") {
                                do { try service.merge(source, into: target) } catch { errorText = (error as? BackupService.Failure)?.message ?? "Das Zusammenführen hat nicht geklappt. Beende CarbStock, öffne die App neu und versuche es noch einmal." }
                            }
                            Button("Abbrechen", role: .cancel) {}
                        } message: {
                            Text("Aus den beiden Einträgen „\(target.displayName)“ wird einer: Der Bestand wird addiert, der zweite Eintrag kommt ins Archiv. Das lässt sich nicht rückgängig machen.")
                        }
                    }
                }
            }
        }
        .foilScreen()
        .navigationTitle("Doppelte Produkte")
        .alert("Aktion nicht möglich", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorText ?? "") }
    }

    private func detail(_ p: Product) -> String {
        "\(Fmt.quantity(InventoryService(context: context).stock(of: p), unit: p.baseUnit)) (\(p.category.title))"
    }
}
