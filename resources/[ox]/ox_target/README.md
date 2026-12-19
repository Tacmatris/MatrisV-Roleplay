# ox_target – RedM-Edition (1889)

Eigene Umsetzung eines Ziel-/Interaktionssystems für **RedM** mit der Export-API von [overextended/ox_target](https://github.com/overextended/ox_target). Skripte, die `exports.ox_target:*` nutzen (z. B. der ox_inventory-Port), laufen ohne Änderung. Die Oberfläche folgt dem 1889-Stil von ox_inventory und ox_lib: Leder, Papier, Messing, Schriften Rye und IM Fell English.

> **Nicht im Spiel getestet.** Geprüft wurden Lua-Syntax, die Logik (Zonen, Gruppen, Items, Menüs) per Unit-Tests und die NUI im Headless-Browser. Steuerungs-Hashes und Shapetest-Natives vor dem Livebetrieb auf einem Testserver prüfen.

## Bedienung

| Taste | Wirkung |
|---|---|
| **Alt** halten | Zielmodus: das Auge in der Bildmitte öffnet sich, sobald ein Ziel Optionen hat |
| **Linksklick** | Maus freigeben und Option wählen |
| ↑ ↓ / W S / Tab | Auswahl bewegen |
| 1–9 | Option direkt wählen |
| Eingabe / Leertaste | Gewählte Option ausführen |
| Rücktaste | Im Untermenü eine Ebene zurück, sonst schließen |
| ESC / Rechtsklick | Schließen |

`Config.ToggleMode = true` macht Alt zum Umschalter statt Halten.

## Exports (Client)

```lua
exports.ox_target:addGlobalPed(options)        -- removeGlobalPed(names)
exports.ox_target:addGlobalVehicle(options)    -- Wagen, Kutschen, Boote
exports.ox_target:addGlobalObject(options)
exports.ox_target:addGlobalPlayer(options)
exports.ox_target:addGlobalOption(options)     -- jedes getroffene Entity
exports.ox_target:addModel(models, options)    -- removeModel(models, names)
exports.ox_target:addEntity(netIds, options)   -- removeEntity(netIds, names)
exports.ox_target:addLocalEntity(entities, options) -- removeLocalEntity(entities, names)
local id = exports.ox_target:addSphereZone({ coords = vec3(...), radius = 1.5, options = {...} })
local id = exports.ox_target:addBoxZone({ coords = vec3(...), size = vec3(2, 1, 2), rotation = 45, options = {...} })
local id = exports.ox_target:addPolyZone({ points = { vec3(...), ... }, thickness = 4, options = {...} })
exports.ox_target:removeZone(idOderName)
exports.ox_target:zoneExists(idOderName)
exports.ox_target:disableTargeting(true|false)
exports.ox_target:isActive()
```

`options` ist eine Option oder eine Liste davon. `names` ist ein Name oder eine Liste. Ohne `names` werden alle Optionen dieses Ziels entfernt. Beim Stoppen einer Ressource verschwinden ihre Optionen und Zonen automatisch.

## Felder einer Option

| Feld | Bedeutung |
|---|---|
| `name` | Eindeutiger Name (zum Entfernen; gleicher Name ersetzt die alte Option) |
| `label` | Angezeigter Text |
| `icon`, `iconColor` | Font-Awesome-Klasse (lokal eingebunden, Free 6.7) und Farbe |
| `distance` | Maximale Entfernung (Standard `Config.DefaultDistance` = 3 m) |
| `groups` | `'sheriff'`, `{ 'sheriff', 'marshal' }` oder `{ sheriff = 2 }` (Mindestrang) |
| `items`, `anyItem` | `'lasso'`, `{ 'lasso', 'rope' }` oder `{ rope = 2 }`. Mit `anyItem = true` reicht eines |
| `bones` | Knochenname(n). Die Option erscheint nur nahe diesem Knochen (`Config.BoneDistance`) |
| `canInteract(entity, distance, coords, name, bone)` | Eigene Bedingung, Fehler darin blenden die Option aus |
| `onSelect(data)` | Lokale Funktion. `data` enthält die Optionsfelder sowie `entity`, `coords`, `distance`, `zone` |
| `export` | `'ressource.funktion'` oder Funktionsname der registrierenden Ressource |
| `event` / `serverEvent` | Client- bzw. Server-Event. Beim Server-Event wird `entity` als netId übertragen |
| `command` | Befehl ausführen |
| `openMenu` / `menuName` | Untermenüs: Option mit `openMenu = 'x'` öffnet alle Optionen mit `menuName = 'x'` |

**Gruppen** stammen aus dem Job-Creator (`exports.rm_job_creator:GetMemberships()`, suspendierte und inaktive Mitgliedschaften zählen nicht). Danach folgen `LocalPlayer.state.rm_job` und als Rückfall der VORP-Charakter. **Items** kommen aus `exports.ox_inventory:GetItemCount`.

## Sicherheit

`groups`, `items`, `distance` und `canInteract` steuern **nur die Anzeige** auf dem Client. Jede Aktion mit Wirkung muss der Server selbst prüfen. Für RM-Lager gibt es dafür den fertigen Weg:

```lua
exports.ox_target:addBoxZone({
    coords = vec3(-275.6, 808.9, 119.4), size = vec3(1.5, 1.0, 2.0), rotation = 10,
    options = {
        { name = 'armory', label = 'Waffenkammer', icon = 'fas fa-box-archive', groups = 'sheriff',
          serverEvent = 'rm_core_bridge:openStash', stash = 'rm_sheriff_val_armory' },
    },
})
```

Der Server prüft dann Abstand, Capability (Dienst, Rang, Zone …) und Rate-Limit, bevor er das Lager öffnet (siehe `rm_core_bridge/server/inventory.lua`).

## Leistung

- Im Leerlauf wird die Aktivierungstaste alle `Config.IdlePollMs` (50 ms) abgefragt, ohne `Wait(0)`.
- Im Zielmodus sperrt die Ressource die Steuerung jeden Frame. Der Raycast (`StartShapeTestLosProbe`, nicht blockierend) läuft alle `Config.RayIntervalMs` (60 ms).
- Die NUI erhält nur bei Änderungen neue Daten (Signatur der sichtbaren Optionen).
- Bei geöffnetem Menü prüft die Ressource Abstand und Ziel alle `Config.MenuCheckMs` (250 ms).

## Lizenzen

- Code: eigene Umsetzung für dieses Projekt. Nur die öffentliche Export-API ist an ox_target angelehnt.
- Schriften Rye und IM Fell English: SIL OFL 1.1 (`web/fonts/*-OFL.txt`).
- Font Awesome Free 6.7.2: Schriften SIL OFL 1.1, CSS MIT (`web/vendor/fontawesome/LICENSE.txt`).
