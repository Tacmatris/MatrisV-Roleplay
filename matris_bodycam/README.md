# matris_bodycam

Bodycam mit eigenem Kanal pro Fraktion, Discord-Archiv, Panik- und Standort-Button.
Läuft mit ESX, QBCore und QBox (wird automatisch erkannt).

| Taste | Funktion |
|---|---|
| Bild hoch | Panikbutton |
| E bei Panik oder 10-28 | Bestätigen und Wegpunkt zum Kollegen setzen (Panik 30, Standort 5 Sekunden lang) |
| Bild runter | Standort senden (10-28) |
| Item `bodycam` benutzen | Bodycam an/aus |
| `/bodycam` im Chat | Dasselbe, als Ersatz, falls sich das Item nicht benutzen lässt |
| Alt (ox_target) am Terminal | Alle Bodycams der eigenen Fraktion live ansehen, Klick auf ein Bild vergrößert es. Ohne ox_target: Marker und E |

Spieler können die Tasten unter *Einstellungen > Tastenbelegung > FiveM* ändern.

## Installation

1. Den Ordner `matris_bodycam` in euren `resources`-Ordner kopieren. Nicht umbenennen.
2. In Discord für jeden Job einen Webhook erstellen (*Kanal bearbeiten > Integrationen > Webhooks*) und die URL in der `config_webhooks.lua` beim passenden Job einfügen:

   ```lua
   Config.Webhooks = {
       police = 'https://discord.com/api/webhooks/...',
       lssd   = 'https://discord.com/api/webhooks/...',
   }
   ```

   Sollen mehrere Jobs in denselben Kanal, die Jobs leer lassen und nur `Config.DefaultWebhook` ausfüllen. Die Webhooks **nicht** in die `config.lua` schreiben: Die bekommt jeder Spieler und könnte damit in euren Discord schreiben.
3. In die `server.cfg`, **nach** dem Framework:

   ```cfg
   set onesync on

   # nur falls ihr ox_target nutzt
   ensure ox_lib
   ensure ox_target

   # mehr Anfragen erlauben, falls mehrere Spieler über denselben Internetanschluss spielen
   set rateLimiter_http_matris_bodycam_rate 40
   set rateLimiter_http_matris_bodycam_burst 80

   ensure matris_bodycam
   ```

4. In der `config.lua` prüfen:
   - Die Schlüssel (`police`, `lssd`, `usms`, `bp`, `doj`, `hls`) müssen genau so heißen wie die Jobs in eurer Datenbank.
   - Die `terminals`-Koordinaten sind Vorschläge. Bitte an eure Gebäude/MLOs anpassen. Mit ox_target am besten direkt auf den Computer legen.

## Bodycam-Item

Die Bodycam geht an und aus, indem man das Item `bodycam` im Inventar benutzt. Klappt das nicht, geht auch der Befehl `/bodycam`. Auch dafür muss man das Item dabeihaben, außer ihr stellt in der `config.lua` bei `Config.BodycamCommand` den Wert `needsItem` auf `false`. Panik und Standort laufen nur über die Tasten, ohne Item. Einrichten:

| Inventar | Eintrag | Bilder aus `_items/images` kopieren nach |
|---|---|---|
| ox_inventory (auch QBox) | Inhalt von `_items/ox_inventory.lua` in `ox_inventory/data/items.lua` | `ox_inventory/web/images` |
| qb-inventory | Inhalt von `_items/qb-core.lua` in `qb-core/shared/items.lua` | `qb-inventory/html/images` |
| ESX ohne ox_inventory | `_items/esx.sql` in die Datenbank importieren | je nach Inventar |

Danach den Server neu starten.

Gibt jemand das Item während der Aufnahme ab, endet die Bodycam automatisch und das Video wird archiviert.

## Logo ändern

`html/logo.png` durch ein eigenes quadratisches PNG ersetzen (am besten 256 x 256, transparenter Hintergrund). Es erscheint in der Anzeige und im Video.

