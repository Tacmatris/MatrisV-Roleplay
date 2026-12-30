# Werkzeuge zum Bau von `dkitsune`

Erzeugen Modell, Texturen und Metas aus dem Original-Mod (nicht enthalten).

Der Arbeitsordner (`$ARBEIT`) braucht:

- `scripts/`: diese Skripte
- `cwcli/`: gebaut mit `dotnet build -c Release -p:CodeWalkerPfad=<CodeWalker-Klon>`
- `src/car.yft.xml`, `src/car.ytd.xml`, `src/tex/*.dds`: Original, mit `cwcli yft2xml` / `ytd2xml` entpackt
- `src/used.txt`: Namen der benutzten Texturen
- `fonts/`: Krona One und Michroma (OFL)

Ablauf im Arbeitsordner:

1. `textures.py src/tex out/tex fonts dkitsune src/used.txt`: Marken in den Texturen ersetzen, Leuchtenfarben erzeugen
2. `build_model.py src/car.yft.xml out/xml fonts dkitsune`: Marken im Modell ersetzen, Rückleuchten abtrennen, Fernstufen bauen
3. `pack.sh`: YFT/YTD schreiben und zur Kontrolle zurücklesen
4. `verify.py out/rt src/car.yft.xml`: Prüfung
5. `metas.py ORIG_DATA CARCOLS_MIT_LIGHTS ZIEL`: Metadateien

Python-Pakete: numpy, pillow, opencv-python, bpy, scipy, meshoptimizer
