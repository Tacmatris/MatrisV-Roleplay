# delprop

Admins löschen Props dauerhaft von der Map. Läuft ohne Framework, also mit ESX, QBCore, Qbox und Standalone.

## Installation

1. Ordner `delprop` nach `resources` kopieren.
2. In die `server.cfg`:

```cfg
ensure delprop
add_ace group.admin command.delprop allow
```

Die zweite Zeile ist unnötig, wenn dort schon `add_ace group.admin command allow` steht. Admins müssen in `group.admin` sein, zum Beispiel mit `add_principal identifier.fivem:12345 group.admin`.

## Befehle

| Befehl | Wirkung |
| --- | --- |
| `/delprop` | Auswahl an und aus. Prop anvisieren (roter Umriss), **E** löscht, **Rücktaste** beendet |
| `/undelprop` | Stellt den nächsten gelöschten Prop im Umkreis von 15 m wieder her |
| `/undelprop 12` | Stellt Prop #12 wieder her, auch aus der Serverkonsole |

## Gut zu wissen

- Die Liste liegt in `deleted_props.json` in diesem Ordner und entsteht beim ersten Löschen. Bei Updates nicht mitlöschen.
- Löschbar sind Objekte wie Bänke, Mülltonnen oder Laternen. Häuser, Straßen und andere feste Kartenteile lassen sich nicht anvisieren, dafür braucht es CodeWalker.
- Umgefahrene oder verschobene Props erst löschen, wenn sie wieder an ihrem Platz stehen. Gespeichert wird die aktuelle Position.
- Stellt ein Script das gleiche Modell an dieselbe Stelle, wird es ebenfalls gelöscht.
- Nach `/undelprop` taucht der Prop manchmal erst auf, wenn man sich kurz entfernt und zurückkommt.
