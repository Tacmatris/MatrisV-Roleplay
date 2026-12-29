# StreetKing für FiveM

Umgebaute rote Simson S51 nach Fotovorlage, mit Tuningteilen und dem schwarzen Helm als schaltbarem Extra. Spawnname: **`StreetKing`** (Groß- und Kleinschreibung ist egal)

| | |
|---|---|
| ![](preview/vorne_links.jpg) | ![](preview/vorne_rechts.jpg) |
| ![](preview/helm.jpg) Helm, Band mit „Matris“ | ![](preview/hinten.jpg) |
| ![](preview/deckel_rechts.jpg) Aufkleber rechts | ![](preview/deckel_links.jpg) Aufkleber links |
| ![](preview/cockpit.jpg) Tacho | ![](preview/sitzbank.jpg) Gesteppte Bank, rote Naht |
| ![](preview/enduro_tuning.jpg) Enduro-Umbau | ![](preview/caferacer_tuning.jpg) Cafe-Racer-Umbau |

> **Stand der Prüfung:** Die Dateien wurden außerhalb des Spiels erzeugt, zurückgelesen und geprüft (Struktur, Maße, Verweise, Passform aller Tuningteile). Ein Test in GTA V/FiveM steht noch aus. Checkliste unten.

## Einbau

1. Den Ordner `streetking` nach `resources/[vehicles]/` auf dem Server kopieren. Den Ordnernamen nicht ändern.
2. In der `server.cfg` eintragen: `ensure streetking`
3. Server neu starten und mit dem Admin-Menü `StreetKing` spawnen.

Für Fahrzeughändler oder Garagen-Skripte (ESX, QBCore usw.) den Modellnamen `streetking` eintragen, Klasse Motorrad. Kann neben `simsons51` laufen, beide teilen sich keine Namen.

## Helm

Der Helm ist **Extra 1** und liegt nach dem Spawnen auf der Bank.

| Weg | So geht es |
|---|---|
| Befehl | `/helm` schaltet um, `/helm an` und `/helm aus` setzen fest. Auf der Maschine oder bis 4 m daneben |
| Taste | Einstellungen > Tastenbelegung > FiveM: „Helm auf der Sitzbank an/aus“ (ab Werk unbelegt) |
| Trainer oder Tuning-Menü | Extra 1 an/aus |
| Andere Client-Skripte | `exports.streetking:SetHelm(fahrzeug, true)` und `exports.streetking:HasHelm(fahrzeug)` |

Wer sich auf den Fahrersitz setzt, säße sonst im Helm. Deshalb verschwindet er beim Aufsteigen und liegt nach dem Absteigen wieder da. War er vorher ausgeschaltet, bleibt er aus. Abschalten lässt sich das in `client/helm.lua` mit `AUTO = false`.

Garagen-Skripte, die Extras speichern, merken sich beim Einparken im Sitzen „ohne Helm“. Dann hilft `/helm an`.

## Daten

| | |
|---|---|
| Länge, Breite, Höhe mit Spiegel | 1,80 m, 0,77 m, 1,28 m |
| Radstand | 1,21 m |
| Reifen | 2¾-16, Radius 273 mm |

| Stufe | Dreiecke | sichtbar bis |
|---|---|---|
| `_hi` | rund 233.000 | ganz nah |
| High | rund 84.500 | 12 m |
| Medium | rund 19.000 | 28 m |
| Low | rund 8.000 | 60 m |
| VeryLow | rund 2.200 | 120 m |

Zwei Sitzplätze. Sitz, Lenkergriffe und Fußrasten liegen für `LAYOUT_BIKE_DIRT`.

## Lackierung

| Zone | GTA-Farbe | Farbwahl |
|---|---|---|
| `tank` | Primärfarbe | frei (RGB) |
| `blech`: Schutzbleche und Seitendeckel | Sekundärfarbe | frei (RGB) |
| `felgen` | Felgenfarbe | GTA-Palette |
| `rahmen`: Rahmen und Schwinge | Armaturenbrettfarbe | GTA-Palette |
| `sitz`: Sitzbank | Innenraumfarbe | GTA-Palette |
| `perl`: Perlglanz | Perlglanzfarbe | GTA-Palette |

Jedes Tuning-Skript, das diese Farben setzt, funktioniert. Zusätzlich gibt es einen Befehl für Berechtigte:

```
/sklack tank #1C4C8C metallic
/sklack blech weiss
/sklack rahmen rot
```

Lackarten: `normal`, `metallic`, `perl`, `matt`, `metall`, `chrom` (nur für `tank` und `blech`). `/sklack` ohne Angaben zeigt alle Farbnamen. Freigabe in der `server.cfg`:

```
add_ace group.admin command.sklack allow
```

Aus anderen Client-Skripten: `exports.streetking:SetPaint(fahrzeug, 'tank', '#1C4C8C', 'metallic')`

## Tuningteile

| Menüpunkt | Slot | Teile |
|---|---|---|
| Auspuff | 4 | Resonanzauspuff Chrom, Enduro-Auspuff hochgelegt, Sportauspuff Carbon |
| Sitzbank | 10 | Höckersitzbank Cafe Racer, Enduro-Sitzbank, Originalsitzbank S51 mit Halteriemen |
| Schutzbleche | 1 | Enduro-Kotflügel hoch, gekürzt, ohne (vorne und hinten), ohne vorne, Aufkleber grüne Kralle, ohne Aufkleber |
| Heck | 2 | Gepäckträger mit Haltebügel, Gepäckträger mit Topcase, ohne Schutzblech hinten |
| Lenker | 9 | Enduro-Lenker mit Handschutz |
| Scheinwerfer | 6 | Enduro-Lampenmaske, LED-Scheinwerfer |
| Spiegel | 8 | Ohne Spiegel, zwei Chromspiegel |
| Zylinder | 7 | 60-ccm-Zylinder schwarz, 70-ccm-Rennzylinder (nur Optik) |
| Luftfilter | 0 | Offener Sportluftfilter |
| Seitendeckel | 3 | Startnummern-Deckel, ohne Aufkleber, ohne Seitendeckel |
| Sturzbügel | 5 | Sturzbügel Chrom |

Dazu Motor (4 Stufen), Bremsen (3), Getriebe (3), Fahrwerk (3), Panzerung (5) und Turbo als Leistungsteile.

8 Lackierungen: Simson Türkis (Original), Rallye-Streifen, Startnummer 51, Retro-Streifen, Werkssport, StreetKing, Simson Schwarz, ohne Dekor.

Tuning-Skripte müssen `SetVehicleModKit(fahrzeug, 0)` aufrufen und Lackierungen über `SetVehicleLivery` setzen. Manche Skripte zeigen eigene feste Slotnamen ("Dach" statt "Sitzbank"); das wird dort in der Konfiguration geändert.

Die Enduro-Sitzbank steigt vorn an, der Helm sinkt dort am Rand etwa 2 cm ein. Mit ihr besser ausschalten.

## Tacho

Zeiger und fünfstelliger Kilometerzähler laufen mit, bei Licht ist der Tacho beleuchtet. Der Kilometerstand wird je Kennzeichen auf dem PC der Spieler gespeichert. Stehen mehrere StreetKing nebeneinander, zeigen alle denselben Wert.

## Anpassen

- **Geschwindigkeit:** `data/handling.meta`, `fInitialDriveMaxFlatVel` (Endgeschwindigkeit) und `fInitialDriveForce` (Beschleunigung). Ausgelegt auf Mopedniveau.
- **Sprache:** `client/names.lua`, `LANG = 'en'` für Englisch.
- **Kit-Nummer:** `5152`. Falls ein anderes Addon dieselbe nutzt, in `carcols.meta` (`kitName` und `id`) und `carvariations.meta` ändern.
- **Motorsound:** `audioNameHash` in `vehicles.meta` (aktuell `SANCHEZ`).

## Im Spiel prüfen

- [ ] Spawnen ohne Absturz, Räder stehen auf dem Boden, Speichen drehen sich mit
- [ ] Helm liegt nach dem Spawnen auf der Bank, `/helm` schaltet ihn auch für andere Spieler sichtbar
- [ ] Aufsteigen links und rechts, Hände am Griff, Füße an den Rasten, Sozius
- [ ] Licht, Bremslicht, Blinker, Kennzeichen, Tacho
- [ ] Jedes Tuningteil ersetzt das Serienteil, auch bei Lenkeinschlag
- [ ] Alle Lackzonen ändern sich, Aufkleber und rote Naht behalten ihre Farbe
- [ ] Endgeschwindigkeit und Kurvenverhalten

## Bekannte Grenzen

- Auf den Fotos nicht lesbar und deshalb frei ergänzt: die Kleinschrift auf der HOME-Karte (nur angedeutet), der helle Längsaufkleber rechts („Vogelserie“), das Banner unter dem Bären („STREETKING“), der orange Streifen links („SIMSON“), die Leiste an der Rahmenstrebe und die Zeile unter „k custom“. Bär und Figur sind neu gezeichnet, keine Kopien.
- Das Muster an der Rückseite des Helms ist auf keinem Foto zu sehen und ist schlicht gehalten.
- Die Dateien sind im Format von GTA V Legacy, das FiveM verwendet.

Quelltext und Bauanleitung: `tools/streetking/`
