# doj_rechte

Item für ox_inventory. Beim Benutzen erscheint die Seite "Deine Rechte" groß auf dem Bildschirm. Das Item wird dabei nicht verbraucht.

## Einbau

1. Ordner `doj_rechte` in `resources` legen.
2. In die `server.cfg`:

   ```cfg
   ensure doj_rechte
   ```

3. In `ox_inventory/data/items.lua` vor der letzten `}` einfügen:

   ```lua
   ['deine_rechte'] = {
       label = 'Deine Rechte',
       description = 'Infoblatt des Department of Justice',
       weight = 10,
       stack = true,
       close = true,
       consume = 0,
       client = {
           image = 'nui://doj_rechte/html/item.png',
           export = 'doj_rechte.oeffnen',
       },
   },
   ```

4. Server neu starten und testen: `/giveitem [ID] deine_rechte 1`

Der Ordner muss `doj_rechte` heißen, sonst findet ox_inventory Bild und Funktion nicht.

## Bild tauschen

`html/rechte.webp` ersetzen. Das Bild füllt immer die Fensterbreite, längere Bilder werden gescrollt.
