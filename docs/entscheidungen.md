# Entscheidungen (kurze ADRs)

## 2027-01-01: Auch die Tests nutzen nur erfundene Marken
- Entscheidung: Tests und Fixtures nennen erfundene Marken (Nabenwerk, Mondsattel, 7Gipfel, Produktlinie NVLT) und den erfundenen Barcode 2000000000015 aus dem Nummernkreis für den Hausgebrauch. Die Open-Food-Facts-Fixture behält Aufbau und Nährwerte der echten Antwort.
- Grund: öffentliches Repo, erfundene Testdaten (Karte D4F7D473, entschieden vom Brain am 30.12.). Die Historie bleibt unverändert.

## 2027-01-01: Abgeschnittene Knopftexte prüft ein Test durch Ablesen vom Bild
- Entscheidung: `CatalogButtonTextUITests` liest den Text des Katalog-Knopfs per Texterkennung (Vision) aus dem Bildschirmfoto, bei allen 12 Schriftgrößen. Umlautpunkte zählen nicht. Der Listentest läuft auch im kleinen Lauf, der Test für den leeren Bestand nur im vollen.
- Grund: Die Beschriftung für Bedienungshilfen bleibt vollständig, auch wenn der gezeichnete Text abgeschnitten ist. Der Knopf selbst ist seit dem 31.12. (Commit 7fbdc6b, ohne Symbol bei Bedienungshilfen-Größen) in Ordnung; mit dem alten Knopf ist der Test rot.

## 2026-12-31: CI-Artefakte nur kurz und Protokolle nur bei Fehlern
- Entscheidung: Artefakte bleiben 3 Tage. `test-log-N` wird nur bei roten Läufen hochgeladen, die Review-Bilder weiter immer. Ein fehlgeschlagener Upload macht den Lauf nicht rot.
- Grund: Der Artefakt-Speicher bei GitHub war voll (Regel des Maintainers vom 09.12.). Die Zeiten je Abschnitt stehen ohnehin im Protokoll des Schritts.

## 2026-12-31: Filter-Menü mit Umschaltern statt Auswahllisten
- Entscheidung: Die drei Blöcke im Filter-Menü sind `Section` mit `Toggle`-Einträgen; das Häkchen kommt weiter vom System.
- Grund: Über einem `Picker` in einem Menü zeigt iOS die Überschrift nicht an (Bild 31 aus Lauf 52873038217); Linos Entwurf verlangt „Darstellung“, „Gruppieren nach“, „Anzeigen“. Das Menü setzt `.toggleStyle(.automatic)`, weil der app-weite Schalter-Stil die Einträge ausgraut (Lauf 52889154525).

## 2026-12-30: Bestand als Kacheln oder Liste, gruppiert, Pulver in Viertelportionen
- Entscheidung (Maintainer 29.12.): Start mit Kacheln nach Art; „Darstellung“, „Gruppieren nach“ und „Anzeigen“ liegen im vorhandenen Filter-Menü. Die Wahl bleibt nur auf dem Gerät (`UserDefaults`), kein Datenfeld. Plus, Minus und Wischen buchen bei Pulver ¼ Portion in ganzen Gramm, Minus nimmt sonst den Rest.
- „Vorhanden“ heißt nutzbar: Abgelaufenes zieht die Schnellbuchung wie bisher nicht ab; das Mengenfenster nennt die Menge.
- Gleiche Namen in anderer Groß-/Kleinschreibung sind eine Gruppe (erste Schreibweise). Während einer Suche sind alle Gruppen offen, sonst wären Treffer versteckt.
- Bei großer Schrift zwei Kacheln je Reihe, in den Bedienungshilfen-Stufen eine. Grund: Drei Spalten zerreißen die Namen.
- Ersetzt: die Liste als einzige Darstellung.
- UI-Tests starten mit der schlichten Liste (`-CarbStockPlainList`), für die sie geschrieben sind; `InventoryViewUITests` prüft den Start wie nach einer Neuinstallation.

## 2026-12-30: Die Farbkorrektur kommt mit Build 14
- Entscheidung: Für PR 25 wird Build 0.1.0 (14) hochgeladen.
- Grund: 12 und 13 sind vergeben (Katalog) und enthalten die Korrektur nicht.

