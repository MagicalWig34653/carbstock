# Datenschutzerklärung CarbStock: Entwurf (nicht freigegeben)

Entwurf vom 02.12.2026 für die Abnahme durch den Maintainer. Verantwortlicher, Anschrift und Kontakt trägt der Maintainer ein
(Platzhalter `[…]`). Keine Rechtsberatung; vor Veröffentlichung prüfen.

## Kurzfassung
CarbStock hat kein eigenes Backend, keine Konten, kein Tracking und keine Analyse. Deine Vorräte, Käufe und Planungen liegen
auf deinem Gerät und, wenn du iCloud nutzt, in deinem privaten iCloud-Bereich (Apple). Das betrifft nicht den Entwickler.

## Was die App sendet
1. **iCloud (privat):** Synchronisierung deiner Vorratsdaten zwischen deinen Geräten über deinen privaten CloudKit-Bereich.
   Der Entwickler hat darauf keinen Zugriff. Trainingsdaten bleiben auf dem Gerät.
2. **Open Food Facts (nur auf Knopfdruck):** Sendet die Barcode-Nummer an openfoodfacts.org, um einen Vorschlag zu holen. Keine
   Konten, keine Cookies, keine persönliche Kennung. Es gilt deren Datenschutzerklärung; die Verbindungsdaten (z. B. IP-Adresse)
   sieht der Dienst.
3. **Gemeinsamer Produktkatalog (neu, nur auf Knopfdruck):**
   - *Abfrage:* Sendet die Barcode-Nummer an die öffentliche CloudKit-Datenbank des Entwicklers. Apple verarbeitet dabei
     Verbindungsdaten nach eigenen Bedingungen.
   - *Beitragen (nur wenn du „Zum Katalog beitragen“ wählst):* Gesendet werden Barcode, Produktname, Marke, Geschmack (falls eingetragen), Kategorie, Einheit (Stück oder Gramm), Portionsgröße,
     Kohlenhydrate je Portion, Natrium und Koffein je Portion (falls eingetragen), ob es Natriumbikarbonat ist, und eine pseudonyme Kennung (aus deiner iCloud-Kennung abgeleitet, nicht umkehrbar, ohne Name oder
     E-Mail). Beiträge sind zuerst nicht öffentlich. Ein Moderator (der Entwickler oder ein in seinem Auftrag arbeitender
     KI-Agent) prüft sie und veröffentlicht nur den zusammengeführten Eintrag (Name, Marke, Geschmack, Portion, Kohlenhydrate, Natrium, Koffein, Bicarb, Zahl der
     Bestätigungen), **ohne** Kennung. Nie gesendet werden Bestände, Preise, Käufe, Training oder Gesundheitsdaten.
   - *Löschen:* Du kannst deine Beiträge zurückziehen; ein bereits veröffentlichter zusammengeführter Eintrag wird beim nächsten
     Prüfdurchlauf ohne deinen Beitrag neu berechnet. Auf Anfrage löscht der Entwickler deine Beiträge: `[Kontakt]`.
4. **Apple Health (nur lesen):** Radfahrten (Beginn, Dauer) zur Planung. Nichts wird geschrieben, geteilt oder gesichert.

## Rechtsgrundlagen (zu prüfen)
Art. 6 Abs. 1 lit. b DSGVO für Funktionen, die du auslöst; lit. a für das Beitragen (Einwilligung, jederzeit widerrufbar).

## Speicherdauer
Beiträge bis zum Rückzug oder Löschwunsch, veröffentlichte Einträge solange sie bestätigt werden.

## Deine Rechte
Auskunft, Berichtigung, Löschung, Widerspruch, Beschwerde bei einer Aufsichtsbehörde. Kontakt: `[…]`.

## Offene Punkte für den Maintainer
- Ist die Kennung rechtlich „personenbezogen“? (Annahme: ja, deshalb Einwilligung und Löschweg.)
- Rückzug in der App: Stufe 3 (Beiträge löschen), bis dahin per Kontakt.
- Moderation durch KI-Agent: soll das in der Erklärung stehen? (Entwurf: ja.)
