# Gemeinsamer Produktkatalog: CloudKit-Schema und Rollen (Entwurf, nicht deployt)

Stand 02.12.2026, Stufe 1. **In CloudKit Development eingespielt (02.12., auf Linos Okay), in Production nicht.** Die Core-Logik
(`Catalog.swift`: Zusammenführung, Rechte, Scan-Reihenfolge) arbeitet gegen das Protokoll `ProductCatalog` und eine
nachgestellte Datenbank. Der Deploy nach Production bleibt beim Maintainer und hängt an der Datenschutz-/Netzwerk-Entscheidung.

## Datenmodell (öffentliche Datenbank, Container `iCloud.de.linolaske.carbstock`)
Ein Record-Typ, **ein Beitrag je Nutzer und Barcode**; die Zusammenführung (häufigster Wert, von N bestätigt) rechnet der Client
(`CatalogMerge`), nicht der Server. Record-Name: `<gtin>-<contributor>` (gtin = `Barcode.digits`, contributor = die vom
Client aus der iCloud-Nutzer-ID abgeleitete undurchsichtige Kennung; nie Klarname oder E-Mail). Ein zweiter Beitrag desselben
Nutzers überschreibt den ersten.

```
DEFINE SCHEMA
    RECORD TYPE CatalogSubmission (
        "___createTime" TIMESTAMP, "___createdBy" REFERENCE, "___etag" STRING, "___modTime" TIMESTAMP,
        "___modifiedBy" REFERENCE, "___recordID" REFERENCE QUERYABLE,
        barcode          STRING QUERYABLE SEARCHABLE SORTABLE,
        contributor      STRING QUERYABLE,
        name             STRING,
        brand            STRING,
        portionAmount    DOUBLE,
        carbsPerPortionG DOUBLE,
        submittedAt      TIMESTAMP SORTABLE,
        GRANT READ TO "_world",
        GRANT CREATE TO "_icloud",
        GRANT WRITE TO "_creator",
        GRANT WRITE TO "Admin"
    );
```

- Abfrage: `barcode == <gtin>`, alle Beiträge laden, im Client zusammenführen. Bei sehr vielen Beiträgen je Barcode später
  auf einen serverseitig geführten Eintrag umstellen (Folgekarte).
- Additiv und vom privaten Schema (`CD_*`) getrennt: neue Typen, keine bestehenden berührt.

## Rollen
| Wer | Lesen | Beitragen | Eigenen Beitrag ändern/löschen | Fremde Beiträge / ganzen Eintrag löschen |
|---|---|---|---|---|
| Alle (auch ohne iCloud) | ja | nein | nein | nein |
| Angemeldet (`_icloud`) | ja | ja | ja (`_creator`) | nein |
| Admin (Rolle `Admin`, nur Maintainer) | ja | ja | ja | ja (Moderation, z. B. Spam) |

Core: `CatalogPermissions.allows(_:by:owner:)`, getestet in `CatalogPermissionTests`. Die Rolle `Admin` wird im CloudKit
Dashboard (Security Roles) angelegt und dem Maintainer-Account zugewiesen; **ungeprüft**, ob die Rollenvergabe im Dashboard für
diesen Container so verfügbar ist (vor dem Deploy in Development ausprobieren).

## Datenschutz
Ein Beitrag enthält nur Produktstammdaten (Barcode, Name, Marke, Portion, Kohlenhydrate je Portion), keine Bestände, Preise,
Training oder Gesundheitsdaten. Die Kennung verknüpft Beiträge desselben Nutzers; sie lässt keinen Rückschluss auf die Person zu,
ist aber öffentlich lesbar. Die Datenschutzerklärung und das App-Store-Datenschutzlabel müssen vor dem Release angepasst werden
(neue öffentliche Daten, Nutzerinhalte); die Netzwerk-Regel in `CLAUDE.md` braucht eine neue Maintainer-Entscheidung, weil der
Katalog ein weiterer Dienst ist.

## Offen für den Maintainer
1. Schema in Development einspielen (`cktool`), dann Production? (Deploy ist Maintainer-Sache.)
2. Admin-Rolle: Name `Admin`, wer bekommt sie?
3. Neue Netzwerk-/Datenschutz-Entscheidung für den öffentlichen Katalog (siehe oben).

## Development-Stand (02.12.2026)
- Per `cktool import-schema` nur in Development: Export des bestehenden Schemas + `CREATE ROLE Admin;` + Typ `CatalogSubmission`
  (zuerst `--validate`, dann Import). Vollständiger Export danach: `cloudkit/development-stand-2026-12-02.ckdb`.
  `cloudkit/schema.ckdb` (nur `CD_*`) bleibt unverändert, `scripts/pruefe-cloudkit-schema.py` meldet weiter „Schema stimmt überein“.
- Rolle `Admin` ließ sich anlegen; der Export zeigt `GRANT READ, CREATE, WRITE TO Admin`. **Noch nicht belegt:** dass ein Account
  mit dieser Rolle fremde Beiträge löscht und ein normaler Account nicht. Rollen werden im Dashboard Accounts zugewiesen und die
  öffentliche Datenbank braucht einen echten Lauf mit zwei iCloud-Konten; das ist ohne Gerät/Anmeldung nicht per Token machbar.
- Bei Production-Deploy wäre `CatalogSubmission` dort ebenfalls dauerhaft (Felder nicht mehr umbenennbar).
