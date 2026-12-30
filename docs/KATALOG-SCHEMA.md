# Gemeinsamer Produktkatalog: CloudKit-Schema und Rollen (Entwurf, nicht deployt)

Stand 02.12.2026, Stufe 1. **In CloudKit Development eingespielt (02.12., auf Linos Okay), in Production nicht.** Die Core-Logik
(`Catalog.swift`: Zusammenführung, Rechte, Scan-Reihenfolge) arbeitet gegen das Protokoll `ProductCatalog` und eine
nachgestellte Datenbank. Der Deploy nach Production bleibt beim Maintainer und hängt an der Datenschutz-/Netzwerk-Entscheidung.

## Datenmodell mit Moderation (Stand 02.12.2026, Development)
Maintainer-Entscheidung 02.12.2026: Beiträge werden **vor** der öffentlichen Sichtbarkeit vom Maintainer oder einem
Claude-Agenten geprüft. CloudKit kann Lesen nicht nach Feldwert einschränken (kein „Status = geprüft“ als Lesefilter). Deshalb zwei
Satztypen statt eines Statusfelds:

| Typ | Inhalt | Lesen | Anlegen | Ändern/Löschen |
|---|---|---|---|---|
| `CatalogSubmission` | ein Beitrag je Nutzer und Barcode (`<gtin>-<pseudonym>`): barcode, contributor, name, brand, flavor, baseUnit, portionAmount, carbsPerPortionG, submittedAt | Ersteller, `Admin` | angemeldete iCloud-Nutzer | Ersteller, `Admin` |
| `CatalogEntry` | geprüfter, zusammengeführter Eintrag (`entry-<gtin>`): barcode, name, brand, flavor, baseUnit, portionAmount, carbsPerPortionG, confirmations, reviewedAt | **alle** | nur `Admin` | nur `Admin` |

Ablauf: Nutzer reicht ein (nicht öffentlich) → Prüfer lädt die Beiträge zu einem Barcode, `CatalogModeration.proposal` (Core) fasst
sie zusammen (häufigster Wert, von N bestätigt) und markiert Auffälligkeiten (`singleContributor`, `disputed(Feld)`,
`implausibleCarbs`) → der Prüfer entscheidet und schreibt `CatalogEntry` mit der Rolle `Admin` → die App liest nur `CatalogEntry`.
Je Person zählt nur der neueste Beitrag: Bei gleichem Barcode überschreibt die App den eigenen Datensatz; nach einer Barcode-Änderung
löscht sie erst den eigenen alten (`<alter gtin>-<pseudonym>`, Recht `_creator`) und speichert dann den neuen
(`CatalogRecord.submissionWrite`); schlägt eins fehl, meldet die App „nicht geklappt“ und ein neuer Versuch holt beides nach. War
der alte schon weg, gilt er als zurückgezogen. Ein bereits veröffentlichter `CatalogEntry`
unter dem alten Barcode bleibt davon unberührt; der Prüfer sieht beim nächsten Durchgang für diesen Barcode einen Beitrag weniger.
Die Kennung (`contributor`) steht nie im öffentlichen Eintrag. `baseUnit` (`piece`/`gram`, seit 03.12.) sagt, wie die Portion
gemeint ist: Stück = Portion 1, Kohlenhydrate je Stück; Gramm = Portion in g. Ein Eintrag ohne `baseUnit` wird nicht angezeigt
(mehrdeutig). Felder und Gewährungen: `cloudkit/development-stand-2026-12-04.ckdb`
(Export, enthält die `CD_*`-Typen unverändert). Additiv zum privaten Schema (`CD_*`); `cloudkit/schema.ckdb` bleibt nur `CD_*`.

## Rollen
| Wer | Lesen | Beitragen | Eigenen Beitrag ändern/löschen | Fremde Beiträge / ganzen Eintrag löschen |
|---|---|---|---|---|
| Alle (auch ohne iCloud) | ja (nur geprüfte Einträge) | nein | nein | nein |
| Angemeldet (`_icloud`) | ja | ja | ja (`_creator`) | nein |
| Admin (Rolle `Admin`, nur Maintainer) | ja | ja | ja | ja (Moderation, z. B. Spam) |

