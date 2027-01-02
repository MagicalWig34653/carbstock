# CarbStock – Status und Übergabe

**Stand:** 31.12.2026

**Eigene Bewertung (31.12., PR 39, auf `main`):** Sterne und kurze Notiz je Produkt, privat. `CD_Product.CD_rating`, `CD_ratingNote`, `CD_ratingNote_ckAsset` und die Koffein-Felder sind in CloudKit Production (Freigabe Maintainer 31.12., lesend geprüft). Voller Lauf 52931527801 grün. TestFlight-Build 0.1.0 (15) mit Kacheln, Koffein und Bewertung (Stand `c893393`) ist intern im Test, VALID, extern zuweisbar (nicht eingereicht), „Was testen“ gesetzt. Am Gerät ungeprüft.

**Kacheln, Gruppen, Viertelportionen (30.12., PR 38):** Bestand als Kacheln oder Liste, gruppiert nach Art, Marke, Produkt oder gar nicht; Pulver in Viertelportionen und über das Fenster „Menge“ (Portionen oder Gramm). Die Überschriften im Filter-Menü sind sichtbar (31.12.). Seit TestFlight-Build 15, zusammen mit Koffein und Bewertung. Build 16 (31.12., PR 43) macht den Hinweis im leeren Notizfeld der Bewertung lesbar.

**Koffein und Kategorie im Katalog (30.12., PR 27):** Beitrag, Prüfung, Vorschlag und Stöbern tragen beides; freiwilliges Feld „Koffein je Portion (mg)“ unter „Mit Koffein“, die Menge steht im Produktdetail. Unbekannte Kategorien gelten nicht als Gel, lange Produktnamen stehen ganz im Inhalt. Nachbesserung 01.01.2027 (noch in keinem TestFlight-Build): mg-Feld auch beim Anlegen im Einkauf, Koffein bei Getränken und Riegeln sichtbar, unbekannte Kategorie muss nach dem Übernehmen gewählt werden.

**Farbe bei nahem MHD (30.12., PR 25):** Packungen verblassen nicht mehr; Zeilentitel der Farbwahl trennen bei großer Schrift. TestFlight-Build 14 (Merge c16ddca) ist als Archiv vorbereitet, Upload nach Sichtung der Bilder; `CURRENT_PROJECT_VERSION` wird beim Archivieren gesetzt. Offen: „Im Katalog stöbern“ auf „Bestand“ ist bei großer Schrift abgeschnitten.

**Katalog-Farben (29.12.):** Der Import setzt Packungs- und Geschmacksfarbe aus einer Farbliste (`--colors`); „Vorschlag übernehmen“ trägt sie ins Formular ein (seit Build 13). Der Maintainer hat am 29.12. importiert: Development und Production, 158 Einträge mit Farben.

**Testlauf (29.12.):** Stufen Doku, klein und voll, der volle Lauf auf fünf Macs verteilt, `scripts/test.sh changed` prüft nur das Betroffene. Stufen, Rezept und Zeiten: `docs/TESTLAUF.md`.

**Zweitprüfung Natrium und Essensplan (29.12.):** Fehler im Rechenkern (Salz und Natrium im Ist, Trinkmomente, Fälligkeit, Vorschlag, Katalog-Abgleich) und in der Anzeige (unbekanntes Natrium, Kopfzeile, Kauf-Text, VoiceOver) behoben, je mit Test. Entscheidungen in `docs/entscheidungen.md`.

**Essensplan auf dem Karoo (29.12.):** Abgenommenes Konzept mit Entscheidungen, Testfällen und Reihenfolge zum Bauen in `docs/konzept-karoo.md`; die Route ist freiwillig, Strecke und Zeit reichen (Abschnitt 5.1). Der Rechenkern ist auf `main`, die Test-App liegt im Repo `carbstock-karoo`; die Datenfelder auf dem Karoo (Stufe 4) folgen.

**Natrium, Bicarb, 0 g Kohlenhydrate (28.12.):** Produkte ohne Kohlenhydrate (nur mit Natrium), Bicarb-Schalter, Zeichen an der Packung, beides im Katalog, in der Sicherung und im Schema. Alle Felder vom 27. und 28.12. sind in Production veröffentlicht (Lino 28.12., am 29.12. lesend geprüft). Offen (Sortiments-Karte): Kategorie im Katalog, Recovery-Produkte, Natrium aus Open Food Facts.

**Packungen und Farben (28.12., PR 14):** eigene Packung je Kategorie, Packungs- und Geschmacksfarbe je Produkt, Geschmack im gemeinsamen Katalog; dazu HIG-Behebungen (VoiceOver nennt die Farbe auch bei „Automatisch“) und erfundene Namen in den Beispieldaten. Das Schema ist in Production veröffentlicht (Lino 27.12., am 28.12. lesend geprüft). Nächster TestFlight-Build: 0.1.0 (11).

**App-Symbol (27.12.):** gefülltes Gel auf Orange (Linos Wahl „A“) liegt auf `main`, kommt mit dem nächsten TestFlight-Build.

