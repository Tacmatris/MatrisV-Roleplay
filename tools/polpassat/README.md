# Passat-Streifenwagen neu bauen

Nur nötig, wenn sich Modell oder Texturen ändern sollen. Das Spiel braucht diesen Ordner nicht.

Voraussetzungen: Python 3.13 mit `bpy==5.2.6 numpy scipy pillow szio==1.4.0`, das Blender-Add-on
[Sollumz](https://github.com/Sollumz/Sollumz), .NET 8 und [CodeWalker](https://github.com/dexyfex/CodeWalker)
(Pfad in `yft_converter/conv.csproj` anpassen).

```bash
python make_textures.py build/tex build/ytd
python build_model.py passat.glb build/tex build/model
conv build/polpassat.ytd.xml build/ytd polpassat.ytd
conv build/model/polpassat.yft.xml build/ytd polpassat.yft
conv build/model/polpassat_hi.yft.xml build/ytd polpassat_hi.yft
```

`passat.glb` ist Objekt `f946c79a2e534137a5ffd30aa0173566` aus dem Datensatz `allenai/objaverse` (CC BY 4.0, ANDREO12).
