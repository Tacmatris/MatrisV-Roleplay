# custom_einreise

Einreise-System für FiveM (Lua 5.4, `fx_version 'cerulean'`) mit zwei Wegen nach Los Santos:

- **Legal:** Tür-Cutscene → Angel → Taxi heranpfeifen (fährt die Route ohne Zwischenstopps) → Cayo Perico Airfield → Luxor → Jet (Fiv3Devs-Cockpit-MLO oder automatischer Fallback-Flug, 4 Minuten) → komplette GTA-Online-Intro (`MP_INTRO_CONCAT`: ganzes Tennisspiel, Flug, Landung bis zum Aufsetzen, ohne Lamar) → Rundtour durch Los Santos (20 Uhr, EXTRASUNNY, eigene Musik) mit Namen unter jedem Gebäude: zuerst RevHub in der echten Welt (Dimension 0), dann das Gefängnis und die übrigen Orte, am Ende die vorbeifahrende Tuning-Gruppe und der Schlüsseldienst → LSIA, Ausweis + Wasser + Sandwich
- **Illegal:** Entführung genau dort, wo der Spieler steht (umsehen ja, bewegen nein): ein Van hält, zwei Entführer ziehen ihn hinein → gefesselt auf dem Folterstuhl, Trevor → Bootssteg (Blip mit Route) → Tug, nach 30 Sekunden Fahrt sinkt er im Sturm → 10 Sekunden Ladebildschirm → Strand, Kater (First Person, Drunk, 2× Kotzen auf allen Vieren) → an Kartellwachen vorbeischleichen → José & Velum (rollt sichtbar am Airfield los) → Flug zum Absprungpunkt (Absprung jederzeit möglich, dort spätestens), Song startet beim Absprung, `Fallschirmrot` → **Pablo** (Startausrüstung, Autoschlüssel) → Einsteigen in Pablos `gbhades` = Einreise abgeschlossen
- **Easter Egg:** Mit Pablos Auto zu **Mechaniker Benno** fahren (Paleto Bay, wartet 10 Minuten): Für 1000 $ vom Bankkonto meldet er das Auto auf den Spieler an und stellt es in seine Garage. Sonst ist das Auto nach dem nächsten Restart für immer weg.

Jeder Spieler läuft die Einreise in einem **eigenen Routing-Bucket** (10–100, einstellbar in `Config.Buckets`) und landet am Ende wieder in Bucket 0. Der Fortschritt wird in der Datenbank gespeichert. Nach Disconnect, Crash oder `/relog` geht es am letzten Checkpoint weiter, in einem neuen Bucket.

---

## Voraussetzungen

| Ressource | Hinweis |
|---|---|
| OneSync | Pflicht (Routing-Buckets) |
| ox_lib | Callbacks, Zonen, TextUI, Notify, Befehle |
| ox_target | NPC-Interaktion (Angel, Trevor, José, Luxor) |
| ox_inventory | Belohnungen und Usable-Items |
| oxmysql | Speichert den Fortschritt |
| ESX / QBCore / Qbox / Standalone | Wird automatisch erkannt (`Config.Framework = 'auto'`) |
| um-multicharacter | Hook siehe unten |
| ms_hud (optional) | Wird automatisch erkannt und während der Einreise ausgeblendet (`Config.Hud`) |
| ms_ambulancejob (optional) | Wird automatisch erkannt (Revive, Bewusstlos-Zustand, Verletzungen nach der Einreise) |
| ms_carkeys (optional) | Schlüssel für Tug und Pablos Auto werden automatisch vergeben |
| `gbhades` (optional) | Addon-Fahrzeug für Pablo. Fehlt es, steht `Config.Illegal.Pablo.Vehicle.FallbackModel` da |

**Gamebuild:** Für die Cayo-Perico-Wachen `g_m_m_cartelguards_01/02` wird Gamebuild **2944 oder höher** empfohlen (`sv_enforceGameBuild 2944` oder neuer). Bei älteren Builds nimmt das Script automatisch `Config.Illegal.Stealth.FallbackModels`.

**Custom Map:** Der Strand (`-12483, 2778`), die Wachen und Josés Flugfeld liegen außerhalb der normalen GTA-Karte. Die Insel-Map, für die diese Koordinaten gedacht sind, muss auf dem Server laufen.

---

## Installation

1. Ordner `custom_einreise` nach `resources/` kopieren.
2. **Musik:** Deine MP3s in `custom_einreise/html/sounds/` ablegen: `jump_song.mp3` für den Absprung bei der illegalen Einreise (`Config.Illegal.Music`) und `tour_song.mp3` für die Rundtour bei der legalen Einreise (`Config.Legal.Arrival.Music`). Name, Lautstärke, Ein-/Ausblenden und Wiederholen sind dort einstellbar; `Enabled = false` schaltet die Musik ab.
3. **server.cfg** (Reihenfolge beachten):
   ```cfg
   ensure oxmysql
   ensure ox_lib
   ensure es_extended        # bzw. qb-core / qbx_core
   ensure ox_target
   ensure ox_inventory
   ensure um-multicharacter
   ensure ms_carkeys
   ensure custom_einreise
   ```
   Electron Anticheat (`ElectronAC`) startest du wie gewohnt vor den anderen Ressourcen. Die Einreise erkennt es automatisch (siehe Abschnitt „Electron Anticheat“).