**TestFlight-Build 10 (27.12.):** 0.1.0 (10) mit den HIG-Behebungen (Stand 3530d80) intern im Test, in App Store Connect VALID, extern zuweisbar (nicht eingereicht), „Was testen“ gesetzt. Am Gerät ungeprüft.

**HIG-Befunde (25.12.):** Produkt und Charge bearbeitbar, Rückfrage vor Verwerfen, Löschen und Zusammenführen, Aktionen auch ohne Wischen, dauerhafte Feldbeschriftungen, tippbare Buchungsmengen. Entscheidungen in `docs/entscheidungen.md`, E2E in `AppUITests/HigFixesUITests.swift`.

**App-Symbol (24.12., Karte C704E22F):** neues Symbol (hell, dunkel, getönt), TestFlight-Build 6 intern, in App Store Connect VALID, „Was testen“ gesetzt, keine externe Prüfung eingereicht. Am Gerät ungeprüft.
**Essensplan, Rechenkern (28.12., Teil A):** `FuelPlan.swift` und `FuelSuggestion.swift` in `CarbStockCore` (Flaschen, Vorschlag, Soll/Ist, Verspätung, Salz/Bicarb, Planformat v1), K-1 bis K-12 und K-14 bis K-16 als gemeinsame JSON-Testfälle. Noch ohne Oberfläche und ohne Speicherung.

Diese Datei ist die Quelle der Wahrheit für den Arbeitsstand. Bei jeder Änderung des Stands mitpflegen.

## Design „Folie“ (auf `main`)

- Alle Ansichten umgestaltet, Richtlinien-Befunde behoben, `main` (App-Icon, Build 6) eingemergt.
- Tests 24.12.2026: 243 App-Tests grün; 52 UI-Tests grün (48 im vollen Lauf, 4 nach Anpassung der Tests im Wiederholungslauf).
- Bewusst abweichend von der Vorlage: Systemschrift in Auswahl- und Datumsfeldern (entschieden 24.12.), dritte Textzeile im Bestand (siehe `docs/entscheidungen.md`).
- Restarbeit 24.12.: „Nachschlagen“ in Schriftfarbe statt Rot, gesperrtes Minus bei Menge 1 sichtbar (`DisabledLookupButtonUITests`, `DisabledMinusUITests`).
- TestFlight: Build 7 und 8 wurden nie hochgeladen; die Gestaltung ist in Build 10 enthalten.

## Was steht (main)
| Bereich | Stand | Nachweis |
|---|---|---|
| Grundgerüst | XcodeGen-Projekt, iOS 26+, nur iPhone, Bundle `de.linolaske.carbstock`, Entitlements iCloud/CloudKit + Push + KVS, PrivacyInfo | `scripts/test.sh` grün |
| Speicher | SwiftData, zwei Konfigurationen: „Inventory“ → privates CloudKit, „Training“ → lokal (O-01 B). Ohne Berechtigung (`CARBSTOCK_CLOUDKIT=NO`) rein lokal | `StoresTests`, `SchemaRulesTests` |
| M1 Rechenkern | Ledger (Σ delta, Idempotenz, Storno, Konflikte), FEFO, Expiry, Verbrauch-zuerst, Bedarf/Prognose/Reichweite/Verfall/Versorgungslücke, Kauf-Urteil R1–R6, Packlisten-Planer, ReminderPlanner | 69 Core-Tests (TV-1…TV-8, AC-G4) |
| M2 Bestand | Liste, Suche/Filter, ±-Schnellbuchung (FEFO), Formular Produkt+Charge, Detail mit Chargen, Archiv, Konfliktanzeige; 5 Tabs, Einstellungen per Zahnrad | App-Tests |
| M3 Haltbarkeit | App rechnet nur noch über `CarbStockCore`; Tab „Zuerst“ (Entsorgen nach Bestätigung, Trotzdem nutzen, Badge); lokale Erinnerungen (Sammelmeldung 60/30 Tage, ≤ 50, Schalter je Gerät, Berechtigung erst beim Einschalten) | 31 App-Tests gesamt |

| M4 Training und Prognose | Sessions, Wochenvorlage, Carbs/h-Einstellung, Tab Bedarf (7/28/84 Tage, Reichweite, Ampel, Verfallsrisiko, Versorgungslücke) | App-Tests |
| M5 Einkauf | Tab „Einkauf“: Kauf-Entscheider (Angebot mit Produkt, Menge, Gesamt-/Stückpreis, Versand, Rabatt, MHD, Kaufhorizont, Schnäppchenregel; Urteil R1–R6 mit Begründungszeilen, €/100 g Carbs), Einkaufsliste (aus Urteil oder manuell; „Gekauft“ = Charge + purchase-Buchung nach Bestätigung), Verlauf (`PurchaseEvaluation`-Snapshots; nur nach Sichern, Gekauft oder Verwerfen). Core: `OfferPricing`. Modell nur additiv erweitert (`ShoppingListItem.expiryDay/offerJSON/batchID`, `PurchaseEvaluation.verdictQuantity`) | Core- und App-Tests, AC-K1…K7 |

