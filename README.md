# Department of Justice | MatrisV Roleplay

Webseite mit Gesetzen, Strafenkatalog, Strafrechner und Bürgerservice. Reines HTML, CSS und JavaScript ohne Build: `index.html` öffnen genügt.

## Anpassen

- `js/einstellungen.js`: Discord-Link, Besetzung, Stand der Gesetze, Repository und Zweig für die Verwaltung
- `js/gesetze/*.js`: Gesetzestexte und Strafen. Die Schreibweise steht oben in `_parser.js`. Nummerierung, Katalog, Suche und Rechner passen sich selbst an.
- `js/inhalte.js`: Rechte, Verfahrensablauf, Glossar

Prozentsätze und Haftobergrenze des Rechners stehen in `js/app.js` (`UM`, `MAX_HE`). Bei Änderungen auch den Text im StGB, Abschnitt Strafzumessung, anpassen.

## Anwälte verwalten

Adresse der Seite mit `#/verwaltung` am Ende öffnen und mit einem GitHub-Schlüssel anmelden. Wer keine Schreibrechte auf dieses Repository hat, kann nichts speichern.

Schlüssel anlegen: GitHub, Settings, Developer settings, Personal access tokens, Fine-grained tokens, Generate new token.

- Repository access: Only select repositories, nur dieses Repository
- Repository permissions: Contents auf Read and write

Den Schlüssel niemandem geben und nie in eine Datei schreiben. Ist er verloren gegangen, auf GitHub löschen und neu anlegen. Die Verwaltung schreibt in `js/anwaelte.js` auf dem Zweig aus `js/einstellungen.js`.

## Veröffentlichen

GitHub Pages: Settings, Pages, Branch auswählen, Ordner `/ (root)`.

Schriften: Archivo und Source Serif 4 (SIL Open Font License, siehe `fonts/`).
