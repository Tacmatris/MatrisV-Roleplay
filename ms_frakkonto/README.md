# ms_frakkonto

Fraktionskassen für ESX mit ox_target, nativer GTA-Nachricht und Ingame-Creator.

## Installation

1. Benötigt: `es_extended`, `ox_lib`, `ox_target` und `mysql-async` (oder `oxmysql`).
2. Alten Ordner `ms_frakkonto` ersetzen. In der `server.cfg` nach den Abhängigkeiten starten.
3. Fraktionsbilder in `images/` austauschen (siehe unten).

Tabellen werden automatisch angelegt, vorhandene Kontostände bleiben erhalten. Beim ersten
Start werden die Punkte aus der `config.lua` in die Datenbank übernommen. Danach zählen nur
noch die Punkte aus dem Creator.

## Creator

Befehl: `/kassencreator` (ESX-Gruppen `owner`, `admin` und `superadmin`, änderbar über
`Config.CreatorGroups`, oder ACE `ms_frakkonto.creator`). Bei einer Ablehnung steht deine Gruppe
in der Meldung und in der Serverkonsole.

- **Prop markieren**: vorhandenes Prop auf der Map anschauen, Enter drücken, Kasse wählen
- **Prop platzieren**: Prop aussuchen oder Namen eingeben, ausrichten, Enter drücken
- **Zone setzen**: Punkt ohne Prop
- **Punkte verwalten**: Kasse/Funktion ändern, löschen, hinteleportieren

## Bilder

PNG, quadratisch (128x128 oder 256x256), Dateiname = Jobname, z.B. `images/mts.png`.
Statt einer Datei geht auch ein GTA-Bild: `image = "CHAR_BANK_MAZE"` bei der Fraktion.

## Neue Fraktion

In der `config.lua` unter `Config.Factions` eintragen und das Script neu starten:

```lua
ballas = {
    name = "Ballas",
    requiredWithdrawGrade = 10
},
```

Den Punkt danach mit dem Creator setzen.