## 2026-12-29: Packungen verblassen nicht mehr bei nahem MHD
- Entscheidung: `FoilMark` zeigt die Farbe immer voll; die Entsättigung (75/55/35 %) aus dem Foliendesign vom 23.12. entfällt. Das MHD zeigen weiter Symbol, Text und Textfarbe.
- Grund: Mit wählbaren Farben sah Orange bei nahem MHD wie Karamell aus; Karte CE63D0B6 verlangt, dass die gewählte Farbe überall gilt.

## 2026-12-14: Deaktivierter Nachschlage-Knopf wird ausdrücklich grau
- Entscheidung: `ProductBarcodeSection` färbt den Knopf „Im Katalog und bei Open Food Facts nachschlagen“ per `foregroundStyle` selbst: aktiv `.tint` (orange), deaktiviert `tertiaryLabel`. Text und Symbol folgen demselben Zustand (`canLookUp`).
- Grund: Das System ließ den deaktivierten Knopf mit Schriftfarbe und orangenem Symbol stehen, er wirkte antippbar.
- Prüfung: `DisabledLookupButtonUITests` misst die Pixel des Knopfs in der laufenden App (hell und dunkel, ohne Barcode, beim Laden); der aktive Knopf ist die Gegenprobe.

## 2026-12-22: Lokale Buchungen machen eine Charge nie negativ
- Entscheidung: `InventoryService.book` und `adjust` lehnen Abgänge über den Chargenbestand hinaus mit `insufficientStock` ab; das Buchen-Fenster sperrt den Knopf und nennt den Bestand.
- Grund: Über das Buchen-Fenster ließ sich negativer Bestand erzeugen. Negativ darf er nur durch zwei Geräte werden (TV-8).

## 2026-12-22: Erneutes Entsorgen bekommt einen neuen Schlüssel
- Entscheidung: Buchungsschlüssel `expire:<Charge>`, danach `expire:<Charge>:<n>`.
- Grund: Nach einer Korrektur tat „Entsorgen“ nichts, weil der alte Schlüssel schon vergeben war. Bestehende Buchungen bleiben unverändert.

## 2026-12-22: Angaben zur ersten Charge ohne Menge halten das Speichern an
- Entscheidung: Preis, MHD oder Quelle ohne Menge zeigt „Noch nötig“ statt die Angaben zu verwerfen.
- Grund: Die Eingaben gingen ohne Hinweis verloren.

## 23.12.2026 – App-Symbol: offene Schublade mit Riegeln

- Entscheidung: `App/Resources/AppIcon.icon` ist die weiße Schublade (Vorlage carbstock-3), als flaches `.icon` (hell, dunkel, getönt; ohne Glas, Glanz, Schatten); löst „C v2 Trikottasche“ ab, die Entwürfe bleiben in `design/icon/`.
- Grund: Linos Wahl (HITL 23.12., zur weißen Schublade „Ja“).

## 2026-12-23: Designsprache „Folie“, nur das Aussehen
- Entscheidung: Alle Ansichten bekommen Grund, Karten, Schrift Kanit, Folienpackungen und die Bewegungen der Vorlage. `List`, `Form`, `NavigationStack`, segmentierte Auswahl, Stepper und Tableiste bleiben vom System.
- Grund: Funktionen, Bedienungshilfen und Apple-Richtlinien bleiben ohne Nachbau erhalten.
- Schrift: Kanit 500 und 800 Italic liegen der App bei (`App/Resources/Fonts`, SIL Open Font License).
- Produktfarbe: nach der Reihenfolge, in der die Produkte angelegt wurden (`FoilShelf`), damit sich die ersten sechs sicher unterscheiden; kein neues Datenfeld, kein Schema-Eingriff. Wird ein nie gebuchtes Produkt gelöscht, rücken jüngere eine Farbe weiter.
- Grün, Rot und Blau sind dunkler als in der Vorlage, damit weiße Schrift mindestens 4,5:1 erreicht (`FoilContrastTests`).
- Der Kategoriefilter steht nur noch als Chips über der Bestandsliste, nicht zusätzlich im Filtermenü.
- In der Produktansicht keine zweiten Knöpfe „Buchen“ oder „Neue Charge“: Beides gibt es dort schon.
- Bedienelemente, Tableiste und Symbole sind wie in der Vorlage in Schriftfarbe statt in einer Akzentfarbe.
- Bewusst nicht nachgebaut: Werte in Systemauswahlfeldern und im Datumsfeld behalten die Systemschrift; Bewegungen beim Überfahren mit der Maus (iPhone ohne Zeiger), das Schwingen des Regals beim Tabwechsel (System-Tableiste), das Zuklappen des Trikots und das Spannen der Zahl am Skalenende (System-Stepper).
- Die Kategorie steht in der Bestandszeile als Text hinter der Marke, weil die Folienfarbe Produkte unterscheidet, nicht Kategorien.
- Die Balken „Bestand nach Kategorie“ sind so lang wie die Gramm Carbs (größte Kategorie = volle Länge), eingefärbt nach den Produkten.
- Formulare nutzen kompakte Abschnittsabstände: Kanit läuft hoch, sonst rutschen Felder unnötig weit nach unten.
- Abweichung von der Vorlage in der Bestandszeile: Unter Name und Marke steht zusätzlich Carbs und Haltbarkeit. Beides zeigte die Zeile schon vorher, und keine Angabe soll wegfallen.
Der Zoom zur großen Packung bringt das Systemverhalten mit: Am Listenanfang heruntergezogen, schließt sich das Produktdetail (zurück zum Bestand), wie bei anderen Zoom-Ansichten in iOS.