4. **Datenbank:** Die Tabelle `custom_einreise` wird beim Start automatisch angelegt. Falls dein DB-User keine `CREATE`-Rechte hat, `sql/custom_einreise.sql` manuell importieren.
5. **Items:** Inhalt von `install/ox_inventory_items.lua` in `ox_inventory/data/items.lua` einfügen. Bild `Fallschirmrot.png` nach `ox_inventory/web/images/` legen. Danach ox_inventory neu starten. Das Item nutzt das Client-Event `custom_einreise:useParachute` und funktioniert damit auch, wenn der Ressourcen-Ordner anders heißt. Eine alte Definition mit `client = { export = 'custom_einreise.useParachute' }` bitte durch die neue ersetzen.
   - Das Script prüft beim Start, ob alle Belohnungs-Items existieren, und schreibt fehlende in die Server-Konsole.
   - **Startausrüstung (illegal):** Bei der illegalen Einreise holt man sie sich bei Pablo ab (`Config.Illegal.Pablo.Items`, Standard: 1000 $, 5 Sandwiches, 5 Wasser). Ein Willkommenspaket gibt es nicht mehr.
   - Ausweis-Item: Standard ist `identitycard` (so heißt es in deiner um-multicharacter-Config). Anpassen in `Config.Rewards.Legal`, die Art der Metadaten in `Config.IdCard.Mode` (`ox`, `um-idcard`, `bl_idcard`, `none`).
6. **um-multicharacter anpassen** (nächster Abschnitt).
7. `config.lua` durchgehen, vor allem `Config.JetInteriorCoords` (siehe unten).

---

## um-multicharacter

Bei um-multicharacter sind nur `config.lua`, `bridge/*` und `server/editable/*` offen. Diese drei Änderungen sind nötig:

### 1. Hook: `bridge/spawn.lua` ersetzen

Die Datei `install/um-multicharacter/bridge/spawn.lua` nach `um-multicharacter/bridge/spawn.lua` kopieren. Sie ist identisch mit dem Original, nur der `isNew`-Zweig ist erweitert:

```lua
if isNew then
    if GetResourceState('custom_einreise') == 'started' then
        TriggerEvent('custom_einreise:client:characterCreated')
    end
    SetupPlayer(lastcoords)
    return false
end
```

Das Event wird **vor** `SetupPlayer` ausgelöst, damit Cayo Perico schon geladen ist, wenn der Charakter-Editor auf der Insel öffnet. Die Einreise selbst startet erst, wenn das Kleidungsmenü geschlossen ist (NUI-Fokus, Pausenmenü und Fades werden abgewartet).

Die zugehörige Funktion steht in `client/main.lua` → `OnCharacterCreated()`. Alternativ kannst du die Einreise von überall starten:

```lua
exports.custom_einreise:StartEinreise()          -- Client
exports.custom_einreise:StartEinreise(source)    -- Server
```

Unter ESX startet die Einreise zusätzlich automatisch über `esx:playerLoaded` (`isNew`), solange `Config.Start.AutoStartOnNewCharacter = true` ist. Doppelte Auslöser schaden nicht.

### 2. `um-multicharacter/config.lua`: Spawnpunkt für neue Charaktere

```lua
Config.DefaultSpawn = vector4(4156.4341, -5669.2729, 17.7745, 267.0088) -- Charaktererstellung auf Cayo Perico
```

### 3. `um-multicharacter/config.lua`: Starter-Items leeren

```lua
Config.StarterItems = {}
```

Die Items vergibt jetzt die Einreise am Ende. Sonst bekäme jeder neue Charakter doppelt Geld, Ausweis, Wasser und Sandwiches.

---

## Jet-Cockpit-MLO (Fiv3Devs)

Die Koordinaten des Cockpits sind eingetragen:

```lua
Config.JetInteriorCoords = vector4(-717.5898, 1437.6641, -81.4979, 194.5480)
```

