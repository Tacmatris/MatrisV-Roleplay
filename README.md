# Department of Justice | MatrisV Roleplay

Webseite mit Gesetzen, Strafenkatalog, Strafrechner und Bürgerservice. Reines HTML, CSS und JavaScript ohne Build: `index.html` öffnen genügt.

## Anpassen

- `js/einstellungen.js`: Discord-Link, Anwaltsregister, Besetzung, Stand der Gesetze
- `js/gesetze/*.js`: Gesetzestexte und Strafen. Die Schreibweise steht oben in `_parser.js`. Nummerierung, Katalog, Suche und Rechner passen sich selbst an.
- `js/inhalte.js`: Rechte, Verfahrensablauf, Formulare, Glossar

Prozentsätze und Haftobergrenze des Rechners stehen in `js/app.js` (`UM`, `MAX_HE`). Bei Änderungen auch den Text im StGB, Abschnitt Strafzumessung, anpassen.

## Veröffentlichen

GitHub Pages: Settings, Pages, Branch auswählen, Ordner `/ (root)`.

Schriften: Archivo und Source Serif 4 (SIL Open Font License, siehe `fonts/`).