Core: `CatalogPermissions.allows(_:by:owner:)`, getestet in `CatalogPermissionTests`. Die Rolle `Admin` wird im CloudKit
Dashboard (Security Roles) angelegt und dem Maintainer-Account zugewiesen; **ungeprüft**, ob die Rollenvergabe im Dashboard für
diesen Container so verfügbar ist (vor dem Deploy in Development ausprobieren).

## Datenschutz
Ein Beitrag enthält nur Produktstammdaten (Barcode, Name, Marke, Geschmack, Portion, Kohlenhydrate je Portion), keine Bestände, Preise,
Training oder Gesundheitsdaten. Die Kennung verknüpft Beiträge desselben Nutzers; sie lässt keinen Rückschluss auf die Person zu,
ist aber öffentlich lesbar. Die Datenschutzerklärung und das App-Store-Datenschutzlabel müssen vor dem Release angepasst werden
(neue öffentliche Daten, Nutzerinhalte); die Netzwerk-Regel in `CLAUDE.md` braucht eine neue Maintainer-Entscheidung, weil der
Katalog ein weiterer Dienst ist.

## Offen für den Maintainer
1. Schema in Development einspielen (`cktool`), dann Production? (Deploy ist Maintainer-Sache.)
2. Admin-Rolle: Name `Admin`, wer bekommt sie?
3. ~~Neue Netzwerk-/Datenschutz-Entscheidung~~ am 02.12.2026 getroffen („erlauben, durch Maintainer oder Claude-Agenten prüfen“); Regel in `CLAUDE.md`.

## Development-Stand (02.12.2026)
- Per `cktool import-schema` nur in Development: Export des bestehenden Schemas + `CREATE ROLE Admin;` + Typ `CatalogSubmission`
  (zuerst `--validate`, dann Import). Vollständiger Export danach: `cloudkit/development-stand-2026-12-02.ckdb`.
  `cloudkit/schema.ckdb` (nur `CD_*`) bleibt unverändert, `scripts/pruefe-cloudkit-schema.py` meldet weiter „Schema stimmt überein“.
- Rolle `Admin` ließ sich anlegen; der Export zeigt `GRANT READ, CREATE, WRITE TO Admin`. **Noch nicht belegt:** dass ein Account
  mit dieser Rolle fremde Beiträge löscht und ein normaler Account nicht. Rollen werden im Dashboard Accounts zugewiesen und die
  öffentliche Datenbank braucht einen echten Lauf mit zwei iCloud-Konten; das ist ohne Gerät/Anmeldung nicht per Token machbar.
- Bei Production-Deploy wäre `CatalogSubmission` dort ebenfalls dauerhaft (Felder nicht mehr umbenennbar).

## Nachtrag 03.12.2026: Feld `baseUnit` (Development)
- Additiv `baseUnit STRING` in `CatalogSubmission` und `CatalogEntry`: Export, Feld ergänzt, `cktool validate-schema`, dann
  `import-schema --validate` nur in Development. Export danach: `cloudkit/development-stand-2026-12-04.ckdb` (ersetzt den Stand
  vom 02.12.; Unterschied genau die zwei Zeilen). `scripts/pruefe-cloudkit-schema.py` meldet weiter „Schema stimmt überein“.
- Production unberührt.

## Nachtrag 27.12.2026: ein gemeinsamer Schema-Schritt (Development)
Additiv, alles auf einmal, damit nach Production nur **einmal** veröffentlicht wird. Vollständiger Export:
`cloudkit/development-stand-2026-12-27.ckdb` (ersetzt den Stand vom 04.12.).

| Satztyp | Neue Felder |
|---|---|
| `CD_Product` (privat) | `CD_packColor`, `CD_flavorColor` (je mit `_ckAsset`), `CD_proteinPerPortionG`, `CD_caffeinePerPortionMg` |
| `CatalogSubmission` | `flavor`, `category`, `proteinPerPortionG`, `caffeinePerPortionMg` |
| `CatalogEntry` | wie `CatalogSubmission`, dazu `packColor`, `flavorColor` (Farben des Prüfers; die Farbwahl eines Nutzers wird nie gesendet) |