- Der Spieler wird nach dem Einsteigen in den Luxor ins Cockpit gesetzt, sobald das MLO geladen ist. Das MLO liegt unter der Map; fällt der Spieler durch einen noch nicht fertigen Boden, setzt das Script ihn sofort zurück. Den Bereich `Config.Legal.Jet.MaxRadius` kann er nicht verlassen.
- Nach dem Flug (4 Minuten) kommen Cutscene und Rundtour. Danach wird der Spieler automatisch an den letzten Spawnpunkt gesetzt: `Config.Legal.Arrival.SpawnCoords` (im Flugzeug, von wo es in den Flughafen geht). Auch dort wartet das Script, bis Map und Interior geladen sind, und schützt vor dem Durchfallen.
- Lädt das MLO nicht innerhalb von `InteriorLoadTimeout`, springt das Script automatisch auf den Fallback-Flug (`FallbackToFlight = true`). Mit `vector4(0.0, 0.0, 0.0, 0.0)` wird immer der Fallback-Flug genutzt.

---

## Electron Anticheat

Die Einreise macht vieles, was für ein Anticheat wie ein Cheat aussieht: Teleports, unsichtbarer Ped ohne Kollision unter der Tour-Kamera, Kameras weit weg vom Spieler, vom Client gespawnte Fahrzeuge und NPCs, Fallschirm. Damit Electron dafür niemanden bannt, passiert Folgendes automatisch, sobald `ElectronAC` läuft (`Config.AntiCheat.Electron`):

- **Während der Einreise:** Der Server setzt für jeden Spieler in der Einreise die Module aus `Modules` per `exports["ElectronAC"]:tempWhitelistPlayer(source, module)` aus. Das gilt auch für fortgesetzte Einreisen und die Test-Befehle.
- **Nach der Einreise:** Die Module bleiben noch `GraceSeconds` (Standard 120 s) ausgesetzt: Ankunft, Spawn, Fahrzeug, Schlüssel. Danach nimmt der Server sie mit `tempUnWhitelistPlayer` wieder zurück. Verlässt der Spieler den Server, passiert das sofort.
- **Nur der Server entscheidet:** Ein Client kann sich nicht selbst freischalten. Die Ausnahme hängt an der serverseitigen Einreise-Sitzung.
- **Godmode ohne Invincible-Flag:** Electron wertet `SetEntityInvincible` als Godmode. Mit `Config.Player.GodModeMethod = 'auto'` nutzt das Script bei laufendem Electron deshalb dessen Empfehlung: Friendly Fire aus, verlorene Gesundheit wird aufgefüllt, ein Tod wird wie bisher per Revive abgefangen. Nach der Einreise ist Friendly Fire wieder an (`FriendlyFireAfter`).
- **Fallschirm-Item außerhalb der Einreise:** Ein ox_inventory-Hook (`usingItem`) setzt beim Benutzen von `Fallschirmrot` für 20 Sekunden `antiIllegalWeapon` aus (`Items`, `ItemSeconds`).

**Modulnamen prüfen:** `antiNoclip`, `antiIllegalEntity`, `antiIllegalWeapon` und `antiEntityTakeover` stehen so in der Electron-Doku. `antiTeleport`, `antiGodmode`, `antiInvisible`, `antiFreecam` und `antiSpectate` folgen demselben Schema, sind dort aber nicht aufgelistet. Vergleiche sie mit den Modulnamen in deinem Electron-Panel bzw. im Ban-Grund und trage abweichende oder fehlende Namen in `Config.AntiCheat.Electron.Modules` ein. Unbekannte Namen schaden nicht. Mit `Config.Debug = true` steht jeder Aufruf in der Server-Konsole.

**Im Electron-Panel (empfohlen):** `custom_einreise` in die Whitelist von `antiIllegalEntity` und von `resourceProtection` eintragen. Dann sind die gespawnten Fahrzeuge und NPCs auch ohne Spieler-Ausnahme erlaubt.

---

## Ablauf und Checkpoints

| Checkpoint | Inhalt | Fortsetzung nach Reconnect |
|---|---|---|
| `start` | Tür-Cutscene, Angel, 70-m-Radius | Tür-Cutscene erneut |
| `legal_taxi` | Taxi-Route, Pfeifen (H), Einsteigen (F) | an der Tür, neues Taxi |
| `legal_airfield` | Cayo Airfield, Luxor | am Airfield |
| `legal_jet` | Jet bzw. Fallback-Flug, danach Cutscene und LSIA | Restflugzeit, mindestens `MinResumeTime` |
| `illegal_chair` | Entführung, Stuhl, Trevor | Stuhl-Szene (ohne Entführung) |
| `illegal_boat` | Trevor am Steg, Schlüssel, Tug, Sturm | an der Stuhl-Position, Trevor wartet am Steg |
| `illegal_beach` | Strand, Kater, Stealth, José | am Strand (ohne Kater-Sequenz) |
| `illegal_plane` | Velum-Flug, Fallschirmsprung | erneut im Flugzeug in der Luft |
| `illegal_pablo` | Pablo: Startausrüstung, Schlüssel, Einsteigen = Abschluss | direkt vor Pablo (bereits abgeholte Items gibt es nicht doppelt) |

Der Server prüft jeden Checkpoint-Wechsel: erlaubte Reihenfolge, Mindestzeiten, Position des Spielers und Rate-Limit. Belohnungen werden pro Charakter nur einmal vergeben.

