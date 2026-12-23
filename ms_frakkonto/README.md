# ms_frakkonto

Fraktionskassen für ESX mit ox_target, nativer GTA-Nachricht und Ingame-Creator.

## Installation

1. Benötigt: `es_extended`, `ox_lib`, `ox_target` und `mysql-async` (oder `oxmysql`).
   Bei aktuellen ox_lib-Versionen liegt im Release-Zip zusätzlich der Ordner `cfxlua-require`. Der muss
   mit in `resources`, und OneSync muss an sein. Sonst starten ox_lib und dieses Script nicht.
2. Alten Ordner `ms_frakkonto` ersetzen. In der `server.cfg` nach den Abhängigkeiten starten.
3. Fraktionsbilder in `images/` austauschen (siehe unten).

Tabellen werden automatisch angelegt, vorhandene Kontostände bleiben erhalten. Beim ersten
Start werden die Punkte aus der `config.lua` in die Datenbank übernommen. Danach zählen nur
noch die Punkte aus dem Creator.

## Creator

Befehl: `/kassencreator`. Zugriff haben die Discord-IDs aus `Config.CreatorDiscordIds`, optional
auch ESX-Gruppen (`Config.CreatorGroups`) oder das ACE `ms_frakkonto.creator`. Discord muss vor
FiveM laufen, sonst kennt der Server die ID nicht. Lässt sich der Creator nicht öffnen, steht der
Grund im Chat und in der Serverkonsole.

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
