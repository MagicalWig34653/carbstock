import CarbStockCore
import SwiftUI

/// „Zum Katalog beitragen“ im Produktdetail und direkt nach dem Anlegen. Konto und Vollständigkeit werden vorher geprüft:
/// Geht es nicht, steht statt des Knopfs ein Hinweis mit dem Weg, der hilft. Gesendet wird erst nach der Bestätigung, die die
/// echten Werte nennt. Ein früherer eigener Beitrag (am Produkt gespeichert) steht statt des Knopfs da.
struct CatalogContributionSection: View {
    let product: ProductInfo
    let submitter: any CatalogSubmitting
    /// Text über dem Knopf (z. B. das Angebot nach dem Anlegen).
    var intro: String?
    /// Am Produkt gespeicherter eigener Beitrag.
    var previous: CatalogContribution?
    /// Speichert einen gesendeten Beitrag am Produkt. Ein Fehler wird im Abschnitt gezeigt.
    var record: (CatalogContribution) throws -> Void = { _ in }

    @State private var model = CatalogContributionModel()
    @State private var confirming = false

    var body: some View {
        FoilSection {
            if let intro, !model.isAnswered { Text(intro) }
            switch model.state {
            case .checking:
                progress("Prüfe iCloud …")
            case .ready, .failed:
                if let since = model.changedSince {
                    HintLabel(CatalogContributionModel.changedText(since, previousBarcode: model.changedBarcode,
                                                                        lacking: model.lacking),
                              systemImage: "clock.arrow.circlepath")
                }
                Button(model.changedSince == nil ? "Zum Katalog beitragen" : "Geänderte Werte beitragen",
                       systemImage: model.state == .failed ? "xmark" : "square.and.arrow.up") { confirming = true }
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityIdentifier("contributeToCatalog")
                if model.state == .failed {
                    HintLabel("Das hat gerade nicht geklappt. Versuch es später noch einmal.", systemImage: "wifi.exclamationmark")
                }
            case .sending:
                progress("Wird gesendet …")
            case .sent:
                Label(CatalogContributionModel.sentText(withdrawn: model.withdrawnBarcode), systemImage: "checkmark.circle")
                    .transition(.scale.combined(with: .opacity))
                if model.notRemembered {
                    HintLabel("Gesendet, aber am Produkt nicht vermerkt. Das Detail bietet das Beitragen deshalb später noch einmal an.",
                              systemImage: "exclamationmark.triangle")
                }
            case .contributed(let date):
                Label(CatalogContributionModel.contributedText(date), systemImage: "checkmark.circle")
            case .blocked(let account):
                HintLabel(CatalogContributionModel.hint(for: account),
                          systemImage: account == .restricted ? "lock" : "icloud.slash")
                if account != .restricted {
                    Button("Erneut prüfen", systemImage: "arrow.clockwise") {
                        Task { await model.check(product, previous: previous, using: submitter) }
                    }
                }
            case .incomplete(let missing):
                HintLabel(CatalogContributionModel.hint(for: missing), systemImage: "exclamationmark.circle")
            }
        } header: {
            SectionTitle("Gemeinsamer Katalog")
        } footer: {
            if model.offersContribution {
                Text("Freiwillig und nur auf Knopfdruck. Dein Beitrag hilft anderen beim Scannen.")
            }
        }
        .onAppear { model.checkOnAppear(product, previous: previous, using: submitter) }
        .onChange(of: product) { model.checkOnAppear(product, previous: previous, using: submitter) }
        .alert("Zum gemeinsamen Katalog beitragen?", isPresented: $confirming) {
            Button("Abbrechen", role: .cancel) {}
            Button("Beitragen") {
                Task {
                    await model.contribute(product, using: submitter, store: store)
                }
            }
        } message: {
            Text(Self.confirmation(for: product, replacing: model.changedBarcode))
        }
    }

    private func progress(_ text: String) -> some View {
        HStack(spacing: 8) {
            SeamProgress()
            Text(text)
        }
    }

    /// Speichert am Produkt; in UI-Tests auf Wunsch mit Fehler (`CarbStockCatalogRemember=fail`).
    private var store: (CatalogContribution) throws -> Void {
        #if DEBUG
        if (submitter as? TestCatalog)?.failsToRemember == true { return { _ in throw TestCatalog.RememberFailed() } }
        #endif
        return record
    }

    /// `replacing`: alter Barcode, unter dem der eigene frühere Beitrag liegt; er wird dabei zurückgezogen.
    static func confirmation(for product: ProductInfo, replacing: String? = nil) -> String {
        let values = CatalogContributionModel.preview(of: product) ?? ""
        let withdraw = replacing.map { "\n\nDein alter Beitrag mit dem Barcode \($0) wird dabei zurückgezogen." } ?? ""
        return "Gesendet wird:\n\(values)\(withdraw)\n\nDazu eine Nummer statt deines Namens, damit jede Person nur einmal zählt. "
            + "Nie Bestände, Preise oder Training. Für andere sichtbar erst nach Prüfung."
    }
}
