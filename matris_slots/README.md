# matris_slots

Charakter-Slots für **um-multicharacter (ESX)**: 5 Slots pro Spieler, 2 kostenlos, 3 über das Tebex-Paket **„Char slots“** freischaltbar, zusätzlich zeitlich begrenzte VIP-Slots. Alles wird auf dem Server entschieden, der Client schickt nur den eingegebenen Code.

## Regeln

| Quelle | Slots |
|---|---|
| Kostenlos | 2 |
| Tebex „Char slots“ (Code einlösen) | +1 pro Kauf, max. 3, dauerhaft |
| VIP Silver / Gold / Diamond | +1 / +2 / +3, solange VIP aktiv ist |
| Bestandsschutz | Wer vor dem ersten Start schon Chars in Slot 3–5 hatte, behält diese Slots dauerhaft und kostenlos |

Spielbare Slots = `min(5, max(2 + gekauft + VIP, Bestandsschutz))`. Slots zählen von vorne: Bei 3 freigeschalteten Slots sind Slot 1–3 spielbar, Chars in Slot 4–5 sind **gesperrt, aber nicht gelöscht**. Läuft VIP ab, werden die VIP-Slots gesperrt; kauft der Spieler einen Slot oder verlängert VIP, ist der Char samt ox_inventory-Inventar sofort wieder da.

## Installation

1. Ordner nach `resources/` kopieren, in der `server.cfg` **nach** `oxmysql`, `ox_lib`, `es_extended` und **vor** `um-multicharacter` starten:
   ```
   ensure matris_slots
   ```
2. Die Tabellen werden beim Start automatisch angelegt (`sql/matris_slots.sql` nur zur Doku). Beim allerersten Start wird der Bestandsschutz einmalig aus der `users`-Tabelle berechnet.
3. In um-multicharacter `config.lua`: `Config.DefaultSlots = 5` lassen (muss gleich `Config.MaxSlots` sein).

## Tebex einrichten

Paket **„Char slots“** anlegen, unter *Game Server Commands*:

| Wann | Befehl |
|---|---|
| Bei Kauf | `matris_slots_addcode {transaction} {purchaseQuantity}` |
| Bei Rückerstattung / Chargeback | `matris_slots_revoke {transaction}` |

Das Paket ist **1 Slot**. Kauft jemand es im Shop 2× oder 3× (Menge im Warenkorb), schaltet die eine Transaktions-ID entsprechend 2 oder 3 Slots frei. Mehrere einzelne Käufe gehen genauso, jede ID wird dann einzeln eingelöst. Insgesamt sind höchstens 3 gekaufte Slots möglich. Empfehlung in Tebex: Kauflimit pro Kunde auf 3 setzen, damit niemand mehr bezahlt, als er nutzen kann.

„Spieler muss online sein“ **aus** lassen, der Befehl braucht keinen Spieler. Der Spieler gibt danach seine Transaktions-ID (`tbx-…`, steht in der Kauf-Mail) am gesperrten Slot ein.

Warum das sicher ist:
- Die Befehle gehen nur von der Server-Konsole (Tebex). Spieler können sie nicht auslösen.
- Ein Code existiert erst, wenn Tebex ihn angelegt hat. Ausgedachte IDs funktionieren nicht.
- Jeder Code geht genau einmal (atomares Update in MySQL), auch wenn zwei Spieler gleichzeitig dieselbe ID eingeben.
- Fehlversuche sind begrenzt (5 in 10 Minuten).
- Bei Rückerstattung werden die Slots wieder entzogen; kommt die Rückerstattung vor dem Code an, wird der Code vorsorglich gesperrt.
- Lädt jemand trotzdem einen gesperrten Char (z. B. per manipuliertem UI), wird er serverseitig getrennt (`server/guard.lua`). Es geht nichts verloren.

## Spielerbefehle

- `/charslot` öffnet ein Eingabefenster (ox_lib) für die Tebex-ID und zeigt den aktuellen Slot-Stand
- `/charslots` zeigt nur den Slot-Stand

## Konsolenbefehle

- `matris_slots_info <license-hash>` zeigt die Slots eines Spielers
- `matris_slots_setpurchased <license-hash> <0-3>` setzt gekaufte Slots manuell (Support)

## Eigenständig lauffähig

matris_slots braucht nur `oxmysql` und `ox_lib`. Läuft `matris_vip` nicht, gibt es einfach keine VIP-Slots, es entsteht kein Fehler. Umgekehrt ruft matris_vip matris_slots nur auf, wenn es gestartet ist.