## Gut zu wissen

- **Aufgenommen wird auf Brusthöhe**, ohne HUD und **ohne Ton**. FiveM kann nur aufnehmen, was der Träger selbst sieht. Deshalb sieht er während der Aufnahme durch die Kamera an seiner Brust. Im Fahrzeug, tot oder mit Zielfernrohr gilt die normale Sicht. Einstellen oder abschalten: `Config.ChestCamera` in der `config.lua`.
- **Lange Aufnahmen kommen in mehreren Teilen an**, weil Discord die Dateigröße begrenzt (ungefähr alle 1,5 Minuten ein Teil). Mit Server-Boosts könnt ihr `Config.Recording.maxPartMB` erhöhen.
- **Das Video wird schon während der Aufnahme zum Server übertragen** und nach dem Beenden zu Discord geschickt. Bei einem Absturz oder Verbindungsabbruch fehlen deshalb höchstens die letzten Sekunden.
- Ist der HTTP-Port des Servers für einen Spieler nicht erreichbar, läuft die Übertragung automatisch über die Spielverbindung. Das Video hat dann eine geringere Qualität und das Livebild kommt nur alle zwei Sekunden.
- Klappt der Upload zu Discord nicht, bleibt das Video in `recordings/` liegen und wird beim nächsten Start der Resource erneut gesendet.
- Pro aktiver Bodycam lädt der Spieler ca. 0,8 Mbit/s hoch. Solange ein Terminal seiner Fraktion offen ist, kommt das Livebild dazu.

## Fehlersuche

| Problem | Lösung |
|---|---|
| Aufnahmen kommen nicht bei Discord an | In der **Serverkonsole** (txAdmin > Live Console) `bodycamtest` eingeben. Pro Job kommt eine Testnachricht in Discord oder der genaue Grund in der Konsole. Beim Start der Resource werden alle Webhooks ebenfalls geprüft. |
| „Es kam kein Video vom Spieler an“ | Der Grund steht in der Serverkonsole bei „Spieler … :“ oder in der F8-Konsole des Spielers. |
| „Uebertragung laeuft jetzt ueber die Spielverbindung“ | Der TCP-Port des Servers (meist 30120) ist für den Spieler zu. Es funktioniert trotzdem, für volle Qualität den Port öffnen. Hinter einem Proxy `Config.PublicUrl` setzen. |
| Kleidung oder Weste verdeckt das Bild | `forward` bei `Config.ChestCamera` erhöhen, z.B. auf 0.3. |
| „Kein Discord-Webhook für …“ in der Konsole | Bei diesem Job fehlt der Webhook in der `config_webhooks.lua`. Nach dem Eintragen die Resource neu starten, liegengebliebene Aufnahmen werden dann nachgereicht. |
| HTTP 413 von Discord | `Config.Recording.maxPartMB` verkleinern. |
| Livebild ruckelt, wenn mehrere Spieler im selben Haushalt spielen | FiveM erlaubt 10 Anfragen pro Sekunde und IP. Die beiden `rateLimiter`-Zeilen aus der Installation in die `server.cfg` eintragen. |
| „Du hast keine Bodycam dabei“ | Der Spieler braucht das Item im Inventar, siehe Abschnitt *Bodycam-Item*. |
| Terminal erscheint nicht oder lässt sich nicht öffnen | Stimmen die `terminals`-Koordinaten in der `config.lua` mit eurem Gebäude überein? Ist der Spieler im Dienst und heißt der Job genau wie in der Config? Läuft OneSync? Lehnt der Server das Öffnen ab, steht der Grund unten im Bild. |
| Terminal zeigt nur „Warte auf Bild…“ | Beim Träger der Bodycam die F8-Konsole prüfen, dort steht der Grund. |
| Tasten reagieren nicht | Ist der Spieler im Dienst (`Config.RequireDuty`)? Heißt der Job genau wie in der Config? |
