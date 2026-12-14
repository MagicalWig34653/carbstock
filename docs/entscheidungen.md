# Entscheidungen (kurze ADRs)

## 2026-12-14: Deaktivierter Nachschlage-Knopf wird ausdrücklich grau
- Entscheidung: `ProductBarcodeSection` färbt den Knopf „Im Katalog und bei Open Food Facts nachschlagen“ per `foregroundStyle` selbst: aktiv `.tint` (orange), deaktiviert `tertiaryLabel`. Text und Symbol folgen demselben Zustand (`canLookUp`).
- Grund: Das System ließ den deaktivierten Knopf mit Schriftfarbe und orangenem Symbol stehen, er wirkte antippbar.
- Prüfung: `DisabledLookupButtonUITests` misst die Pixel des Knopfs in der laufenden App (hell und dunkel, ohne Barcode, beim Laden); der aktive Knopf ist die Gegenprobe.