| M6 Packliste | Planer je Session oder freiem Ziel, Abhaken = eine Buchung, Haken weg = Gegenbuchung, Rest zurücklegen, Fertig = schreibgeschützt | AC-L1…L6 |
| M7 Sicherung (Teil) | Export/Import JSON (idempotent), doppelte Produkte zusammenführen, Alle Daten löschen, iCloud-Status | App-Tests |
| Sicherung vollständig (26.11.) | Zusätzlich in Export und Import: Einkaufsliste, Einkaufsverlauf, Packlisten samt Posten (der Haken bleibt, weil die Posten-ID erhalten bleibt) und die Anlege-/Änderungszeitpunkte von Produkten, Chargen, Sessions und Carbs/h-Abweichungen. Neue JSON-Schlüssel `shoppingItems`, `purchaseEvaluations`, `packLists`, `recordTimes`, `carbRateTimes`; Dateiversion bleibt 1, alte Sicherungen bleiben lesbar, eine ältere App ignoriert die neuen Schlüssel. Eine schon vorhandene Packliste bleibt beim Import unverändert, auch ihre Posten (sie kann inzwischen neu berechnet sein). Kein `@Model` und kein CloudKit-Schema geändert | `BackupCompletenessTests` (5), 3 Core-Tests, UI-Test `BackupRestoreUITests` (hell, dunkel, echter Dateien-Dialog) |

| M8 (Teil) Erster TestFlight-Build | App-Icon (damals Platzhalter), signiertes Release-Archiv, Upload **0.1.0 (1)** am 23.11. über Xcode, in App Store Connect verarbeitet (VALID, Verteilung „intern“). Distribution-Signierung geprüft: `aps-environment=production`, iCloud-Umgebung Production, `get-task-allow=false` | Archiv + IPA-Prüfung, Core 92 Tests, App-Tests grün |

