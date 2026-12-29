# Essensplan auf dem Karoo – Konzept (Stand 28.12.2026)

**Status: vom Maintainer abgenommen am 28.12.2026**, mit einer Änderung: Die Route ist freiwillig (Abschnitt 5.1).

Am iPhone planst du, was du auf einer Fahrt wann isst und trinkst. Der Karoo zeigt den Plan während der Fahrt, erinnert und
zählt mit. Danach weiß CarbStock, was vom Vorrat weg ist.

**Kennzeichnung:** Ohne Zusatz = vom Maintainer entschieden (28.12.2026). **[Vorschlag]** = Empfehlung, umkehrbar, darf so
gebaut werden. **[Ungeprüft]** = vor dem Bauen am Gerät klären (Abschnitt 11).

Alle Werte sind Voreinstellungen für die Planung, keine Ernährungs- oder Gesundheitsberatung.

## 1. Ablauf

1. **Planen (iPhone):** Route importieren **oder** nur Strecke und Zeit eingeben, Stundenziel wählen, Flaschen mischen, Vorschlag
   ansehen und ändern.
2. **Packen:** Der Plan füllt die Packliste, dazu kommt die Reserve.
3. **Senden:** Der Plan geht über WLAN oder den Hotspot des iPhones an den gekoppelten Karoo.
4. **Fahren:** Der Karoo erinnert, du bestätigst, tauschst oder lässt aus.
5. **Danach:** Der Karoo legt einen Text für die Beschreibung bereit und schickt das Protokoll ans iPhone. Der Rest geht nach
   Bestätigung zurück in den Vorrat.

## 2. Was entschieden ist

| Thema | Entscheidung |
|---|---|
| Über- oder unterversorgt | Gemessen am Plan bis zu diesem Moment. Der geschätzte Verbrauch steht klein daneben, ohne Warnfarbe. |
| Andere Menge gegessen | Es zählt, was wirklich gegessen wurde. Das Soll bleibt wie geplant. |
| Zu spät gegessen | Der Plan bleibt stehen, nur der Mindestabstand (20 min) wird geschützt. Das Verhalten ist einstellbar. |
| Ausgelassen | Die Menge fehlt in der Anzeige. In der nächsten Pause oder auf einem flachen Stück fragt der Karoo **einmal**, ob man es nachholen will. |
| Route | Freiwillig. Ohne Route reichen Strecke und Zeit, Höhenmeter kann man ergänzen. Auf dem Karoo läuft dann alles nach Fahrzeit. |
| Ort oder Zeit | Mit Route: Was an einem Ort hängt (vor dem Anstieg, Pause, Auffüllen), kommt nach Kilometern, alles andere nach Fahrzeit. |
| Route verlassen | Weiter nach Fahrzeit. Zurück auf der Route gelten wieder die Kilometer. |
| Tauschen unterwegs | Am Karoo, gegen einen späteren Posten oder gegen die Reserve. |
| Reserve | Eigene Liste mit Produkten über den Plan hinaus, zum Beispiel für anderen Geschmack oder Koffein. |
| Trinken | Schlucke bestätigen, dazu jederzeit den Füllstand antippen (voll, ¾, ½, ¼, leer). Die Schluckgröße gibt man vorher an. |
| Trinkerinnerung | Der Karoo nennt gleich die Zahl der Schlucke („2 Schlucke“). Ein Tipp bestätigt, „+“ und „−“ ändern. Voreinstellung höchstens alle 15 Minuten, einstellbar. |
| Trinkfrage | Geht von selbst auf, im unteren Drittel und für 10 Sekunden. In den Einstellungen abschaltbar. |
| Wasser | Hinweis „Jetzt nur Wasser trinken“, zum Beispiel nach einem Gel. Keine Bestätigung. Das Wort „Nachspülen“ kommt nicht vor. |
| Vorschlag | Entsteht automatisch (Abschnitt 5) und lässt sich vollständig ändern. |
| Vorlieben | Je Situation: flach (Riegel), kurz vor dem Anstieg (Gel), Pause (Gel). Abfrage in der Einrichtung. |
| Natrium | Am Produkt und im gemeinsamen Katalog. Aufnahme gegen Ziel, keine Verlustrechnung. |
| Salz | Salzkapseln sind ein Produkt. Der Flaschen-Rechner kann zusätzliches Salz vorschlagen, zum Beispiel bei Hitze. |
| Bicarb | Wird berücksichtigt (Abschnitt 4.4). |
| Hitze | Stufe kühl, normal oder heiß beim Planen, Vorschlag über WeatherKit auf Knopfdruck. Unterwegs prüft der Karoo mit seiner Temperatur nach. |
| Verbrauch | Aus Leistung und FTP; ohne Leistungsmesser gröber aus Pulszone und FTP; ohne beides keine Zahl. Immer mit „etwa“. |
| Karte | Geplante Einnahmen stehen als Punkte auf der Karoo-Karte. |
| Zeichen | Blitz für Koffein, durchgestrichener Salzstreuer für „ohne Elektrolyte“, auf iPhone und Karoo. Der Text steht immer dabei. |
| Aktivitätstext | Der Karoo legt ihn in die Zwischenablage, man fügt ihn in die Beschreibung ein. Rückfall: am iPhone kopieren. |
| Bild | Optional, in die Fotos sichern. Grobe Karte ohne Straßen, Start und Ende gekürzt. |
| Health | Die App schlägt die passende Radfahrt vor. Zuordnen geht auch von Hand, weil eine Uhr andere Zeiten aufzeichnen kann. |
| Übertragung | WLAN oder Hotspot. Zum Koppeln zeigt der Karoo einen QR-Code, das iPhone scannt ihn. |

