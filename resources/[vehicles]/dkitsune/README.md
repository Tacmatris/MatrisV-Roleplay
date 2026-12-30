# Dinka Kitsune (`dkitsune`)

Widebody-Coupé für FiveM. Alle echten Marken sind durch **DINKA** ersetzt. Die Farbe der Rückleuchten ist ein Tuningteil.

## Installation

1. Ordner `dkitsune` nach `resources/[vehicles]/` kopieren (inklusive `stream/`).
2. In der `server.cfg` eintragen: `ensure dkitsune`
3. Server neu starten. Der Spawnname ist `dkitsune`.

## Rückleuchten

Die Farben liegen im Tuning-Slot **2** (`VMT_BUMPER_R`), weil jedes Tuningmenü diesen Slot anzeigt. Eine Heckstoßstange zum Tauschen hat das Auto nicht.

| Index | Farbe |
|---|---|
| -1 | Rot (Serie) |
| 0 | Weiß |
| 1 | Cyan |
| 2 | Gelb |
| 3 | Pink |
| 4 | Lila |
| 5 | Dunkelblau |

Per Skript: `SetVehicleModKit(veh, 0)` und danach `SetVehicleMod(veh, 2, index, false)`.

Der Slot heißt „Rückleuchten“, wenn das Menü den Namen aus dem Spiel liest (`GetModSlotName`). Menüs mit fest eingetragenen Namen zeigen „Heckstoßstange“. Die Namen der einzelnen Teile kommen aus `client/names.lua`.

`client/taillights.lua` zeichnet den farbigen Lichtschein auf die Straße. Blinker bleiben orange, der Rückfahrscheinwerfer bleibt weiß.

## Folierungen

`0` = ohne Folierung (Lackfarbe sichtbar), `1` = Dinka Motorsport

## IDs

Modkit `873_dkitsune_modkit` (873), Lights `214`. Beide dürfen von keinem anderen Fahrzeug auf dem Server benutzt werden.

## Herkunft

Grundlage: „Subaru BRZ Rocket Bunny V3“ von gta5-mods.com. Beteiligt laut Mod-Seite: TGIJ, p4elkin, D3NKE, JonVer87x, Emil/zievs, Just_Riko, GTAFan0802, J-Speed.
Der Autor untersagt das Hochladen auf andere Seiten. Die Dateien in `stream/` deshalb nicht veröffentlichen.
