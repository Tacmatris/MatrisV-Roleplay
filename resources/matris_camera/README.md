# matris_camera

Immersive Kamera für FiveM: Schulterkamera, Egoperspektive und Fahrkamera. Standalone, rein clientseitig,
ohne Abhängigkeiten. Läuft neben ESX, QBCore und Qbox.

## Installation

1. Den Ordner `matris_camera` nach `resources/` kopieren.
2. In der `server.cfg` eintragen: `ensure matris_camera`

## Bedienung

| Eingabe | Wirkung |
|---|---|
| `/kamera` | Einstellungsmenü |
| V (GTA-Kamerataste) | Nah, Mittel, Weit, Ego |
| H | Schulter wechseln |
| C halten | In der Egoperspektive frei umsehen |
| nicht belegt | Lehnen links/rechts (Egoperspektive) |

Spieler ändern die Tasten unter *Einstellungen > Tastenbelegung > FiveM*. Neue Standardtasten in der
`config.lua` gelten nur für Spieler, die die Resource noch nie geladen haben.

## Wann GTA die Kamera behält

- Zielen in der Egoperspektive, Scharfschützengewehre, Schießen aus dem Fahrzeug
- Deckung, Schwimmen, Fallschirm, Tod, Zwischensequenzen
- Innenansicht im Fahrzeug, Kinokamera, Helikopter, Flugzeuge, Züge, bewaffnete Fahrzeuge
- sobald ein anderes Skript eine eigene Kamera zeigt (Kleidung, Garage, Handy)

## Fairness

Treffer berechnet weiterhin GTA. Die Schulterkamera richtet ihre Bildmitte auf den Punkt aus, den die
GTA-Kamera anvisiert. Verdeckt etwas die Schusslinie, wird der Zielpunkt zum roten Strich.

Schulterwechsel und Lehnen bewegen nur die Kamera. Andere Spieler sehen davon nichts, man kann damit also um
Ecken schauen. Wer das nicht möchte, setzt `leanSide = 0.0` oder sperrt Teile über `Config.Locks`.

## Server-Einstellungen

`config.lua` enthält alle Werte. `Config.Locks` erzwingt Einstellungen für alle Spieler,
`Config.ForceFirstPerson` erzwingt die Egoperspektive in Innenräumen oder beim Zielen.

## Exports (Client)

```lua
exports.matris_camera:suspend('meinGrund')          -- Kamera aussetzen
exports.matris_camera:resume('meinGrund')
exports.matris_camera:forceView('firstperson')      -- oder 1, 2, 3
exports.matris_camera:forceView(nil)                -- wieder freigeben
exports.matris_camera:getMode()                     -- 'native' | 'foot' | 'eyes' | 'vehicle'
exports.matris_camera:openSettings()
```

Stoppt die aufrufende Resource, werden ihre Sperren automatisch aufgehoben.
