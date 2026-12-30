# Katalog befüllen (Import)

Das Werkzeug `scripts/import-catalog.py` legt aus einer geprüften CSV-Liste Einträge (`CatalogEntry`) im gemeinsamen
Katalog an. Packungs- und Geschmacksfarbe kommen aus einer zweiten CSV (`brand,product,flavor,packColor,flavorColor`),
zugeordnet nach Marke, Produkt und Geschmack; Zeilen ohne Treffer nennt das Werkzeug. Beide Listen liegen **nicht** in
diesem Repo.

Ohne `--apply` wird nichts gelesen und nichts geschrieben. Ohne `--environment production` geht alles nach Development.

## Einmal einrichten (Lino)
1. **Admin-Rolle:** [CloudKit Console](https://icloud.developer.apple.com) → Container `iCloud.de.linolaske.carbstock` →
   Umgebung wählen → Data → Public Database → Record Type `Users` (meldet die Abfrage einen fehlenden Index: unter Schema →
   Indexes beim Typ `Users` für `recordName` den Index `Queryable` anlegen) → den eigenen Nutzer öffnen → bei den Security Roles
   `Admin` ankreuzen → speichern. Das gilt je Umgebung (Development und Production getrennt).
2. **User-Token:** `xcrun cktool save-token --type user` und den Anweisungen folgen (Anmeldung im Browser mit derselben
   Apple-ID). Das Token landet im Schlüsselbund, nicht in einer Datei im Repo.

## Importieren
```sh
python3 -I scripts/import-catalog.py <liste.csv> --colors <farben.csv>                                   # nur anzeigen
python3 -I scripts/import-catalog.py <liste.csv> --colors <farben.csv> --apply                           # Development
python3 -I scripts/import-catalog.py <liste.csv> --colors <farben.csv> --environment production --apply  # erst nach dem Probelauf
```
Danach in der App: Produkt anlegen → „Im Katalog stöbern“.

- Ein zweiter Lauf ist gefahrlos: Was es schon gibt (gleicher Barcode oder gleiche Marke, Name, Geschmack), wird
  übersprungen. Bestehende Einträge werden nie geändert oder gelöscht –
  auch ihre Farben nicht.
- Neue Listen zuerst gegen Development laufen lassen. Versteht das
  Werkzeug die Antwort von `cktool` nicht, bricht es ab, ohne zu schreiben.

## Zurücknehmen
`xcrun cktool delete-record` mit dem Record-Namen aus der Console, oder in der Console löschen.