| Upload-Prüfung Health-Texte (26.11.) | App Store Connect verlangt mit der HealthKit-Berechtigung auch `NSHealthUpdateUsageDescription`; daran scheiterte am 24.11. der erste Upload-Versuch von 0.1.0 (3). Der Text sagt, dass die App nichts in Apple Health schreibt (weiterhin `toShare: []`). `scripts/test.sh` läuft jetzt mit `-collect-test-diagnostics never` | `InfoPlistTests` (rot, dann grün) |
| M4b Allgemein nutzbar (Teil) | Ersteinrichtung der Carbs/h je Art beim ersten Start (Sheet, überspringbar, nur Abweichungen vom Vorschlag werden gespeichert, Gerät merkt „erledigt“). Keine festen persönlichen Werte. Nicht im Test-/Beispieldaten-Start | 4 App-Tests `RateSetupTests`; Sheet im Simulator gesehen (23.11.) |
| M4b Leerzustand (24.11.) | Frischer Start ohne Daten: alle fünf Tabs zeigen einen neutralen Leerzustand, Bedarf ohne Vorrat und ohne Bedarf zeigt nur „Bedarf unbekannt“ statt Zeilen aus Nullen (`DemandScreen.showsForecast`). Keine Vorbelegung außer den ausdrücklich als „Vorschlag“ gekennzeichneten Carbs/h der Ersteinrichtung. UI-Test `EmptyStateUITests` (hell, dunkel, größte Schrift, Ersteinrichtung; Startargument `-CarbStockShowSetup`) | `EmptyStateTests` (3), 6 UI-Tests; Bilder in runtime/nachweise/carbstock-m4b |
| M4b Leerzustand verschwindet (24.11.) | UI-Test `EmptyStateGoesAwayUITests` (hell, dunkel): Bestand, Training und Bedarf zeigen den Leerzustand am Anfang, nach dem ersten Eintrag (Produkt über das Formular, Session über „Session anlegen“) ist er weg; Produkt entfernen (ohne Buchungen) und Session löschen bringen ihn zurück. Gegenprobe: mit erzwungenem Leerzustand schlagen alle 6 Tests fehl. Hinweis: Ein Produkt mit Buchungen wird beim „Archivieren“ nur archiviert und liegt im Filter „Archiv“; das ist bewusst kein Leerzustand | `AppUITests/EmptyStateGoesAwayUITests`; Bilder vorher/während/nachher als Anhänge des Testlaufs |
| M6 Packliste, UI-Test (24.11.) | `PackListUITests` (hell, dunkel): Packliste aus der Session anlegen, Haken setzen (Bestand sinkt), Haken entfernen (Bestand wie vorher), erneut abhaken und Rest zurücklegen („1 zurückgelegt · verbraucht 3“). Sichtprüfung der Bilder erledigt | `AppUITests/PackListUITests` |
| Geschmack (Lino 23.11.) | Optionales Feld „Geschmack“ am Produkt: Formular, Liste, Suche, Detail (nachträglich änderbar), Einkauf (Entscheider, Liste, Gekauft), Packliste, Zuerst, Bedarf. Sicherung/Import mit `flavor` (fehlt in alten Dateien = keiner, Version bleibt 1). Doppelerkennung berücksichtigt den Geschmack. Schema: ein neues optionales Feld `Product.flavor`, additiv | Core 122, App 127 Tests (vor den Zusätzen); Karte „Geschmacksrichtungen tracken“ |
| Koffein-/Laktatzusatz (Lino 23.11.) | Zwei Ja/Nein-Optionen „Mit Koffein“ / „Mit Laktat“ als Geloption am Produkt (nur Kategorie Gel): Formular, Einkauf (Neues Produkt), Detail (nachträglich änderbar), Liste, Titel in allen Auswahlen. Sicherung/Import und Einkaufsverlauf mit `hasCaffeine`/`hasLactate` (fehlen in alten Dateien = nein, Version bleibt 1). Doppelerkennung berücksichtigt die Zusätze. Ohne Mengen, Grenzwerte, Hinweise. Schema: zwei neue Felder `Product.hasCaffeine`/`hasLactate` mit Vorgabewert false, additiv, gemeinsame Migration mit `flavor` | Core 128, App 134 Tests; Karte „Geschmacksrichtungen tracken“ |
| Review-Nacharbeit (23.11.) | Ersteinrichtung und „Carbs pro Stunde“ bei größter Schrift: Name und Wert vollständig lesbar (`RateStepperRow`, bei großer Schrift zweizeilig). Orange auf Weiß lag bei 2,9:1: Akzent, Warnton und Knopffläche jetzt ≥ 4,5:1 in hell und dunkel, per `ContrastTests` gemessen. `CarbRateOverride.updatedAt` additiv, jüngster Eintrag gewinnt. Spec: 7.6 (Dublettengrenzen 60 % / 15 min / längeres Fenster / Dauer 0), Abschnitt 12 (HealthKit) | Core 132, App 140 Tests; Karte „Review-Nacharbeit“ |
| Listenzeile bei größter Schrift (23.11.) | Bestandsliste: Bei Bedienungshilfen-Schriftgrößen rutschen die Knöpfe −/+ unter den Text, der Name bricht an Wortgrenzen um statt Buchstabe für Buchstabe zu zerfallen (`ProductRowView.stacksControls`). Vorher/Nachher im Simulator gesehen | 1 App-Test; Brain-Entscheidung (Qualitätsmangel) |
| Inventarisierungshelfer (Lino 23.11.) | Bestand → „Inventur“: **Erstaufnahme** (Produkt, Menge, MHD, mehrere Chargen am Stück, Neues Produkt) und **Zählen** (gezählt gegen erwartet, bucht nur die Differenz als `adjust` mit Notiz „Inventur“, Bestätigung, Zusammenfassung). Core `InventoryCount` verteilt die Differenz auf Chargen (Spec 4.6). Kein neues Datenfeld, kein Schema-Eingriff. Hell, dunkel, größte Schrift im Simulator gesehen | Core 142 (+10), App +5 Tests; Karte „Inventarisierungshelfer“ |
| M9a Externe Aktivitäten (Core) | `ExternalActivity`, idempotenter Import, Duplikatregel (≤ 5 min, ≥ 80 %, Sportart; „Vielleicht doppelt“), Nutzerentscheidungen, Zählung einmal, Vorschlag „erledigt“ | 26 Core-Tests (AC-X1…X5), Core gesamt 118 |
| M9c Apple Health (Lesen) | Tab Training → „Fahrten aus Apple Health“: einlesen (nur Radfahrten, 90 Tage, Beginn und Dauer), Duplikate zusammengefasst, Vorschlag „Session als erledigt markieren“ (bucht nichts), Ausblenden, Löschen. Store „Imports“ lokal, vom Geräte-Backup ausgenommen, nicht im Export; „Alle Daten löschen“ räumt ihn. HealthKit-Entitlement + Nutzungstext gesetzt. Quelle hinter Protokoll (`WorkoutSource`), Tests mit Attrappe | 10 App-Tests `ActivityServiceTests`, Schema-Test Imports; App gesamt 117 grün |
| **Gate G1 Schema-Review (25.11.)** | **Erledigt:** alle 12 `@Model`-Typen erfüllen die CloudKit-Regeln, kein Verstoß, keine Modelländerung. Neuer Test im Core-Paket (`ModelSourceRulesTests`, läuft ohne Simulator und in der CI), App-Test prüft zusätzlich Vorgabewerte am echten Schema. Fund behoben: Sicherung behält jetzt Bezugsquelle, Buchungsnotiz, Session-Titel/-Notiz/-Startzeit (Version bleibt 1, alte Sicherungen lesbar) | `docs/G1-SCHEMA-REVIEW.md` |
| CloudKit-Schema-Werkzeug (25.11.) | DEBUG-Werkzeug „Schema anlegen“ (Schema `CarbStockSchema`), im Release-Build nicht enthalten; Prüfskript `scripts/pruefe-cloudkit-schema.py` (nur lesend). Der Werkzeug-Weg lief nie echt (kein iCloud-Konto im Simulator); das Development-Schema wurde stattdessen per `cktool` aus `cloudkit/schema.ckdb` importiert und per Export belegt | `CloudKitSchemaFileTests`, `CloudKitSchemaToolTests`, `CloudKitSchemaUITests` (hell, dunkel) |
| M4b Leerer Bestand trotz Produkten (25.11.) | Ist alles archiviert oder blendet ein Filter alles aus, erschien fälschlich der Such-Leerzustand. Jetzt „Alle Produkte archiviert“ (Knopf „Archiv anzeigen“) bzw. „Keine passenden Produkte“ („Filter zurücksetzen“); Suche ohne Treffer wie bisher | `InventoryListTests.emptyListNamesTheRightReason`, `EmptyStateGoesAwayUITests` (hell, dunkel) |
| Barcode (Lino 28.11.) | Additives Feld `Product.barcode` (Prüfziffer, eine Schreibweise je GTIN, in Sicherung/Import, bleibt beim Zusammenführen). Bestand → „Barcode scannen“ (VisionKit oder Handeingabe): bekannt → Produkt, unbekannt → Formular, doppelt → Hinweis/Auswahl; im Detail setzen/entfernen. Open Food Facts **nur auf Knopfdruck**, nur die Nummer, Vorschlag erst nach Bestätigung (Spec 4.7). Ändert die Netzwerk-Regel in `CLAUDE.md` | Core `BarcodeTests`, `OpenFoodFactsTests` (Fixture); App `BarcodeAppTests`; UI `BarcodeUITests` (hell, dunkel). **Kamera auf echtem Gerät ungeprüft** |

