# MatrisV – Coinshop, Tebex, Charakter-Slots & VIP

Dieser Ordner enthält:

| Ordner | Inhalt |
| --- | --- |
| `NX-Coinshop/` | Kompletter, überarbeiteter Coinshop (Server, Client, UI) |
| `um-multicharacter-patch/` | **Nur die geänderten/neuen Dateien** für das gekaufte `um-multicharacter` (das Repo ist öffentlich – das verschlüsselte Original wird hier bewusst nicht hochgeladen) |

---

## 1. Installation

1. `NX-Coinshop` in den Ressourcen-Ordner kopieren (alte Version ersetzen).
2. Die Dateien aus `um-multicharacter-patch/` **in deinen vorhandenen** `um-multicharacter`-Ordner kopieren und überschreiben.
   Die verschlüsselten Dateien und der `.fxap`-Ordner deiner Installation bleiben unverändert.
3. `server.cfg` – Reihenfolge und Secrets:

```cfg
ensure oxmysql
ensure es_extended
ensure ox_inventory
ensure screenshot-basic     # für automatische Fahrzeugfotos (Greenscreen)
ensure NX-Coinshop          # VOR um-multicharacter
ensure um-multicharacter

set nx_tebex_secret "DEIN_TEBEX_SECRET"              # Tebex > Integrations > Game Servers
set nx_tebex_webhook_secret "DEIN_WEBHOOK_SECRET"    # optional, Tebex > Developers > Webhooks
# set nx_coinshop_discord_webhook "https://discord.com/api/webhooks/..."   # optional

add_ace group.admin nx_coinshop.admin allow          # Shop-Admins (zusätzlich zu Config.AdminFiveMIds)
```

> Secrets gehören **nicht** in `config.lua` – das Repository ist öffentlich.

Die Datenbanktabellen werden beim Start automatisch angelegt. Alte Coin-Guthaben (früher in der KVP-Datei gespeichert) werden beim ersten Zugriff automatisch nach MySQL übernommen.

---

## 2. Charakter-Slots

* Jeder Spieler hat **2 Basis-Slots** und kann **bis zu 3 weitere** freischalten (`Config.CharacterSlots`).
* Freischalten über:
  * **Coins** im Coinshop (Produkt mit Lieferart „Charakter-Slot“),
  * **Tebex**: Spieler kauft das Paket und gibt in der **Charakterauswahl** oben rechts unter „+ Charakter-Slot freischalten“ die Transaktions-ID (`tbx-xxxxxxxxxxxxx-xxxxxx`) ein,
  * **VIP**: Bronze = +1, Silber = +2, Gold = +3 (`Config.Vip.Tiers`). VIP und gekaufte Slots zusammen ergeben maximal 3 Extra-Slots.
* **Bestandsschutz:** Wer beim ersten Einloggen nach dem Update schon Charaktere hat, behält entsprechend viele Slots (z. B. 5 Charaktere → 5 Slots, muss nichts kaufen).
* `um-multicharacter/config.lua`: `Config.DefaultSlots = 2` (wird nur genutzt, wenn NX-Coinshop nicht läuft).
* Manuelle Slot-Liste und Discord-Rollen aus `server/list/slotslist.lua` funktionieren weiterhin (der höhere Wert gewinnt).

---

## 3. Tebex einrichten

1. Im Tebex-Dashboard die Pakete anlegen (z. B. „Charakter-Slot“, „VIP Gold 30 Tage“, „1000 Coins“).
2. Ingame `F11` → **Administration → Tebex → „Tebex-Pakete laden“**.
3. Im **Katalog** ein Produkt anlegen und unter **Tebex-Paket-ID** das passende Paket wählen:

| Was soll Tebex liefern? | Einstellung im Produkt |
| --- | --- |
| Charakter-Slot | Lieferart `Charakter-Slot`, Anzahl Slots `1` |
| VIP | Lieferart `VIP-Status`, Stufe + Laufzeit (0 = dauerhaft) |
| Coins | `Coins bei Tebex-Kauf` = Betrag, Lieferart `Keine` |
| Item / Fahrzeug | Lieferart `ox_inventory-Item` bzw. `Fahrzeug` |

   Ein Produkt mit **Coin-Preis > 0** ist zusätzlich mit Coins kaufbar (z. B. Slot für 5000 Coins **und** über Tebex).
4. **Einlösen:** Spieler geben ihre `tbx-…`-ID im Shop („Tebex-Code einlösen“) oder – für Slots – in der Charakterauswahl ein.
   Der Server prüft die Zahlung direkt bei Tebex (`plugin.tebex.io/payments/<id>`). **Ein Webhook ist dafür nicht nötig.**