## 2026-12-24: Restarbeit zur Designsprache „Folie“
- Entschieden (Brain): Werte in Auswahl- und Datumsfeldern bleiben in Systemschrift. Grund: System-Bedienelemente, Apple-Richtlinien; kein Nachbau.
- Der Nachschlagen-Knopf steht in Schriftfarbe wie die anderen Bedienelemente, deaktiviert grau (ersetzt die Akzentfarbe aus dem Eintrag vom 2026-12-14). Grund: Rot gehört den Löschaktionen.
- Im Buchen-Blatt wird bei Menge 1 das Minus gedämpft über die gesperrte System-Taste gezeichnet. Grund: Weder Vordergrundfarben noch `UIStepper.appearance()` erreichen den gesperrten Zustand (gemessen); Stepper und Sperre bleiben vom System.

## 2026-12-24: Review-Bilder kommen aus GitHub Actions
- Entscheidung: `ci.yml` hat den von Hand gestarteten Job „Review pictures“ (`gh workflow run ci.yml`). Er fährt `ReviewPicturesUITests` auf einem iPhone-Simulator von GitHub, hell und dunkel, und legt die Bilder als Artefakte `review-pictures-light`/`-dark` ab.
- Grund: Ansehen ohne Simulator am Mac. Ohne Start von Hand läuft der Job nicht, der Test überspringt sich ohne Zielordner.

## 2026-12-25: Review-Bilder wie die Vorlage auf `xcode-27`
- Entscheidung: Der Job läuft wie in todo-apple auf `xcode-27` mit Xcode 27.3 und iPhone 18 Pro; das löst `macos-26` (24.12.) ab.
- Grund: Die Vorlage ist verbindlich. `macos-26` war nur ein Ausweg, als `xcode-27` keine Jobs annahm.

## 2026-12-25: Bearbeiten und Rückfragen (HIG-Befunde)
- Produktansicht: Geschmack, Barcode, Koffein und Laktat werden dort nur noch angezeigt; geändert wird alles über „Bearbeiten“ (dasselbe Formular wie beim Anlegen). Grund: jede Funktion genau einmal.
- Basiseinheit bleibt fest, sobald etwas gebucht ist. Buchungen sind unveränderlich; die Menge einer Charge ändert sich nur durch Buchen.
- Eingabeblätter mit Eingaben: Wegwischen ist gesperrt, „Abbrechen“ fragt „Eingaben verwerfen?“. Grund: iOS bietet ohne UIKit-Eingriff keine Rückfrage beim Wegwischen.
- Löschen und Verwerfen fragen nach, statt ein Rückgängig anzubieten. Grund: ein Weg für alle Stellen, kein neuer Zwischenzustand in den Daten.
- Jede Wischaktion gibt es zusätzlich sichtbar (Knopf, Menü an der Charge, Status in der Session).
- Zahlenfelder übernehmen jeden Tastendruck (`NumberField`), damit beim Umschalten oder Schließen nichts Getipptes fehlt.
- Die Inventur schließt mit „Schließen“ statt „Fertig“, weil das Schließen nichts bucht.

## 2026-12-26: Blätter und Dateidialoge an genau einer Stelle
- `sheet`, `fileExporter`, `fileImporter` und Rückfragen hängen an der Liste oder an einer einzelnen Zeile, nie an einer `Section` oder `Group`. Grund: Dort hängen sie an jeder Zeile einzeln; „Gekauft …“ und „Sicherung exportieren“ öffneten dann oft nicht.
- Der Titel beim Bearbeiten einer Charge ist „Charge ändern“, weil „Charge bearbeiten“ zwischen den Knöpfen abgeschnitten wird.
- TestFlight-Build 10, weil 9 in einem anderen offenen Zweig vergeben ist.