Die App nutzt davon jetzt die Farben am Produkt und `flavor` im Katalog; der Rest wartet auf die Sortiments-Karte. Neue
Kategorien (Recovery, Nahrungsergänzung) brauchen kein weiteres Feld: die Kategorie ist Text. Ältere App-Versionen lesen
unbekannte Felder nicht und laufen weiter; ein Beitrag ohne Geschmack bleibt gültig.

## Nachtrag 28.12.2026: Natrium und Bicarb
Additiv, in Development und Production. Vollständiger Export: `cloudkit/development-stand-2026-12-28.ckdb`.

| Satztyp | Neue Felder |
|---|---|
| `CD_Product` (privat) | `CD_sodiumPerPortionMg` (leer = unbekannt, 0 = ohne Elektrolyte), `CD_hasBicarbonate` |
| `CatalogSubmission`, `CatalogEntry` | `sodiumPerPortionMg`, `hasBicarbonate` (nur gesetzt, wenn bekannt bzw. wahr) |

Ein Eintrag mit 0 g Kohlenhydraten ist nur mit Natrium über 0 mg gültig. Die Kategorie sendet die App seit 29.12.2026
(Sortiments-Karte); bei 0 g schlägt sie beim Übernehmen „Nahrungsergänzung“ vor.

### In Production veröffentlicht
Der Maintainer hat alle Felder vom 27.12. und 28.12. am 28.12. in einem Schritt veröffentlicht. Nur lesend geprüft am
29.12. mit `scripts/pruefe-cloudkit-schema.py --environment production`: „Schema stimmt überein“ (`CD_Product` 34 Felder).

## Nachtrag 29.12.2026: Stöbern, Kategorie und Import (kein neues Feld, kein neuer Index)
- Die App sendet `category` mit jedem Beitrag und liest sie aus `CatalogEntry`. Neuer Wert: `recovery`.
- **Stöbern** lädt alle `CatalogEntry` (Abfrage ohne Filter, in Seiten) und gruppiert und sucht auf dem Gerät.
- **Scannen:** zuerst `entry-<gtin>`, sonst Abfrage `barcode == <gtin>`. Importierte Einträge haben einen
  erzeugten Record-Namen, weil `cktool` keinen setzen kann. Builds bis 11 finden sie beim Scannen nicht.
- Import: `scripts/import-catalog.py`, Anleitung in `KATALOG-IMPORT.md`.

## Nachtrag 31.12.2026: eigene Bewertung (nur privat)
Additiv in Development: `CD_Product` `CD_rating` (INT64), `CD_ratingNote` (STRING, mit `_ckAsset`). Export:
`cloudkit/development-stand-2026-12-31.ckdb`. **Production fehlt noch**, Deploy durch den Maintainer vor einem Build mit diesem
Stand. Die Katalog-Satztypen bleiben unverändert.

## Stufe 2 (App, nur gegen Development) und Stufe 3
- **Gebaut (Commit siehe Karte):** `App/Persistence/CloudKitCatalog.swift` (Abfrage `CatalogEntry` per Record-Name, Beitrag
  `CatalogSubmission`, Beitragsmodell), `ProductLookup` fragt erst den Katalog, dann Open Food Facts, nur auf Knopfdruck;
  „Zum Katalog beitragen“ in der Produktansicht mit Bestätigungsdialog. Unsignierte Builds (`CARBSTOCK_CLOUDKIT=NO`) und Tests
  greifen nie auf CloudKit zu.
- **Production:** `CatalogSubmission` und `CatalogEntry` stehen seit dem 22.12. in Production, die Felder vom 27. und 28.12. seit dem 28.12.
- **Stufe 3 (offen):** (a) Prüf-Werkzeug für Maintainer/Agent (Beiträge laden, Vorschlag zeigen, `CatalogEntry` schreiben): braucht
  einen **CloudKit-User-Token** für die öffentliche Datenbank (`cktool save-token --type user`, nur der Maintainer kann ihn
  ausstellen); der gespeicherte Management-Token reicht nur für das Schema. (b) Beiträge zurückziehen und Meldefunktion in der
  App. (c) Admin-Rolle einem Account zuweisen und mit zwei Konten prüfen. (d) Datenschutzerklärung und Label freigeben
  (`docs/DATENSCHUTZ-ENTWURF.md`, `docs/APP-STORE-LABEL-ENTWURF.md`).
