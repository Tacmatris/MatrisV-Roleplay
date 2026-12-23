# ms_frakkonto

Fraktionskassen für ESX mit ox_target, nativer GTA-Nachricht und Ingame-Creator.

## Installation

1. Benötigt: `es_extended`, `ox_lib`, `ox_target` und `mysql-async` (oder `oxmysql`).
   Bei aktuellen ox_lib-Versionen liegt im Release-Zip zusätzlich der Ordner `cfxlua-require`. Der muss
   mit in `resources`, und OneSync muss an sein. Sonst startet ox_lib nicht.
2. Alten Ordner `ms_frakkonto` löschen und den neuen einfügen. Danach den Server neu starten oder
   in der Serverkonsole erst `refresh`, dann `ensure ms_frakkonto` eingeben. Ohne `refresh` benutzt
   FiveM noch die alte `fxmanifest.lua`.
3. Fraktionsbilder in `images/` austauschen (siehe unten).

Tabellen werden automatisch angelegt, vorhandene Kontostände bleiben erhalten. Beim ersten
Start werden die Punkte aus der `config.lua` in die Datenbank übernommen. Danach zählen nur
noch die Punkte aus dem Creator.

## Creator

Befehl: `/kassencreator` im Chat oder `kassencreator` in der F8-Konsole. Zugriff haben:

- die ESX-Gruppen aus `Config.CreatorGroups` (Standard: `admin`)
- die `group.admin` aus der `server.cfg`, also alle mit dem ACE `command` (`Config.CreatorAllowAce`)
- die Discord-IDs aus `Config.CreatorDiscordIds` (Discord muss vor FiveM laufen)

Lässt sich der Creator nicht öffnen, steht der Grund auf dem Bildschirm und in der Serverkonsole.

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