## 2026-12-27: „Was testen“ und Nachweis für Build 10
- „Was testen“ sagt beim Wegwischen: Das Blatt bleibt stehen, erst „Abbrechen“ fragt nach. Grund: Beim Wegwischen kommt keine Rückfrage; der alte Text hätte das als Fehler aussehen lassen.
- Der Lauf gegen den echten lokalen Speicher ist ein einmaliger UI-Test ohne `-CarbStockInMemory` und liegt beim Nachweis, nicht im Repo. Grund: Er braucht eine frische Installation und gehört nicht in die CI.

## 2026-12-27: Eigene Packung je Kategorie, mit zwei Farben je Produkt
- Entscheidung: Fünf Packungen als SwiftUI-Zeichnungen (`PackArt`) nach Linos freigegebener Vorlage; die bisherige Zackenpackung entfällt. Zwei optionale Felder `packColor` und `flavorColor` (leer = automatisch). Löst „Produktfarbe nach Reihenfolge, kein neues Datenfeld“ (23.12.) ab; die Reihenfolge bleibt die Automatik.
- Grund: Linos Auftrag (27.12.): Kategorien auf einen Blick unterscheiden, Farbe selbst wählen.
- Automatik: Packung wie bisher, Geschmack wie die Packung. Neue Produkte bekommen beide Farben aus dem Geschmack; vorhandene werden nie umgefärbt. Ein Wert, den diese Version nicht lesen kann, bleibt stehen.
- Lesbarkeit: Schriftfarbe, Glanz und Falte werden je Farbe berechnet (`PackStyle`, mindestens 4,5:1, auch für eigene Farben).

## 2026-12-27: Geschmack im gemeinsamen Katalog, Farbwahl nicht
- Entscheidung: Beiträge und Einträge tragen den Geschmack. Die selbst gewählten Farben bleiben privat; `CatalogEntry` hat eigene Farbfelder für den Prüfer.
- Grund: Linos Wunsch („im öffentlichen Katalog soll auch der Geschmack stehen“).
- Der gemerkte Stand eines Beitrags bekommt nur bei vorhandenem Geschmack ein weiteres Feld, damit frühere Beiträge ohne Geschmack nicht als geändert gelten.

## 2026-12-27: Ein Schema-Schritt für Farben, Geschmack und Sortiment
- Entscheidung: Auch die Felder der Sortiments-Karte (Kategorie und Koffein/Eiweiß im Katalog, Eiweiß/Koffein am Produkt) entstehen jetzt.
- Grund: Lino soll nur einmal nach Production veröffentlichen; Felder sind dort nicht mehr änderbar.

## 27.12.2026 – App-Symbol: gefülltes Gel

- Entscheidung: `App/Resources/AppIcon.icon` ist das gefüllte Gel (schwarze Packung, gelbe Enden, weißer Tropfen) auf Orange, flach, mit dunkler und getönter Variante; löst die Schublade ab.
- Grund: Linos Wahl („A“, 27.12.).

## 2026-12-28: Natrium, Bicarb und Produkte ohne Kohlenhydrate
- Aufgesetzt auf `brain/gel-colour-flavour-ce63d0b6` (PR 14 war noch offen), wie im Auftrag vorgesehen.
- 0 g Kohlenhydrate gehen nur mit Natrium über 0 mg; sonst bliebe ein Produkt ohne jeden Inhalt möglich (Tippfehler). Leer heißt „unbekannt“, 0 mg heißt „ohne Elektrolyte“.
- Zeichen an der Packung: Blitz (Koffein), durchgestrichener Salzstreuer (ohne Elektrolyte), Salzstreuer (Elektrolyte ohne Kohlenhydrate), Blasen (Bicarb). Die letzten zwei gehen über Linos zwei Zeichen hinaus, weil er Kapsel und Bicarb „mit Zeichen“ sehen soll. Jederzeit änderbar.
- Die Kategorie geht noch nicht in den Katalog (Sortiments-Karte). Bei einem Treffer mit 0 g setzt die App „Nahrungsergänzung“.
- Der Kauf-Entscheider urteilt bei 0 g nicht („nicht bewertbar“), weil sich der Bedarf nur an Kohlenhydraten misst.
- `hasBicarbonate` wird nur gesendet, wenn es wahr ist; so bleiben frühere Beiträge unverändert.

