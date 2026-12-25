# loffe_robbery

Ladenüberfälle für FiveM (ESX) mit Ingame-Creator und knackbarem Tresor.
Basiert auf [loffe_robbery](https://www.youtube.com/watch?v=l926BP_HdS8) von Loffe (MIT-Lizenz, siehe `LICENSE.md`).

## Installation

1. Ordner `loffe_robbery` nach `resources` kopieren. Die alte Version vorher entfernen.
2. In der `server.cfg` nach `es_extended` (und Inventar) eintragen: `ensure loffe_robbery`
3. Admins festlegen: ESX-Gruppen in `Config.AdminGroups` oder per ACE-Recht:
   `add_ace group.admin loffe_robbery.creator allow`

Eine Datenbank wird nicht gebraucht. Alle Läden stehen in `stores.json` im Resource-Ordner. Die Datei entsteht
beim ersten Start aus `Config.Shops`. Bei Updates diese Datei behalten, sonst sind die Läden weg.

## Creator

`/storerobcreator` öffnet den Creator (nur Admins, der Server prüft jede Aktion).

| Einstellung | Bedeutung |
| --- | --- |
| Verkäufer | Boden anvisieren, Mausrad dreht, Pfeiltasten ändern die Höhe, E stellt hin |
| Kasse | Kasse anschauen (Pfeil erscheint darüber), E wählt sie aus. Höchstens 5 m vom Verkäufer entfernt |
| Geld von/bis | Zufälliger Betrag aus der Kasse |
| Polizisten im Dienst | Mindestzahl, damit der Überfall startet |
| Abklingzeit | Minuten bis zum nächsten Überfall |
| Tresor | Modell, Standort, Methode (Dietrich, Zahlenrad oder Spieler wählt), Schwierigkeit |
| Beute | Bargeld, Schwarzgeld, Items, Waffen, jeweils mit Menge und Chance |

Speichern setzt den Laden sofort zurück und aktualisiert ihn bei allen Spielern, ohne Neustart.

## Ablauf für Spieler

1. Mit einer Waffe auf den Verkäufer zielen, bis der Balken voll ist. Die Polizei wird alarmiert, der Verkäufer wirft eine Geldtasche.
2. Ab jetzt ist der Tresor 10 Minuten lang knackbar (`Config.Safe.window`).
   - **Dietrich:** Maus seitlich wählt einen Stift, Maus hoch hebt ihn an. Sobald er zittert, klicken. Er wird grün und sitzt. Ein Klick auf falscher Höhe bricht den Dietrich ab.
   - **Zahlenrad:** abwechselnd rechts und links drehen, bis es klackt. Bei der letzten Zahl kurz stehen bleiben, dann geht der Tresor auf.
3. Passt nicht alles ins Inventar, bleibt der Rest im Tresor.

Spieler mit einem Job aus `Config.PoliceJobs` können weder Kasse noch Tresor ausrauben. Zum Testen also den Polizeijob ablegen
und im Creator 0 Polizisten einstellen.

Schwierigkeitsgrade, Tresormodelle, benötigtes Dietrich-Item und Texte stehen in `config.lua`.
