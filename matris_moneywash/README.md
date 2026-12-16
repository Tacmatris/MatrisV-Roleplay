# matris_moneywash

Mehrstufiges, serverautoritatives Geldwäsche-Script für **ESX / QBCore / QBox** mit `ox_lib`,
`ox_target` / `qb-target` und `ox_inventory` / `qb-inventory` / ESX-Standardinventar.

## Installation

1. Ordner `matris_moneywash` in euren `resources`-Ordner legen.
2. In der `server.cfg` **nach** Framework, Inventar, Target und `ox_lib` starten:
   ```
   ensure ox_lib
   ensure oxmysql        # nur bei Config.Persistence.mode = 'oxmysql'
   ensure ox_target
   ensure ox_inventory
   ensure matris_moneywash
   ```
3. **OneSync** muss aktiv sein (serverseitige Distanz-Checks).
4. Items registrieren (siehe unten).
5. Webhooks in `server/logs.lua` eintragen (nicht in `config.lua` – die wird an Clients gesendet).
6. Koordinaten in `config.lua` an eure MLOs anpassen. Die Standort-`id` danach nicht mehr ändern,
   sonst gehen persistierte Maschinen-Timer verloren.

Die Datenbanktabelle `matris_moneywash` wird beim ersten Start automatisch angelegt.
Bei `Config.Persistence.mode = 'json'` wird stattdessen `moneywash_data.json` im Ressourcenordner geschrieben.

## Ablauf

| Schritt | Ort | Ergebnis |
|---|---|---|
| 1. Sortieren | Packtisch | Schwarzgeld → `mw_prepared_bills` (+ ggf. `mw_paper_scraps`) |
| 2. Einlegen | Waschmaschine | Echtzeit-Timer startet (persistiert), Wartung, Farbpatronen-Risiko, Alarm/Stromausfall |
| 3a. Entnehmen | Waschmaschine | `mw_wet_cash` (nur Besitzer – andere müssen aufbrechen) |
| 3b. Trocknen | Trockner | `mw_cash_crate` (schwer, verlangsamt) + Ruf |
| Auspacken | ruhiger Ort / eigener Geldtransporter | `mw_clean_bundle` (Metadata „feucht / riecht nach Waschmittel“) |
| Einlösen | Item benutzen | Bargeld |

Business-Kassen: Schwarzgeld einzahlen → Fake-Rechnungen (`mw_receipt`) als Alibi →
nach Ablauf sauberes Geld aufs Firmenkonto (`society`) oder als Kiste an der Kasse (`cash`).

## Items – ox_inventory (`ox_inventory/data/items.lua`)

```lua
['mw_prepared_bills'] = { label = 'Sortiertes Schwarzgeld', weight = 500, stack = false, close = true },
['mw_wet_cash']       = { label = 'Nasses Geld', weight = 1500, stack = false, close = true },
['mw_cash_crate']     = { label = 'Geldbündel-Kiste', weight = 15000, stack = false, close = true },
['mw_clean_bundle']   = { label = 'Geldbündel', weight = 250, stack = false, close = true },
['mw_paper_scraps']   = { label = 'Papierschnipsel', weight = 200, stack = false },
['mw_dyed_cash']      = { label = 'Farbmarkiertes Geld', weight = 500, stack = false },
['mw_receipt']        = { label = 'Rechnung', weight = 10, stack = false, close = true },
['mw_evidence_cash']  = { label = 'Beweismittel: Geld', weight = 500, stack = false },
['mw_detergent']      = { label = 'Waschmittel', weight = 1000 },
['mw_repairkit']      = { label = 'Maschinen-Reparaturset', weight = 2000 },
['mw_solvent']        = { label = 'Lösungsmittel', weight = 500 },
['mw_laundry_keycard']= { label = 'Keycard Hinterzimmer', weight = 10 },
['mw_dirty_laundry']  = { label = 'Schmutzwäsche', weight = 800 },
['acetone']           = { label = 'Aceton', weight = 300 },
['bleach']            = { label = 'Bleichmittel', weight = 300 },
-- 'lockpick' existiert meist bereits
```

## Items – qb-core (`qb-core/shared/items.lua`)