## 3. Datenmodell

### 3.1 Produkt (CloudKit, nur additiv)

| Feld | Typ | Bedeutung |
|---|---|---|
| `sodiumPerPortionMg` | Zahl, optional | leer = unbekannt, 0 = ohne Elektrolyte |
| `hasBicarbonate` | Ja/Nein, Vorgabe nein | Natrium wird getrennt gezählt **[Vorschlag]** |

- Beide Felder auch in `CatalogSubmission` und `CatalogEntry`, in Sicherung und Import.
- **0 g Carbs erlauben:** Heute lehnen `InventoryLogic.swift`, `PurchaseLogic.swift` und `Catalog.swift` solche Produkte ab.
  Neu gültig, wenn Natrium über 0 angegeben ist. Preis je 100 g Carbs und Packlisten-Planer müssen damit umgehen.
- **Kategorie für Kapseln und Tabletten** („Nahrungsergänzung“; die Packung dafür fehlt in der App noch). Achtung: Ältere
  App-Versionen zeigen eine unbekannte Kategorie als Gel und können eine Sicherung damit nicht lesen, weil
  `ProductInfo` beim Einlesen eine bekannte Kategorie verlangt.
- **Unbekanntes Natrium** nie als 0 rechnen. Der Plan zeigt dann „mindestens 280 mg“ und nennt das Produkt ohne Angabe.

### 3.2 Plan (Speicher „Training“, lokal)

- `FuelPlan`: Titel, optional `sessionID`, Dauer, Strecke (`distanceMeters`), optional Höhenmeter (`elevationGainMeters`),
  optional Route, Carbs je Stunde, Natrium je Stunde, Hitzestufe, Posten, Flaschen, Reserve, Verhalten bei Verspätung,
  Mindestabstand, Revision. Sportart als Feld (Vorgabe Rad), damit Laufen später passt. Mit Route kommen Strecke und Höhenmeter
  aus ihr, ohne Route von Hand. Leere Höhenmeter heißen „unbekannt“, nicht 0.
- `FuelPlanItem`: Produkt, Portionen, Anker und Art.
  - Anker: Minuten vor dem Start, Minuten Fahrzeit oder Meter auf der Route. Ein Ortsanker trägt zusätzlich die geplante Zeit.
    Ein Plan ohne Route enthält keine Ortsanker.
  - Art: essen, trinken, auffüllen, Wasserhinweis.
  - `isPinned`: von Hand geändert, bleibt bei „Neu vorschlagen“ stehen.
- `PlanBottle`: Volumen in ml und Zutaten (Produkt mal Portionen, zusätzliches Salz in g). Ohne Zutaten = Wasserflasche. Keine
  Obergrenze von einer Portion je Flasche.
- `RideLogEntry`: Uhrzeit, Fahrzeit, Meter, Art (gegessen, Schlucke, Füllstand, aufgefüllt, ausgelassen, verschoben, getauscht,
  zusätzlich, zurückgenommen), Posten, Produkt, Menge. Einträge werden wie Buchungen **nie geändert**, nur zurückgenommen.
- Der Maintainer erlaubt die Route in iCloud, Sicherungsdatei und Geräte-Backup. **[Vorschlag]** Version 1 nimmt Pläne in
  Sicherungsdatei und Geräte-Backup auf. Der iCloud-Abgleich kommt später, weil Trainingsdaten heute lokal bleiben (O-01) und er
  neue Satztypen in Production braucht.
- `SchemaRulesTests.noForbiddenFieldNames` lehnt Feldnamen mit „location“, „latitude“, „power“ oder „health“ ab, auch lokal.
  Namen wie `routeLine` und `linkedActivityKey` halten den Test grün.

### 3.3 Planformat zwischen iPhone und Karoo

JSON mit `formatVersion`; unbekannte Felder werden ignoriert. Es enthält alles, was der Karoo anzeigt (Name, Geschmack, Farben,
Kategorie, Koffein, Carbs, Natrium), aber nicht die Route: Der Karoo nimmt seine eigene. Ob der Plan mit Route entstanden ist und
wie lang sie war, steht darin. Die Testfälle aus Abschnitt 4 und 5 sind JSON-Dateien und laufen in Swift **und** Kotlin (Quelle
und Kopie: Abschnitt 10). Eine spätere Uhr-App nutzt dasselbe Format.

## 4. Rechenregeln und Testfälle

### 4.1 Soll und Ist

