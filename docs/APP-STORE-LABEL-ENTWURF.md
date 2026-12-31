# App-Privacy-Angaben (App Store Connect): Entwurf (nicht freigegeben)

Stand 02.12.2026. Die Angabe macht der Maintainer in App Store Connect; `App/Resources/PrivacyInfo.xcprivacy` ist bis dahin
unverändert (keine erhobenen Datentypen). Nach Freigabe anpassen.

Nach Apples Definition („Collect“: Daten verlassen das Gerät so, dass Entwickler oder Dritte darauf zugreifen können) ändert der
Katalog die bisherige Einstufung „Data Not Collected“ voraussichtlich, **nur wenn der Nutzer beiträgt**:

| Datentyp (Apple) | Inhalt | Verknüpft mit Identität | Tracking | Zweck |
|---|---|---|---|---|
| User Content → Other User Content | Produktname, Marke, Geschmack, Kategorie, Einheit, Portion, Kohlenhydrate, Natrium, Koffein, Bicarb, Barcode | Ja (pseudonyme Kennung) | Nein | App Functionality |
| Identifiers → User ID | pseudonyme Beitragenden-Kennung | Ja | Nein | App Functionality |

- Abfragen (nur Barcode) und Open Food Facts senden keine Nutzerdaten in diesem Sinn (Barcode ist kein Nutzerinhalt); zu prüfen,
  ob Apple die IP-Verarbeitung durch Dritte anders wertet.
- Alternative ohne Label-Änderung: Beiträge nur durch den Maintainer (Option „nur lesend“): dann bleibt „Data Not Collected“.
- `NSPrivacyCollectedDataTypes` in `PrivacyInfo.xcprivacy` müsste dann `OtherUserContent` und `UserID` (Zweck AppFunctionality,
  nicht verknüpft mit Tracking) deklarieren.
- Review-Hinweis für Apple (Guideline 1.2, nutzergenerierte Inhalte): Beiträge werden vor Veröffentlichung moderiert, es gibt
  einen Kontaktweg und den Rückzug eigener Beiträge. Meldefunktion für veröffentlichte Einträge: Stufe 3.