## 2026-12-28: Rechenkern für den Essensplan (Teil A)
- Nur `CarbStockCore` (`FuelPlan.swift`, `FuelSuggestion.swift`), noch keine Oberfläche und nichts gespeichert. Testfälle aus `docs/konzept-karoo.md` als JSON in `Tests/CarbStockCoreTests/Fixtures`; K-15/K-16 (ohne Route) laufen mit.
- Gelände und Pausen nimmt der Vorschlag als fertige Zeitfenster entgegen; wie sie aus der Route entstehen (Steigung, Dauer je Abschnitt), kommt mit dem Routen-Import.
- Ein Posten wird nur vorgeschlagen, solange mindestens die Hälfte seiner Carbs noch fehlt.
- Trinkmomente verteilen die Schlucke aller Flaschen mit Inhalt gleichmäßig, eine Flasche nach der anderen.

## 2026-12-27 Macs gebündelt
- Entscheidung: Macs only in started runs: push and pull request run the Linux check (`linux-check (…)`), Mac jobs run on `bundle/**` (started by the shared start queue, five Macs for all repos), at night, before a release or by hand.
- Grund: Waits of up to 16 h at GitHub; nothing is merged without a green bundle run.

## 2026-12-28: Gesprochene Farbe und Beispieldaten
- VoiceOver bekommt bei „Automatisch“ die angezeigte Farbe dazu („Automatisch, Orange“). Grund: Das Farbfeld ist für VoiceOver unsichtbar, die Karte verlangt beide Farben.
- Beispieldaten und UI-Tests nutzen erfundene Namen. Grund: öffentliches Repo, keine Herstellernamen in Beispieldaten.

## 2026-12-28: Nach „Vorschlag übernehmen“ rollt das Formular zur Rückmeldung
- Das Produktformular rollt nach dem Übernehmen an den Barcode-Abschnitt. Grund: Mit der Geschmackszeile stand die Rückmeldung außerhalb des Bildschirms (`CatalogUITests.testCatalogHit*`, Lauf 52280944810 dunkel).

## 2026-12-28: Testlauf in Stufen, auf fünf Macs verteilt
- Entscheidung: `scripts/test_level.py` wählt aus den geänderten Dateien Doku, klein oder voll. Klein prüft nur den Bereich in einem Aussehen; voll prüft alles, verteilt auf fünf Macs, mit Bildern in Hell und Dunkel in **einem** Durchgang. Was nicht ausdrücklich als klein eingetragen ist, läuft voll. Im Dunkeln werden im vollen Lauf die Bilder aufgenommen und alle `…Dark`-Tests ausgeführt; die Schritte der Bildertests laufen einmal, im Hellen.
- Grund: Der volle Lauf dauerte 125 Minuten für jede noch so kleine Änderung (Lino: „Das ist zu lang“). Die Bildertests liefen doppelt, einmal je Aussehen.
- Verworfen: Tests streichen oder nur nachts laufen lassen. `test_level.py ran` macht den Lauf rot, wenn ein ausgewählter Test nicht gelaufen ist.

## 2026-12-28: UI-Tests warten auf Elemente und halten Antworten an
- Entscheidung: Die Tests nutzen ein eigenes `waitForExistence`, das sofort nachsieht (Apples Fassung wartet erst eine Sekunde). Antworten der Nachschlage-Dienste werden im Test angehalten und ausdrücklich freigegeben (`TestHold`) statt mit fester Verzögerung. Daten, um die es im Test nicht geht, stehen beim Start schon da.
- Grund: Zeitabhängige Tests waren langsam und fielen auf langsamen Macs um (Nachschlagen abbrechen, Barcode, Sicherung).
- Übergänge laufen im Test fünfmal so schnell, sie sind nicht abgeschaltet: Die Tests prüfen weiter den echten Weg.
- Der Code dafür (`App/Persistence/TestSupport.swift`) ist nur in Debug-Builds enthalten.