Soll = Summe der Posten, die bis jetzt dran waren, samt geplanter Schlucke. Ist = Summe der bestätigten Mengen.

| Fall | Soll | Ist | Anzeige |
|---|---|---|---|
| K-1: 1:17 h, Riegel 40 g und 5 Trinkmomente je 10 g dran; Riegel und 4 davon bestätigt | 90 g | 80 g | −10 g |
| K-2: Posten 40 g dran, stattdessen 22 g gegessen | 40 g | 22 g | −18 g |
| K-3: Reserve 22 g zusätzlich gegessen, nichts dran | 0 g | 22 g | +22 g |

### 4.2 Flasche

- Carbs je Schluck = Carbs der Flasche ÷ Volumen × Schluckgröße. Natrium genauso.
- Der Füllstand ersetzt die Schluck-Schätzung seit dem letzten Füllen oder dem letzten Füllstand.
- Beim Auffüllen gilt: Rest + neue Zutaten, Flasche wieder voll. Ein Gel in der Flasche ist Flascheninhalt und zählt nicht
  zusätzlich als gegessen. Vom Vorrat geht es trotzdem ab.

| Fall | Ergebnis |
|---|---|
| K-4: 4 Portionen je 90 g in 750 ml, Schluck 30 ml | 360 g, 14,4 g je Schluck |
| K-5: dieselbe Flasche, 10 Schlucke gezählt, dann Füllstand ½ | getrunken 180 g statt 144 g |
| K-6: dieselbe Flasche bei ¼ mit 2 Gels je 45 g aufgefüllt | 180 g in 750 ml, 7,2 g je Schluck |
| K-7: 80 g in 500 ml, Schluck 30 ml | 4,8 g je Schluck |

**Trinkmomente:** K-7 zeigt, dass Erinnern bei jedem Schluck zu oft wäre: Für 40 g je Stunde wären es gut 8 Schlucke. Der Karoo
fasst sie deshalb zusammen. Der Abstand ist einstellbar (Voreinstellung 15 Minuten), die Zahl der Schlucke folgt daraus.

### 4.3 Verspätung

Ein Posten ist fällig, wenn Kilometer oder Zeit erreicht sind **und** seit dem letzten Essen der Mindestabstand vorbei ist.
Trinken zählt dabei nicht. Ausgangslage: Gel 1:25, Gel 2:10, Riegel 2:55. Das erste Gel wird erst um 1:55 gegessen.

| Fall | Verhalten | Gel | Riegel |
|---|---|---|---|
| K-8 | Abstand schützen (Voreinstellung) | 2:15 | 2:55 |
| K-9 | Plan bleibt fest | 2:10 | 2:55 |
| K-10 | Alles verschieben | 2:40 | 3:25 |

### 4.4 Natrium, Salz und Bicarb

- Kochsalz besteht zu 39,3 % aus Natrium, 1 g sind rund 390 mg.
- K-11: Ziel 800 statt 500 mg je Stunde, 4 Stunden: Es fehlen 1.200 mg, also rund 3,1 g Salz oder entsprechend viele Kapseln.
- Natriumbikarbonat besteht zu 27,4 % aus Natrium. K-12: 20 g ergeben rund 5.470 mg. Dieses Natrium steht als eigene Zeile und
  zählt **nicht** zum Ziel, sonst wäre es sofort weit überschritten **[Vorschlag]**.
- CarbStock berechnet **keine Bicarb-Dosis**, weil die vom Körpergewicht abhängt. Menge und Zeitpunkt gibt man selbst ein, auch
  vor dem Start, dann mit einer lokalen Mitteilung am iPhone.
- Das Natriumziel je Hitzestufe legt man selbst fest. Ohne Ziel zeigt der Karoo nur die aufgenommene Menge.

### 4.5 Verbrauch (nur auf dem Karoo)

Energie = Arbeit ÷ 4,184 ÷ Wirkungsgrad (24 %). Carbs = Energie × Carb-Anteil ÷ 4 kcal. K-13: 186 W über 1:17 h sind 859 kJ,
rund 856 kcal und bei 60 % Anteil rund 128 g. Die Kurve „Carb-Anteil nach Prozent der FTP“ ist noch **offen** und braucht vor dem
Bauen eine Quelle. Fehlt nur zeitweise die Leistung, springt der Puls ein.

## 5. Automatischer Vorschlag

1. **Menge:** Stundenziel × Fahrzeit − Inhalt der Flaschen. Den Rest decken Gels, Riegel und Ähnliches.
2. **Plätze** gleichmäßig verteilen, mit Mindestabstand, nichts in den ersten und letzten 20 Minuten. **[Vorschlag]** Die Zeit
   dazwischen wird in so viele gleiche Abschnitte geteilt, wie es Posten gibt; jeder Posten liegt in der Mitte seines Abschnitts.
3. **Gelände:** Nie in der Abfahrt oder mitten im steilen Anstieg, sondern davor oder danach.
4. **Pause** höchstens 15 Minuten entfernt: Der Posten rückt in die Pause.
5. **Produkt:** Nur aus dem Vorrat, zuerst nach Vorliebe für die Situation, danach nach Ablaufdatum (FEFO).
6. **Reicht der Vorrat nicht,** nennt der Vorschlag die fehlenden Gramm.