---

## Admin-Befehle

Berechtigung: `Config.AdminAce` (Standard `group.admin`).

| Befehl | Wirkung |
|---|---|
| `/einreise status [id]` | Zeigt Status, Pfad, Checkpoint und Bucket |
| `/einreise start [id]` | Startet die Einreise für den Spieler, auch für bestehende Charaktere (bei abgeschlossener Einreise vorher `reset`) |
| `/einreise skip [id]` | Überspringt den 4-Minuten-Flug (nur `legal_jet`) |
| `/einreise abort [id]` | Bricht ab und markiert als erledigt (`skipped`). Läuft die Einreise gerade, kommt der Spieler nach LSIA in Bucket 0 |
| `/einreise reset [id]` | Löscht den Fortschritt komplett. Läuft die Einreise gerade, kommt der Spieler nach LSIA in Bucket 0 |

### Test-Befehle

`/testlegalentry [abschnitt] [id]` und `/testillegalentry [abschnitt] [id]`. Die Reihenfolge der beiden Angaben ist egal; ohne ID gilt der Befehl für dich selbst. Berechtigung: `Config.TestCommands.Ace`.

Ein Testlauf nutzt einen eigenen Bucket und den echten Ablauf mit allen Prüfungen, wird aber **nicht in der Datenbank gespeichert**. Der echte Einreise-Status des Charakters bleibt also unverändert, auch bei Admins, die ihre Einreise längst abgeschlossen haben. Nach einem Disconnect ist der Test einfach beendet. Belohnungen gibt es im Test nur mit `Config.TestCommands.GiveRewards = true`. Bei Angel ist nur der getestete Weg auswählbar.

| Abschnitt | Legal (`/testlegalentry`) | Illegal (`/testillegalentry`) |
|---|---|---|
| `tuer` (Standard) | Tür-Cutscene → Angel → kompletter legaler Weg | Tür-Cutscene → Angel → kompletter illegaler Weg |
| `taxi` | an der Tür, Taxi kommt | – |
| `flugfeld` | Cayo Airfield mit Luxor | – |
| `jet` | Jet bzw. Fallback-Flug (4 Min., `/einreise skip` beendet ihn) | – |
| `ankunft` | direkt die Ankunftscutscene → LSIA | – |
| `entfuehrung` | – | vor Angel, direkt die Entführung |
| `stuhl` | – | Stuhl-Szene mit Trevor |
| `boot` | – | Trevor am Steg, Tug & Sturm |
| `strand` | – | Strand mit Kater, Stealth, José |
| `flug` | – | Velum in der Luft, Fallschirmsprung |
| `pablo` | – | direkt vor Pablo, sein Auto steht bereit |

Im Testlauf wird auch Benno nur simuliert: kein Geld, kein Datenbank-Eintrag.

Beispiele: `/testillegalentry strand`, `/testlegalentry ankunft 12`, `/testlegalentry` (alles ab der Tür).
Ein laufender Test lässt sich mit `/einreise abort [id]` abbrechen; die Datenbank bleibt dabei unberührt. Läuft beim Spieler gerade eine echte Einreise, wird sie durch den Test ersetzt, bleibt aber gespeichert und geht nach dem nächsten Einloggen weiter.

---

## Exports und Events

```lua
-- Client
exports.custom_einreise:StartEinreise()
exports.custom_einreise:IsInEinreise()      -- boolean
exports.custom_einreise:GetCheckpoint()     -- string|nil
AddEventHandler('custom_einreise:client:started',  function(checkpoint, resumed, isTest) end)
AddEventHandler('custom_einreise:client:finished', function(path, isTest) end) -- 'legal' | 'illegal'

-- Server
exports.custom_einreise:StartEinreise(source)
exports.custom_einreise:IsInEinreise(source)
exports.custom_einreise:GetEinreiseCheckpoint(source)
```

---

## Was gegenüber der Vorgabe angepasst wurde

- **`ig_trevor` gibt es in GTA V nicht.** Trevors Model heißt `player_two` und ist so eingetragen (`Config.Illegal.Chair.TrevorModel`).
- **Taxi-Route 1 und Route 2 waren identisch** (`4228.9546, -5205.8979`). Der doppelte Wegpunkt wurde entfernt, sonst stünde das Taxi sofort „am Ziel“.
- **Ausweis-Item:** `identitycard` statt `id_card`, passend zu deiner um-multicharacter-Config.
- **Velum-Flug:** Nach dem Einsteigen rollt die Velum am Airfield sichtbar los (`Config.Illegal.Plane.Takeoff`). Nach dem Blackscreen fliegt sie vom Punkt in der Luft direkt zum Absprungpunkt `Destination` (695.4, 7177.3, 2100.7). Dort wird der Spieler spätestens rausgeworfen. Freiwillig abspringen geht über Land, in den letzten `JumpAllowedDistance` m vor dem Ziel oder nach `JumpAllowedAfter`. Der Song (`html/sounds/jump_song.mp3`) startet genau beim Absprung. Fehlt die Datei, steht ein Hinweis in F8.
- **Doppelte Starter-Items:** um-multicharacter vergibt eigene Starter-Items. Diese müssen geleert werden (siehe oben).
- **Cayo Perico** wird geladen, solange sich der Spieler auf der Insel befindet, und danach wieder entladen (`Config.CayoPerico`). Hast du schon einen eigenen Cayo-Loader, setz `Config.CayoPerico.Enabled = false`.