5. **Optional – Webhook** (automatische Gutschrift von Coins/VIP/Items + automatische Rücknahme bei Rückerstattung/Chargeback):
   URL `https://DEINE-DOMAIN/NX-Coinshop/nx-coinshop/tebex-webhook` per Reverse-Proxy auf `http://SERVER-IP:30120/NX-Coinshop/nx-coinshop/tebex-webhook` leiten,
   in Tebex die Events `payment.completed`, `payment.refunded`, `payment.dispute.opened`, `payment.dispute.lost` aktivieren.
   Charakter-Slots werden auch mit Webhook bewusst per ID in der Charakterauswahl eingelöst.
6. **Testkauf:** Administration → Tebex → „Testkauf ohne Tebex“ simuliert eine bezahlte Transaktion für dein eigenes Konto.

---

## 4. VIP

Alle Werte stehen in `NX-Coinshop/config.lua` unter `Config.Vip.Tiers`:

| Stufe | Slots | Shop-Rabatt | Gehaltsbonus | Coins täglich | Inventar |
| --- | --- | --- | --- | --- | --- |
| Bronze | +1 | 5 % | +10 % | 25 | +5 kg |
| Silber | +2 | 10 % | +20 % | 50 | +10 kg |
| Gold | +3 | 15 % | +30 % | 100 | +20 kg |

* **Rabatt:** wird vom Server auf alle Coin-Käufe angewendet; der Shop zeigt den reduzierten Preis.
* **Gehaltsbonus (ESX):** alle `PaycheckIntervalMinutes` X % des Job-Gehalts zusätzlich aufs Bankkonto.
* **Tägliche Coins:** automatisch beim Laden eines Charakters, höchstens einmal pro 24 Stunden.
* **Inventar:** erhöht das Maximalgewicht in ox_inventory (`BaseInventoryWeight` + Bonus).
* **Für andere Skripte:** `LocalPlayer.state.nxVip` (`'bronze'`/`'silver'`/`'gold'`/`false`) und `nxVipLevel` (0–3), serverseitig `Player(src).state.nxVip` oder `exports['NX-Coinshop']:GetVip(src)`.
* **Stapeln:** gleiche Stufe → Laufzeit wird verlängert; höhere Stufe → ersetzt die alte; niedrigere Stufe während einer höheren → die höhere wird um die Tage verlängert.
* **Ablauf:** wird alle 5 Minuten geprüft – Vorteile und Discord-Rolle werden entfernt, der Spieler bekommt eine Nachricht. 3 Tage vor Ablauf gibt es beim Einloggen einen Hinweis.

### Tebex-Abo (automatische Verlängerung)
1. Paket in Tebex als **Abo** (z. B. monatlich) anlegen und im Shop mit einem Produkt „VIP-Status“ verknüpfen. Laufzeit etwas länger als der Abrechnungszeitraum wählen (z. B. **32 Tage** bei monatlich), damit keine Lücke entsteht.
2. Der Spieler löst die **erste** Zahlung einmal per `tbx-…` ein (oder sie wird per Webhook automatisch zugeordnet).
3. **Webhook erforderlich:** Events `recurring-payment.started`, `recurring-payment.renewed`, `recurring-payment.ended`, `recurring-payment.cancellation.requested` aktivieren. Jede Verlängerung wird automatisch demselben Spieler gutgeschrieben. Endet das Abo, bleibt VIP bis zum bezahlten Datum aktiv.

### Discord-Rolle automatisch
1. Discord-Bot erstellen, auf deinen Server einladen, Berechtigung **Rollen verwalten**; die Bot-Rolle muss **über** den VIP-Rollen stehen.
2. In der `server.cfg`:
   ```cfg
   set nx_discord_guild_id "DEINE_SERVER_ID"
   set nx_discord_bot_token "DEIN_BOT_TOKEN"
   ```
3. In `Config.Vip.Tiers` bei jeder Stufe `discordRole = 'ROLLEN_ID'` eintragen.
4. Rolle wird beim Kauf/Setzen vergeben, beim Stufenwechsel getauscht und beim Ablauf/Rückbuchung entfernt. Voraussetzung: Der Spieler hat Discord mit FiveM verbunden (Identifier `discord:`) und war mindestens einmal online.

---

## 5. Produktbilder