## 2026-12-29: Hell und Dunkel schaltet die App im Test selbst um
- Entscheidung: `-CarbStockLook light|dark` beim Start und eine Darwin-Mitteilung im laufenden Test setzen das Aussehen des Fensters. `LookUITests` misst die Helligkeit des Bildschirms.
- Grund: `XCUIDevice.shared.appearance` hat mit Xcode 27.3 keine Wirkung. Die Dunkel-Tests im Hauptlauf prüften deshalb in Wahrheit Hell, auch bei GitHub, und ihre „dunklen“ Bilder waren hell. Wirklich dunkel war nur der zweite Lauf, der den ganzen Simulator umstellte. Niemand hatte es gemerkt, weil nichts danach sah.

## 2026-12-29: Endlose Bewegung steht im Test still, die Sicherung meldet sich
- Entscheidung: Die laufende Lade-Naht (`SeamProgress`) steht im Testlauf still wie bei „Bewegung reduzieren“. Nach dem Exportieren schickt die App im Debug-Build eine Mitteilung, auf die der Sicherungstest wartet.
- Grund: Eine Naht, die nie steht, gibt XCTest keinen Ruhepunkt. Und iOS ersetzt eine vorhandene Datei erst, nachdem der Dialog weg ist; der Test beendete die App vorher und fand dann die alte Datei.

## 2026-12-29: Verlorene Animationsenden zählt die App im Test nach
- Entscheidung: `AnimationCount` in `App/Persistence/TestSupport.swift` (nur Debug) stellt den Animationszähler von XCTest richtig, wenn er drei Sekunden über null steht, obwohl sich keine Ebene mehr bewegt. `LostAnimationUITests` löst den Fehler künstlich aus.
- Grund: XCTest zählt in der App Beginn und Ende jeder UIView-Animation. Mit Xcode 27.3 ging manchmal ein Ende verloren, wenn der Test kurz nach einem Zeilenwechsel in ein gefülltes Feld tippte (`testLookupNotFound…`, `testLookupCancelled…`, bis zu jeder vierte Lauf). Ab dann wartete XCTest vor jedem Schritt 60 Sekunden, einmal 17 Minuten in einem Test. Im Debugger stand der Zähler auf 1, ohne dass eine Animation lief.
- Warum das Ende verloren geht, ist offen; es liegt in UIKit oder XCTest, nicht in der App. Verworfen: Symbolwechsel ohne Bewegung (half nicht).

## 2026-12-29: Erst bauen, dann ein schlanker Simulator
- Entscheidung: `scripts/app-tests.sh` startet den Simulator nach dem Bauen und nimmt beim Start 110 Dienste heraus, die weder App noch Tests brauchen (Siri, Widgets, Push, News, Home, Musik …). XCTest nimmt keine Bildschirmvideos mehr auf.
- Grund: Ein GitHub-Mac hat 7 GB Speicher und drei Kerne. Bauen und Simulator nebeneinander dauerten dort bis zu 10 Minuten, nacheinander unter 6. Mit allen Diensten war im Test kein Speicher frei, und `apsd` belegte mit seinem Protokoll zwei der drei Kerne; dieselben vier Tests brauchten 506 statt 292 Sekunden und fielen sporadisch um („Timed out while evaluating UI query“).
- Nicht herausnehmen: `sleepd` (der Weckerdienst fragt sonst endlos), `gamed` und `gamesaved` (jede App braucht sonst 10 Sekunden länger zum Beenden), `nano…` (der Start endet sonst nie).

## 2026-12-29: Sortiment im gemeinsamen Katalog
- Stöbern lädt alle Einträge und sucht auf dem Gerät. Grund: Auftrag (kein neues Schema-Feld, kein neuer Index).
- Barcodes von Verkaufspackungen werden nicht veröffentlicht. Grund: Es gibt kein Feld für die Stückzahl, ein Karton-Scan sähe wie ein Gel aus.
- Werte je Stück = Wert je Portion / Stück je Portion; ist die Stückzahl unbekannt, bleibt der Wert leer. Fehlendes wird nicht geschätzt.
- „Recovery“ und „Nahrungsergänzung“ zählen nicht zum Bedarf, zur Reichweite und zur Packliste; dort sind 0 g Kohlenhydrate auch ohne Natrium erlaubt.
- Die Kategorie steht nur dann im Merker „schon beigetragen“, wenn sie nicht zum Bedarf zählt, sonst würden alle alten Beiträge neu angeboten.
- Importierte Einträge haben erzeugte Record-Namen (`cktool` kann keine setzen); die App sucht deshalb zusätzlich über `barcode`. Einträge ohne Kohlenhydrate findet der Scan trotzdem.
- Die Blätter „Kamera“ und „Katalog“ hängen am Knopf: am Abschnitt schlossen sie das ganze Formular (Kamera-Knopf war so schon auf `main` betroffen).