---

## Hinweise

- **Map-Laden (`Config.MapLoad`):** Vor jedem Teleport und jeder Kamera-Einstellung wartet das Script, bis die Map beim Spieler wirklich geladen ist: Gebäude und Props (Load-Scene), Kollision, Interiors/MLOs und die offenen Streaming-Anfragen. Schnelle PCs merken davon nichts, langsame bekommen bis zu `Timeout` (15 s) pro Teleport bzw. `ShotTimeout` (6 s) pro Tour-Einstellung. Bei Interiors (Cockpit, Spawn im Flugzeug, Laden am Start) setzt das Script den Spieler zurück, falls er durch einen noch nicht fertigen Boden fällt.
- **Fahrzeuge auf der Straße:** Taxi, Tuning-Gruppe und Entführer-Van wurden bisher mit festem Tempo geschoben. Dabei wurde jeden Frame auch die Fallgeschwindigkeit auf 0 gesetzt, deshalb blieben die Autos in der Luft hängen, wenn sie minimal zu hoch standen oder die Straße abfiel. Jetzt bestimmt die Physik die Höhe (`Utils.DriveForward`), und jedes Auto wird erst auf die Straße gestellt, wenn die Kollision darunter geladen ist.
- **Taxi:** Das Taxi startet am Spawn-Punkt, fährt die Route ab und verschwindet erst am Despawn-Punkt. Erst dann, also wenn der Spieler es verpasst hat, erscheint der Countdown „Nächstes Taxi in 01:00“ (`Config.Legal.Taxi.RespawnDelay`, Standard 1 Minute). Die GTA-KI bremst vor jedem Ziel ab, deshalb fährt das Taxi mit dem **Autopiloten** (`Config.Legal.Taxi.Autopilot`): Spawn → Route → Despawn sind eine durchgehende Linie, das Script lenkt und hält das Tempo selbst, an den Wegpunkten wird nicht angehalten. Stehen bleibt es nur, wenn der Spieler vor ihm auf der Fahrbahn steht oder es herangepfiffen wurde. Die Fahr-Cutscene nutzt ihn ebenfalls. `Autopilot.Enabled = false` schaltet zurück auf die alte KI-Fahrt. Steigt der Spieler am Airfield aus, um zum Luxor zu gehen, fährt das Taxi an und ist 4 Sekunden später verschwunden (`DespawnAfterExit`, blendet zum Schluss aus). Mit `0` fährt es wie früher zurück und verschwindet erst am Despawn-Punkt.
- **Entity-Lockdown:** `Config.Buckets.LockdownMode` muss `'inactive'` bleiben. Bei `'relaxed'` oder `'strict'` blockiert FiveM die vom Client erstellten Script-Entities (Taxi, Tug, Velum, Ersatz-Jet), und sie verschwinden sofort wieder. Die Population bleibt trotzdem aus (`DisablePopulation`). Löscht ein Anticheat die Fahrzeuge, steht ein Hinweis in F8, und das Taxi wird ersatzweise nur lokal erstellt.
- **Tür-Szene:** Der Spieler startet im Laden vor der Tür (`Config.Start.DoorCoords`), drückt die Tür auf und läuft zum Endpunkt draußen (`Config.Start.DoorExitCoords`). Die Kamera steht fest draußen (`Config.DoorScene.Camera.Coords`), schaut auf den Laden und schwenkt nur dem Spieler hinterher. Hängt er fest, wird er kurz abgeblendet am Endpunkt abgesetzt. Rücksetzungen (Taxi-Bereich verlassen, Reconnect) landen am Endpunkt.
- **Intro-Cutscene:** Es laufen die Abschnitte 0–2 von `MP_INTRO_CONCAT` (ganzes Tennisspiel, Flug, Landung bis zum Aufsetzen) bis zu ihrem Ende, ohne vorzeitigen Schnitt. Den Jet der Cutscene (`p_cs_mp_jet_01_s` als „MP_Plane“) stellt wie im Original-Script `fm_intro` das Script selbst, mit Triebwerks-Abgasen und Reifenqualm beim Aufsetzen; vorher fehlte das Flugzeug beim Überflug und bei der Landung (`Config.Legal.Arrival.PlaneModel`). Die Abschnitte mit Lamar sind gar nicht in der Abspielliste, Lamar und sein Auto werden zusätzlich ausgeblendet (`Config.Legal.Arrival.HideLamar`). **Tennis:** Das Original-Script stellt den Spieler vor der Cutscene an den Vespucci Beach neben die Tennisplätze. Ohne das lädt GTA die Umgebung dort nicht, und der Tennis-Abschnitt fehlt. Das Script macht das jetzt genauso (`CutsceneStartCoords`, `CutsceneLoadRadius`).
- **Rundtour (`Config.Legal.Arrival.Tour`):** Nach der Cutscene (`Mode = 'both'`) zeigt die Kamera nacheinander: Vorbeifahrt am RevHub (Dimension 0), San Andreas Strafanstalt, Legion Square, Vorbeifahrt am Mile High Club, Del Perro Pier, Medical Department, DOJ, Mega Mall, die Tuning-Gruppe und zum Schluss den Schlüsseldienst. Die Reihenfolge entspricht der Reihenfolge der Einträge in `Tour`. Unter jedem gezeigten Ort steht groß sein Name (`text`), darunter automatisch der Stadtteil (`Captions`, `CaptionZone`, pro Eintrag `sub`). Beim Schlüsseldienst steht oben links der Hinweis „Geh hier zuerst hin bevor du dir ein Auto Kaufst“, nach der Ankunft wird dorthin ein GPS-Wegpunkt gesetzt. Die Kamerapositionen für Gefängnis und Legion Square habe ich selbst gewählt; Neigung (`pitch`), Schwenk (`pan`) und Dauer sind pro Einstellung anpassbar.
- **Tuning-Gruppe (`convoy` im Tour-Eintrag):** Die Kamera fährt wie aus dem Auto die Straße entlang, und genau drei Autos überholen auf der linken Spur, jedes mit festem Tuning aus `convoy.cars`:
  - `m3g80`: Lack 0 (Metallic Black), Spoiler 4, Unterboden pink
  - `elegy2`: Lack primär/sekundär 84, Perllack 92, Unterboden grün
  - `gstrz1` (auch unter `gstjrz1` gefunden): Spoiler 4, Frontstoßstange 12, Heckstoßstange 5, Seitenschweller 6, Auspuff 4, Motorhaube 2, Lack primär/sekundär Schneeweiß (111), Unterboden cyan

  Die Teile-Nummern sind die Indizes wie in den ESX/QB-Fahrzeugdaten (`modSpoilers = 4` → `spoiler = 4`). Zählt dein Tuning-Menü ab 1, zieh jeweils 1 ab. Gibt es eine Nummer bei einem Auto nicht, nimmt das Script das letzte vorhandene Teil und schreibt einen Hinweis in F8. Ersatz- oder Zufallsautos gibt es nicht mehr: Fehlt ein Addon-Auto auf dem Server, fehlt es in der Szene (Hinweis in F8 mit dem gesuchten Spawnnamen). Verkehr wird während der Szene ausgeblendet. Damit die Autos nicht durch die noch nicht geladene Map fallen, steht der unsichtbare Spieler-Ped während der Szene unter der Kamera; die Autos warten eingefroren, bis die Kollision geladen ist. Die Modelle werden schon zu Beginn der Ankunft geladen. Mit `Config.Debug = true` steht in F8, welche Modelle gespawnt wurden. **Warum die Autos vorher fehlten:** Einige Native-Namen im Script (Neon, Xenon, eine Cutscene-Abfrage und zwei Lade-Natives) gibt es in FiveM unter diesem Namen nicht. Der Aufruf schlug fehl, und die Einstellung wurde ohne sichtbaren Fehler übersprungen. Alle Natives sind jetzt gegen die FiveM-Native-Liste geprüft; Natives, die in FiveM keinen Namen haben, laufen über ihren Hash.
