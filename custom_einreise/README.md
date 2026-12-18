# custom_einreise

Einreise-System für FiveM (Lua 5.4, `fx_version 'cerulean'`) mit zwei Wegen nach Los Santos:

- **Legal:** Tür-Cutscene → Angel → Taxi heranpfeifen → Cayo Perico Airfield → Luxor → Jet (Fiv3Devs-Cockpit-MLO oder automatischer Fallback-Flug, 4 Minuten) → GTA-Online-Intro (`MP_INTRO_CONCAT`, nur Tennis-Szene, Flug und Landung, ohne Lamar) → LSIA, Ausweis + Wasser + Sandwich + `willkommenspaket`
- **Illegal:** Entführung in einen Van → gefesselt auf dem Folterstuhl, Trevor → Bootssteg (Blip mit Route) → Tug, nach 2 Minuten Sturm → Wrack, Strand, Kater (First Person, Drunk, 2× Kotzen) → an Kartellwachen vorbeischleichen → José & Velum (rollt sichtbar am Airfield los) → Flug zum Absprungpunkt (Absprung jederzeit möglich, dort spätestens), Song startet beim Absprung, `Fallschirmrot` + `willkommenspaket`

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
| ms_carkeys (optional) | Schlüssel für den Tug werden automatisch vergeben |

**Gamebuild:** Für die Cayo-Perico-Wachen `g_m_m_cartelguards_01/02` wird Gamebuild **2944 oder höher** empfohlen (`sv_enforceGameBuild 2944` oder neuer). Bei älteren Builds nimmt das Script automatisch `Config.Illegal.Stealth.FallbackModels`.

**Custom Map:** Der Strand (`-12483, 2778`), die Wachen und Josés Flugfeld liegen außerhalb der normalen GTA-Karte. Die Insel-Map, für die diese Koordinaten gedacht sind, muss auf dem Server laufen.

---

## Installation

1. Ordner `custom_einreise` nach `resources/` kopieren.
2. **Musik:** Deine MP3 als `custom_einreise/html/sounds/jump_song.mp3` ablegen (Name/Lautstärke in `Config.Illegal.Music`).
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
4. **Datenbank:** Die Tabelle `custom_einreise` wird beim Start automatisch angelegt. Falls dein DB-User keine `CREATE`-Rechte hat, `sql/custom_einreise.sql` manuell importieren.
5. **Items:** Inhalt von `install/ox_inventory_items.lua` in `ox_inventory/data/items.lua` einfügen. Bilder `Fallschirmrot.png` und `willkommenspaket.png` nach `ox_inventory/web/images/` legen.
   - Das Script prüft beim Start, ob alle Belohnungs-Items existieren, und schreibt fehlende in die Server-Konsole.
   - **Willkommenspaket:** Beide Wege bekommen eins. Beim Benutzen gibt es den Inhalt aus `Config.WelcomePackage` (Standard: 1000 $, 5 Sandwiches, 5 Wasser), vorher wird der Platz im Inventar geprüft. Es funktioniert mit dem Eintrag aus `install/ox_inventory_items.lua` (`server.export`). Fehlt dort `server.export`, ist es trotzdem benutzbar, weil das Script das Item zusätzlich bei ESX, QBCore oder Qbox als benutzbar registriert.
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

Die Koordinaten des Cockpit-MLOs ließen sich nicht ermitteln. Deshalb steht in der Config ein Platzhalter:

```lua
Config.JetInteriorCoords = vector4(0.0, 0.0, 0.0, 0.0)
```

- Solange dort `0, 0, 0` steht, nutzt das Script automatisch den **Fallback-Flug**: Der Spieler sitzt in einem echten Luxor mit Pilot, der Richtung LSIA fliegt. Die 4 Minuten laufen genauso.
- Hast du das MLO installiert, stell dich im Spiel in die Kabine, lies die Koordinaten aus (z. B. mit einem `/coords`-Befehl) und trag sie als `vector4` ein. Der Spieler kann dann den Bereich `Config.Legal.Jet.MaxRadius` nicht verlassen.
- Lädt das MLO nicht innerhalb von `InteriorLoadTimeout`, springt das Script automatisch auf den Fallback-Flug (`FallbackToFlight = true`).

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

