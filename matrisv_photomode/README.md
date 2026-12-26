# matrisv_photomode

Fotomodus für ESX Legacy: Zeitstopp, Freecam, 3-Punkt-Licht, Kamerafahrten, Live-Effekte und Discord-Galerie.

## Installation

1. Ordner `matrisv_photomode` nach `resources/` kopieren.
2. [screenshot-basic](https://github.com/citizenfx/screenshot-basic) installieren.
3. In die `server.cfg` eintragen:

```cfg
set onesync on

ensure es_extended
ensure screenshot-basic
ensure matrisv_photomode

# optional: Staff-Rechte per ACE statt über ESX-Gruppen
add_ace group.admin photomode.staff allow
```

4. Webhook eintragen: In Discord unter „Kanal bearbeiten > Integrationen > Webhooks“ einen Webhook anlegen und die URL kopieren. Dann in der Serverkonsole eingeben (mit Anführungszeichen):

```
photowebhook gallery "https://discord.com/api/webhooks/..."
```

Im Kanal erscheint sofort eine Testnachricht mit Bild, sonst nennt die Konsole den Grund. Die URL bleibt auf dem Server gespeichert, auch wenn der Ordner ausgetauscht wird. Mit `photowebhook audit "..."` lässt sich ein eigener Kanal für das Team-Log eintragen, `photowebhook` allein testet beide.

Jedes Foto geht danach automatisch in den Kanal. Spieler können das unter Ausgabe > Galerie für die laufende Sitzung abschalten. Mehrere Fotos kurz hintereinander warten in einer Schlange. Ein Upload dauert etwa 10 bis 20 Sekunden, weil FiveM nur rund 100 KB pro Sekunde vom Spieler zum Server erlaubt. `Config.Upload` regelt Breite und Zielgröße des Bildes.

Alternativ geht der Eintrag in `server/webhook.lua` oder in der `server.cfg` (`set photomode_webhook_gallery "..."`, nie `setr`). Webhooks nie in die `config.lua` schreiben: Sie würde an alle Clients ausgeliefert.

Nach jedem Update des Ordners in der Serverkonsole erst `refresh`, dann `ensure matrisv_photomode` eingeben oder den ganzen Server neu starten. `restart` allein lädt neue Dateien nicht.

Voraussetzungen: ESX Legacy, OneSync, Server-Build 5848 oder neuer. Läuft `screenshot-basic` nicht, nimmt die NUI das Spielbild selbst auf.

## Steuerung

| Taste | Funktion |
| --- | --- |
| F9 oder `/photomode` | Öffnen und schließen |
| WASD, E/Q, Strg | Kamera bewegen, hoch und runter |
| Maus | Umsehen (bei offenem Menü mit gedrückter Maustaste ziehen) |
| Umschalt, Mausrad | Schneller bewegen, Zoom |
| Pfeil links/rechts | Kamera neigen |
| F | Ziel im Fadenkreuz fokussieren |
| Leertaste, Enter | Auslösen |
| K, L | Keyframe setzen, Kamerafahrt mit Aufnahme-Countdown |
| G | Entity für den Freeze-Filter markieren (Staff) |
| Tab, H, Esc | Mauszeiger, Oberfläche ausblenden, beenden |

Solange der Fotomodus offen ist, kommen keine anderen Tasten an: weder Laufen, Waffen und Fahrzeug noch Tasten anderer Scripts (Emotes, Inventar, Handy). Das gilt auch für Chat und Push-to-Talk. Die Tasten oben stehen in `Config.Controls`.

Leertaste kann nicht gleichzeitig auslösen und die Kamera anheben. `Config.SpaceAction = 'up'` tauscht die Belegung, ausgelöst wird dann mit Enter. Doppelklick auf einen Regler setzt ihn zurück.

Mündungsfeuer lässt sich unter Szene an- und ausschalten, auch ohne Schuss. „Wie im Moment“ lässt das Bild unverändert. Es gilt für die Waffe der eigenen Figur, nur der Fotograf sieht es.

## Befehle

| Befehl | Wer | Funktion |
| --- | --- | --- |
| `/photocontest on <Hashtag>`, `off`, `top` | Staff | Wettbewerb starten, beenden, Rangliste |
| `/photovote PM-042` | alle | Stimme abgeben, eine pro Foto |
| `/photowebhook` | Staff, Konsole | Testnachricht an die Webhooks senden |
| `photowebhook gallery "<URL>"` | Konsole | Webhook speichern und testen |
| `/photomodekick <ID>` | Staff | Fotomodus eines Spielers beenden |

## Schutz in andere Scripts einbauen

Kugeln, Fahrzeuge, Explosionen und `ox_target` erreichen den Fotografen nicht, solange `Config.Protection.Mode = 'passive'` gilt. Aktionen, die einen Spieler nur über die Entfernung suchen (Fesseln, Durchsuchen, Tragen), kann eine fremde Resource nicht von außen abbrechen. Dort fehlt je Aktion eine Zeile.

`esx_policejob/server/main.lua`, am Anfang der Handler `handcuff`, `drag`, `putInVehicle` und `OutVehicle`:

```lua
if exports.matrisv_photomode:IsPlayerInPhotoMode(target) then return end
```

`ox_target` mit eigenen Spieler-Optionen, clientseitig:

```lua
canInteract = function(entity)
    local id = GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))
    return not exports.matrisv_photomode:IsPlayerInPhotoMode(id)
end
```

Alle Exports:

| Export | Seite | Rückgabe |
| --- | --- | --- |
| `IsPlayerInPhotoMode(serverId)` | Server, Client | boolean |
| `ExitPhotoMode(serverId)` | Server | |
| `IsInPhotoMode()`, `ExitPhotoMode()` | Client | boolean, – |
| `TriggerShutter()` | Client | löst aus, wenn der automatische Auslöser scharf ist |

Außerdem steht der Zustand als StateBag `inPhotoMode` am Spieler. Empfohlen ist `setr sv_stateBagStrictMode true`, damit Clients ihn nicht selbst setzen können. Prüfungen auf dem Server sollten den Export nutzen, der unabhängig vom StateBag ist.

## Wetter-Sync und HUD

Wetter-Scripts wie vSync, `qb-weathersync` oder `cd_easytime` überschreiben Zeit und Wetter laufend. Trage ihre Pause-Funktion in `Config.Hooks.onEnter` und `onExit` ein, sonst flackert das Bild. An derselben Stelle lässt sich ein eigenes HUD ausblenden.

## Verhalten, das man kennen sollte

- **Zeitstopp:** Angehalten werden Figuren, Fahrzeuge und bewegte Objekte im Umkreis von `HoldRadius`, dazu Wind und Uhrzeit. Was erst später ins Bild kommt, wird ebenfalls festgehalten. Andere Spieler laufen auf dem Server weiter, der Fotograf sieht sie an der Stelle beim Einfrieren. `SetTimeScale(0)` lässt die Engine minimal weiterlaufen, deshalb können sich Rauch, Feuer und Wasser noch sehr langsam verändern.
- **Ausnahmen:** Nur diese Aktionen lassen die Welt kurz oder ganz weiterlaufen: „Einen Moment weiter“, ein neuer Gesichtsausdruck (0,25 s), der Freeze-Filter des Teams und `Config.Freeze.AllowLive`, das ab Werk aus ist.
- **Eigene Figur:** Beim Öffnen werden Haltung, Blick, Zielrichtung und Lenkung festgehalten. Die Fotokamera hat keinen Einfluss auf Zielen und Blick der Figur.
- **Mitten im Schuss:** Schusstaste gedrückt halten und F9 drücken. Der Modus friert dann beim nächsten Schuss ein. Schüsse ohne Treffer sperren den Fotomodus nur, wenn ein anderer Spieler im Umkreis von `Config.Combat.ShotRadius` ist. Treffer und Explosionen sperren ihn immer.
- **Auswirkung auf andere:** NPCs und Fahrzeuge, die der Client des Fotografen gerade steuert, stehen auch für andere Spieler still. Das eigene Fahrzeug ist für sie ohne Kollision.
- **Unschärfe:** Beim Start ist jede Unschärfe aus. Tiefenunschärfe steht unter Kamera; Smart-Blur, Randunschärfe und Tilt-Shift stehen unter Linse.
- **Freeze-Filter:** "Nur Auswahl" und "Alles außer Auswahl" halten Positionen fest. Animationen, Partikel und Projektile laufen weiter, weil die Engine sie nur mit der gesamten Spielzeit anhält.
- **T-Pose:** Andere Clients blenden die echte Figur aus und zeigen eine lokale Kopie in der Pose. Der Fotograf behält dadurch seine eigene Haltung für das Bild. Im Fahrzeug gibt es keine Kopie.
- **Belichtung auf Ziel:** Gemessen und geregelt wird im Shader. Was die Engine bereits komplett weiß oder schwarz ausgibt, lässt sich nicht zurückholen.
- **Effekte im Foto:** Das Spielbild enthält keine NUI. `html/fx.js` rechnet Effekte, Rahmen und Wasserzeichen deshalb nachträglich in den Screenshot ein.
- **Datenschutz:** Der öffentliche Beitrag zeigt je nach Wahl nur den Namen oder zusätzlich Ort, Uhrzeit und Koordinaten. Das Audit-Log enthält immer Server-ID, Identifier (ohne IP), Job und Position. Die Oberfläche weist Spieler darauf hin.

## Dateien

| Datei | Aufgabe |
| --- | --- |
| `client/main.lua` | Start, Ende, Schutz, Eingabe |
| `client/freeze.lua` | Zeitstopp, Freeze-Filter |
| `client/cam.lua` | Freecam, Fokus, Orbit, Dolly-Zoom |
| `client/lights.lua` | Key, Fill, Rim, Blitz |
| `client/world.lua` | Zeit, Wetter, Filter, Figur, Fahrzeug |
| `client/keyframes.lua` | Kamerafahrt, Clip-Countdown |
| `client/capture.lua` | Auslöser, Serie, Upload |
| `client/remote.lua` | Pose und 3D-Text für andere Spieler |
| `client/contest.lua` | Wettbewerb |
| `server/webhook.lua` | Webhook-URLs |
| `server/discord.js` | Versand der Bilder an Discord |
| `server/main.lua` | Prüfung, Schutz, Discord, Audit, Abstimmung |
| `html/fx.js` | WebGL-Effekte für Vorschau und Export |
| `html/script.js` | Oberfläche |

Das Logo im Wasserzeichen liegt in `html/logo.svg` und kann durch ein eigenes ersetzt werden.