Bekannte Verhaltensdetails: ±-Schnellbuchung bucht nicht, wenn nur abgelaufener Bestand da ist (Meldung in der Liste); Abgang über mehrere Chargen meldet `insufficientStock` statt negativ zu buchen. Negativer Bestand entsteht damit nur noch durch Sync-Überschneidung (TV-8) und wird als Konflikt angezeigt.
Nicht geprüft: Erinnerungen auf einem echten Gerät (Spike S3), Tippen auf Meldung → Tab „Zuerst“ ohne UI-Test.

## Pflege-Runde 22.12.2026
- Behoben, je mit Test (`CareRoundTests`, `CareRoundUITests` hell/dunkel): Buchen über den Chargenbestand hinaus; „Entsorgen“ ohne Wirkung nach einer Korrektur; Verlust in „Stück“ statt g/ml; Erinnerungen nicht neu geplant nach Archivieren/Umbenennen; Lösch-Frage versprach Wiederherstellen; Angaben zur ersten Charge ohne Menge gingen verloren; Speicherfehler beim Buchen und Charge-Anlegen blieben stumm.
- Offene Aufräumkarten: DEBUG-Schema-Werkzeug entfernen (der Weg ist `cktool`); Doppelungen zusammenlegen (Produktliste, Euro→Cent, FEFO-Vergleich); ungenutzten Code entfernen.
- Offene kleine Verbesserungen: Grammmengen beim Buchen eintippen; Produktformular nicht wegwischbar; Packliste mit Einheit und erhaltener Aufteilung bei „Neu berechnen“.

