import AVFoundation
import CarbStockCore
import SwiftUI
import UIKit
import VisionKit

/// Barcode erfassen: mit der Kamera (VisionKit) oder von Hand. Meldet genau einen gültigen Code.
struct BarcodeScanView: View {
    /// Beschriftung des Knopfs unter der Handeingabe.
    var submitLabel = "Suchen"
    /// Nur beim vorhandenen Produkt: den gespeicherten Code entfernen.
    var onRemove: (() -> Void)?
    let onCode: (Barcode) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var access = BarcodeCamera.access()
    @State private var typed = ""
    @State private var problem: String?
    @State private var cameraFailed = false
    @State private var delivered = false

    var body: some View {
        NavigationStack {
            Form {
                FoilSection { camera }
                FoilSection("Nummer von Hand") {
                    TextField("EAN, UPC oder GTIN", text: $typed).seamField()
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("barcodeInput")
                        .onChange(of: typed) { problem = nil }
                    if let problem {
                        HintLabel(problem, systemImage: "exclamationmark.circle")
                    }
                    Button(submitLabel) { submit() }
                        .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let onRemove {
                    FoilSection {
                        Button("Barcode entfernen", systemImage: "trash", role: .destructive) {
                            onRemove()
                            dismiss()
                        }
                        .foregroundStyle(Color.danger)
                    }
                }
            }
            .keyboardDoneToolbar()
            .foilScreen()
            .navigationTitle("Barcode scannen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
            .task { if access == .ask { await requestAccess() } }
            // Zurück aus den Einstellungen: Erlaubnis neu lesen.
            .onChange(of: scenePhase) {
                guard scenePhase == .active else { return }
                access = BarcodeCamera.access()
                cameraFailed = false
            }
        }
    }

    @ViewBuilder private var camera: some View {
        switch access {
        case .ready where !cameraFailed:
            BarcodeCamera(onCode: deliver, onFailure: { cameraFailed = true })
                .frame(height: 280)
                .listRowInsets(EdgeInsets())
                .accessibilityLabel("Kamerabild zum Scannen")
            Text("Halte den Barcode ins Bild.").font(.foil(.footnote)).foregroundStyle(Color.muted)
        case .ready:
            Label("Die Kamera lässt sich gerade nicht starten. Gib die Nummer von Hand ein.", systemImage: "camera.fill")
        case .ask:
            Button("Kamera erlauben", systemImage: "camera") { Task { await requestAccess() } }
        case .denied:
            Label("Kein Zugriff auf die Kamera. Gib die Nummer von Hand ein oder erlaube die Kamera in den Einstellungen.",
                  systemImage: "camera.fill")
            Button("Einstellungen öffnen", systemImage: "gearshape") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        case .unsupported:
            Label("Scannen geht auf diesem Gerät nicht. Gib die Nummer von Hand ein.", systemImage: "camera.fill")
        }
    }

    private func requestAccess() async {
        _ = await AVCaptureDevice.requestAccess(for: .video)
        access = BarcodeCamera.access()
    }

    private func submit() {
        do {
            deliver(try Barcode(typed))
        } catch {
            KeyboardDismiss.now()
            problem = error.message
        }
    }

    private func deliver(_ code: Barcode) {
        guard !delivered else { return }
        delivered = true
        KeyboardDismiss.now()
        onCode(code)
    }
}

/// Livebild mit Barcode-Erkennung (`DataScannerViewController`). Auf Geräten ohne Unterstützung nie angezeigt.
struct BarcodeCamera: UIViewControllerRepresentable {
    let onCode: (CarbStockCore.Barcode) -> Void
    let onFailure: () -> Void

    @MainActor static func access() -> ScannerAccess {
        let permission: ScannerAccess.Permission = switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: .notDetermined
        case .authorized: .authorized
        case .restricted: .restricted
        default: .denied
        }
        return .state(supported: DataScannerViewController.isSupported, permission: permission)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13, .upce, .itf14])],
            recognizesMultipleItems: false, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.parent = self
        guard !scanner.isScanning else { return }
        do { try scanner.startScanning() } catch { Task { onFailure() } }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: BarcodeCamera
        init(_ parent: BarcodeCamera) { self.parent = parent }

        func dataScanner(_ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) {
            added.forEach(read)
        }

        func dataScanner(_ scanner: DataScannerViewController, didTapOn item: RecognizedItem) { read(item) }

        func dataScanner(_ scanner: DataScannerViewController,
                         becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            parent.onFailure()
        }

        /// Ein falsch gelesener Code (Prüfziffer) wird übergangen; die Kamera sucht weiter.
        private func read(_ item: RecognizedItem) {
            guard case .barcode(let found) = item, let payload = found.payloadStringValue,
                  let code = try? CarbStockCore.Barcode(payload, upcE: found.observation.symbology == .upce) else { return }
            parent.onCode(code)
        }
    }
}

/// Scannen vom Bestand aus: bekannter Code → Produkt, unbekannter → Formular, doppelter → Auswahl mit Hinweis.
struct BarcodeFlowView: View {
    let onProduct: (Product) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var route: BarcodeRoute?

    var body: some View {
        switch route {
        case nil, .product:
            BarcodeScanView { code in
                let target = BarcodeRoute.resolve(code, service: InventoryService(context: context))
                if case .product(let product) = target { open(product) } else { route = target }
            }
        case .newProduct(let code):
            ProductFormView(barcode: code, unknownBarcode: true)
        case .choose(let products):
            NavigationStack {
                List {
                    FoilSection {
                        ForEach(products) { product in
                            Button { open(product) } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(product.displayName).font(.foil(.headline))
                                    if let brand = product.brand {
                                        Text(brand).font(.foil(.subheadline)).foregroundStyle(Color.muted)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Label("Dieser Barcode steht an \(products.count) Produkten.", systemImage: "square.on.square")
                            .textCase(nil)
                    } footer: {
                        Text("Wähle eines. Im Produkt lässt sich der Barcode ändern oder entfernen.")
                    }
                }
                .foilScreen()
                .navigationTitle("Produkt wählen")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
            }
        }
    }

    private func open(_ product: Product) {
        onProduct(product)
        dismiss()
    }
}
