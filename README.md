# MatrisV-Roleplay

## Easthaven – Insel weit im Osten

![Easthaven](docs/insel.jpg)

Eigenständige Ostküsten-Metropole für FiveM. Der Stil ist an eine Großstadt wie Liberty City angelehnt (Straßenraster, Brownstones, Feuertreppen, Wassertürme, Metro), aber Name, Stadtplan, Gebäude, Texturen und Schilder sind komplett selbst erstellt. Straßenmöbel, Bäume, Stühle und viele weitere Props sind Originale aus GTA V. Sie werden nur über ihren Namen eingebunden und aus dem Spiel des Spielers geladen, die Ressource enthält keine Rockstar-Dateien.

> **Stand:** Alle Dateien wurden mit CodeWalker.Core gebaut, wieder eingelesen und geprüft. **Im laufenden Spiel wurde die Karte noch nicht getestet**, weil hier kein GTA V / FiveM zur Verfügung stand. Bitte zuerst auf einem Testserver laden (Prüfliste unten).

### Installation

1. Ordner `resources/[maps]/easthaven` in den `resources`-Ordner des Servers kopieren.
2. In die `server.cfg`:

```cfg
ensure easthaven
add_ace group.admin command.easthaven allow
add_ace group.admin easthaven.doors allow
```

3. Server neu starten und im Spiel `/easthaven` eingeben (Admin). Alle anderen reisen über den Marker am LSIA (`config.lua`, abschaltbar).

OneSync (Infinity) wird dringend empfohlen, weil die Insel sehr weit außerhalb der Standardkarte liegt. ESX, QBCore und Qbox werden automatisch erkannt. Sonst gibt es keine Abhängigkeiten.

### Orte

| `/easthaven …` | Ort | Koordinaten |
|---|---|---|
| `airport` | Easthaven International Airport (MLO: Check-in, Security, Gates, Gepäck, Café) | 15162, -800, 14 |
| `hq` | Police Headquarters (MLO, 2 Etagen, 23 Räume, 4 Zellen) | 14780, -1127, 14 |
| `precinct` | 12th Precinct (MLO, 12 Räume, 3 Zellen) | 14300, -427, 14 |
| `hospital` | Easthaven General Hospital (MLO, 2 Etagen, 20 Räume) | 14780, -1030, 14 |
| `brigid` | St. Brigid Medical Center (MLO, 8 Räume) | 14780, -328, 14 |
| `court` | Supreme Court + Department of Justice (MLO, 15 Räume) | 14660, -1126, 14 |
| `metro_jsq`, `metro_park`, `metro_brg`, `metro_air` | Metro-Stationen | – |
| `docks`, `runway`, `park` | Containerhafen, Landebahn 18/36 (1,5 km), Linden Park | – |

![Gericht](docs/gericht.jpg)
![Gerichtssaal](docs/saal.jpg)
![Metro](docs/metro.jpg)
![Flughafen](docs/flughafen.jpg)
![Straße](docs/strasse.jpg)
![Nacht](docs/nacht.jpg)

### Lage und Anflug

Easthaven liegt frei im Meer bei x = 14.800, y = −800, ohne Brücke oder andere Landverbindung nach Los Santos. Vom LSIA bis zur Landebahn sind es rund 17 km. Das ergibt etwa 4 Minuten reinen Reiseflug mit Luxor oder Shamal (~255 km/h) und 4,5 Minuten mit der Velum (~225 km/h), mit Start und Landung also ungefähr 5 Minuten. Kurs vom LSIA: fast genau Osten, leicht nördlich. Der Flughafen-Blip bleibt immer am Rand der Minimap sichtbar.

Weiter östlich geht es kaum: FiveM überträgt mehrere Positionswerte nur bis ±16.000 m, und auch das Wasser des Spiels endet dort. Verschieben lässt sich die Insel über `ORIGIN` in `tools/easthaven/gen/world.py`, danach muss die Karte neu gebaut werden.

### Metro

Unterirdischer zweigleisiger Ring (rund 3 km) mit vier Stationen und vier Zügen zu je vier begehbaren Wagen. Einsteigen: einfach durch die offene Tür gehen. Während der Fahrt kann man sich im Wagen bewegen, an der nächsten Station läuft man wieder hinaus. Auf dem Bahnsteig werden die nächsten Abfahrten angezeigt.

GTA V kann über FiveM keine zusätzlichen Gleise für die eingebauten Züge laden. Deshalb berechnet ein Skript die Züge auf jedem Client aus der gemeinsamen Netzwerkzeit. Das kostet keinen Netzwerkverkehr. Tempo, Haltezeit, Wagen- und Zugzahl stehen in `config.lua`.

### Türen