| Produkt | Bild |
| --- | --- |
| **ox_inventory-Item** | Automatisch: Ohne eigenes Bild wird das Item-Bild aus ox_inventory genommen (`web/images/<item>.png`, berücksichtigt `client.image` und den Convar `inventory:imagepath`). Bild-Feld einfach leer lassen. |
| **Fahrzeug** | Automatisch per Greenscreen-Foto (siehe unten). |
| Alles andere | Bild-URL (`https://…`) oder Datei von der Festplatte hochladen. |

### Fahrzeugfoto vor Greenscreen

Voraussetzung: Die Ressource [`screenshot-basic`](https://github.com/citizenfx/screenshot-basic) läuft (`ensure screenshot-basic`).

* Adminpanel → Katalog → Lieferart **Fahrzeug** → Modell eintragen → **„Fahrzeugfoto erstellen“**.
  Das Fahrzeug wird kurz lokal (nur bei dir, für niemanden sonst sichtbar) über dir erzeugt, von einer grünen Box umgeben
  und fotografiert. Der grüne Hintergrund wird automatisch entfernt, das Bild zugeschnitten, eingefügt und das Produkt gespeichert.
* Wird ein Fahrzeugprodukt **ohne Bild gespeichert**, passiert das Foto automatisch.
* **„Fehlende Fahrzeugbilder erstellen“** fotografiert alle Fahrzeugprodukte ohne Bild nacheinander.
* Tipp: Draußen stehen (nicht in einem Interior). Sehr grellgrüne Lackierungen können teilweise transparent werden –
  dann einfach ein eigenes Bild hochladen.

Hochgeladene Bilder und Fahrzeugfotos liegen in der Tabelle `nx_coinshop_images`. Spieler laden sie nur einmal und
speichern sie lokal zwischen – der Katalog selbst bleibt dadurch klein. Nicht mehr verwendete Bilder werden automatisch gelöscht.

---

## 6. Admin-Werkzeuge

* Adminpanel → **Coins**: Coins geben/abziehen, VIP setzen/entfernen, Slots anpassen.
* `/setvip <id> <bronze|silver|gold|none> [tage]` (Konsole oder Admin).
* `nx_addcoins <license:xxx|id> <betrag>` (nur Konsole – z. B. für Tebex „Game Server Commands“).
* Exports: `GetCharacterSlots`, `GetSlotInfo`, `GetVip`, `SetVip`, `GetCoins`, `AddCoins`, `RemoveCoins`
  (Parameter: Server-ID oder `license:xxx`), z. B. `exports['NX-Coinshop']:GetVip(source)`.

---

## 7. Cheat-Schutz (Überblick)

* Der Client sendet nur Produkt-IDs bzw. Codes – Preise, Mengen, Empfänger und Berechtigungen bestimmt ausschließlich der Server.
* Coins liegen in MySQL; Abbuchen passiert in **einer** SQL-Anweisung (`… WHERE coins >= preis`) → keine Doppelkäufe durch Spam/Race-Conditions. Zusätzlich Sperre pro Account während eines Kaufs.
* Lieferbarkeit (Inventarplatz, Charakter geladen, Slot-Limit) wird **vor** dem Abbuchen geprüft; schlägt die Lieferung fehl, werden die Coins erstattet.
* Tebex-IDs: Format-Prüfung, Prüfung bei Tebex (Status „Complete“), jede Zeile kann per atomarem `UPDATE … WHERE status='available'` nur **einmal** beansprucht werden, Sperre nach 5 Fehlversuchen in 10 Minuten, optional `RequireBuyerMatch`.
* Webhook: HMAC-SHA256-Signatur mit konstanter Vergleichszeit, Rückerstattungen/Chargebacks entziehen Coins, VIP und Slots.
* Rate-Limits auf allen Server-Events, Admin-Aktionen nur mit FiveM-ID **oder** ACE, kein IP-Fallback als Identität.
* Slot-Schutz in um-multicharacter (`server/editable/nx_slotguard.lua`): Wird ein Charakter über dem Limit erstellt (manipulierte NUI), wird er gelöscht und der Spieler gekickt.

---

## 8. Hinweise

* Wenn du `um-multicharacter` aktualisierst, ändert sich der Dateiname des Web-Bundles in `web/build/index.html`.
  Füge dann nur wieder diese zwei Zeilen im `<head>` ein:
  ```html
  <link rel="stylesheet" href="./nx-slots.css">
  <script src="./nx-slots.js"></script>
  ```
  und trage `'bridge/nx_slots_client.lua'` in `client_scripts` der `fxmanifest.lua` ein.
* Nach dem Einlösen in der Charakterauswahl lädt das Menü einmal neu (kurzer Ladebildschirm), damit der neue Slot erscheint.
