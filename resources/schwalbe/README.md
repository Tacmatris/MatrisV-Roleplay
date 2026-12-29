# Simson Schwalbe KR51/1 für FiveM

Add-on-Fahrzeug, nach Fotos und Videos des Originals nachgebaut. Spawnname: `schwalbe`

## Einbau

1. Ordner `schwalbe` nach `resources/` auf den Server kopieren.
2. In die `server.cfg`: `ensure schwalbe`
3. Im Spiel über das eigene Fahrzeugmenü `schwalbe` spawnen. Zum Testen kann in `config.lua`
   `Config.TestCommand = true` gesetzt werden, dann spawnt `/schwalbe` das Fahrzeug.

## Lackierung

| Farbe | Teile |
|---|---|
| Primär | vorderer Kotflügel, Lampengehäuse, Lenkerverkleidung, Tunnel, Tank/Heck, Schwingen, Spiegelgehäuse, Topcase-Deckel |
| Sekundär | Seitenschutz (Beinschilde innen und außen) |

Ab Werk salbeigrün (RGB 163, 170, 140, einstellbar in `config.lua`). Der Werkston hängt an Farbindex 107.
Sobald eine andere Farbe gewählt wird, gilt diese.

## Tuningteile

| Menüpunkt | Teile | Sitzt an |
|---|---|---|
| Auspuff | schwarz, Reso-Sportauspuff, kurz verchromt | Krümmerende links |
| Motorhaube (Sitzbank) | Höckersitzbank, cremeweiß, braun | Sitzrahmen |
| Spoiler (Gepäckträger) | Chromträger, Sissybar, Topcase, ohne | Heck |
| Stoßstange vorn (Kotflügel) | kurz, mit Chromzier | Gabel, lenkt mit |
| Stoßstange hinten | Spritzlappen | unter dem Kennzeichen |
| Schweller | Sturzbügel Chrom, schwarz | vor den Beinschilden |
| Chassis | Leder-Packtaschen | Heck links und rechts |
| Kühlergrill (Lampenring) | Wagenfarbe, Chrom, Chrom mit Gitter | Scheinwerfer |
| Kotflügel links (Spiegel) | runde Chromspiegel, Originalpaar, ohne | Lenker, lenkt mit |
| Dach (Windschild) | Tourenscheibe, Sportscheibe getönt | Lenker, lenkt mit |

Dazu Motor, Bremsen, Getriebe, Federung, Panzerung, Hupe und Felgen. Werkstattfelgen ersetzen das komplette
Speichenrad durch die GTA-Felge.

## Feinabstimmung

- **Sitzposition:** `data/handling.meta`, `fSeatOffsetDistY` (vor/zurück) und `fSeatOffsetDistZ` (hoch/runter), in Metern.
- **Tempo:** `fInitialDriveMaxFlatVel` und `fInitialDriveForce` in derselben Datei.
- **Modkit-ID:** 5157. Falls ein anderes Fahrzeug dieselbe ID nutzt, in `carcols.meta` und `carvariations.meta` ändern.

## Neu erzeugen

Modell, Texturen und Teile entstehen aus `tools/schwalbe/` (Python mit numpy, scipy, Pillow, bpy):
`python export.py <ordner>` schreibt CodeWalker-XML, `cwx` (benötigt CodeWalker.Core) wandelt es in `.yft/.ytd/.ydr/.ytyp`,
`python meta.py <resource>` schreibt `carcols.meta` und die Teilenamen.