K-14: 118 km, 4 Stunden, 80 g je Stunde sind 320 g. Zwei Flaschen mit je 80 g decken 160 g, es bleiben 4 Posten zu 40 g.

**[Vorschlag]** Anstieg ab 3 % über 500 m, steil ab 6 %, Abfahrt ab −3 %. Die Dauer gibt man an; CarbStock verteilt sie nach
Steigung auf die Strecke.

### 5.1 Ohne Route

Nicht jede Fahrt hat eine genaue Route. Dann gibt man **Strecke und Zeit** ein, **Höhenmeter** sind freiwillig. Die Menge und die
Plätze hängen nur an der Zeit. Die Strecke zeigt daneben den Schnitt in km/h, damit eine vertippte Zeit auffällt.

| Regel | Ohne Route |
|---|---|
| Menge, gleichmäßige Plätze, Mindestabstand, Vorrat und FEFO, fehlende Gramm (Schritt 1, 2, 5, 6) | gilt unverändert |
| Flaschen, Natrium, Salz, Bicarb, Verspätung, Soll und Ist (Abschnitt 4) | gilt unverändert |
| Gelände (Schritt 3) | entfällt |
| Rücken in die Pause (Schritt 4) | entfällt |
| Dauer nach Steigung verteilen | entfällt |
| Auffüllen | bekommt eine Fahrzeit statt eines Ortes |
| Vorliebe je Situation | nur „flach“ oder „Anstieg“ für die ganze Fahrt, siehe unten |
| Höhenprofil am iPhone | Zeitleiste mit denselben Produkten |
| Punkte auf der Karoo-Karte | entfallen |
| Wetter auf Knopfdruck | entfällt, weil der Ort fehlt. Hitzestufe von Hand, die Prüfung am Karoo bleibt |
| Karte im Bild nach der Fahrt | entfällt, das Bild zeigt die Zeitleiste **[Vorschlag]** |

**[Vorschlag] Was die Höhenmeter bewirken:** Ab 10 Höhenmetern je Kilometer gilt die Vorliebe „kurz vor dem Anstieg“ für alle
Posten, darunter oder ohne Angabe die Vorliebe „flach“. Wo ein Anstieg liegt, weiß der Plan trotzdem nicht. Menge und Zeiten
ändern sich nicht.

**[Vorschlag] Route später ergänzen:** Das geht jederzeit. „Neu vorschlagen“ nutzt sie dann, von Hand geänderte Posten bleiben
stehen.

Ausgangslage für beide Fälle: 100 km, 4 Stunden, 80 g je Stunde, zwei Flaschen mit je 80 g, keine Route. Im Vorrat liegen genug
Riegel und Gels zu je 40 g. Vorliebe: flach Riegel, vor dem Anstieg Gel.

| Fall | Ergebnis |
|---|---|
| K-15: ohne Höhenmeter | 4 Riegel bei 0:45, 1:35, 2:25 und 3:15, alle mit Zeitanker. Der zweite ist bei 1:35 Fahrzeit dran, egal bei welchem Kilometer, auch wenn am Karoo eine Route geladen ist |
| K-16: mit 1.200 Höhenmetern (12 je km) | dieselben Zeiten, aber 4 Gels |

## 6. iPhone

- **Einrichtung:** Der Bildschirm „Willkommen“ fragt zusätzlich nach Vorlieben und Schluckgröße. Wer schon eingerichtet ist,
  wird beim ersten Essensplan gefragt. Hilfe zur Schluckgröße: zehn Schlucke trinken, Rest ablesen, durch zehn teilen.
- **Route oder Eckdaten:** Oben im Plan wählt man „Route importieren“ oder „Ohne Route“. Beides ist gleichwertig, die App fragt
  nicht nach, wenn die Route fehlt.
- **Plan:** Höhenprofil (ohne Route: Zeitleiste) mit den Produkten, darunter die Liste. Verschieben, austauschen,
  löschen, ergänzen, „Neu vorschlagen“.
- **Flaschen:** je Flasche Größe und Zutaten, dazu die Summe an Carbs und Natrium und was zum Ziel fehlt.
- **Packliste:** baut auf der vorhandenen auf. Neu ist, dass sie Posten, Zutaten der Flaschen und
  Reserve aus dem Plan übernimmt.
- **Nach der Fahrt:** „Rest zurücklegen“ ist mit dem Protokoll vorausgefüllt. Gebucht wird erst nach Bestätigung und je Fahrt nur
  einmal, auch wenn das Protokoll zweimal ankommt.

## 7. Karoo