## Gemeinsamer Produktkatalog (Stufe 1 und 2, 02.12.2026, nur Development)
- Entscheidung Lino 02.12.: erlauben, vor der Veröffentlichung durch Maintainer oder Claude-Agent prüfen. Regel in `CLAUDE.md`.
- Core (`Catalog.swift`, Tests `Catalog*Tests`, `ScanResolverTests`): Zusammenführung, Rechte, Moderationsvorschlag, Scan-Reihenfolge, Feldabbildung.
- Schema: `CatalogSubmission` (nicht öffentlich) und `CatalogEntry` (öffentlich lesbar, nur `Admin` schreibt) in **Development**; Production unberührt. Details: `docs/KATALOG-SCHEMA.md`.
- App: `CloudKitCatalog.swift`, Abruf Katalog → Open Food Facts auf Knopfdruck, „Zum Katalog beitragen“ in der Produktansicht.
- Entwürfe zur Abnahme: `docs/DATENSCHUTZ-ENTWURF.md`, `docs/APP-STORE-LABEL-ENTWURF.md`.
- UI-Test `CatalogUITests` (03.12., hell und dunkel) mit nachgestellter Datenbank `TestCatalog` statt CloudKit (nur DEBUG, Umgebung `CarbStockCatalog`/`-Submit`/`-DelayMs`): Treffer im Katalog ohne Open Food Facts, Katalog-Ausfall fällt auf Open Food Facts zurück, „Zum Katalog beitragen“ nur nach Bestätigung (Abbrechen, ohne iCloud, Fehler, gesendet). Ohne CloudKit im Build gibt es den Abschnitt nicht (kein toter Knopf).
- Nachforderung der Abnahme (03.12.): Beitrag und Eintrag tragen die Basiseinheit (`baseUnit`, additiv in Development eingespielt, Export `cloudkit/development-stand-2026-12-03.ckdb`), Stück-Einträge zeigen „je Stück“ und füllen kein Gramm-Produkt. Konto wird vor dem Knopf geprüft (ohne iCloud, eingeschränkt, vorübergehend, nicht prüfbar, je mit Weg), Bestätigung nennt die Werte, „Wird gesendet …“, Angebot zum Beitragen direkt nach dem Anlegen. Herkunft und „von N bestätigt“ vor den Knöpfen; „nur Open Food Facts nicht erreichbar“ eigene Meldung. Spec 4.7/4.8 und KONZEPT nachgezogen. Packungsgröße: führt CarbStock nicht, wird nicht gesendet.
- Nachforderung der Abnahme (04.12.): Der eigene Beitrag wird am Produkt gespeichert (`catalogContributedAt`, `catalogContributedValues`, additiv, synchronisiert, nicht in der Sicherungsdatei) und im Detail statt des Knopfs gezeigt („Du hast dieses Produkt am … beigetragen“); nach geänderten Werten „Geänderte Werte beitragen“. „Prüfe iCloud …“, „iCloud gerade nicht bereit“ und „nicht prüfbar“ mit Bild im UI-Test; „Erneut prüfen“ zeigt die Prüfung. Formular: Abbrechen als Symbol, damit der Titel „Produkt anlegen“ ganz passt. Ohne iCloud kürzerer Weg. Silbentrennung: SwiftUI bietet dafür keine öffentliche Schnittstelle, bleibt offen. Neue Felder im privaten Schema (`CD_catalogContributedAt`, `CD_catalogContributedValues` + `_ckAsset`): `schema.ckdb` ergänzt, per cktool nach Development importiert (Export `cloudkit/development-stand-2026-12-04.ckdb`, `pruefe-cloudkit-schema.py`: CD_Product 26 Felder, stimmt überein). **Production-Deploy macht Lino** (vor einem Build mit diesem Stand).
- Dritte Abnahmerunde (04.12.): Hinweis nach Änderung lautet „Am … hast du dieses Produkt beigetragen. Seitdem hast du es geändert, dein Beitrag enthält noch die alten Werte.“ (UI-Test mit Bild über eine Barcode-Änderung, denn nur der Barcode ist nach dem Anlegen änderbar); Fußzeile „Freiwillig …“ nur beim Knopf, Angebotsfrage entfällt nach dem Senden; ein Fehler beim Vermerken am Produkt wird angezeigt statt verschluckt. „Carbs“ bleibt als Fachbegriff (Umbenennung wäre app-weit, eigener Auftrag).
- Vierte Abnahmerunde (04.12.): Nach einer Barcode-Änderung ersetzt „Geänderte Werte beitragen“ den eigenen alten Beitrag wirklich: Der Datensatz unter dem alten Barcode wird vor dem Speichern des neuen gelöscht (Core `CatalogRecord.submissionWrite`, App `CloudKitCatalog.save(_:replacing:)`). Hinweis, Bestätigung und Dank nennen den alten Barcode und das Zurückziehen. Der Hinweis „Gesendet, aber am Produkt nicht vermerkt“ hat ein UI-Bild (Testschalter `CarbStockCatalogRemember=fail`) und verschwindet nach einem späteren erfolgreichen Vermerken. Ungeprüft gegen echtes CloudKit (Löschen mit `_creator`): gehört zu Linos Zwei-Konten-Test. Beobachtung ohne Auftrag: Das Produktformular lässt sich nach unten wegwischen und verwirft dabei Eingaben.
- **Offen (nur Lino):** CloudKit-User-Token für das Prüf-Werkzeug, Admin-Rolle zuweisen, Rollen-Test mit zwei Konten, Datenschutz/Label freigeben, Production-Deploy. Ungeprüft: echter Lauf gegen Development auf einem Gerät.

## Build 0.1.0 (4): in TestFlight, intern im Test (29.11.)
- Inhalt: Barcode-Scan und Open Food Facts. Archiv aus `92e7de8`; auf diesem Stand: Core 178, App- und UI-Tests 226 bestanden, 2 übersprungen (Schema-Läufe nur auf Wunsch), Icon-Prüfung ohne Befund.
- Danach nur UI-Tests ergänzt (`81f1e54`, kein App- oder Core-Code): Meldungen, Ladezustand, Vorschlag und Doppel-Hinweis verschwinden wieder; `BarcodeUITests` 8 bestanden, hell und dunkel. Gegenprobe ohne die Zurücksetz-Zeilen: die drei geprüften Tests schlagen fehl.
- IPA vor dem Upload geprüft (Apple Distribution): `aps-environment=production`, iCloud-Umgebung Production, `get-task-allow=false`, HealthKit vorhanden, Kamera-Zweckerklärung deutsch, kein Test-Stub im Binary.
- Hochgeladen am 29.11. nach Freigabe, ohne `testFlightInternalTestingOnly`. App Store Connect: VALID, `usesNonExemptEncryption=false`, Gruppe `intern` (Zugriff auf alle Builds, 1 Tester) mit `IN_BETA_TESTING`, extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ (de-DE) steht am Build.
- CloudKit-Schema mit `CD_barcode` seit 29.11. in Production (siehe „CloudKit-Schema“).
- Beim Maintainer: Kamera am Gerät prüfen; externe Gruppen zuordnen und zur Beta-Prüfung einreichen.
- Bekannt, nicht in diesem Build behoben: Der deaktivierte Knopf „Bei Open Food Facts nachschlagen“ ist nicht ausgegraut (Text in Schriftfarbe, Symbol orange); eigene Folgekarte.

