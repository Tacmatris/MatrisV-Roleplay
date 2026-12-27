# Liberty City als Add-on-Insel

`libertyv.zip` ersetzt im Original die komplette GTA-V-Karte (`replace_level_meta`).
`convert.py` baut daraus eine normale Map-Resource: Los Santos bleibt, Liberty City
liegt als Insel weit draussen im Osten.

Das Ergebnis ist rund 6 GB gross und gehoert deshalb nicht ins Git-Repository.

## Bauen

Voraussetzungen: Python 3.9+, `libertyv.zip`, etwa 7 GB freier Speicher.

```bash
python convert.py libertyv.zip out/liberty-island
```

```bash
python verify.py libertyv.zip out/liberty-island
```

`verify.py` vergleicht das Ergebnis mit der Quelle und muss `PROBLEME: 0` melden.

| Option | Standard | Bedeutung |
| --- | --- | --- |
| `--dx` | 12500 | Verschiebung nach Osten in Metern |
| `--dy` | 0 | Verschiebung nach Norden in Metern |
| `--sichtweite` | 5000 | groesste Sichtweite der Insel in Metern |

## Installieren

1. `out/liberty-island` in den `resources`-Ordner des Servers kopieren.
2. In die `server.cfg`:

   ```
   set onesync on
   sv_enforceGameBuild 2189
   ensure liberty-island
   add_ace group.admin command.liberty allow
   ```

   Ein hoeherer Game Build ist in Ordnung, 2189 ist das Minimum fuer das Insel-Wasser.
3. Die alte `libertyv`-Resource darf nicht gleichzeitig laufen.
4. `/liberty` teleportiert Admins zum Testen auf die Insel.

## Lage und Flugzeit

| Variante | Insel liegt bei | Strecke ab LSIA | Luxor (ca. 256 km/h) | 200 km/h |
| --- | --- | --- | --- | --- |
| Standard | X 10400..15800, Y -1200..2800 | ca. 17 km | ca. 4 min | ca. 5 min |
| `--dy 13000` | X 10400..15800, Y 11800..15800 | ca. 23,6 km | ca. 5,5 min | ca. 7 min |

Die Zeiten sind gerechnet (LSIA bis Flughafen der Insel), nicht im Spiel gestoppt.
Weiter draussen geht es nicht: Die Spielwelt endet praktisch bei +-16000, `convert.py`
lehnt Positionen dahinter ab. 10 Minuten im Luxor waeren rund 43 km.

## Was fehlt

- NPC-Verkehr und herumlaufende Passanten: Wegenetze funktionieren so weit draussen nicht.
- Zuege und U-Bahn, Liberty-Fahrzeuge und -Peds.
- Eigene Strassen- und Zonennamen sowie die Insel auf Minimap und Pausenkarte.
- Rund 100 Modelle (vor allem Lampen) fehlen schon in der Quelle und bleiben unsichtbar.

## Was der Konverter aendert

- Verschiebt Ymaps, statische Kollisionen und Wasser.
- Begrenzt Sichtweiten, damit in Los Santos nichts von der Insel geladen wird.
- Benennt Dateien um, die sonst Teile von Los Santos ersetzen wuerden.
- Loest doppelte Dateien auf, ergaenzt fehlende Ymap-Abhaengigkeiten und repariert
  kaputte Mittelpunkte in den Kollisionen.

## Rechtliches

Die Karte stammt aus GTA IV. Vor dem Einsatz auf einem oeffentlichen Server die Regeln von
Rockstar/Cfx.re zu fremden Rockstar-Inhalten und die Lizenz der LibertyV-Autoren pruefen.
