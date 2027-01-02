# VANGUARD

Kampfanzug für FiveM: dreimal schnell F, der Anzug fliegt zu dir, du steigst ein. Eigener Entwurf, läuft ohne Framework.

## Installation

1. Ordner `mv_vanguard` nach `resources` kopieren.
2. In die `server.cfg`: `ensure mv_vanguard`
3. OneSync muss an sein (in txAdmin Standard).
4. Discord muss laufen, wenn du FiveM startest. Sonst sieht der Server deine Discord-ID nicht.

Wer den Anzug benutzen darf, steht in `server/config.lua`. Alles andere (Modell, Tempo, Schaden, Farben) steht in `config.lua`.

## Steuerung

| Taste | Wirkung |
| --- | --- |
| F dreimal | Anzug rufen. Steht er schon neben dir, fliegt er weg. Im Anzug: aussteigen |
| E | Einsteigen |
| Leertaste zweimal | Abheben |
| W A S D | Fliegen, Richtung über die Kamera |
| Umschalt + W | Schub |
| Leertaste / Strg | Steigen / Sinken, am Boden landen |
| Mausrad oder 1 bis 5 | Waffe wechseln |
| Linke Maustaste | Feuern |
| Q | EMP: Fahrzeuge in der Nähe fallen 8 Sekunden aus |
| H | Nachtsicht, Wärmebild, aus |

F lässt sich unter Einstellungen, Tastenbelegung, FiveM ändern.

## Waffen

Der Anzug sieht bei jeder Waffe anders aus.

1. **Impuls**: Energieschüsse aus den Handflächen
2. **Kernstrahl**: halten, lädt kurz auf und feuert aus der Brust
3. **Raketen**: halten erfasst bis zu sechs Ziele, loslassen feuert
4. **Klinge**: Energieklinge am rechten Arm
5. **Schild**: Energieschild am linken Arm, Klick stößt alles in der Nähe weg

## Schutz

Kugeln, Explosionen, Feuer, Stürze, Aufprall, Nahkampf und Ertrinken machen keinen Schaden. Ein Sturz aus großer Höhe endet in einer Druckwelle. Leben lädt sich langsam auf.

## Anderes Aussehen

`Config.Model` nimmt jedes Ped-Modell, das auf dem Server läuft. Bei einem Add-on-Ped vorher klären, ob der Autor die Nutzung auf Servern erlaubt.

## Gut zu wissen

- Ein Anticheat kann Unverwundbarkeit, Modellwechsel und Explosionen melden. Dann dort eine Ausnahme für dich eintragen.
- Gesicht, Kleidung und Waffen kommen beim Aussteigen zurück. Waffenaufsätze und Tattoos kann das Script nicht auslesen. Mit `illenium-appearance` wird der Skin danach neu geladen, für andere Skin-Scripts ist `Config.AfterRestore` da.

Schrift: Archivo (SIL Open Font License, `html/LICENSE-archivo.txt`).
