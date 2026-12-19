# ox_inventory – RedM / VORP-Edition (1889)

Ein Umbau von [ox_inventory](https://github.com/overextended/ox_inventory) (Overextended, GPL-3.0) für **RedM** mit **VORP**:

- **RedM-Port:** `game 'rdr3'`, RDR3-Natives für Waffen, Munition, Blips und Statuswerte, eigene Tastenabfrage (RedM kennt kein `RegisterKeyMapping`)
- **VORP-kompatibel:** Die Ressource meldet sich als `vorp_inventory` an und bildet dessen öffentliche API nach (61 Exports, einschließlich `vorp_inventoryApi`). Dadurch laufen bestehende VORP-Skripte weiter. Charaktere, Jobs, Geld und Gold kommen aus `vorp_core`.
- **Eigene Oberfläche im Stil von 1889:** Lederpaneele, Papier-Slots, Messing; Schriften „Rye“ und „IM Fell English“ (SIL OFL 1.1)
- **Item-Katalog** für das Westernsetting:
  - 774 Items, 74 Waffen und 33 Munitionsarten
  - Nahrung, Getränke, Tonika, Kräuter, Felle (drei Qualitäten und legendär), Fleisch, Fische, Köder, Wertsachen, Sammelobjekte, Dokumente, Werkzeuge, Materialien und Behälter
  - Alle Beschreibungen sind eigene deutsche Texte.
- Läden, Lagerkisten, Lizenzen und Crafting-Bänke für bekannte Orte (Valentine, Saint Denis, Rhodes, Blackwater …)
- Ein Konverter übernimmt bestehende VORP-Inventare.

> **Nicht im Spiel getestet.** Der Code wurde nur statisch geprüft: Lua-Syntax, Datenvalidierung, Konverter mit Testdaten, UI-Build und Browser-Vorschau. Teste zuerst auf einem Testserver.

---

## Voraussetzungen

- RedM-Server (Artefakt ≥ 6116, OneSync aktiv)
- [oxmysql](https://github.com/overextended/oxmysql)
- [ox_lib](https://github.com/overextended/ox_lib)
- [vorp_core](https://github.com/VORPCORE/vorp-core-lua)

## Installation

1. **`vorp_inventory` entfernen bzw. nicht mehr starten.** Diese Ressource ersetzt es (`provide 'vorp_inventory'`). Beide gleichzeitig führen zu Konflikten.
2. Den Ordner `ox_inventory` nach `resources/` kopieren.
3. In der `server.cfg` die Startreihenfolge einhalten:

   ```cfg
   ensure oxmysql
   ensure ox_lib
   ensure vorp_core
   ensure ox_inventory
   # danach alle anderen VORP-Ressourcen (vorp_character, vorp_stables, …)
   ```

4. Die Item-Bilder in `web/images/` legen. Es sind **keine Bilder enthalten**. Die Liste aller erwarteten Dateinamen steht in [`web/images/README.md`](./web/images/README.md). Fehlt ein Bild, zeigt die UI ein Monogramm als Platzhalter.
5. Server starten. Beim ersten Start passiert automatisch Folgendes:
   - In der Tabelle `characters` wird die Spalte `ox_inventory` (LONGTEXT) angelegt. Name einstellbar über `inventory:vorpcolumn`.
   - Die Tabellen `ox_inventory` (Lager, Wagen, Satteltaschen) und `ox_licenses` werden angelegt.
   - Items aus der VORP-Tabelle `items`, die noch nicht in `data/items.lua` stehen, werden dort ergänzt (siehe unten).

### Bestehende VORP-Inventare übernehmen (optional)

Ohne Spieler auf dem Server in der **Serverkonsole**:

```
convertinventory vorp
```

- Übernimmt Items aus `character_inventories`/`items_crafted`, Waffen aus `loadout` (Seriennummer, eigener Name/Beschreibung) und Munition aus `characters.ammo` sowie der Waffenmunition.
- Wurfwaffen (Dynamit, Molotow, Wurfmesser, Tomahawks, Bolas …) werden zu stapelbaren Waffen-Items.
- Konvertiert nur Charaktere, deren `ox_inventory`-Spalte noch leer ist. Ein zweiter Lauf überschreibt also nichts.
- Die VORP-Tabellen bleiben unverändert. **Vorher trotzdem ein Datenbank-Backup machen.**
- Unbekannte Items und Items ohne freien Slot listet die Konsole auf.
- Eigene VORP-Inventare (z. B. Lager anderer Skripte) werden **nicht** übernommen.
- Das Tragegewicht wird bei der Übernahme nicht geprüft.

## Einstellungen (`server.cfg`)

```cfg
setr inventory:framework "vorp"
setr inventory:slots 40                 # Slots in der Tasche
setr inventory:weight 35000             # Traglast in Gramm (35 kg)
setr inventory:police ["sheriff", "marshal", "police", "pinkerton"]
setr inventory:keys ["I", "B", "U", "E", "R"]   # Inventar, Pferd/Wagen, Schnellleiste, Interagieren, Nachladen
setr inventory:wagonstorage true        # Ladefläche von Wagen
setr inventory:saddlebags true          # Satteltaschen von Pferden
setr inventory:imagepath "nui://ox_inventory/web/images"

set inventory:vorpcolumn "ox_inventory"         # Spalte in `characters`
set inventory:vorpimportitems "true"            # fehlende Items aus der VORP-Tabelle `items` übernehmen
set inventory:accounts ["money", "gold"]
```

Die Schnellleiste nutzt die Tasten 1–5.

**Geld und Gold** sind Items, intern in Cent gespeichert und in der UI als „$12.50“ bzw. „1.50 Gold“ angezeigt. Maßgeblich bleibt `vorp_core`: Änderungen im Inventar landen beim Charakter, Änderungen durch andere Skripte erscheinen im Inventar.

**Wagen und Pferde:** Ein Lager ist dauerhaft, wenn das Entity einen State-Bag-Wert `invId` hat, z. B. aus einem Stall- oder Wagen-Skript:

```lua
-- serverseitig, z. B. im Stall- oder Wagen-Skript
exports.ox_inventory:SetEntityInventoryId(NetworkGetNetworkIdFromEntity(wagon), 'wagon_' .. wagonDbId)
-- oder direkt: Entity(wagon).state:set('invId', 'wagon_' .. wagonDbId, true)
```

Ohne `invId` ist das Lager nur vorübergehend und wird mit dem Entity gelöscht.

## Daten anpassen

| Datei | Inhalt |
| --- | --- |
| `data/items.lua` | Alle Items (Gewicht in Gramm, Hunger/Durst über `client.status`, Effekte, Animationen) |
| `data/weapons.lua` | Waffen und Munition. Eine Waffe kann mehrere Munitionsarten haben (`ammoname = { … }`). |
| `data/shops.lua` | Läden (Preise in **Dollar**, z. B. `price = 1.25`) |
| `data/crafting.lua` | Lagerfeuer (überall per `kit_campfire`), Werkbank, Kräuterkunde, Schwarzbrennerei |
| `data/stashes.lua`, `data/evidence.lua`, `data/licenses.lua` | Lager, Beweismittelschränke, Lizenzen |
| `modules/items/containers.lua` | Behälter (Satteltasche, Brieftasche, Munitionskiste …) |
| `locales/de.json` | Alle Texte der Oberfläche |

> Die **Koordinaten** von Läden, Lagern und Werkbänken sowie die **Blip-Sprite-Namen** sind ungefähre Werte. Prüfe sie im Spiel und korrigiere sie bei Bedarf.

## Oberfläche bauen (nur bei Änderungen an `web/src`)

Der fertige Build liegt bereits in `web/build/`. Nach Änderungen an der Oberfläche:

```bash
cd web && bun install && bun run build
```

Zum Ansehen im Browser mit Beispieldaten: `bun run start`.

## Lizenz

- Dieser Ordner steht wie das Original unter der **GPL-3.0** (siehe [`LICENSE`](./LICENSE) und [`NOTICE.md`](./NOTICE.md) mit der Liste der Änderungen). Die Apache-2.0-Lizenz im Hauptverzeichnis des Repositorys gilt **nicht** für diesen Ordner.
- Schriften: Rye und IM Fell English unter der SIL Open Font License 1.1 (siehe [`web/fonts-licenses/`](./web/fonts-licenses/)).
- Red Dead Redemption ist eine Marke von Rockstar Games/Take-Two. Dieses Projekt steht in keiner Verbindung dazu. Es enthält keine Grafiken oder Texte aus dem Spiel. Item- und Waffennamen dienen nur als technische Bezeichner.
