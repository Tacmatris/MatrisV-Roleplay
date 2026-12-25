# matris_silvester

Dauerhaftes Silvester-Feuerwerk am Himmel, überall auf der Map. Alle Spieler sehen dieselben
Raketen. Läuft ohne Framework (ESX, QBCore, Qbox oder standalone) und verursacht keinen Schaden.

## Installation

1. Den Ordner `matris_silvester` in `resources` kopieren.
2. In die `server.cfg` eintragen:

```cfg
ensure matris_silvester
add_ace group.admin command.feuerwerk allow
```

## Befehle

| Befehl | Wer | Wirkung |
| --- | --- | --- |
| `/feuerwerk an` / `aus` | Admin, Konsole | Feuerwerk für alle starten oder stoppen, wird gespeichert |
| `/feuerwerk 6` | Admin, Konsole | Raketen pro Sekunde (0.1 bis 10), schaltet es auch an |
| `/feuerwerk test` | Admin | Zeigt jeden Effekt einzeln mit Namen, nur für dich sichtbar |
| `/feuerwerkton 0-100` | Jeder | Eigene Lautstärke, wird gespeichert |

An oder aus bleibt auch nach einem Neustart so, wie es zuletzt gesetzt wurde. Die Raketen pro
Sekunde kommen nach einem Neustart wieder aus der `config.lua`.