- **Taxi:** Das Taxi startet am Spawn-Punkt, fährt die Route ab und verschwindet erst am Despawn-Punkt. Erst dann, also wenn der Spieler es verpasst hat, erscheint der Countdown „Nächstes Taxi in 01:00“ (`Config.Legal.Taxi.RespawnDelay`, Standard 1 Minute).
- **Entity-Lockdown:** `Config.Buckets.LockdownMode` muss `'inactive'` bleiben. Bei `'relaxed'` oder `'strict'` blockiert FiveM die vom Client erstellten Script-Entities (Taxi, Tug, Velum, Ersatz-Jet), und sie verschwinden sofort wieder. Die Population bleibt trotzdem aus (`DisablePopulation`). Löscht ein Anticheat die Fahrzeuge, steht ein Hinweis in F8, und das Taxi wird ersatzweise nur lokal erstellt.
- **Tür-Szene:** Der Spieler startet im Laden vor der Tür (`Config.Start.DoorCoords`), drückt die Tür auf und läuft zum Endpunkt draußen (`Config.Start.DoorExitCoords`). Die Kamera steht fest draußen (`Config.DoorScene.Camera.Coords`), schaut auf den Laden und schwenkt nur dem Spieler hinterher. Hängt er fest, wird er kurz abgeblendet am Endpunkt abgesetzt. Rücksetzungen (Taxi-Bereich verlassen, Reconnect) landen am Endpunkt.
- **Intro-Cutscene:** Es laufen nur die Abschnitte 0–2 von `MP_INTRO_CONCAT` (Tennis-Szene, Flug, Landung). Lamar und sein Auto werden ausgeblendet, und die Cutscene endet, bevor die Ankunft mit Lamar beginnt (`Config.Legal.Arrival.HideLamar`, `LastSection`).
- **Folterstuhl:** Der Charakter sitzt gefesselt auf `prop_torture_ch_01`, mit der synchronisierten Szene aus der Mission „By the Book“ (`Config.Illegal.Chair.TiedScene`). Stuhl und Charakter passen so exakt zusammen.
- **Sturm:** Er kommt nach `Config.Illegal.Storm.TriggerAfter` (Standard 2 Minuten) im Tug. Gezählt wird nur die Zeit, in der der Spieler im Tug sitzt.
- **Dimensionen 10–100:** Der Bereich ist klein und überschneidet sich mit Spieler-IDs. Das Script meidet deshalb zuerst Buckets, die einer aktuellen Spieler-ID entsprechen, weil viele Multichar- und Instanz-Scripts „Bucket = Spieler-ID“ nutzen.
- **Wetter:** Für Sturm und Strand pausiert das Script den Wettersync und setzt ihn danach fort. Erkannt werden qb-weathersync, Renewed-Weathersync, cd_easytime und vSync. Für andere Ressourcen `Config.WeatherSync` erweitern.
- **HUD:** In Cutscenes wird das Radar ausgeblendet. Dein eigenes HUD bindest du in `Config.SetHudVisible` an.
- **Fahrzeugschlüssel:** `Config.GiveVehicleKeys` bzw. `Config.GiveVehicleKeysServer`. ms_carkeys, qb-vehiclekeys, qbx_vehiclekeys, wasabi_carlock und MrNewbVehicleKeys sind vorbereitet.
- **Fallschirm und ox_inventory:** Der Fallschirm wird als Gadget (`GADGET_PARACHUTE`) angelegt, wie beim eingebauten Parachute-Item von ox_inventory. Falls `inventory:weaponmismatch` bei dir Probleme macht, `GADGET_PARACHUTE` in `inventory:ignoreweapons` aufnehmen.
- **Stealth:** `Config.Illegal.Stealth.OnDetect = 'reset'` setzt bei Entdeckung an den Strand zurück. `'combat'` lässt die Wachen angreifen: Der Spieler ist dann verwundbar, nach dem Tod wird er wiederbelebt und zurückgesetzt.
- **Debug:** Mit `Config.Debug = true` werden Zonen angezeigt und Ablauf-Logs in F8 bzw. die Server-Konsole geschrieben.
