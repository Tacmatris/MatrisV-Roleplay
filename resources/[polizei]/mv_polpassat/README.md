# VW Passat Variant – Streifenwagen (Add-on)

Spawnname: `polpassat` · eigenständig, ersetzt kein GTA-Fahrzeug · kein ESX/QBCore nötig

## Installation

1. Ordner `[polizei]` nach `resources/` kopieren.
2. In die `server.cfg`:

```cfg
set onesync on
ensure mv_polpassat
add_ace group.admin mv.polpassat allow
```

3. Server neu starten, im Spiel `/polpassat` eingeben (nur mit dem ACE-Recht oben).

Für den Dienstbetrieb `polpassat` in die Fahrzeugliste der Polizeigarage eintragen und
`Config.SpawnCommand = false` setzen.

## Bedienung (nur Fahrer)

| Taste | Funktion |
|---|---|
| Q | Blaulicht an/aus |
| R | Martinhorn an/aus (nur mit Blaulicht) |
| Linke Alt-Taste | Stadt-/Landhorn umschalten |
| E halten | Hupe |
| `/signal stop`, `/signal folgen`, `/signal aus` | Anhaltesignal hinten am Balken |

Jeder Spieler kann die Tasten unter *Einstellungen > Tastenbelegung > FiveM* ändern.

## Extras

| Extra | Inhalt |
|---|---|
| 1 | Lichtbalken (immer an) |
| 2 | „STOP POLIZEI“ |
| 3 | „BITTE FOLGEN“ |

## Lackierung ändern

Die Vorlage ist `tools/polpassat/polpassat_sign_1.png` (2048 × 2048, transparent = Fahrzeuglack).
Bearbeiten und in OpenIV oder CodeWalker als `polpassat_sign_1` in `stream/polpassat.ytd` ersetzen (DXT5 mit Mipmaps).

## Quellen und Lizenz

Das 3D-Modell basiert auf „Volkswagen Passat Variant R- Line2016“ von **ANDREO12**
(https://sketchfab.com/3d-models/f946c79a2e534137a5ffd30aa0173566), Lizenz
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Bearbeitet: zerlegt, reduziert, mit Polizeiausstattung,
Lackierung, Skelett und Kollisionen versehen. **Diese Namensnennung muss erhalten bleiben.**
Volkswagen und Passat sind Marken der Volkswagen AG; das Projekt steht in keiner Verbindung zu VW oder einer Polizeibehörde.