- **RevHub in Dimension 0 (`publicDimension = true`):** Nur bei dieser Einstellung schickt der Server den Spieler kurz in Dimension 0, damit die echten Spieler und Autos am RevHub zu sehen sind. Der einreisende Spieler ist dabei unsichtbar, ohne Kollision und steht `HiddenDepth` (15 m) unter der Kamera im Boden. Andere Spieler sehen ihn also nicht und können ihn nicht anfahren. Nach der Einstellung geht es sofort zurück in die eigene Dimension; spätestens nach `PublicDimensionMaxTime` holt ihn der Server selbst zurück. Der Server erlaubt das nur nach dem Flug und nur so oft, wie es Einträge mit `publicDimension` gibt. `publicDimension = true` kann auch bei anderen Einträgen gesetzt werden.
- **Uhrzeit und Wetter (`Config.Legal.Arrival.Environment`):** Während Cutscene und Rundtour ist es für den einreisenden Spieler 20:00 Uhr bei EXTRASUNNY, nur clientseitig. Der Zeit-/Wettersync ist solange pausiert, mit cd_easytime hält auch cd_easytime selbst diese Stunde. Direkt nach der Tour, noch im Schwarzbild vor dem Spawn, holt cd_easytime sofort die für alle Spieler gleiche Serverzeit und das Serverwetter (`cd_easytime:SyncMe`), ohne Zeitraffer. Der Spieler spawnt also z. B. um 13 Uhr, wenn auf dem Server 13 Uhr ist. `SyncDelay` (1,5 s) hält das Bild so lange schwarz, bis die Zeit übernommen ist. `DuringCutscene = false` setzt die Zeit erst ab der Rundtour. Für Sturm und Strand (illegale Einreise) wird nur das Wetter festgehalten; cd_easytime behält dabei die aktuelle Stunde statt wie bisher 20 Uhr.
- **Schlüsseldienst:** Die Position stammt aus deiner ms_carkeys-Config (`Config.Locksmith.Coords`, Paleto Bay: `158.72, 6653.35`). Der zweite Eintrag dort (`-3499.5, -4104.3, 1101.0`) liegt außerhalb der Karte (Interior). Soll die Tour ihn zeigen, die Koordinate im letzten Tour-Eintrag tauschen.
- **Entführung:** Wie im GTA-V-Zufallsereignis „Snatched“ (`Config.Illegal.Kidnap.DragScene`, `random@kidnap_girl`). Sie findet genau dort statt, wo der Spieler gerade steht: Er kann sich frei umsehen, aber nicht bewegen, es gibt keine Skript-Kamera. Der Haltepunkt des Vans wird aus der Animation berechnet, damit der Spieler exakt neben der Schiebetür steht. Die Fahrtrichtung sucht sich das Script selbst (Platz für den Van, dahinter eine freie Gerade von bis zu `ApproachDistance` m); der Van fährt geradeaus heran und bremst punktgenau. Zwei Entführer springen aus der Seitentür und ziehen ihn hinein.
- **Folterstuhl:** Der Charakter sitzt gefesselt auf `prop_torture_ch_01`, mit der synchronisierten Szene aus der Mission „By the Book“ (`Config.Illegal.Chair.TiedScene`). Der Stuhl steht eingefroren auf dem Fußboden unter `Config.Illegal.Chair.Coords`, mit seiner Unterkante genau auf dem Boden (berechnet aus den Modellmaßen, der Spieler sitzt mit). Feinjustierung: `HeightOffset`. Bis Trevor ihn losbindet, kann der Spieler nicht aufstehen: Die Steuerung ist gesperrt (außer Umsehen, Chat, Funk, Pause), und wird die Animation von außen abgebrochen (Emote-Menü, `/e c` …), sitzt er sofort wieder. Trevor läuft seitlich um den Stuhl herum und stellt sich direkt dahinter (`TrevorSideOffset`, `TrevorBehindDistance`).
- **Sturm:** Rein zeitbasiert, nicht mehr nach Strecke. Gezählt wird nur die Zeit, in der der Spieler im Tug sitzt: Nach `Config.Illegal.Storm.TriggerAfter` (10 Sekunden) zieht der Sturm auf, nach weiteren `Duration` (20 Sekunden), also nach 30 Sekunden Fahrt, explodiert und sinkt der Tug. Danach läuft 10 Sekunden ein Ladebildschirm (`Config.Illegal.Storm.LoadingScreen`), währenddessen wird der Strand geladen.
- **Kotzen am Strand:** Der Spieler kniet auf allen Vieren am Boden, wie beim rpemotes-Emote „puke3“ (`anim@scripted@ulp_missions@injured_agent@` / `idle`, Gamebuild 2699+; ältere Builds nehmen Trevors Kotz-Animation). Damit man das Emote sieht, schaltet die Kamera dafür kurz in Third Person (`Config.Illegal.Beach.Drunk.PukeThirdPerson`), Dauer über `PukeDuration`.
- **Pablo (`Config.Illegal.Pablo`):** Nach der Landung wartet Pablo bei `-1573.90, 5172.10`. Sein Blip erscheint schon beim Absprung, so kann man in seine Richtung gleiten. Per ox_target gibt es zuerst die Startausrüstung, danach den Autoschlüssel für den `gbhades` daneben (vorher ist er abgeschlossen). Steigt der Spieler ein, ist die Einreise abgeschlossen; das Auto zieht mit in die normale Welt um und bleibt stehen. Der Server prüft dabei Position, Reihenfolge und dass der Spieler wirklich in diesem Auto sitzt.
- **Benno (`Config.Benno`):** Nur für Spieler, die mit Pablos Auto unterwegs sind, steht in Paleto Bay (`105.44, 6630.74`) Mechaniker Benno. Er wartet höchstens 10 Minuten nach dem Ende der Einreise (`AvailableFor`), dann geht er und kommt nie wieder; der Server prüft das ebenfalls. Wer ihn verpasst, behält Pablos Auto nur bis zum nächsten Server-Restart, danach ist es für immer weg. Mit dem Auto heranfahren und `E` drücken (oder zu Fuß per ox_target). Nach einer Bestätigung zieht er 1000 $ vom Bankkonto ab, trägt das Auto mit neuem Kennzeichen in die Garage ein (ESX `owned_vehicles`, QBCore `player_vehicles`, Qbox `qbx_vehicles`) und der Spieler fährt einfach weiter. Mit ms_carkeys bekommt er einen Leih-Schlüssel aufs neue Kennzeichen, die Besitzliste wird neu geladen. Den Schlüsselbund gibt es beim Schlüsseldienst gleich nebenan. Eigene Garage: `Config.Benno.CustomRegister`.
- **Dimensionen 10–100:** Der Bereich ist klein und überschneidet sich mit Spieler-IDs. Das Script meidet deshalb zuerst Buckets, die einer aktuellen Spieler-ID entsprechen, weil viele Multichar- und Instanz-Scripts „Bucket = Spieler-ID“ nutzen.
- **Wetter:** Für Sturm und Strand pausiert das Script den Wettersync und setzt ihn danach fort. Erkannt werden qb-weathersync, Renewed-Weathersync, cd_easytime und vSync. Für andere Ressourcen `Config.WeatherSync` erweitern.
- **HUD / ms_hud (`Config.Hud`, `Config.SetHudVisible`):** ms_hud wird automatisch erkannt (`exports.ms_hud:setHidden`). In allen Szenen (Tür, Taxi-Fahrt, Cutscene, Rundtour, Flug, Entführung …) sind HUD und Minimap aus. Mit `HideDuringEntry = true` (Standard) bleibt das HUD die ganze Einreise über aus; die Minimap kommt außerhalb der Szenen zurück, damit Blips wie der Bootssteg sichtbar sind. `false` blendet das HUD nur in den Szenen aus. Nach der Einreise (auch bei Abbruch, Logout oder Ressourcen-Stopp) ist es wieder da. Ein anderes HUD bindest du in `Config.SetHudVisible` an.
- **ms_ambulancejob:** Wird automatisch erkannt (`Config.MedicResources`, auch unter dem Manifest-Namen `hyper_medic`). Weil ms_ambulancejob den Ped beim Tod sofort selbst wiederbelebt und einen eigenen Bewusstlos-Zustand nutzt, erkennt das Script den Tod zusätzlich über `medicState` (`Config.IsPlayerDowned`). Der Spieler wird dann über `medic:cl:revive` vollständig wiederbelebt (Blackscreen, Stimme und Status werden zurückgesetzt), die Todesmeldung wird mit `medic:sv:finished` geschlossen, danach geht die Einreise weiter. Sterben kann man in der Einreise nur im Stealth-Modus `'combat'`. Damit dabei keine Einsatzkarte an die Medics geht, in ms_ambulancejob `Config.Dispatch.autoDelay = 3000` setzen (Standard dort: 0). Hat der Spieler nach der Einreise Verletzungen (z. B. durch eine Landung), werden sie am Ende entfernt (`Config.ClearMedicalState`), ein neuer Charakter startet gesund.
- **Fahrzeugschlüssel:** `Config.GiveVehicleKeys` bzw. `Config.GiveVehicleKeysServer` (Parameter `kind`: `'tug'`, `'pablo'`, `'owned'`). ms_carkeys, qb-vehiclekeys, qbx_vehiclekeys, wasabi_carlock und MrNewbVehicleKeys sind vorbereitet. Mit ms_carkeys ist der Tug ohne Schlüssel fahrbar; Pablos Auto bekommt einen echten Leih-Schlüssel (`GiveTempKey`), damit es nach der Einreise nicht jeder fahren kann.
- **Fallschirm und ox_inventory:** Der Fallschirm wird als Gadget (`GADGET_PARACHUTE`) angelegt, wie beim eingebauten Parachute-Item von ox_inventory. Die Item-Logik steckt in `client/parachute.lua`, das als erstes Client-Skript lädt. Event und Export sind damit sofort registriert. Der Fehler `No such export useParachute in resource custom_einreise` tritt nicht mehr auf. Falls `inventory:weaponmismatch` bei dir Probleme macht, `GADGET_PARACHUTE` in `inventory:ignoreweapons` aufnehmen.
- **Stealth:** `Config.Illegal.Stealth.OnDetect = 'reset'` setzt bei Entdeckung an den Strand zurück. `'combat'` lässt die Wachen angreifen: Der Spieler ist dann verwundbar, nach dem Tod wird er wiederbelebt und zurückgesetzt.
- **Debug:** Mit `Config.Debug = true` werden Zonen angezeigt und Ablauf-Logs in F8 bzw. die Server-Konsole geschrieben.
