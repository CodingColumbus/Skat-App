# Skat-App
Vibe-Coded Skat-App with Claude

## Spielvarianten (Hauptmenü → Regeln einstellen)
Standardmäßig gelten die klassischen Regeln. Alles ist einstellbar, mit Vorlagen („Klassisch“, „Hausregeln“, eigene):

- **Ramsch**: Passen alle, wird Ramsch gespielt. Wertung fest (z. B. −23 für den Verlierer) oder nach Augen.
- **Kontra / Re** (optional bis Supra und Hirsch): ×2, ×4, ×8, ×16.
- **Bockrunden**: Auslöser wählbar. In den Hausregeln löst Kontra automatisch drei Bockspiele aus.
- **Seeger-Fabian-Wertung** auch im Live-Spiel.
- **Ansagen**: Schneider, Schwarz und Ouvert beim Hand-Spiel (Null Ouvert auch nach dem Drücken).

## Weitere Funktionen
- Spiel speichern und fortsetzen, Zug zurücknehmen (gegen Bots), Spielverlauf, Statistik.
- Punkte-Notizblock mit Kontra, Bock, Ramsch und Export (Text/CSV in die Zwischenablage).
- WLAN-Mehrspieler: Nach einem Verbindungsabbruch verbindet sich der Gast automatisch neu, bis dahin spielt ein Bot.
- Bots zählen Karten und sagen bei sehr starken Händen Schneider an.

## Einstellungen als System
- Suchfeld, Bereiche, farbiger Balken bei geänderten Werten, Zurücksetzen pro Bereich.
- Einfach- und Experten-Modus (Experten zeigt alle Optionen).
- Export/Import aller Einstellungen als Code, Backup inkl. Statistik und Spielstand, Rohmodus.

## Tests
`flutter test` (Engine, Wertung, Kontra, Ramsch, Bock, Ansagen, Speichern/Rückgängig, Statistik, Export, Reconnect).
