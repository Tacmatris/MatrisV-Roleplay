# ms_itemprops

1308 eigene Props (`ms_prop_<itemname>`), aus den Item-Bildern von ox_inventory gebaut.
Davon gehören 151 zum Drogenpaket (`ms_prop_dr_*`, Ordner `stream/drogen`, Datei `ms_drogen.ytyp`).

## Einbau

1. Ordner `ms_itemprops` nach `resources` kopieren.
2. In der `server.cfg` vor ox_inventory starten:

   ```
   ensure ms_itemprops
   ensure ox_inventory
   ```
3. In ox_inventory diese Dateien aus diesem Branch ersetzen bzw. neu dazulegen:
   - `data/itemprops.lua`, `data/drops.lua`, `data/itemphysics.lua` (neu)
   - `modules/drops/client.lua`, `server.lua`, `shared.lua`
   - `modules/dropphysics/shared.lua` (neu)
4. Server neu starten (nicht nur die Resource, damit alle Clients die Modelle laden).

## Gut zu wissen

- Gibt es den Gegenstand in GTA, steht in der `itemprops.lua` das GTA-Prop vorn und das eigene Modell dahinter.
  Gefällt dir bei einem Item das eigene besser, stell es dort an die erste Stelle.
- Beim Drogenpaket steht immer das eigene Modell vorn.
- Hinter jedem eigenen Modell steht ein GTA-Prop als Ersatz.
  Startet die Resource nicht, liegt eben der Ersatz auf dem Boden.
- Alle 1308 Modelle sind realistisch neu gebaut, auch die Ersatzmodelle, die erst hinter einem GTA- oder BzZz-Prop stehen.
- Die Modelle haben keine Kollision. Fallen, Abprallen, Rollen und Rutschen rechnet `modules/dropphysics` selbst.
- Wie sich ein Item verhaelt: Klasse in `data/itemphysics.lua`, Werte der Klassen in `data/drops.lua` unter `physics`.
- Im Fahrzeug fliegt das Item aus der Hand, die am eigenen Fenster draussen ist (links sitzen = links, rechts sitzen = rechts).
- Probleme beim Werfen: `/dropdebug` (Admin) eingeben, werfen, dann F8 oeffnen.
- Gefaellt ein Modell nicht: `ms_prop_...` im Eintrag loeschen, dann gilt das naechste Prop.
- Rueckseiten sind geschaetzt, denn auf dem Bild sieht man nur die Vorderseite.
- `bzzz_*` in der `itemprops.lua` sind kostenlose Props von BzZz (https://bzzz.tebex.io). Sie gehören BzZz und liegen
  deshalb nicht in diesem Repo. Auf dem Server gehören sie nach `ms_itemprops/stream/bzzz_free`, die `fxmanifest.lua`
  lädt sie dort von selbst. Fehlt der Ordner, nimmt das Skript das nächste Prop.