- **Während der Fahrt:** sechs Datenfelder in mehreren Größen (7.2).
- **Posten ist dran:** Das Feld wird gelb und zeigt „Jetzt“. Auf jeder anderen Seite meldet sich der Karoo mit einem Hinweis.
- **Tauschen, Füllstand, Reserve, zusätzlich essen:** eigene Seite der App, geöffnet durch Tippen auf das Produkt oder die Flasche.
- **Getauscht** kommt das ersetzte Produkt in die Reserve. Tauschen zwei Posten den Platz, bleibt die Gesamtmenge gleich.
- **Zurücknehmen [Vorschlag]:** Jede Bestätigung lässt sich auf dieser Seite zurücknehmen, weil man sich beim Fahren vertippt.
- **Tasten am Gerät (Idee des Maintainers) [Ungeprüft]:** Solange die Trinkfrage offen ist, gelten die vier Tasten des Karoo
  für sie: oben links „−“, oben rechts „+“, unten links „Nein“, unten rechts „Ja“. Sonst hält unten rechts das Training an, und
  unten links markiert eine Runde. Weg dafür: eine eigene Seite im Vordergrund, denn Tasten kommen dort als normale
  Android-Tastendrücke an. Beim Schließen gelten sie wieder wie gewohnt. Tippen auf den Bildschirm geht immer auch.
- **Schutz vor Fehldruck:** In der ersten Sekunde wirken die Tasten nicht. Im Stand und kurz vor einem Abbiegen erscheint die
  Frage nicht. Ohne Antwort bleibt der Posten offen, er zählt nicht als „Nein“.
- **Rückfall:** Darf die Seite nicht von selbst aufgehen, öffnet ein Tipp auf das Feld sie, und die Tasten gelten dort. Kommen
  auch dort keine Tasten an, bleibt das Tippen auf dem Bildschirm.
- **Beim Essen genauso [Vorschlag]:** oben zwischen geplantem Produkt und Reserve wechseln, unten „Ja“ oder „Nein“.
- **Zusatztasten [Vorschlag]:** „Gegessen“ und „Schluck“ als Aktionen für Tasten am Lenker.
- **Fahrzeit** heißt überall: aufgezeichnete Zeit ohne Pausen, am Karoo das Feld `ELAPSED_TIME` (nicht `RIDE_TIME`) **[Vorschlag]**.
- **Plan ohne Route:** Alles läuft nach Fahrzeit, auch wenn am Karoo eine Route geladen ist. Es kommt keine Meldung, denn es ist so
  gewollt. Das „flache Stück“ zum Nachholen erkennt der Karoo an der aktuellen Steigung.
- **Plan mit Route, aber am Karoo ist keine geladen:** Der Plan läuft nach Zeit, und der Karoo sagt es einmal.
- **Karte:** Der Karoo rechnet die Punkte aus Kilometer und seiner eigenen Route. Ohne Route gibt es keine Punkte.
- **Passt die geladene Route nicht zum Plan** (andere Länge, umgekehrte Richtung), läuft der Plan nach Zeit, und der Karoo sagt es.
- **Neustart unterwegs:** Das Protokoll wird nach jedem Eintrag gespeichert, der Plan läuft danach weiter.
- **Text zum Einfügen,** zum Beispiel: „Gegessen und getrunken: 310 von 320 g Carbs, 78 g je Stunde, 1.900 mg Natrium“. Er muss
  bereitliegen, bevor der Bildschirm nach dem Beenden erscheint. Sicherer ist es, ihn schon beim Pausieren zu erneuern.

**Die gezeichneten Entwürfe** sind eine Vorlage. Zu ändern: Schluckmengen (dort 10 g je Schluck), Tauschen, Füllstand, Reserve,
Wasserhinweis und die Zeichen für Koffein und „ohne Elektrolyte“.

### 7.1 Strom sparen

Vorgabe des Maintainers (28.12.2026): so stromsparend wie möglich. Das gilt schon für die Test-App.

- **Rechnen:** kein eigener Sekundentakt. Den nächsten fälligen Posten einmal ausrechnen, neu nur bei Pause, Tausch oder
  Bestätigung. Nur die Datenströme des Karoo abonnieren, die der Plan gerade braucht, und nach der Fahrt alle abmelden. Ohne
  Plan oder ohne Fahrt läuft nichts.
- **Anzeige:** keine Animationen, kein Dauerzeichnen. Neu gezeichnet wird nur bei geändertem Inhalt und sichtbarem Feld, bei
  dunklem Bildschirm nie. Den Bildschirm weckt höchstens ein fälliger Posten.
- **Prozessor und Funk:** keine Wachhalte-Sperre, kein eigenes GPS, kein Bluetooth, keine Netzsuche. Der Zugang fürs iPhone ist
  nur auf der offenen Übertragungsseite an, mit Zeitgrenze, und während der Fahrt aus. Kein eigener Update-Takt.
- **Speichern:** nur bei einem Ereignis, nicht im Takt.
- **Verbrauch (Stufe 6):** nur in groben Abständen aus der Leistung rechnen, abschaltbar.
- **Nachweis:** Zähler für Aufwachen, Zeichnen und Schreiben im Test mit festen Obergrenzen. Vor dem ersten Release mit
  Fahrtfunktion prüft den Stromverbrauch jemand, der nicht gebaut hat, und es wird mit dem Maintainer am echten Karoo gemessen:
  je 60 Minuten mit und ohne App. Ziel sind höchstens 0,5 % Akku je Stunde, Grenze 1 %. Vorher keine Aussage über den Verbrauch.