```lua
mw_prepared_bills  = { name = 'mw_prepared_bills',  label = 'Sortiertes Schwarzgeld', weight = 500,   type = 'item', image = 'mw_prepared_bills.png', unique = true,  useable = false, shouldClose = true, description = 'Sortiertes Schwarzgeld' },
mw_wet_cash        = { name = 'mw_wet_cash',        label = 'Nasses Geld',            weight = 1500,  type = 'item', image = 'mw_wet_cash.png', unique = true,  useable = false, shouldClose = true, description = 'Tropfnasse Scheine' },
mw_cash_crate      = { name = 'mw_cash_crate',      label = 'Geldbündel-Kiste',       weight = 15000, type = 'item', image = 'mw_cash_crate.png',  unique = true,  useable = true,  shouldClose = true, description = 'Schwere Kiste voller Geld' },
mw_clean_bundle    = { name = 'mw_clean_bundle',    label = 'Geldbündel',             weight = 250,   type = 'item', image = 'mw_clean_bundle.png',    unique = true,  useable = true,  shouldClose = true, description = 'Gebündeltes Bargeld' },
mw_paper_scraps    = { name = 'mw_paper_scraps',    label = 'Papierschnipsel',        weight = 200,   type = 'item', image = 'mw_paper_scraps.png',       unique = true,  useable = false, shouldClose = false, description = 'Zerfetzte Scheine' },
mw_dyed_cash       = { name = 'mw_dyed_cash',       label = 'Farbmarkiertes Geld',    weight = 500,   type = 'item', image = 'mw_dyed_cash.png', unique = true,  useable = false, shouldClose = false, description = 'Mit Farbe markiert' },
mw_receipt         = { name = 'mw_receipt',         label = 'Rechnung',               weight = 10,    type = 'item', image = 'mw_receipt.png',     unique = true,  useable = true,  shouldClose = true, description = 'Rechnung / Beleg' },
mw_evidence_cash   = { name = 'mw_evidence_cash',   label = 'Beweismittel: Geld',     weight = 500,   type = 'item', image = 'mw_evidence_cash.png',    unique = true,  useable = false, shouldClose = false, description = 'Beschlagnahmtes Geld' },
mw_detergent       = { name = 'mw_detergent',       label = 'Waschmittel',            weight = 1000,  type = 'item', image = 'mw_detergent.png',   unique = false, useable = false, shouldClose = false, description = 'Für Waschmaschinen' },
mw_repairkit       = { name = 'mw_repairkit',       label = 'Maschinen-Reparaturset', weight = 2000,  type = 'item', image = 'mw_repairkit.png',   unique = false, useable = false, shouldClose = false, description = 'Repariert Waschmaschinen' },
mw_solvent         = { name = 'mw_solvent',         label = 'Lösungsmittel',          weight = 500,   type = 'item', image = 'mw_solvent.png',     unique = false, useable = false, shouldClose = false, description = 'Chemiker-Zubehör' },
mw_laundry_keycard = { name = 'mw_laundry_keycard', label = 'Keycard Hinterzimmer',   weight = 10,    type = 'item', image = 'mw_laundry_keycard.png',     unique = false, useable = false, shouldClose = false, description = 'Zugang zum Hinterzimmer' },
mw_dirty_laundry   = { name = 'mw_dirty_laundry',   label = 'Schmutzwäsche',          weight = 800,   type = 'item', image = 'mw_dirty_laundry.png',     unique = false, useable = false, shouldClose = false, description = 'Echte Wäsche zur Tarnung' },
```

## Item-Bilder

Im Ordner `images/` liegen passende Icons (256×256 PNG, transparenter Hintergrund) für alle Items,
inklusive `acetone.png` und `bleach.png`. Der Dateiname entspricht jeweils dem Item-Namen.

- **ox_inventory:** nach `ox_inventory/web/images/` kopieren
- **qb-inventory / ps / lj:** nach `qb-inventory/html/images/` kopieren

## ESX-Standardinventar (ohne Metadata)

Ohne Metadata entspricht bei Wert-Items **1 Stück = 1 $** (z. B. 15.000× `mw_wet_cash`).
Gewicht dieser Items daher auf `0` setzen. Kisten werden beim Auspacken direkt als Bargeld ausgezahlt,
der Waschmittelgeruch wird dann als Statuseffekt gespeichert. Für alle Features wird `ox_inventory` empfohlen.

## Befehle

- `/waschruf` – eigener Ruf & Gesamtsumme
- `/waescheeinsatz` (Standardtaste **Y**) – Polizei: Wäsche-Einsatz annehmen
- `/mwreset <maschine>` – Admin (ACE `command.mwreset`), z. B. `/mwreset spin_clean:washer:1`

## Sicherheit

- Jede Aktion läuft als Server-Sitzung: Start (Prüfung) → Skillcheck/Progress am Client → Abschluss (erneute Prüfung).
- Serverseitig geprüft: Distanz (Start **und** Abschluss), Mindestdauer, Zeitlimit, Job/Gang/Item/Ruf,
  Maschinenzustand & Reservierung, Item-Slot & Wert unverändert, Cooldown & Spam-Sperre.
- Skillcheck-Ergebnisse können vom Client nur „verschlechtert“ werden; fehlende Angaben zählen als Fehlschlag.
  Zusätzlich würfelt der Server immer einen eigenen Grundverlust.
- Verdachtsfälle landen im Webhook `exploit`.
