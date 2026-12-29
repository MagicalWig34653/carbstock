# Testlauf: Stufen, Rezept, Zeiten

`scripts/test_level.py` liest aus den geänderten Dateien, was zu prüfen ist. Dieselbe Auswahl gilt bei GitHub, im lokalen Mac-Lauf und von Hand.

| Stufe | Wann | Was läuft | Ziel |
|---|---|---|---|
| Doku | nur Texte (`docs/`, `*.md`) | Linux-Check, kein Mac | 1 min |
| Klein | einzelne Ansichten oder Tests, eingetragen in `SMALL` | App-Tests und die UI-Tests des Bereichs, nur Hell (geänderte Testdateien ganz) | höchstens 10 min |
| Voll | alles andere: Speicher, Löschen, Sync, Rechte, gemeinsames Design, Rechenkern, CI, Test-Werkzeuge, unbekannte Dateien; nachts; vor einem Release; Label `full-tests` | alles, Prüfbilder in Hell und Dunkel, auf fünf Macs verteilt | höchstens 30 min |

Eine neue Ansicht läuft voll, bis sie in `SMALL` steht. Ein neuer UI-Test ist sofort im vollen Lauf dabei, denn die Liste kommt aus den Quelltexten. Läuft ein ausgewählter Test nicht oder überspringt er sich, wird der Lauf rot (`test_level.py ran`).

## Von Hand

```sh
scripts/test.sh changed                                          # nur das Betroffene
python3 scripts/test_level.py parts App/Features/Demand/DemandView.swift   # was liefe hier?
scripts/app-tests.sh -only-testing:CarbStockUITests/LookUITests  # einzelne Tests
CARBSTOCK_LOOK=both CARBSTOCK_SHOTS=/tmp/shots scripts/app-tests.sh        # alles mit Bildern in Hell und Dunkel
```

`scripts/app-tests.sh` legt einen eigenen Simulator an, startet ihn nach dem Bauen, nimmt Dienste heraus, die niemand braucht (Siri, Widgets, Push …), und löscht ihn am Ende. Am Ende stehen die Zeiten im Protokoll (`== build`, `== tests`, `== total`).

Bei GitHub: `gh workflow run ci.yml --ref <zweig>`, mit `-f full=true` immer alles.

## Schnelle UI-Tests schreiben

- Start mit `XCUIApplication.testArguments(dark:)`. Hell und Dunkel **nie** über `XCUIDevice.appearance`: Das wirkt mit Xcode 27.3 nicht. `LookUITests` misst, dass der Weg über die App wirkt.
- Prüfbilder mit `Pictures.take`: ein Durchgang, beide Aussehen.
- Auf ein Element warten (`waitForExistence`, `poll`), keine festen Pausen.
- Antworten von Diensten anhalten und freigeben (`Hold`), keine Verzögerung in Millisekunden.
- Was der Test nicht selbst prüft, beim Start laden (`SampleData`, Umgebungswerte `CarbStockSample…`) statt es einzutippen.

- Was der Bildschirm nicht zeigt, meldet die App im Test über `TestWindows.tell`, zum Beispiel dass die Sicherung geschrieben ist. Ein verschwundener Dialog ist kein Beweis dafür.
- Bricht ein Test in Minutenschritten ein, wartet XCTest auf eine Bewegung, die nicht endet. Der Lauf nennt solche Tests am Ende („min lost“).

## Verteilung

`scripts/test_seconds.json` enthält je Test die Sekunden auf einem GitHub-Mac. Der längste Test kommt zuerst, jeweils auf den Mac mit der wenigsten Arbeit. Ein unbekannter Test zählt 60 Sekunden. Werden die Teile ungleich lang, die Zeiten aus den Protokollen übernehmen.

## Gemessene Zeiten

Alte Zahlen vom 28.12.2026 (Lauf 52348881967), neue lokal vom 29.12.2026 auf dem Mac des Maintainers, ein Simulator.

| | vorher | nachher |
|---|---|---|
| Klein, größter Fall (Produktformular: 10 UI-Tests, 265 App-Tests, frischer Ordner) | gab es nicht, immer 125 min | 7,1 min lokal |
| Voll, je Teil mit Bauen und Simulatorstart | 125 min (hell) und 55 min (dunkel) bei GitHub | 7,2 / 8,5 / 8,7 / 8,3 / 8,1 min lokal |
| Alle UI-Tests nacheinander | 111 min bei GitHub, nur ein Aussehen | 38,5 min lokal, Bilder in beiden Aussehen |
| Rechenkern | 1,3 min | 0,3 min lokal |

Ein GitHub-Mac braucht für dieselben Tests etwa das 2,3-Fache.