- **In Stufe 0 klären:** Kommt ein Hinweis bei dunklem Bildschirm ohne Wachhalte-Sperre pünktlich an? Wie oft liefert der Karoo
  Datenströme, und lässt sich das drosseln? Bleiben Felder auf verdeckten Seiten angemeldet?

### 7.2 Datenfelder

Freigegeben am 28.12.2026. Sie ersetzen das eine große Feld.

| Feld | Zeigt |
|---|---|
| **Als Nächstes** | den frühesten offenen Posten, Essen und Trinken zusammen |
| **Nur Essen** | den nächsten Posten zum Essen, zur selben Zeit wie „Als Nächstes“ |
| **Nur Trinken** | Füllstand der Flasche und nächsten Schluck |
| **Carbs** | Gegessenes gegen das Soll, ein weißer Strich zeigt den Plan bis jetzt; bei mehr Platz je Stunde und, ab Stufe 6, etwa verbrannt |
| **Natrium** | Natrium gegen das Soll, für Elektrolyte und Salzkapseln |
| **Plan** | die nächsten Posten der Reihe nach |

- **Größen:** Jedes Feld richtet sich nach dem Platz, den der Karoo ihm gibt, und zeigt bei mehr Platz mehr. Vier Stufen: klein,
  breit, hoch, groß. Klein bleiben bei „Als Nächstes“ und „Nur Essen“ nur Zeichen und volle Minuten.
- **Bedienen:** Knöpfe gibt es nur in der großen Stufe, sonst öffnet Tippen die Seite zum Bestätigen.
- **Gelb als Fläche** heißt in allen Feldern nur „Jetzt“.
- **Vorgelesen:** Jedes Zeichen hat einen Text.
- **Ohne Plan oder nach dem letzten Posten [Vorschlag]:** ein klarer Text statt einer Zahl. In der Pause steht der Countdown.
- **Strom:** Alle Felder teilen sich eine Berechnung. Je sichtbarem Feld höchstens ein neues Bild je Minute oder nach einer
  Bestätigung (7.1).
- **Tests:** jede Stufe und Zwischengrößen, nichts abgeschnitten, auch bei zweistelligen Minuten und dreistelligen Mengen.

## 8. Übertragung

- Vorlage ist die Übertragung einer vorhandenen eigenen Karoo-Erweiterung: Der Karoo ist der Server, das iPhone verbindet sich. TLS 1.3, das
  Zertifikat kommt aus dem QR-Code, danach verbindet sich nur das gekoppelte iPhone. Offen ist der Zugang nur auf der
  offenen Übertragungsseite der Karoo-App, mit Zeitgrenze und nie während der Fahrt (7.1).
- Neu gegenüber der Vorlage: Das iPhone **schreibt** auch. Nötig sind Plan senden, Protokolle holen, Empfang bestätigen und
  Kopplung lösen. Der Karoo prüft Größe, Format und Version, bevor er einen Plan übernimmt.
- Eine laufende Fahrt behält ihren Plan. Ein neuer Plan gilt ab der nächsten Fahrt.
- Das iPhone braucht den Hinweistext für das lokale Netzwerk.

## 9. Datenschutz und Regeln

Leistung, Puls, Gewicht, FTP und Verbrauch bleiben auf dem Karoo und stehen nicht im Protokoll. Das iPhone bekommt nur, was wann
gegessen und getrunken wurde. Auch der Text für die Beschreibung enthält keinen Verbrauch.

Freigegeben am 28.12.2026. Text für `CLAUDE.md`, zu übernehmen mit der ersten Stufe, die ihn braucht:

> - **Netzwerk-Ausnahme (Maintainer-Entscheidung 28.12.2026): Wetter über Apple WeatherKit.** Nur auf Knopfdruck beim Planen;
>   gesendet werden ein auf etwa 10 km gerundeter Ort der Route und die Uhrzeit. Ohne Route kein Abruf. Das Ergebnis ist ein
>   Vorschlag zum Ändern.
> - **Netzwerk-Ausnahme (Maintainer-Entscheidung 28.12.2026): Karoo im lokalen Netz.** Verschlüsselte Verbindung nur zum
>   gekoppelten Karoo im eigenen WLAN oder Hotspot, nichts davon ins Internet.
> - **Ausnahme Standort (Maintainer-Entscheidung 28.12.2026): importierte Routen.** Eine Route darf gespeichert, gesichert und in
>   iCloud abgelegt werden. Keine Aufzeichnung des Standorts durch die App.

WeatherKit verlangt in der App die Marke „Weather“ und den Link zu den Datenquellen. Datenschutzerklärung und App-Store-Label
ergänzt die Stufe, die es einbaut; frei gibt sie der Maintainer.

## 10. Reihenfolge zum Bauen

Jede Stufe ist für sich prüfbar. Stufe 0 bis 5 zusammen ergeben die **erste Version**.

