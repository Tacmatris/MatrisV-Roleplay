# ms_activities – Freizeitaktivitäten für FiveM

Modulares Freizeit-Paket mit 18 Aktivitäten. Jedes Modul lässt sich in `config.lua` einzeln ein- und ausschalten (`Config.EnableDarts = true/false` usw.).

## Abhängigkeiten

| Ressource | Pflicht | Hinweis |
|---|---|---|
| `ox_lib` | ja | Callbacks, Zonen, Dialoge, Skillchecks |
| `oxmysql` | ja | Bestenlisten und aufgestellte Objekte |
| Framework | ja | ESX, QBCore, Qbox oder ox_core – wird automatisch erkannt (`Config.Framework = 'auto'`) |
| `ox_inventory` | empfohlen | Ohne ox_inventory wird das Framework-Inventar genutzt |
| `ox_target` | empfohlen | Alternativ `qb-target` oder 3D-Text (`Config.Target`) |

## Installation

1. Ordner nach `resources/[matris]/ms_activities` kopieren.
2. In der `server.cfg` **nach** ox_lib, oxmysql, Framework, Inventar und Target starten:
   ```
   ensure ms_activities
   ```
3. Items eintragen (Dateien in `install/`):
   - **ox_inventory** (auch Qbox/ox_core): Inhalt von `install/ox_inventory_items.lua` in `ox_inventory/data/items.lua` einfügen. Benutzbare Items laufen über `server = { export = 'ms_activities.useItem' }`.
   - **QBCore**: Inhalt von `install/qb_items.lua` in `qb-core/shared/items.lua` einfügen.
   - **ESX ohne ox_inventory**: `install/esx_items.sql` importieren.
   - Bilder: Alle 50 Item-Bilder liegen in `install/images/` (256×256, transparentes PNG). Kopieren nach
     - ox_inventory: `ox_inventory/web/images/`
     - QBCore: `qb-inventory/html/images/`
     - ESX/andere: in den Bilder-Ordner deines Inventars
4. Datenbank: Die Tabellen `freizeit_highscores` und `freizeit_placeables` werden beim Start automatisch angelegt (`install/freizeit.sql` nur für manuelle Installation).
5. Optional – Admins dürfen fremde aufgestellte Objekte abbauen:
   ```
   add_ace group.admin freizeit.admin allow
   ```

## Module

| # | Modul | Schalter |
|---|---|---|
| 1 | Darts (501/301, 1–4 Spieler) | `EnableDarts` |
| 2 | Schießstand mit Bestenliste | `EnableShootingRange` |
| 3 | Jetski-Verleih mit Kaution | `EnableJetski` |
| 4 | Tauchen mit erzwungener Ausrüstung | `EnableDiving` |
| 5 | Golf & Minigolf | `EnableGolf` |
| 6 | Armdrücken mit Wetten | `EnableArmWrestling` |
| 7 | Go-Kart (Zeitfahren & Rennen) | `EnableKarting` |
| 8 | Angeln | `EnableFishing` |
| 9 | Fallschirm & Bungee | `EnableSkydiving` |
| 10 | Boxring & MMA-Käfig | `EnableBoxing` |
| 11 | Kirmes am Del Perro Pier | `EnableCarnival` |
| 12 | Autokino | `EnableDriveIn` |
| 13 | Paintball | `EnablePaintball` |
| 14 | Arcade (Tetris, Snake, Invaders) | `EnableArcade` |
| 15 | Klettern & Zipline | `EnableClimbing` |
| 16 | Camping | `EnableCamping` |
| 17 | Tischspiele (Poker, Blackjack, Roulette) | `EnableTableGames` |
| 18 | Würfel-Duell | `EnableDice` |

## Befehle

| Befehl | Zweck |
|---|---|
| `/tauchenbeenden` | Tauchgang beenden (nur an Land) |
| `/aufstehen` | Vom Armdrück-Tisch aufstehen |
| `/autokino` | Autoradio-Frequenz im Autokino einstellen |
| `/tisch` | Tisch-UI wieder öffnen |
| `/wuerfeln` | Würfel-Duell (nur wenn kein Target-System für Spieler verfügbar ist) |
| `/fz_coords` | Koordinaten kopieren (nur `group.admin`, `Config.DevCommands`) |
| `/fz_achterbahn start` / `stopp` / `abbrechen` / `reset` | Achterbahn-Strecke aufnehmen (nur `group.admin`) |

