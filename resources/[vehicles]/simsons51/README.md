# Simson S51 B für FiveM

Eigenständig modelliertes Addon-Motorrad mit Tuningteilen. Spawnname: **`simsons51`**

| Original | Retro-Streifen |
|---|---|
| ![](preview/original.jpg) | ![](preview/retro.jpg) |
| ![](preview/enduro_tuning.jpg) Enduro-Umbau | ![](preview/caferacer_tuning.jpg) Cafe-Racer-Umbau |
| ![](preview/motor.jpg) Motor | ![](preview/cockpit.jpg) Instrumente |
| ![](preview/zweifarbig.jpg) Primärfarbe Rot, Sekundärfarbe Weiß | ![](preview/ohne_schutzbleche.jpg) Ohne Schutzbleche |

![](preview/tacho.gif)

> **Stand der Prüfung:** In FiveM bestätigt sind Hinterrad, Serienlenker, Speichen, Lack und Licht (v1.3.1). Dabei schwebten Schutzbleche, Scheinwerfer und Spiegel aus dem Tuningmenü noch vor dem Motorrad. v1.3.2 behebt das für alle Teile an Gabel und Lenker; die Bestätigung in FiveM steht dafür noch aus. Checkliste unten.

## Einbau

1. Den Ordner `simsons51` nach `resources/[vehicles]/` auf dem Server kopieren.
2. In der `server.cfg` eintragen: `ensure simsons51`
3. Server neu starten (nach einem Update auch FiveM selbst) und mit dem eigenen Admin-Menü `simsons51` spawnen.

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
| `_hi` | rund 169.000 | ganz nah |
| High | rund 63.500 | 12 m |
| Medium | rund 13.500 | 28 m |
| Low | rund 5.300 | 60 m |
| VeryLow | rund 1.500 | 120 m |

Zwei Sitzplätze. Sitz, Lenkergriffe und Fußrasten liegen für `LAYOUT_BIKE_DIRT`.

## Bewegte Instrumente

Tacho, Drehzahlmesser und fünfstelliger Kilometerzähler laufen mit. Eine kleine Seite (`html/dials.html`) zeichnet die Zeiger, `client/dials.lua` legt sie auf das Zifferblatt. Bei eingeschaltetem Licht sind die Instrumente beleuchtet.

- Der Kilometerstand wird je Kennzeichen auf dem PC der Spieler gespeichert, nicht auf dem Server.
- Die Zeiger zeigen die eigene S51, sonst die nächste im Umkreis von 5 m. Stehen mehrere S51 nebeneinander, zeigen alle denselben Wert.
- Ohne laufendes Skript bleibt das normale Zifferblatt mit Zeigern in Ruhelage sichtbar.

## Lackierung

| Zone | GTA-Farbe | Farbwahl |
|---|---|---|
| `tank`: Tank und Schutzbleche | Primärfarbe | frei (RGB) |
| `deckel`: Seitendeckel | Sekundärfarbe | frei (RGB) |
| `felgen` | Felgenfarbe | GTA-Palette |
| `rahmen`: Rahmen und Schwinge | Armaturenbrettfarbe | GTA-Palette |
| `sitz`: Sitzbank | Innenraumfarbe | GTA-Palette |
| `perl`: Perlglanz | Perlglanzfarbe | GTA-Palette |

Jedes Tuning-Skript, das diese Farben setzt, funktioniert. Zusätzlich gibt es einen Befehl für Berechtigte, auf der S51 oder direkt daneben:

```
/s51lack tank #1C4C8C metallic
/s51lack deckel silber chrom
/s51lack rahmen rot
```

Lackarten: `normal`, `metallic`, `perl`, `matt`, `metall`, `chrom` (nur für `tank` und `deckel`). `/s51lack` ohne Angaben zeigt alle Farbnamen. Freigabe in der `server.cfg`:

```
add_ace group.admin command.s51lack allow
```

Aus anderen Client-Skripten: `exports.simsons51:SetPaint(fahrzeug, 'tank', '#1C4C8C', 'metallic')`

**Spiegelung:** Lack (`reflectivePower` 0.8), Chrom, Spiegel (1.0) und Instrumentengläser (0.8) spiegeln die Umgebung über die Umgebungsspiegelung von GTA. Wie stark, hängt von der Grafikeinstellung „Reflexionsqualität“ ab. Matter Lack spiegelt kaum.

## Tuningteile

| Menüpunkt | Slot | Teile |
|---|---|---|
| Auspuff | 4 | Resonanzauspuff Chrom, Enduro-Auspuff hochgelegt, Sportauspuff Carbon |
| Sitzbank | 10 | Höckersitzbank Cafe Racer, Enduro-Sitzbank |
| Schutzbleche | 1 | Enduro-Kotflügel hoch, Kotflügel gekürzt, **ohne Schutzbleche (vorne und hinten)**, ohne Schutzblech vorne |
| Heck | 2 | Heck ohne Gepäckträger, Gepäckträger mit Topcase, ohne Schutzblech hinten, ohne Gepäckträger und Schutzblech |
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
- [x] Hinterrad bleibt beim Lenken im Rahmen, Lenkerrohr und Spiegel sind sichtbar
- [ ] Schutzbleche, Scheinwerfer, Spiegel und Enduro-Lenker sitzen am Motorrad und lenken mit (neu in v1.3.2)
- [ ] Speichen und Naben sind sichtbar und drehen sich mit
- [ ] Aufsteigen links und rechts, Hände am Griff, Füße an den Rasten, Sozius
- [ ] Licht, Bremslicht, Blinker, Kennzeichen
- [ ] Jedes Tuningteil ersetzt das Serienteil, auch bei Lenkeinschlag; „Ohne Schutzbleche“ blendet vorne und hinten aus
- [ ] Zeiger und Kilometerzähler laufen beim Fahren, Beleuchtung bei Licht
- [ ] Alle sechs Lackzonen ändern sich, auch für andere Spieler
- [ ] Himmel und Umgebung spiegeln sich in Tank und Chrom
- [ ] Endgeschwindigkeit und Kurvenverhalten

## Bekannte Grenzen

- GTA berechnet Spiegelungen grob und zeigt keine exakten Spiegelbilder, auch nicht im Rückspiegel.
- Die Skala des Drehzahlmessers unter 3000 U/min ist geschätzt, weil sie auf den Vorlagen nicht zu erkennen war.
- Die Dateien sind im Format von GTA V Legacy, das FiveM verwendet.

Quelltext und Bauanleitung: `tools/simsons51/`
