# StreetKing: Quelltext des Modells

Das Modell wird vollständig aus Python erzeugt. Fremde Geometrie oder Texturen sind nicht enthalten.

| Datei | Inhalt |
|---|---|
| `helmet.py` | Helm mit Brille und Schriftzug (`STRAP_TEXT`), hängt am Bone `extra_1` |
| `bike.py`, `mods.py`, `geom.py`, `letters.py` | Motorrad, Tuningteile, Geometriewerkzeuge, geprägte Schrift |
| `tex.py`, `mapping.py` | Texturen, Lackierungen, Shaderzuordnung |
| `export.py` | Skelett, Physik, Kollision, LODs als CodeWalker-XML |
| `metas.py` | Metadateien und Namen der Resource |
| `verify.py`, `mannequin.py`, `backfaces.py` | Prüfung der fertigen Dateien, der Sitzposition und auf Löcher |
| `fit.py`, `clip.py` | Passprüfung je Tuningteil: lose Bauteile, Anstoßen bei 30° Lenkeinschlag, Radfreigang; Durchdringungen, auch zwischen zwei Tuningteilen |
| `render.py`, `view_yft.py` | Vorschaubilder aus Quelle bzw. fertiger Datei |
| `cwcli/` | Konverter XML zu YFT/YTD auf Basis von CodeWalker.Core |

## Bauen

Benötigt Python mit `bpy`, `numpy`, `pillow`, die Schriften Inter und DejaVu Sans (`apt install fonts-inter fonts-dejavu`), das .NET 8 SDK und den Quelltext von [CodeWalker](https://github.com/dexyfex/CodeWalker).

```bash
dotnet build -c Release -p:CodeWalkerCore=/pfad/CodeWalker.Core/CodeWalker.Core.csproj tools/streetking/cwcli
```

```bash
CW="dotnet $PWD/tools/streetking/cwcli/bin/Release/net8.0/cwcli.dll" tools/streetking/build.sh /tmp/streetking "$PWD/resources/[vehicles]/streetking/stream"
```

```bash
cd tools/streetking && python3 metas.py "../../resources/[vehicles]/streetking"
```
