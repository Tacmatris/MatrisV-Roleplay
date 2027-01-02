# matris_powers

Superhelden-System für FiveM: 16 Kräfte, Standalone in Lua, gesteuert über ein `ox_lib`-Menü.

## Installation

1. [ox_lib](https://github.com/overextended/ox_lib/releases) als fertiges Release in `resources/ox_lib` legen.
2. Den Ordner `matris_powers` nach `resources/` kopieren. Der Name muss so bleiben.
3. In die `server.cfg` eintragen, ox_lib zuerst:

```cfg
set onesync on
# Neuerer DLC-Stand, damit das Spiel die DLC-Partikel kennt
sv_enforceGameBuild 3258

ensure ox_lib
ensure matris_powers
```

Wer txAdmin nutzt, stellt OneSync dort unter Settings > FXServer ein und lässt die erste Zeile weg.
Läuft schon ein höherer Game Build, diesen behalten.

4. Discord-ID in `config.lua` unter `Config.AllowedDiscords` prüfen. Discord muss beim Verbinden laufen, sonst kennt der Server die ID nicht.
5. Server neu starten, im Spiel `/powers` eingeben.

## Steuerung

| Taste | Wirkung |
| --- | --- |
| E | gewählte Kraft einsetzen (Laser, Eis-Atem und Telekinese: halten) |
| Tab, Mausrad, 1 bis 5 | Kraft wechseln |
| Linksklick oder Q | Puls-Schlag / Puls-Tritt (unbewaffnet) |
| Leertaste x2 | abheben und landen |
| WASD, Leertaste, Strg, Shift | Flug steuern, hoch, runter, Überschall |
| Shift + Leertaste | Super-Sprung |
| Telekinese: E loslassen oder Linksklick | schleudern |
| Telekinese: Rechtsklick, Mausrad | absetzen, Abstand ändern |

Jeder kann die Tasten unter Einstellungen > Tastenbelegung > FiveM umlegen. Kräfte gehen nur zu Fuß, nicht im Fahrzeug.

## Aufbau

| Datei | Inhalt |
| --- | --- |
| `config.lua` | Tasten, Schaden, Timer, Reichweiten, Animationen, Partikel |
| `server.lua` | Berechtigung, Prüfung aller Events, Verteilung im Umkreis, Freeze- und EMP-Dauer |
| `client/main.lua` | Menü, Hotbar, Anzeige, Eigenschutz |
| `client/combat.lua`, `movement.lua`, `defense.lua` | die Kräfte nach Kategorie |
| `client/props.lua` | Props für die Telekinese, synchronisiert |
| `client/impact.lua` | Knockback, Schaden, Einfrieren |
| `client/fx.lua` | alle sichtbaren Effekte und ihre Synchronisation |
| `html/` | erzeugt die Sounds, ohne Audiodateien |

## Gut zu wissen

- **Anticheat:** Explosionen, Unverwundbarkeit und hohes Tempo sehen für ein Anticheat wie Cheats aus. Die eigene ID dort ausnehmen.
- **Spieler in der Telekinese:** Andere Spieler lassen sich nicht greifen, GTA gibt die Kontrolle über fremde Spielfiguren nicht ab.
- **Props in der Telekinese:** 120 Sekunden nach dem Loslassen stehen sie wieder am alten Platz (`PropLifetime`). Fest verbaute, sehr große und von anderen Scripts festgesetzte Props lassen sich nicht greifen. `sv_entityLockdown` darf nicht auf `strict` oder `relaxed` stehen, sonst löscht der Server die bewegten Props.
- **Sieht eine Animation oder ein Partikel unpassend aus:** in `config.lua` unter `Anim` oder `Config.Fx` austauschen, dann `ensure matris_powers`.
