# matris_bodycam

Bodycam mit eigenem Kanal pro Fraktion, Discord-Archiv, Panik- und Standort-Button.
Läuft mit ESX, QBCore und QBox (wird automatisch erkannt).

| Taste | Funktion |
|---|---|
| Bild hoch | Panikbutton |
| E bei Panikalarm | Bestätigen und Wegpunkt zum Kollegen setzen (30 Sekunden lang) |
| Bild runter | Standort senden (10-28) |
| Pos1 oder `/bodycam` | Bodycam an/aus |
| Alt (ox_target) am Terminal | Bodycams der eigenen Fraktion ansehen. Ohne ox_target: Marker und E |

Spieler können die Tasten unter *Einstellungen > Tastenbelegung > FiveM* ändern.

## Installation

1. Den Ordner `matris_bodycam` in euren `resources`-Ordner kopieren. Nicht umbenennen.
2. Im Discord-Kanal einen Webhook erstellen (*Kanal bearbeiten > Integrationen > Webhooks*).
3. In die `server.cfg`, **nach** dem Framework:

   ```cfg
   set onesync on

   # nur falls ihr ox_target nutzt
   ensure ox_lib
   ensure ox_target

   # ein Webhook für alle Fraktionen
   set matris_bodycam_webhook "https://discord.com/api/webhooks/..."

   # optional: eigener Kanal für einzelne Fraktionen
   set matris_bodycam_webhook_police "https://discord.com/api/webhooks/..."
   set matris_bodycam_webhook_lssd "https://discord.com/api/webhooks/..."

   ensure matris_bodycam
   ```

   Immer `set` verwenden, nie `setr`: `setr` würde den Webhook an alle Spieler schicken.
4. In der `config.lua` prüfen:
   - Die Schlüssel (`police`, `lssd`, `usms`, `bp`, `doj`, `hls`) müssen genau so heißen wie die Jobs in eurer Datenbank.
   - Die `terminals`-Koordinaten sind Vorschläge. Bitte an eure Gebäude/MLOs anpassen. Mit ox_target am besten direkt auf den Computer legen.

## Items

Es gibt zwei Items: `bodycam` (an/aus) und `panikbutton` (löst Panik aus). Einrichten:

| Inventar | Eintrag | Bilder aus `_items/images` kopieren nach |
|---|---|---|
| ox_inventory (auch QBox) | Inhalt von `_items/ox_inventory.lua` in `ox_inventory/data/items.lua` | `ox_inventory/web/images` |
| qb-inventory | Inhalt von `_items/qb-core.lua` in `qb-core/shared/items.lua` | `qb-inventory/html/images` |
| ESX ohne ox_inventory | `_items/esx.sql` in die Datenbank importieren | je nach Inventar |

Danach den Server neu starten.

**Die Items sind Pflicht:** Ohne `bodycam` keine Aufnahme, ohne `panikbutton` weder Panik noch Standort. Das gilt auch für die Tasten. Soll es ohne Items gehen, in der `config.lua` bei `Config.Items` den Wert `required` auf `false` stellen.

## Logo ändern

`html/logo.png` durch ein eigenes quadratisches PNG ersetzen (am besten 256 x 256, transparenter Hintergrund). Es erscheint in der Anzeige und im Video.

## Gut zu wissen

- **Aufgenommen wird das Spielbild des Trägers**, so wie er es sieht, ohne HUD und **ohne Ton**. FiveM gibt den Spielton nicht an Skripte weiter.
- **Lange Aufnahmen kommen in mehreren Teilen an**, weil Discord die Dateigröße begrenzt (ungefähr alle 1,5 Minuten ein Teil). Mit Server-Boosts könnt ihr `Config.Recording.maxPartMB` erhöhen.
- **Das Video wird schon während der Aufnahme zum Server übertragen** und nach dem Beenden zu Discord geschickt. Bei einem Absturz oder Verbindungsabbruch fehlen deshalb höchstens die letzten Sekunden.
- Klappt der Upload zu Discord nicht, bleibt das Video in `recordings/` liegen und wird beim nächsten Start der Resource erneut gesendet.
- Pro aktiver Bodycam lädt der Spieler ca. 0,8 Mbit/s hoch, mit Zuschauer etwas mehr.

## Fehlersuche

| Problem | Lösung |
|---|---|
| „Es kam kein Video vom Spieler an“ | Der TCP-Port des Servers (meist 30120) muss für Spieler offen sein. Hinter einem Proxy `Config.PublicUrl` setzen. |
| HTTP 413 von Discord | `Config.Recording.maxPartMB` verkleinern. |
| Livebild ruckelt, wenn mehrere Spieler im selben Haushalt spielen | FiveM erlaubt 10 Anfragen pro Sekunde und IP. In der `server.cfg`: `set rateLimiter_http_matris_bodycam_rate 40` und `set rateLimiter_http_matris_bodycam_burst 80` |
| „Du hast keine Bodycam / keinen Panikbutton dabei“ | Der Spieler braucht das Item im Inventar, siehe Abschnitt *Items*. |
| Tasten reagieren nicht | Ist der Spieler im Dienst (`Config.RequireDuty`)? Heißt der Job genau wie in der Config? |