## Build 0.1.0 (3): in TestFlight, intern im Test (26.11.)
- Archiv aus `02805f6` (Icon C v2, vollständige Sicherung, Health-Schreib-Text). Auf diesem Commit: Core 157, App- und UI-Tests 192 bestanden, 2 übersprungen (Schema-Läufe nur auf Wunsch), Icon-Prüfung ohne Befund.
- IPA vor dem Upload geprüft (Apple Distribution): `aps-environment=production`, iCloud-Umgebung Production, `get-task-allow=false`, HealthKit vorhanden.
- Hochgeladen am 26.11. nach Freigabe, ohne `testFlightInternalTestingOnly`. App Store Connect: VALID, `usesNonExemptEncryption=false`, Gruppe `intern` (Zugriff auf alle Builds, 1 Tester) mit `IN_BETA_TESTING`, extern `READY_FOR_BETA_SUBMISSION`. „Was testen“ (de-DE) steht am Build.
- Beim Maintainer: externe Gruppen anlegen/zuordnen und zur Beta-Prüfung einreichen.
- Bekannt, nicht in diesem Build behoben: „1 Sessions“ (Einzahl).

## Barcode: was nur Lino tun kann / noch offen
- **Erledigt (29.11.): CloudKit-Schema in Production.** Der Maintainer hat deployt; `CD_Product.CD_barcode` und `CD_barcode_ckAsset` stehen in Production (nur lesend belegt, siehe „CloudKit-Schema“). Ob ein Barcode zwischen Geräten ankommt, ist ungeprüft (Spike S1).
- **Kamera am echten Gerät:** Erlaubnisabfrage, Erkennung (EAN-13, EAN-8, UPC-A, UPC-E), kleine und gewölbte Gel-Verpackungen. UPC-E mit der Kamera ist nur nach Dokumentation gebaut.
- **Datenschutz-Etikett und -Text** müssen den Abruf bei Open Food Facts berücksichtigen (siehe `docs/KONZEPT.md` §4).
- Mögliche Folgekarten: weitere Quelle (ean-search.org, kostenpflichtig), Beitragen zu Open Food Facts, Marke am Firmenpräfix erkennen. (Gemeinsamer Katalog: gebaut, siehe oben.)

## Zu TestFlight allgemein
- **Erledigt (25.11.): CloudKit-Schema in Production** (siehe „CloudKit-Schema“). Ob die TestFlight-Version damit synchronisiert, ist noch an keinem Gerät belegt (Spike S1).
- Build-Nummer vor jedem weiteren Upload erhöhen (`CURRENT_PROJECT_VERSION` in `project.yml`).
- Export-Hinweis: Mit Homebrew-rsync im PATH scheitert Xcodes IPA-Export („--extended-attributes unknown option“). Abhilfe: `PATH=/usr/bin:/bin:/usr/sbin:/sbin:… xcodebuild -exportArchive …`.

## Zu Apple Health: was nur Lino tun kann / noch offen
- **Capability HealthKit in der App-ID:** Xcode ergänzt sie beim nächsten signierten Archiv automatisch (Portal-Änderung durch Automatic Signing). Erst nach Linos Okay archivieren; der Build 0.1.0 (1) enthält noch kein HealthKit.
- **Datenschutz-Etikett / Review-Text:** Health wird gelesen, nicht erhoben („Collect“ = Übertragung vom Gerät); Etikett und Datenschutzerklärung (M8b) bewertet Lino. Der Nutzungstext steht in `project.yml`.
- **Spike S4 (zwei Geräte, echte Health-Daten):** ungeprüft. Die App nimmt nicht an, dass jede Fahrt auf jedem Gerät liegt; der Abgleich läuft zeitbasiert (AC-X3), nicht über die Health-UUID.
- **Sicht-Prüfung mit Health-Daten** steht aus: Leerzustand von „Fahrten“ im Simulator gesehen (23.11.), aber ohne Fahrten; Listen, Vorschläge und „Vielleicht doppelt“ nur durch Attrappen-Tests belegt.

## CloudKit-Schema (in Production, zuletzt 28.12.)
- **Stand:** Der Maintainer hat das Schema am 25.11. nach Production deployt und am 29.11. um die Barcode-Felder ergänzt. Am 29.11. per `scripts/pruefe-cloudkit-schema.py --environment production` (nur lesend) belegt: `CD_Batch` (18 Felder), `CD_Product` (23, mit `CD_barcode` STRING und `CD_barcode_ckAsset` ASSET), `CD_PurchaseEvaluation` (13), `CD_ShoppingListItem` (16), `CD_StockMovement` (17), „Schema stimmt überein“. Development ebenso.
- **Wie angelegt:** `cloudkit/schema.ckdb` per `cktool` nach Development importiert, ohne iCloud-Anmeldung (gespeicherter CloudKit-Management-Token):
  ```
  xcrun cktool import-schema --team-id J2DU2P47XW --container-id iCloud.de.linolaske.carbstock \
    --environment development --validate --file cloudkit/schema.ckdb
  scripts/pruefe-cloudkit-schema.py            # Development gegen die Datei, nur lesend
  ```
