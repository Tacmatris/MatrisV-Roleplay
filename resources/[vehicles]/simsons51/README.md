# Simson S51 B für FiveM

Eigenständig modelliertes Addon-Motorrad mit Tuningteilen. Spawnname: **`simsons51`**

| Original | Retro-Streifen |
|---|---|
| ![](preview/original.jpg) | ![](preview/retro.jpg) |
| ![](preview/enduro_tuning.jpg) Enduro-Umbau | ![](preview/caferacer_tuning.jpg) Cafe-Racer-Umbau |

> **Stand der Prüfung:** Die Dateien wurden außerhalb des Spiels erzeugt, zurückgelesen und geprüft (Struktur, Maße, Verweise). Ein Test in GTA V/FiveM steht noch aus. Checkliste unten.

## Einbau

1. Den Ordner `simsons51` nach `resources/[vehicles]/` auf dem Server kopieren.
2. In der `server.cfg` eintragen: `ensure simsons51`
3. Server neu starten und mit dem eigenen Admin-Menü `simsons51` spawnen.

Für Fahrzeughändler oder Garagen-Skripte (ESX, QBCore usw.) den Modellnamen `simsons51` eintragen, Klasse Motorrad.

## Daten

| | Original | Modell |
|---|---|---|
| Länge | ca. 1890 mm | 1893 mm |
| Radstand | 1210 mm | 1210 mm |
| Breite | 710 bis 770 mm | 758 mm |
| Reifen | 2¾-16 | Radius 273 mm |

| Stufe | Dreiecke | sichtbar bis |
|---|---|---|
| `_hi` | rund 113.000 | ganz nah |
| High | rund 54.000 | 12 m |
| Medium | rund 12.100 | 28 m |
| Low | rund 4.800 | 60 m |
| VeryLow | rund 1.500 | 120 m |

Zwei Sitzplätze. Sitz, Lenkergriffe und Fußrasten liegen für `LAYOUT_BIKE_DIRT`. Haupt- und Zweitfarbe sind frei wählbar.

## Tuningteile

| Menüpunkt | Slot | Teile |
|---|---|---|
| Auspuff | 4 | Resonanzauspuff Chrom, Enduro-Auspuff hochgelegt, Sportauspuff Carbon |
| Sitzbank | 10 | Höckersitzbank Cafe Racer, Enduro-Sitzbank |
| Kotflügel vorne | 1 | Enduro-Kotflügel hoch, Kotflügel gekürzt |
| Heck | 2 | Heck ohne Gepäckträger, Gepäckträger mit Topcase |
| Lenker | 9 | Enduro-Lenker mit Handschutz |
| Scheinwerfer | 6 | Enduro-Lampenmaske, LED-Scheinwerfer |
| Spiegel | 8 | Ohne Spiegel, zwei Chromspiegel |
| Zylinder | 7 | 60-ccm-Zylinder schwarz, 70-ccm-Rennzylinder (nur Optik) |
| Luftfilter | 0 | Offener Sportluftfilter |
| Seitendeckel | 3 | Startnummern-Deckel, ohne Seitendeckel |
| Sturzbügel | 5 | Sturzbügel Chrom |

Dazu Motor (4 Stufen), Bremsen (3), Getriebe (3), Fahrwerk (3), Panzerung (5) und Turbo als Leistungsteile.

8 Lackierungen: S51 B Original, S51 Enduro, S51 Comfort, Rallye-Streifen, Startnummer 51, Retro-Streifen, Werkssport Suhl, ohne Dekor.

Tuning-Skripte müssen `SetVehicleModKit(fahrzeug, 0)` aufrufen und Lackierungen über `SetVehicleLivery` setzen. Manche Skripte zeigen eigene feste Slotnamen ("Dach" statt "Sitzbank"); das wird dort in der Konfiguration geändert.

## Anpassen

- **Geschwindigkeit:** `data/handling.meta`, `fInitialDriveMaxFlatVel` (Endgeschwindigkeit) und `fInitialDriveForce` (Beschleunigung). Ausgelegt auf Mopedniveau.
- **Sprache:** `client/names.lua`, `LANG = 'en'` für Englisch.
- **Kit-Nummer:** `5151`. Falls ein anderes Addon dieselbe nutzt, in `carcols.meta` (`kitName` und `id`) und `carvariations.meta` ändern.
- **Motorsound:** `audioNameHash` in `vehicles.meta` (aktuell `SANCHEZ`).

## Im Spiel prüfen

- [ ] Spawnen ohne Absturz, Räder stehen auf dem Boden
- [ ] Aufsteigen links und rechts, Hände am Griff, Füße an den Rasten, Sozius
- [ ] Licht, Bremslicht, Blinker, Kennzeichen
- [ ] Jedes Tuningteil ersetzt das Serienteil
- [ ] Endgeschwindigkeit und Kurvenverhalten

## Bekannte Grenzen

- Tacho und Drehzahlmesser sind feste Texturen, die Nadeln bewegen sich nicht.
- Die Dateien sind im Format von GTA V Legacy, das FiveM verwendet.

Quelltext und Bauanleitung: `tools/simsons51/`