| Stufe | Inhalt | Fertig, wenn |
|---|---|---|
| **0 Proben am Karoo** | Repo `carbstock-karoo` anlegen, Test-App für die Punkte aus Abschnitt 11, Release mit APK, Update-Suche | Ein zweites Release kommt als Update auf dem Karoo an. Jeder Punkt hat „geht“ oder „geht nicht“ mit Karoo-Version. Die Fragen aus 7.1 sind beantwortet, die Strom-Zähler halten ihre Obergrenzen. Stand 28.12.2026: teilweise belegt, siehe Abschnitt 11; Stufe 4 beginnt trotzdem. |
| **1 Produkte** | Natrium, Bicarb, 0 g Carbs, Nahrungsergänzung, Zeichen, Katalog, Sicherung | Kapsel und elektrolytfreies Gel lassen sich anlegen, Schema steht in Development |
| **2 Rechenkern** | Plan, Flaschen, Vorschlag, Soll und Ist, Verspätung, Planformat | K-1 bis K-12 und K-14 bis K-16 grün in `CarbStockCore` |
| **3 Planen am iPhone** | Einrichtung, Routen-Import, Planen ohne Route, Flaschen-Rechner, Reserve, Packliste, Hitzestufe von Hand | je eine Beispielfahrt mit und ohne Route planen und packen, UI-Tests hell und dunkel |
| **4 Karoo-App** | Sechs Datenfelder (7.2), Hinweise, Protokoll, Tauschen, Füllstand, Text. Plan zuerst aus einer Testdatei | dieselben Testfälle grün in Kotlin, Kopie geprüft, alle Zustände im Emulator, auch ohne Route; jedes Feld in jeder Größe; Strom-Zähler unter festen Obergrenzen, Stromprüfung und Messung nach 7.1 vor dem Release |
| **5 Verbindung** | Koppeln, Plan senden, Protokoll holen, Rest zurücklegen | ganze Fahrt vom Planen bis zum Zurücklegen auf echten Geräten; Zugang nur auf der Übertragungsseite, mit Zeitgrenze, während der Fahrt aus |
| **6 Mehr am Karoo** | Punkte auf der Karte, Verbrauch, Nachprüfen der Temperatur | K-13 grün, Quelle für die Kurve im Dokument; Verbrauch in groben Abständen gerechnet und abschaltbar, Strom-Zähler unter den Obergrenzen |
| **7 Mehr am iPhone** | WeatherKit, Pläne wiederverwenden, Rückblick, Health-Zuordnung, Bild | je Funktion ein UI-Test |

- **Stufe 1 kommt vor der Schema-Veröffentlichung** (entschieden 28.12.2026): Erst stehen `sodiumPerPortionMg` und
  `hasBicarbonate` in Development, dann veröffentlicht der Maintainer sie zusammen mit den Feldern vom 27.12. nach Production.
- Stufe 0, 1 und 2 hängen nicht voneinander ab. Stufe 4 braucht nur das Planformat aus Stufe 2.

**Ort der Karoo-App** (entschieden 28.12.2026): ein eigenes öffentliches Repo, `magicalwig34653/carbstock-karoo`. Die iPhone-App,
der Rechenkern und dieses Konzept bleiben hier.

**Test-App und Updates:**
- Auf den Karoo kommt sie erst, wenn sie auf GitHub liegt und eine APK an einem Release hängt, auch mit automatischem Update.
  Dafür hat der Maintainer die Installation freigegeben.
- Update-Suche: Die App nennt dem Karoo die Adresse einer `manifest.json` (karoo-ext, seit 1.1.1). Darin stehen Adresse der APK
  und Versionsnummer; jedes Release erhöht `latestVersionCode`.
- **[Vorschlag]** Die Test-App hat schon den endgültigen Paketnamen und Signaturschlüssel. So wird aus ihr per Update die
  richtige App. Der Schlüssel liegt nie im Repo.

**Gemeinsame Testfälle, eine Quelle:**
- Die Quelle liegt bei den Tests von `CarbStockCore` (`Tests/CarbStockCoreTests/Fixtures`). Geändert wird nur dort, zuerst in Swift.
- Das Karoo-Repo enthält eine Kopie mit dem Commit, aus dem sie stammt. Seine CI vergleicht die Kopie mit diesem Commit und
  schlägt fehl, wenn sie abweicht.
- Ändert sich das Planformat, steigt `formatVersion`. Der Karoo lehnt eine unbekannte Version mit einer klaren Meldung ab.

**Spätere Versionen:** Drinks selbst mischen (Haushaltszucker, Maltodextrin, Salz in Gramm), Läufer, vielleicht eine Uhr-App statt
Karoo (sie darf nicht verlangen, dass die Uhr dafür ein zweites Training aufzeichnet), Schluckgröße aus Füllständen lernen,
Pläne über iCloud abgleichen, Strava-Beschreibung über einen eigenen Zugang (Wahl in `TRAININGSQUELLEN.md` 6.1).

## 11. Belegt und ungeprüft

