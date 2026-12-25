# matris_feuerwerk

Böller-Script für ESX mit ox_inventory.

| Item | Name | Effekt |
|---|---|---|
| `boeller_klein` | Kleiner Böller | nur ein Pistolenschuss, kein Schaden |
| `boeller_kanonenschlag` | Kanonenschlag | kleine Explosion |
| `boeller_blitzknaller` | Blitzknaller | mittlere Explosion |
| `boeller_dynamit` | Dynamit-Böller | große Explosion |
| `boeller_fass` | Böllerfass | Orbitalkanonen-Explosion |

**Ablauf:** Item benutzen → Gardening-Emote (5 Sek., abbrechbar) → Böller steht am Boden → 10 Sek. Flare-Rauch → Explosion.
Das Item wird erst abgezogen, wenn der Böller wirklich platziert ist.

## Voraussetzungen

- OneSync
- es_extended (Legacy)
- ox_lib
- ox_inventory

## Installation

1. Den Ordner `matris_feuerwerk` nach `resources` kopieren. **Nicht umbenennen**, sonst findet ox_inventory den Export und die Bilder nicht.
2. Die Einträge aus `install/ox_inventory_items.lua` in `ox_inventory/data/items.lua` einfügen.
3. In die `server.cfg`, **nach** den anderen Resources:

   ```
   ensure ox_lib
   ensure es_extended
   ensure ox_inventory
   ensure matris_feuerwerk
   ```

4. Server neu starten. Zum Testen: `/giveitem [ID] boeller_klein 1`

## Anticheat

Anticheats blockieren oder bannen oft bei Explosionen. Diese Explosionstypen müssen erlaubt sein:
`45` (Kanonenschlag), `43` (Blitzknaller), `5` (Dynamit) und `59` (Fass, Orbitalkanone).
Eventuell muss auch `ShootSingleBulletBetweenCoords` für den kleinen Böller erlaubt werden.

## Anpassen

Zündzeit, Platzierdauer, Props, Rauchgröße, Explosionstyp und Schaden stehen in der `config.lua`.
Für Böller ohne Schaden `damage = 0.0` setzen.