## Sicherheit

- Alle Geld-, Item- und Ergebnisentscheidungen fallen serverseitig; Zufallswerte (Karten, Roulette, Würfel, Fänge, Schätze) erzeugt nur der Server.
- Events und Callbacks sind rate-limitiert und prüfen die Entfernung anhand der Server-Koordinaten.
- Einsätze liegen in einem Treuhandkonto (Escrow) und werden bei Abbruch, Verbindungsabbruch oder Ressourcen-Stopp zurückerstattet.
- Minigame-Ergebnisse brauchen ein Sitzungs-Token und werden auf Plausibilität geprüft (Zeiten, Geschwindigkeiten, Punkte pro Sekunde).
- Verdächtiges Verhalten wird geloggt. Optional kickt das Script (`Config.Security.KickOnExploit`) und meldet an einen Discord-Webhook (`Config.Security.DiscordWebhook`).

## Performance

Im Leerlauf laufen keine Schleifen. Pro-Frame-Logik startet erst, wenn ein Spieler in der Nähe eines Punkts ist (`lib.points`/`lib.zones`) oder eine Aktivität aktiv ist.

## Wichtige Hinweise

- **Koordinaten, Animationen und Props** sind sorgfältig gewählt, aber nicht ingame getestet. Prüfe sie auf deinem Server und passe sie in `config.lua` an. `/fz_coords` hilft dabei. Fehlende Animations-Dictionaries werden ohne Fehler übersprungen, fehlende Modelle durch ein Ersatz-Prop ersetzt.
- **Autokino**: Die Leinwand nutzt eine DUI-Seite (`web/cinema.html`). Video-URLs müssen per HTTPS erreichbar und direkt abspielbar sein (z. B. MP4). Der Ton läuft über die NUI des Spielers, sobald das Autoradio auf die Frequenz gestellt ist.
- **Riesenrad**: Verwendet wird das vorhandene Riesenrad am Del Perro Pier. Es fährt im Takt (`moveTime`/`stopTime` in `Config.Carnival.FerrisWheel`). Einsteigen geht nur, wenn es hält. Aussteigen geht, sobald die eigene Gondel unten angekommen ist und hält (Taste E); nach der eingestellten Rundenzahl steigt man automatisch aus. Drehrichtung (`rotationSign`) und Gondel-Ausrichtung (`cabinAngleOffset`) bitte ingame prüfen.
- **Achterbahn**: Die Standardstrecke ist eine Schleife auf dem Pier, aber nicht die exakte Original-Schiene. Für die echte Schiene: als Admin am Einstieg in den Noclip, `/fz_achterbahn start`, die Schiene in Sitzhöhe einmal abfliegen, `/fz_achterbahn stopp`. Die Strecke wird in `data/coaster_track.json` gespeichert und sofort für alle verwendet.
- **Tauchen**: Den Taucheranzug im Inventar benutzen, dann wird die Ausrüstung angezogen (Maske und Pressluftflasche müssen dabei sein). Erneut benutzen oder `/tauchenbeenden` an Land legt sie wieder ab.
- **Dart**: Die Seite vor der Scheibe wird automatisch per Raycast erkannt. Zeigt das Modell trotzdem mit der Rückseite zum Spieler, `Config.Darts.BoardModelOffset = 180.0` setzen.
- **Platzierte Objekte** (Zelt, Stuhl, Lagerfeuer usw.) werden beim Platzieren exakt auf den Boden gelegt und an die Hangneigung angepasst (`Config.Placement.AlignToSlope`, `MaxTilt`, `GroundOffset`). Bereits vorher platzierte Objekte einmal abbauen und neu aufstellen.
- **Fahrzeugschlüssel/Tank**: Unterstützte Schlüssel-Ressourcen siehe `Config.Hooks`. Für andere Systeme dort eigene Funktionen eintragen.
- **Fallschirm-Item**: Manche Server nutzen `gadget_parachute` – in `Config.Items.parachute` anpassen.
- Alle Texte stehen auf Deutsch in `Config.Strings` und können dort angepasst werden.