Belegt heißt: im Quelltext oder in den Issues von [karoo-ext](https://github.com/hammerheadnav/karoo-ext) 1.1.10 (Vorabversion
vom 30.11.2026) gelesen. Am Gerät ist bisher nur belegt,
was in der folgenden Liste steht. Die Proben laufen mit der Test-App aus Stufe 0.

**Am Karoo belegt** (Testfahrt von gut 3 Minuten am 28.12.2026):

- Die Frage ging in der Fahrt zweimal von selbst auf (mit der Erlaubnis „Über anderen Apps“) und einmal per Tippen aufs Feld.
  Dabei gab es nie eine Pause oder Runde; per Tippen geantwortet, die Antwort per Taste ist offen.
- Der Hinweis nach 20 Sekunden kam pünktlich.
- Der Text lag in der Zwischenablage, auch beim Zustand „beendet“; das Einfügen selbst ist offen.
- Datenfelder melden sich im Lauf der Fahrt ab und wieder an; was das beim einzelnen Seitenwechsel auslöst, ist nicht erfasst.
- In 197 Sekunden kamen 187 Meldungen Fahrzeit, 136 Tempo und 134 Steigung, also bis zu etwa eine je Sekunde.

**Folgen für den Bau:** Die Erlaubnis ist ein fester Schritt der Einrichtung, mit einem Satz wofür; ohne sie Hinweis und Tippen
aufs Feld. Nur nötige Datenströme abonnieren und nur bei geändertem Wert (minutengenau) neu zeichnen, nicht je Meldung.

**Offen:** Antwort per Taste während der Fahrt, Hinweis nach 2 Minuten bei dunklem Bildschirm (Zeitgeber dafür erst danach
festlegen), Fahrzeit in einer Pause von mindestens 10 Sekunden, Entfernen der Kartenpunkte, Kalorien, Leistung und Route,
Hotspot des iPhones, Updates, Version der Karoo-Software.

| Thema | Belegt | In Stufe 0 klären |
|---|---|---|
| Tippen im Feld | Eine vorhandene eigene Karoo-Erweiterung nutzt Tasten im Feld und öffnet daraus eine eigene Seite. | Bleibt das lange Drücken des Karoo nutzbar? |
| Hinweis | `InRideAlert` hat keinen Knopf. | Erscheint er auf jeder Seite, auch auf der Karte? |
| Tasten am Gerät | Die Bibliothek kann Tasten auslösen, aber nicht abfangen. Zwei fremde offene Erweiterungen werten auf ihren eigenen Seiten alle vier aus (`KEYCODE_NAVIGATE_PREVIOUS`, `KEYCODE_NAVIGATE_NEXT`, `KEYCODE_BACK`, `KEYCODE_NAVIGATE_IN`). | Darf die Seite während der Fahrt von selbst erscheinen? Bleiben Pause und Runde dabei wirklich aus? Läuft die Aufzeichnung weiter, und bleibt die Fahrtseite darüber sichtbar? |
| Karte | `ShowSymbols` zeichnet Punkte, gleiche ID aktualisiert. Ein Punkt kann einen Knopf haben (`actionLabel`, `actionIntent`, neu in 1.1.10). Beim Näherkommen meldet sich der Karoo nicht (Issue 77). | Welche Karoo-Version zeigt den Knopf? Verschwinden Punkte mit `HideSymbols` (Issue 53, Behebung für 1.542.2080 angekündigt)? |
| Beschreibung | Die Bibliothek kann sie nicht schreiben. Laut Maintainer gibt man sie nach dem Beenden der Fahrt am Karoo ein, und sie kommt in Strava an. | Geht Einfügen aus der Zwischenablage? Welcher `RideState` gilt auf diesem Bildschirm? |
| Kalorien | Als „Calories from Power“ beschrieben. | Liefert der Karoo ohne Leistungsmesser etwas? |
| Route | Verlauf, Höhe, Anstiege, Richtung und Abstand zum nächsten Abbiegen sind lesbar, dazu ein Feld „auf der Route“ (`ON_ROUTE`). Ohne Route meldet die Navigation `Idle`; Die aktuelle Steigung ist ein eigenes Feld (`ELEVATION_GRADE`). | Welche Werte liefert `ON_ROUTE` beim Verlassen, auch ohne Abbiegehinweise? Kommen Fahrzeit und Steigung auch ohne geladene Route an? |
| Fahrzeit | Die Namen führen in die Irre: `ELAPSED_TIME` ist die aufgezeichnete Zeit ohne Pausen, `RIDE_TIME` die Gesamtzeit mit Pausen. | Steht `ELAPSED_TIME` in der Pause wirklich still, auch bei automatischer Pause? |
| Updates | Der Karoo liest die Angaben aus der `manifest.json` der App (`KarooAppManifest`). | Findet er das nächste Release von selbst, wie schnell, und bleiben Einstellungen und Kopplung erhalten? |
| Hotspot | – | Findet der Karoo den iPhone-Hotspot, und erreichen sich beide Geräte dort? |
| WeatherKit | Laut Apple 500.000 Abrufe im Monat enthalten, stündliche Vorhersage für 10 Tage. | Reicht ein Ort aus der Route ohne Standortfreigabe (am iPhone prüfen)? |
