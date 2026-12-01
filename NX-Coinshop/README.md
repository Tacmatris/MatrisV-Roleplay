# NX-Coinshop 2.0

## Installation
1. Ordner `NX-Coinshop` nach `resources/` kopieren.
2. In die `server.cfg` (oxmysql optional – ohne läuft es über KVP):
   ```
   ensure oxmysql
   ensure NX-Coinshop
   add_ace group.admin coinshop.admin allow
   ```
3. `config.lua` anpassen (Servername, Artikel, Tebex-Link, Admins per Discord-/FiveM-ID).

## Bedienung
- `/coinshop` oder **F11** öffnet das Tablet, **ESC** schließt es.
- `/coinadmin` öffnet direkt das Admin-Panel.
- Kaufen: Artikel anklicken → Button **3 Sekunden gedrückt halten** (Maus oder Leertaste).

## Coins im Admin-Panel per Discord-/FiveM-ID
Admin-Panel → **Spieler & Coins** → Typ wählen (Automatisch / Discord-ID / FiveM-ID / Server-ID / License / Name) → suchen → **Geben / Abziehen / Setzen**.
Funktioniert auch für Spieler, die offline sind. Wenn ein Spieler noch nie auf dem Server war, kannst du per Discord- oder FiveM-ID ein Konto anlegen.
Die Coins werden ihm beim ersten Join automatisch gutgeschrieben.

## Konsole / Tebex
```
coinshop_add    <Server-ID | discord:ID | fivem:ID | license:HASH> <Betrag>
coinshop_remove <ziel> <Betrag>
coinshop_set    <ziel> <Betrag>
coinshop_check  <ziel>
```
Tebex-Paketbefehl, z. B.: `coinshop_add {sid} 1200` (in Tebex die Option „Spieler muss online sein“ aktivieren).

## Exports
```lua
exports['NX-Coinshop']:GetCoins(src)
exports['NX-Coinshop']:AddCoins(src, amount)
exports['NX-Coinshop']:RemoveCoins(src, amount) -- true/false
exports['NX-Coinshop']:SetCoins(src, amount)
```

## Sicherheit & Performance
- Jede Aktion wird serverseitig geprüft (Admin-Rechte, Beträge, Preise). Der Client kann keine Coins oder Preise vorgeben.
- Spam-Schutz (max. 20 Anfragen pro 5 s), Kauf-Cooldown, Schutz gegen NaN-/Inf-Werte. Unerlaubte Versuche landen im Log.
- Käufe ziehen die Coins atomar ab. Kann die Belohnung nicht ausgegeben werden (z. B. weil das Inventar voll ist), werden die Coins automatisch erstattet.
- Client ohne Threads/Loops → **0.00 ms** im Resmon.