## 2026-12-29: Zweitprüfung Natrium und Essensplan
- Der Vorschlag hält den Mindestabstand zu festen Posten auch dann ein, wenn er dafür später liegt als bisher (Minute 61 statt 49 im Testfall). Passt ein Posten nirgends, entfällt er und seine Carbs gelten als fehlend.
- Offene Posten sind nie früher fällig als der zuletzt gegessene plus Mindestabstand; die Verspätung richtet sich nach der zeitlich letzten Mahlzeit, feste Posten bleiben stehen. Übersprungene haben keine Fälligkeit.
- Jede Flasche mit Inhalt (auch nur Salz) bekommt Trinkmomente.
- Bicarb bleibt im Katalog ein „ja/nein“; sagt ein Beitrag „ja“ und die Mehrheit nicht, gilt der Eintrag als umstritten. Grund: Ein „nein“ lässt sich von einem alten Beitrag ohne Feld nicht unterscheiden, und ein neues Feld braucht es so nicht.
- Unbekanntes Natrium wird als „unbekannt“ gezeigt, nie als 0 mg.
- Eine Kategorie, die diese App-Version nicht kennt, bleibt beim Speichern erhalten (vorher wurde daraus „Gel“). Bereits ausgelieferte Builds kann das nicht ändern.

## 2026-12-29: Zugang zum Katalog auf der Bestand-Seite (Abnahme f-6fec08ca)
- „Im Katalog stöbern“ steht zusätzlich auf der Bestand-Seite (Leerzustand und über der Liste) und öffnet nach der Auswahl „Produkt anlegen“ mit dem Vorschlag. Grund: Der Maintainer hat den Katalog mit Build 12 nicht gefunden.
- Der Knopf im Formular bleibt. Grund: Nach einem Scan mit unbekanntem Code und aus der Inventur heraus ist die Bestand-Seite nicht erreichbar, und Einträge ohne Barcode findet nur das Stöbern.

## 2026-12-29: Farben aus dem Katalog
- Der Import verlangt eine Farbliste (`--colors`), zugeordnet nach Marke, Produkt und Geschmack. Grund: Ein Import ändert Einträge nie, vergessene Farben ließen sich nur noch von Hand nachtragen.
- „Vorschlag übernehmen“ setzt die Farben des Eintrags ins Formular. Eine selbst gewählte Farbe (und eine aus einer neueren Version) bleibt. Die Farben eines vorher übernommenen Vorschlags werden ersetzt. Grund: Die Wahl des Nutzers geht vor; die Automatik soll nicht vom ersten Treffer hängen bleiben.
- Gesendet werden Farben weiterhin nie (Beiträge tragen keine).

## 2026-12-30: Unnötige Dienste des Simulators starten gar nicht erst
- Entscheidung: `scripts/app-tests.sh` schreibt vor dem ersten Start die Liste der abgeschalteten Dienste in den Zustandsordner des Simulators (`/private/var/tmp/com.apple.CoreSimulator.SimDevice.<ID>/disabled.plist`). Dazugekommen sind Hintergrundbild, Suche, Teilen, Karten und rund 30 weitere.
- Grund: Ein GitHub-Mac hat drei Kerne und 7 GB. Bisher nahm der Lauf die Dienste erst aus dem startenden Simulator heraus. Dieser Aufruf wartete dort bis zu vier Minuten, und bis dahin liefen alle. Der Start schwankte zwischen 98 und 558 s, einzelne volle Läufe lagen dadurch über 30 Minuten (52599695077: 33,5; 52622493976: 31,3).
- Gemessen am Mac: 78 statt 133 Prozesse, halb so viel Speicher, Start 12 bis 19 statt 17 bis 30 s.
- Ersetzt den eingepackten Simulator aus dem GitHub-Cache vom 29.12. Der brachte in echten Läufen keinen sichtbaren Gewinn.

## 2026-12-29: Koffein im gemeinsamen Katalog
- Der Beitrag sendet Koffein je Portion und Kategorie (Maintainer-Entscheidung 29.12.). 0 mg heißt „ohne Koffein“ (Gel mit ausgeschaltetem „Mit Koffein“), ein fehlendes Feld heißt „unbekannt“; „mit Koffein“ ohne Zahl wird nie als 0 gesendet. Grund: Das Produktdetail sagt für diese Gels schon „Koffein: Nein“, und die Bestätigung vor dem Senden nennt den Wert.
- Ältere Beiträge ohne Kategorie oder Koffein gelten als unvollständig: Das Produkt bietet den neuen Beitrag an und nennt genau, was fehlte (Karte 29.12.). Folge: Das Angebot erscheint einmal bei jedem früher beigetragenen Produkt.
- Dafür gibt es unter „Mit Koffein“ ein freiwilliges Feld „Koffein je Portion (mg)“. Grund: Ohne Eingabe käme bei selbst angelegten Gels nie etwas mit.