Glastüren öffnen automatisch, Büro-, Stahl- und Zellentüren mit **E**. Mit ESX/QBCore/Qbox dürfen nur die Jobs aus `Config.DoorJobs` gesicherte Türen öffnen. Ohne Framework darf es jeder.

### Props, LODs und Farben aus GTA V

- **Props:** 64 Originalmodelle, u. a. Straßenlaternen, Ampeln, Bänke, Haltestellen, Briefkästen, Telefonzellen, Parkuhren, Müllcontainer, Automaten, Bürostühle, Wartesitze, Sofas, Pflanzen sowie Vorfeld-, Hangar- und Hafenausstattung. Ausrichtung und Höhe sind aus den Originalplatzierungen in Los Santos abgeleitet.
- **LODs:** Alle Original-Props in den Kartendateien nutzen die LOD-Stufen und Sichtweiten des Spiels (`lodDist -1`). Die Gebäude gibt es in GTA nicht, sie behalten ihre eigenen LOD-Modelle.
- **Farben:** Innenräume, Metro und nächtliche Straßen verwenden Timecycle-Modifier aus dem Spiel (`PoliceStation`, `int_Hospital_Blue`, `METRO_platform`, `METRO_Tunnels`, `StreetLighting` usw.). Wetter, Himmel und Tageslicht kommen ohnehin vom Spiel. Die Glasfassaden sind entsprechend gedämpfter.
- **Ampeln** schalten per Skript, bei allen Spielern gleich. Falls Rot und Grün vertauscht sind: `Config.TrafficLights.states` in `config.lua`.
- **Prüfen:** `/easthaven_check` listet in der F8-Konsole, ob alle Originalmodelle in der Spielversion vorhanden sind.
- Die Zuordnung steht in `tools/easthaven/gen/vanilla.py`.

### Bekannte Grenzen

- Keine Pfadknoten: Es fährt kein KI-Verkehr, und das GPS zeigt auf der Insel keine Route.
- Kein Kartenbild auf Minimap und Pausenkarte, nur Blips.
- KI-Fahrzeuge gibt es nicht, die Ampeln regeln also nur Spielerverkehr.
- Hochhäuser, Wohn- und Geschäftshäuser sind nicht begehbar, nur die sechs MLOs, die Metro und die Hangars.
- Die Vorschaubilder zeigen die GTA-Props nicht: Dort stehen Platzhalter-Bäume und die eigenen Modelle der ersten Version.
- Container, Zäune, Hafenkräne, Krankenbetten, Schreibtische und die Gerichtsmöbel sind weiterhin eigene Modelle.

### Prüfliste für den ersten Test

1. `/easthaven airport`: Boden vorhanden, Terminal betretbar, Räume sichtbar (Portale)?
2. `/easthaven hq`: Türen mit E, Treppe ins Obergeschoss, Zellen.
3. `/easthaven metro_jsq`: Treppe hinunter, einsteigen, eine Station fahren.
4. Mit zwei Spielern: Mitfahrende im selben Wagen sichtbar?
5. `/easthaven_check` ausführen, dann `/easthaven metro_jsq`: Stehen Laternen, Bänke und Ampeln richtig herum und auf dem Boden? Schalten die Ampeln?
6. Vom LSIA nach Easthaven fliegen: Flugzeit stoppen, keine Weltgrenze, kein Einfrieren, Wasser durchgehend vorhanden?
7. Mit Boot und Flugzeug um die Insel, auch kurz östlich der Landebahn (jenseits von x = 16.000).

### Neu bauen

Die Karte wird vollständig aus Skripten erzeugt (`tools/easthaven`). Größere Änderungen gehören dorthin, z. B. `gen/city.py` (`MAP` = Stadtplan), `gen/plans.py` (Grundrisse), `gen/world.py` (`ORIGIN` = Lage der Insel). Einzelne `.ymap`-Dateien lassen sich auch in CodeWalker bearbeiten.

Nötig sind Python 3 mit `numpy pillow etcpak shapely`, das .NET-8-SDK, der Quellcode von CodeWalker und die `Shaders.xml` aus `szio`.

```bash
cd tools/easthaven/conv && dotnet build -c Release -p:CodeWalkerDir=/pfad/zu/CodeWalker -o /tmp/conv
```

```bash
cd tools/easthaven/gen && python3 textures.py /tmp/tex && python3 build.py /tmp/tex /tmp/b/xml /pfad/zu/Shaders.xml
```

```bash
dotnet /tmp/conv/conv.dll build /tmp/b/xml /tmp/tex /tmp/b/stream && python3 tools/easthaven/gen/lua_data.py /tmp/b/data.json "resources/[maps]/easthaven/shared/data.lua"
```

Danach den Inhalt von `/tmp/b/stream` nach `resources/[maps]/easthaven/stream` kopieren.