## Für andere Ressourcen (nur serverseitig)

```lua
exports.matris_slots:GetAllowedSlots(source)          -- Zahl 2..5
exports.matris_slots:IsSlotUnlocked(source, slot)     -- true/false
exports.matris_slots:GetSlotInfo(sourceOrIdentifier)  -- Tabelle mit allen Werten
exports.matris_slots:SetVipTier(identifier, 'gold', expiresAtUnix) -- von matris_vip; tier nil = kein VIP
```

`identifier` darf `license:abc`, `char2:abc` oder `abc` sein.

## Anbindung an um-multicharacter

Die fertig angepasste Version von um-multicharacter liegt als eigene ZIP bei (siehe `MATRISV_AENDERUNGEN.md` darin). Kurz:

1. `server/editable/slots_discord.lua` gibt `exports.matris_slots:GetAllowedSlots(source)` zurück, `Slots.DiscordPerm.status = true`.
2. Im Menü erscheint oben rechts ein Feld mit den gesperrten Slots und einem Eingabefeld für die Tebex-ID. Es ruft `https://matris_slots/redeem` auf.
3. Nach dem Einlösen lädt der Server die Charakterauswahl neu (`Config.RefreshMultichar`).

Im Spiel geht das Einlösen zusätzlich mit `/charslot`.

## Spielerbefehle

- `/charslot` öffnet ein Eingabefenster (ox_lib) für die Tebex-ID und zeigt den aktuellen Slot-Stand
- `/charslots` zeigt nur den Slot-Stand

## Konsolenbefehle

- `matris_slots_info <license-hash>` zeigt die Slots eines Spielers
- `matris_slots_setpurchased <license-hash> <0-3>` setzt gekaufte Slots manuell (Support)

## Eigenständig lauffähig

matris_slots braucht nur `oxmysql` und `ox_lib`. Läuft `matris_vip` nicht, gibt es einfach keine VIP-Slots, es entsteht kein Fehler. Umgekehrt ruft matris_vip matris_slots nur auf, wenn es gestartet ist.

## Für andere Ressourcen (nur serverseitig)

```lua
exports.matris_slots:GetAllowedSlots(source)          -- Zahl 2..5
exports.matris_slots:IsSlotUnlocked(source, slot)     -- true/false
exports.matris_slots:GetSlotInfo(sourceOrIdentifier)  -- Tabelle mit allen Werten
exports.matris_slots:SetVipTier(identifier, 'gold', expiresAtUnix) -- von matris_vip; tier nil = kein VIP
```

`identifier` darf `license:abc`, `char2:abc` oder `abc` sein.

## Anbindung an um-multicharacter

> **Annahme, noch zu prüfen:** Der Kern von um-multicharacter ist verschlüsselt. Bearbeitbar sind nur `server/editable/*`, `server/list/*`, `config.lua`, `bridge/*` und das gebaute UI. Die Anbindung unten ist ein Entwurf und wird angepasst, sobald die ZIP-Datei vorliegt.

1. **Slotzahl pro Spieler** in `server/editable/slots_discord.lua` (oder der Funktion, die dort die Slots pro Spieler liefert):
   ```lua
   return exports.matris_slots:GetAllowedSlots(source)
   ```
2. **Code-Eingabe am gesperrten Slot:** Das UI kann direkt den Endpunkt dieser Ressource aufrufen:
   ```js
   fetch('https://matris_slots/redeem', { method: 'POST', body: JSON.stringify({ code }) })
     .then(r => r.json()) // { ok, message, info: { unlocked, max, ... } }
   ```
   Bis das eingebaut ist, geht es im Spiel mit `/charslot` (ox_lib-Eingabefenster).
3. Nach erfolgreicher Einlösung muss die Charakterauswahl neu geladen werden, damit der Slot offen angezeigt wird.

## Farben

Die Farben im Menü kommen aus dem MatrisV-Farbverlauf und stehen in `um-multicharacter/web/build/matris/theme.css`.

## Offene Annahmen

- ESX-Char-Identifier haben das Format `char<N>:<license-hash>` (Standard bei ESX und um-multicharacter mit `Config.Prefix = 'char'`, `Config.Identifier = 'license'`).
- Die Tebex-Transaktions-ID hat das Format `tbx-<buchstaben/ziffern>-<buchstaben/ziffern>`.
- matris_vip meldet VIP-Änderungen und den Ablauf über `SetVipTier`.