## 2026-12-30: Koffein-Feld, unbekannte Kategorie, lange Namen
- Das Feld heißt „Koffein je Portion (mg)“ und steht unter „Mit Koffein“ (Linos Antwort auf 8B0E3849). Das Produktdetail zeigt die Menge. Grund: Sonst sieht man den eingetragenen oder übernommenen Wert nirgends.
- Eine Kategorie, die diese Version nicht kennt, bleibt beim Stöbern leer. Die Liste sagt „Andere Kategorie“, der Vorschlag „Unbekannt, bitte selbst wählen“. Grund: nie als Gel ausgeben, was keines ist. Die Auswahl im Formular behält ihre Vorgabe (überholt am 01.01.2027, siehe unten).
- Lange Produktnamen stehen ganz im Inhalt (Abschnittstitel im Katalog, erste Zeile im Produktdetail). Grund: Die Titelleiste schneidet sie ab.
- Koffein-Stimmen beim Prüfen zählen wie Natrium über `CatalogMerge.electorate`.
- Ersetzt aus „Sortiment im gemeinsamen Katalog“ (29.12.) die Regel, dass nur Kategorien ohne Bedarf im Merker „schon beigetragen“ stehen. Grund: Die Karte verlangt das Ergänzen-Angebot auch, wenn nur die Kategorie fehlt.

## 2026-12-31: Eigene Bewertung je Produkt (Karte 37B71FCD)
- Aufgesetzt auf `brain/tiles-c7b0e2f3` (PR 38) und PR 27, beide noch offen: Lino will Kacheln, Bewertung und Koffein in einer Version.
- Zwei optionale Felder am Produkt: `rating` (1 bis 5, leer = nicht bewertet) und `ratingNote`. Privat: Sicherung, Import und Zusammenführen ja, gemeinsamer Katalog nie (`ProductRatingTests`).
- Sterne und Notiz werden direkt im Produkt geändert, nicht über „Bearbeiten“. Grund: Linos freigegebenes Bild; gilt nur für die Bewertung, sie steht nirgends ein zweites Mal (Ausnahme zum Eintrag vom 25.12.).
- Beim Zusammenführen bleibt die Bewertung des bleibenden Produkts; nur was dort fehlt, kommt vom anderen.
- 31.12.: Der kleine Stern neben Marke und Kachel ist das Textzeichen „★“ in Schriftfarbe wie im freigegebenen Bild. Grund: Das Systemsymbol blieb im Text gelb, auch als Vorlage.
- 31.12.: Der Katalog-Abschnitt prüft iCloud einmal je Produktstand, nicht bei jedem Zurückscrollen. Grund: Unter dem neuen Bewertungsblock liegt er außerhalb des Bildschirms, die Liste startete die Prüfung mehrfach (rot: `testNoAccountLight`, `testAccountStatesLight`, Lauf 52881788267). Erneut prüfen geht weiter per Knopf.
- In Liste und Kacheln steht „★4“ klein bei der Marke bzw. unter dem Namen; VoiceOver sagt „4 Sterne“.

## 2027-01-01: Nachbesserung Koffein und Kategorie (Abnahme f-a6fd4e31)
- Wird ein Katalogeintrag ohne bekannte Kategorie übernommen, steht die Auswahl auf „Bitte wählen“; Sichern geht erst nach der Wahl. Grund: Sonst wird still ein Gel gespeichert und so beigetragen.
- Getränke, Riegel und alles außer Gels bekommen keinen Koffein-Schalter. Feld und Zeile erscheinen, sobald eine Menge da ist. Grund: Ein gespeicherter Wert muss sichtbar und änderbar sein, ohne jeder Salzkapsel ein neues Feld zu geben.
- Das mg-Feld steht auch beim neuen Produkt im Einkauf; der Angebots-Schnappschuss behält die Menge.
- Beim Gel wird 0 mg mit eingeschaltetem Schalter gemeldet statt still zu „unbekannt“.
