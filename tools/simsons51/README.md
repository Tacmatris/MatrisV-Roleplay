# Simson S51: Quelltext des Modells

Das Modell wird vollständig aus Python erzeugt. Fremde Geometrie oder Texturen sind nicht enthalten.

| Datei | Inhalt |
|---|---|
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
dotnet build -c Release -p:CodeWalkerCore=/pfad/CodeWalker.Core/CodeWalker.Core.csproj tools/simsons51/cwcli
```

```bash
CW="dotnet $PWD/tools/simsons51/cwcli/bin/Release/net8.0/cwcli.dll" tools/simsons51/build.sh /tmp/s51 "$PWD/resources/[vehicles]/simsons51/stream"
```

```bash
cd tools/simsons51 && python3 metas.py "../../resources/[vehicles]/simsons51"
```