- **Herkunft der Felder:** Abbildung Core Data → CloudKit nach Apple („Reading CloudKit Records for Core Data“); `CloudKitSchemaFileTests` hält die Datei feld- und typgenau am SwiftData-Modell. Bei Modelländerungen (nur additiv): Datei ergänzen, Test grün, neu importieren.
- **Ab jetzt endgültig:** In Production lassen sich Satztypen und Felder nicht mehr umbenennen oder löschen. Neue Felder nur additiv: Modell, `schema.ckdb`, Import nach Development, Prüfung; den Deploy nach Production macht nur der Maintainer.
- **Production belegt (22.12.):** `scripts/pruefe-cloudkit-schema.py --environment production` meldet „Schema stimmt überein“ (`CD_Product` 26 Felder, mit den Katalog-Beitragsfeldern). Auch `CatalogSubmission` und `CatalogEntry` stehen in Production (nur lesend per `cktool export-schema`); Rollen und Zwei-Konten-Test bleiben ungeprüft.
- **Build 0.1.0 (5):** am 22.12. archiviert und als Probeexport geprüft, noch nicht hochgeladen (Upload-Freigabe fehlt).
- **Noch unbelegt:** ein echter Abgleich zwischen Geräten (Spike S1). Das Schema ist per Export geprüft, nicht das Zusammenspiel der Spiegelung damit.

## Nächste Schritte (Reihenfolge)
0. **Spike S1: Abgleich auf echten Geräten prüfen** (CloudKit-Schema seit 25.11. in Production, siehe oben).
1. **M7 Rest:** Einstellungen über iCloud-KVS (O-24) bewusst noch nicht gebaut: es gibt keine synchronisierte Einstellung (Farbschwellen, Horizont, Reserve haben keine Oberfläche; Carbs/h und Erinnerungen sind gerätelokal). Baut man den `SettingsStore` jetzt, hat er keinen Nutzer. Wird mit der ersten solchen Einstellung gebaut; Prüfung am Gerät (Spike S1) liegt bei Lino.
2. **M4b Rest:** Englisch-Frage O-21 vor dem externen TestFlight. (Neutrale Leerzustände: erledigt 24.11., siehe Tabelle.)
3. **M9 Trainingsquellen:** M9a (Core) und M9c (Health lesen) stehen; Strava (M9b) wartet auf Linos Wahl A/B/C und ist laut Lino nachrangig: `docs/TRAININGSQUELLEN.md`.
4. **M8:** Barrierefreiheit, Datenschutzerklärung, TestFlight (auch extern) nach Freigabe des Maintainers. App-Icon erledigt (26.11.: abgenommener Entwurf C v2 als `App/Resources/AppIcon.icon`, Prüfung `scripts/pruefe-app-icon.py`; sichtbar ab dem nächsten TestFlight-Upload).
5. **Spikes S1/S3/S4–S7** auf echten Geräten.

## Wartet auf Lino (Board-Fragen, nicht blockierend)
- **O-01** Trainingsdaten in iCloud? Gebaut: B (lokal). Apple-Anfrage-Entwurf in `docs/SPEC.md` Anhang C – nur Lino sendet.
- **O-18** Veröffentlichung (TestFlight intern / App Store / privat).
- **O-06/O-07** echte Werte (Z2 g/h, Wochenbedarf).
- **Öffentliches Repo (AGPLv3):** freigegeben; Push erst nach Bereinigung und zweiter Prüfung.
- **App ID + iCloud-Container**: am 21.11. per Xcode-Signierung registriert (siehe `docs/APP-STORE-CONNECT.md`); **App-Store-Connect-Eintrag** weiter offen. Karte „Lino: App-Store-Connect-Eintrag und iCloud-Container anlegen“ – ab sofort möglich.

## Festgestellte Spec-Abweichungen (für die nächste Spec-Fassung)
- **TV-6**: Mit „MHD gilt bis einschließlich“ (AC-H2) ergibt MHD = heute+14 genau 15 Verbrauchstage (≈ 214 g verbraucht, 286 g Verfall). Die Spec-Zahl 300 g passt zu MHD = heute+13. Test nutzt +13 und dokumentiert das.
- **TV-2 mit Wochenvorlage**: 900 g/Woche auf Mo/Mi/Sa verteilt ergibt 107 Tage / 15,3 Wochen statt 108 / 15,5 (Teilwoche). Mit gleichmäßigem Tagesbedarf stimmt TV-2 exakt.
- **Ampel „knapp“**: Spec definiert sie nicht; Core-Annahme: Deckung 100–110 % = knapp, < 100 % = Engpass, keine Ampel bei unvollständigem Bedarf.
- Weitere Core-Annahmen stehen als Kommentare mit Spec-Abschnitt im Code (`Forecast.swift`, `PurchaseAdvisor.swift`, `PackListPlanner.swift`).
