# ms_itemprops

1158 eigene Props (`ms_prop_<itemname>`), aus den Item-Bildern von ox_inventory gebaut.

## Einbau

1. Ordner `ms_itemprops` nach `resources` kopieren.
2. In der `server.cfg` vor ox_inventory starten:

   ```
   ensure ms_itemprops
   ensure ox_inventory
   ```
3. `ox_inventory/data/itemprops.lua` durch die Datei aus diesem Branch ersetzen.
4. Server neu starten (nicht nur die Resource, damit alle Clients die Modelle laden).

## Gut zu wissen

- Hinter jedem eigenen Modell steht in der `itemprops.lua` ein GTA-Prop als Ersatz.
  Startet die Resource nicht, liegt eben der Ersatz auf dem Boden.
- Die Modelle haben keine Kollision. Das Wurf-Skript in ox_inventory rechnet die Flugbahn dann selbst.
- Gefaellt ein Modell nicht: `ms_prop_...` im Eintrag loeschen, dann gilt das naechste Prop.
- Rueckseiten sind geschaetzt, denn auf dem Bild sieht man nur die Vorderseite.
