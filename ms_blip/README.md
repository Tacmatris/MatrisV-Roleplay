# ms_blip

Blips für ESX mit Ingame-Creator, Karten-Fix und Infokarte im Stil von GTA-Online-Missionen.

## Installation

1. Ordner `ms_blip` in `resources` ersetzen und den Server neu starten.
2. Wer den Creator nutzen darf, steht in `config.lua` unter `Config.AdminGroups`. Alternativ per ACE in der `server.cfg`:

   ```
   add_ace group.admin ms_blip.admin allow
   ```

Bei späteren Updates die Dateien `blips.json` und `icons.json` behalten. Darin liegt alles, was im Creator gespeichert wurde. Die eigene `config.lua` darf ebenfalls bleiben, für fehlende Einträge gelten Standardwerte. Nach dem Austauschen in der Server-Konsole erst `refresh`, dann `ensure ms_blip` eingeben, sonst kennt FiveM neue Dateien nicht.

### ElectronAC

Ganz oben in der `fxmanifest.lua` müssen dieselben ElectronAC-Zeilen stehen wie in den anderen Scripts auf dem Server. Seit Version 2.14.0 nutzt ElectronAC eine gemeinsame `shared_script`-Zeile statt getrennter Zeilen für Server und Client. Passen die Zeilen nicht, können Anfragen des Spiels verloren gehen und der Creator meldet „Der Server hat nicht geantwortet“. `/blipcheck` zeigt dann, welche Zeilen die anderen Scripts nutzen. Bei Updates von `ms_blip` die eigenen Zeilen behalten.

## Beschreibung zu einem Blip

Entweder im Spiel mit `/blipcreator` oder in der `config.lua`:

```lua
description = "Frische Burger und kalte Getränke.\nTäglich ab 18 Uhr geöffnet.",
```

Zeigt man auf der großen Karte auf den Blip, erscheint oben links die Infokarte mit Name und Beschreibung. Ohne Beschreibung und Bild erscheint keine Karte.

Wurde ein Config-Blip im Creator geändert, gilt die Version aus dem Creator. „Auf Config zurücksetzen“ macht das rückgängig. Wird ein Blip in der `config.lua` umbenannt, verfällt seine Änderung aus dem Creator.

## Blips löschen

Im Creator in der Liste auf den Papierkorb neben dem Blip klicken und mit einem zweiten Klick bestätigen.

- **Eigene Blips** sind sofort und endgültig weg.
- **Blips aus der `config.lua`** landen im Papierkorb und lassen sich dort zurückholen.
- **Blips anderer Scripts** stehen in der Liste unter „Andere Scripts“, benannt nach Symbol und Gegend, weil GTA den Namen nicht verrät. Sie werden für alle Spieler ausgeblendet, auch nach einem Neustart. Das andere Script bleibt unverändert.

Verschiebt das andere Script seinen Blip oder ändert dessen Symbol, taucht er wieder auf. Blips an Spielern und Fahrzeugen stehen nicht in der Liste.

## Eigene Bilder als Symbol

Im Creator bei „Symbol“ auf den Knopf klicken, dann „Eigene Bilder“:

1. Direkten Link zu einem Bild einfügen (PNG, JPG, WebP oder GIF, höchstens 8 MB) und „Laden“ klicken.
2. „Nur Bild“, „Kreis“ oder „Pin“ wählen, Größe und Farbe einstellen.
3. „Als Symbol verwenden“ und den Blip speichern.

Leere Ränder werden automatisch abgeschnitten, und jedes Bild wird auf die passende Auflösung gebracht. Fotos füllen den Rahmen, Logos mit durchsichtigem Hintergrund passen vollständig hinein.

Das fertige Symbol liegt danach auf dem Server in `icons.json`. Der Link wird nicht mehr gebraucht. Bilder, die kein Blip benutzt, werden beim nächsten Start entfernt.

In der `config.lua` geht es mit einer Datei aus `html/images`:

```lua
symbol = 'images/burger.png',
```

Größe und Verhalten stehen unter `Config.CustomIcons`. Das GTA-Symbol bleibt unter dem eigenen Bild sichtbar, bis du `hideSprite = true` setzt. Ausgeblendet wird es dann nur, wenn das Bild wirklich gezeichnet ist. In der Legende neben der Karte zeigt GTA immer das GTA-Symbol.

`overlay.gfx` zeichnet die Bilder auf Karte und Minimap. Der Quelltext dazu ist `tools/build_overlay.py`.

## Karte im Creator

Die Kartenbilder liegen in `html/map` (`original.webp`, `satellite.webp`). Wer eine eigene Karte streamt, kann sie dort ersetzen. Seitenverhältnis 2:3, gleicher Ausschnitt wie die sechs `minimap_sea`-Kacheln. Die Kartengrafik gehört Rockstar Games.

## Befehle

| Befehl | Wirkung |
| --- | --- |
| `/blipcreator` | Creator öffnen (nur Admins) |
| `/blips` | Blips für sich selbst aus- und einblenden |
| `/blipcheck` | Zeigt in der F8-Konsole, wie viele Blips angekommen und sichtbar sind und ob der Server antwortet |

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

Per Export angelegte Blips werden nicht gespeichert und verschwinden, wenn die aufrufende Ressource stoppt. Im Creator stehen sie mit Namen unter „Andere Scripts“ und lassen sich dort löschen und zurückholen.
