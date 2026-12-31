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

`scripts/app-tests.sh` legt einen eigenen Simulator an, startet ihn nach dem Bauen und löscht ihn am Ende. Dienste, die niemand braucht (Siri, Hintergrundbild, Suche, Widgets, Push …), sind schon vor dem ersten Start abgeschaltet. Steht im Protokoll `warning: … unused services are off`, hat eine neue Fassung von Xcode das geändert, und der Lauf wird langsam. Am Ende stehen die Zeiten im Protokoll (`== build`, `== boot`, `== tests`, `== total`).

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

Alle Zeiten von Anfang bis Ende je Mac, ohne Wartezeit auf einen freien Mac.

| | vorher | jetzt (seit 30.12.2026, PR 36) |
|---|---|---|
| Voll bei GitHub | 109 bis 147 min (hell), rund 55 min (dunkel) | 20,9 / 19,7 / 22,5 / 22,1 / 23,0 min, Lauf 52784426089; 21,7 / 18,2 / 18,8 / 22,5 / 21,0 min, Lauf 52815194137 auf `main` |
| Voll lokal, je Teil, ein Simulator | nicht gemessen | 8,5 bis 9,5 min, alle fünf nacheinander rund 45 min |
| Klein bei GitHub, größter Fall (Produktformular: 12 UI-Tests, 277 App-Tests), fünf Macs | gab es nicht, immer alles | 7,4 / 7,8 / 8,6 / 4,7 / 7,5 min, Lauf 52810298398 |
| Klein lokal, derselbe Fall | gab es nicht | 7,0 min |
| Klein lokal, Änderung im Einkauf (7 UI-Tests, 277 App-Tests) | gab es nicht | 4,8 min, noch ohne PR 36 gemessen |
| Rechenkern | 1,3 min | 0,3 min lokal |

Zwischenstand vom 28. bis 30.12., vor PR 36: Der volle Lauf war schon verteilt, aber nicht verlässlich. Längster Teil je Lauf: 26,7 (52560764631), 26,6 (52574271271), 26,9 (52585316652), 28,4 (52585481392), 26,2 (52602250934), **33,5** (52599695077), **31,3** (52622493976) und 27,4 min (52750563139). Der kleine Lauf brauchte 9,1 bis 11,9 min (52620616245), davor bis 13,4 min (52572397275).

Der Grund war der erste Start des Simulators: Rund 280 Dienste liefen gleichzeitig an, je nach Mac dauerte das 98 bis 558 s, und danach vergingen noch fast 3 Minuten bis zum ersten Test. Jetzt starten die unnötigen Dienste gar nicht erst: Der Simulatorstart dauert 43 bis 114 s, der erste Test beginnt etwa 1 Minute später.

Wird ein Lauf wieder langsam: `== build`, `== boot` und `== tests` im Protokoll des Schritts „Tests“ zeigen, welcher Abschnitt es ist. Nur an roten Läufen hängen zusätzlich die Dateien `test-log-N` (3 Tage). Bei einer neuen iOS-Fassung zuerst die Liste der abgeschalteten Dienste in `scripts/app-tests.sh` prüfen.
