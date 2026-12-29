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

Der erste Start eines neuen Simulators dauert auf einem GitHub-Mac 2 bis 5 Minuten. Deshalb packt ein voller Lauf einen einmal gestarteten Simulator ein (GitHub-Cache `simulator-<Fassung>`), und die anderen Läufe beginnen damit (`CARBSTOCK_SIMULATOR`). Andere Zweige sehen nur, was ein voller Lauf auf `main` abgelegt hat, also der Nachtlauf. Fehlt der Cache, startet der Lauf wie bisher einen neuen.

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

| | vorher | nachher |
|---|---|---|
| Voll bei GitHub, je Mac von Anfang bis Ende | 125 min (hell) und 55 min (dunkel), Lauf 52348881967 | 26,2 / 23,6 / 23,4 / 20,1 / 24,8 min, Lauf 52602250934 |
| Voll lokal, je Teil, ein Simulator | nicht gemessen | 7 bis 8 min, alle fünf nacheinander etwa 40 min |
| Klein lokal, größter Fall (Produktformular: 12 UI-Tests, 276 App-Tests) | gab es nicht, immer 125 min | 7,1 min |
| Klein lokal, echte Änderung im Einkauf (7 UI-Tests, 276 App-Tests) | 125 min | 4,8 min |
| Klein bei GitHub, dieselbe Änderung, fünf Macs, Lauf 52620616245 | 125 min | 9,1 bis 11,9 min, **Ziel verfehlt** |
| Rechenkern | 1,3 min | 0,3 min lokal |

Ein GitHub-Mac braucht für dieselben Tests etwa das 2,3-Fache, und die Macs dort sind verschieden schnell. Wartezeit auf einen freien Mac ist nicht mitgezählt.

Die kleine Stufe hält ihre 10 Minuten deshalb nur lokal ein. Bei GitHub vergehen etwa 8 Minuten, bevor der erste Test beginnt (Bauen 1,5 bis 2, Simulatorstart 3 bis 4, erster Start der App im Simulator 3), gleich wie wenig getestet wird. Kleine Änderungen also mit `scripts/test.sh changed` prüfen.

Wird ein Lauf wieder langsam: Die Protokolle `test-log-N` hängen am Lauf. `== build`, `== boot` und `== tests` zeigen, welcher Abschnitt es ist. Bei einer neuen iOS-Fassung zuerst die Liste der herausgenommenen Dienste in `scripts/app-tests.sh` prüfen.
