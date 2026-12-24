# ms_blip

Blips für ESX mit Ingame-Creator, Karten-Fix und Infokarte im Stil von GTA-Online-Missionen.

## Installation

1. Ordner `ms_blip` in `resources` ersetzen und den Server neu starten.
2. Wer den Creator nutzen darf, steht in `config.lua` unter `Config.AdminGroups`. Alternativ per ACE in der `server.cfg`:

   ```
   add_ace group.admin ms_blip.admin allow
   ```

Bei späteren Updates die Datei `blips.json` behalten. Darin liegt alles, was im Creator gespeichert wurde.

## Beschreibung zu einem Blip

Entweder im Spiel mit `/blipcreator` oder in der `config.lua`:

```lua
description = "Frische Burger und kalte Getränke.\nTäglich ab 18 Uhr geöffnet.",
```

Zeigt man auf der großen Karte auf den Blip, erscheint oben links die Infokarte mit Name und Beschreibung. Ohne Beschreibung und Bild erscheint keine Karte.

Wurde ein Config-Blip im Creator geändert, gilt die Version aus dem Creator. „Auf Config zurücksetzen“ macht das rückgängig. Wird ein Blip in der `config.lua` umbenannt, verfällt seine Änderung aus dem Creator.

## Befehle

| Befehl | Wirkung |
| --- | --- |
| `/blipcreator` | Creator öffnen (nur Admins) |
| `/blips` | Blips für sich selbst aus- und einblenden |

## Karten-Fix

Die Blips werden neu gezeichnet, sobald die geöffnete Karte bereit ist. Fehlen beim allerersten Öffnen trotzdem noch welche, in der `config.lua` `Config.MapFix.warmup = true` setzen.

## Exports (Server)

```lua
local id = exports.ms_blip:addBlip({
    label = 'Shop', description = 'Text', coords = vector3(0.0, 0.0, 70.0),
    sprite = 52, color = 2, scale = 0.7
})
exports.ms_blip:removeBlip(id)
exports.ms_blip:getBlips()
```

Per Export angelegte Blips werden nicht gespeichert und verschwinden, wenn die aufrufende Ressource stoppt.
