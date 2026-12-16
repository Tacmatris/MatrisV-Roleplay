# matris_vip

VIP-System für MatrisV Roleplay (ESX). Die Stufen **Silver**, **Gold** und **Diamond** werden über Tebex gekauft und gelten 30 Tage pro Kauf. Alles wird serverseitig geprüft: ein Client kann VIP weder setzen noch verlängern.

## Installation

1. Ordner `matris_vip` nach `resources/` kopieren.
2. In der `server.cfg` **nach** `oxmysql`, `ox_lib`, `es_extended` und `ox_inventory` starten:
   ```cfg
   ensure matris_vip
   ```
3. Optional für Admins (manuelles Vergeben im Spiel):
   ```cfg
   add_ace group.admin command.matris_vip_add allow
   add_ace group.admin command.matris_vip_remove allow
   add_ace group.admin command.matris_vip_check allow
   ```
4. Optional Discord-Log: Webhook in `server/logs.lua` eintragen.

Die Tabellen `matris_vip` und `matris_vip_tx` werden beim Start automatisch angelegt.

## Tebex einrichten

Pro Paket einen **Game-Server-Befehl** anlegen. Die Option „Spieler muss online sein“ ist **nicht** nötig, weil mit der FiveM-ID gearbeitet wird.

| Paket | Befehl bei Kauf | Befehl bei Rückbuchung/Chargeback |
|---|---|---|
| Silver VIP | `matris_vip_add silver fivem:{id} {transaction}` | `matris_vip_remove silver fivem:{id} {transaction}` |
| Gold VIP | `matris_vip_add gold fivem:{id} {transaction}` | `matris_vip_remove gold fivem:{id} {transaction}` |
| Diamond VIP | `matris_vip_add diamond fivem:{id} {transaction}` | `matris_vip_remove diamond fivem:{id} {transaction}` |

- `{id}` ist die FiveM-ID des Käufers, `{transaction}` die Tebex-Transaktions-ID. Wird ein Befehl doppelt ausgeführt, schreibt der Server nur einmal gut.
- Ein erneuter Kauf derselben Stufe verlängert sie um 30 Tage. Jede Stufe hat ihre eigene Laufzeit, aktiv ist immer die höchste. So kann man z. B. mit Silver keine Diamond-Laufzeit verlängern.

## Befehle

| Befehl | Wer | Wirkung |
|---|---|---|
| `matris_vip_add <stufe> <ziel> [transaktion] [tage]` | Konsole/ACE | Stufe vergeben oder verlängern |
| `matris_vip_remove <stufe> <ziel> [transaktion] [tage]` | Konsole/ACE | Tage abziehen oder ohne Tage komplett entfernen |
| `matris_vip_check <ziel>` | Konsole/ACE | Status anzeigen |
| `/vip` | jeder Spieler | eigenen Status anzeigen |

`<ziel>` ist `fivem:<id>`, `license:<hash>` oder `sid:<server-id>` (nur online). Für manuelle Geschenke im Spiel z. B.: `/matris_vip_add gold sid:12 - 7` (7 Tage Gold).

## Vorteile (Standardwerte, in `config.lua` anpassbar)

| Stufe | Charakterslots | Traglast ox_inventory | Farbe |
|---|---|---|---|
| Silver | +1 | +5 kg | `#C0C7D1` |
| Gold | +2 | +10 kg | `#FFC83D` |
| Diamond | +3 | +15 kg | `#4FD8FF` |

Die Slots berechnet **matris_slots**. matris_vip meldet jede Änderung (Kauf, Ablauf, Login) an:

```lua
exports.matris_slots:SetVipTier(licenseOhnePraefix, tier --[[ 'silver'|'gold'|'diamond'|nil ]], expiresAt --[[ Unix-Zeit|nil ]])
```

**Beide Resources laufen einzeln.** Ist matris_slots nicht gestartet, überspringt matris_vip die Meldung ohne Fehler (abschaltbar mit `Config.SyncSlots = false`). Wird matris_slots später gestartet, meldet matris_vip alle Online-Spieler nach. Gekaufte Einzelslots (ein Slot pro Tebex-Paket, mehrfach kaufbar) verwaltet allein matris_slots.

Bei Ablauf werden Charaktere über dem freien Limit von matris_slots gesperrt, nicht gelöscht.

## Farben im Multicharacter-Menü

Das Farbschema stammt aus tims Vorlage (Verlauf fast Schwarz → Lila → Magenta → Koralle/Pfirsich) und ist bereits in um-multicharacter (`web/build/matris/theme.css`) eingetragen. Dieselben Werte stehen in `Config.Theme`, damit andere Menüs sie über `GetTheme()` nutzen können:

| Rolle | Farbe |
|---|---|
| Hintergrund | `#130912` |
| Panels/Karten | `#220a20` |
| Gesperrter Slot | `#3c1033` |
| Lila (Rahmen) | `#741b49` |
| Löschen/gesperrt | `#a92f56` |
| Hauptfarbe (Buttons, Auswahl) | `#df4964` |
| Akzent (Hover) | `#fc9366` |
| Text | `#fbeff2` |
| Nebentext | `#b99aa8` |

VIP-Slots können zusätzlich mit der Stufenfarbe markiert werden.

## Exports

Server:
```lua
exports.matris_vip:GetVip(srcOderLicense) -- { tier, label, color, slots, expiresAt } oder nil
exports.matris_vip:HasVip(src, 'gold')    -- true, wenn mindestens Gold
```

Client (nur Anzeige):
```lua
exports.matris_vip:GetMyVip()  -- { tier, label, color, expiresAt } oder nil
exports.matris_vip:GetTheme()  -- Config.Theme
```
