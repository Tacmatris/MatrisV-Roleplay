# Werkzeuge zum Bau von `dinkasre`

Erzeugen Modell, Tuningteile, Folierungen, Texturen und Metas aus dem Original-Mod (nicht enthalten).

Der Arbeitsordner liegt neben `scripts/` (Inhalt von `tools/dkitsune`) und `cwcli/` (siehe `tools/dkitsune/README.md`) und braucht:

- den Inhalt dieses Ordners
- `src/car.yft.xml`, `src/car.ytd.xml` und Texturen: Original, mit `cwcli` entpackt

Ablauf:

1. `textures2.py`, `liveries.py`, `kit/ptex.py`: Texturen und Folierungen zeichnen
2. `base2.py`: Grundfahrzeug mit vier Fernstufen, Dinka-Emblemen und abgetrennten Rückleuchten
3. `mods2.py k n`: Tuningteile bauen, Paket k von n (parallel startbar)
4. `pack2.py`, `conv.sh`, `cwcli xml2ytd`: YFT/YTD schreiben und zur Kontrolle zurücklesen
5. `metas2.py ORIG_DATA CARCOLS_VORLAGE CARVARIATIONS_VORLAGE out ZIEL`: Metas, Anzeigenamen, Rad-Skript
6. `verify2.py RESOURCE out/rt src/car.yft.xml k n`: Prüfung, Paket k von n
7. `final.py bild.png ansicht teil,teil liv=name`: Vorschau aus den fertigen Spieldateien

Neue Teile stehen als Funktion in `kit/p_*.py` und werden über `kit/parts.py` registriert.

Python-Pakete: numpy, scipy, pillow, bpy, meshoptimizer
