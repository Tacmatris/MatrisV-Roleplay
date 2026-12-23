# Installation – MatrisV Roleplay (RedM)

Diese Anleitung führt von einem leeren RedM-Server bis zum geprüften Start des ganzen Pakets: 40 RM-Ressourcen, dazu ox_lib, ox_inventory (RedM/VORP-Port), ox_target (RedM) und require. Die Abnahme danach beschreibt der [Gesamt-Testplan](TESTPLAN_GESAMT.md).

Kurzfassung:

1. Voraussetzungen prüfen, Datenbank und Benutzer anlegen.
2. `resources/[ox]` und `resources/[rm]` kopieren, `server.cfg` nach der [Vorlage](server.cfg.example) ergänzen, zwei Geheimnisse setzen.
3. Server starten. Die Tabellen legen sich selbst an. Nach 90 Sekunden meldet der Selbsttest in der Konsole, was noch fehlt.
4. `rmcheck voll` in der Konsole lesen, Admin-Rechte vergeben, im Spiel `/jobadmin` öffnen.

## Voraussetzungen

| Baustein | Anforderung | Hinweis |
|---|---|---|
| RedM-Server (FXServer) | Build 6116 oder neuer | ox_inventory verlangt `/server:6116`. Aktuelle empfohlene Artefakte nutzen. |
| OneSync | an (`set onesync on`) | Pflicht für ox_inventory, State-Bags und alle Abstandsprüfungen am Server. |
| Datenbank | MariaDB ab 10.2 oder MySQL ab 8.0.16 | Die Tabellen nutzen `CHECK`-Bedingungen. Ältere Versionen ignorieren sie oder brechen ab. |
| oxmysql | aktuelle Version mit Transaktionen | Geld, Items, Gebote, Stimmen und Erbfolgen laufen in Transaktionen. |
| Framework | `vorp_core` 3.4 mit `vorp_character`, `vorp_menu`, `vorp_lib`, `vorp_inputs`, `vorp_progressbar`, **ohne** `vorp_inventory` | Der mitgelieferte ox_inventory-Port setzt VORP voraus. Die Bridge kennt auch RSG und Standalone, aber nicht mit diesem Inventar. Welche VORP-Skripte bleiben können und welche raus müssen: [VORP.md](VORP.md). |
| Steam | jeder Spieler mit laufendem Steam | `vorp_core` weist Spieler ohne Steam-Kennung ab. `steam_webApiKey` setzen, VORP braucht ihn für die Steam-Namen. |
| Mitgeliefert | ox_lib 3.42.2, ox_inventory 2.48.3-redm.1, ox_target 1.0.0-redm, require 1.0.2 | Liegen in `resources/[ox]`. Ein eigenes ox_inventory braucht die RM-Items aus `data/items.lua`. |
| Werkzeuge (optional) | Lua 5.4, Node.js mit Playwright | Nur für die automatischen Tests und die NUI-Vorschau, nicht für den Server. |

## Dateien kopieren

```
server-data/
├── server.cfg
└── resources/
    ├── [ox]/        ox_inventory, ox_lib, ox_target, require
    ├── [rm]/        rm_core_bridge, rm_job_creator und 38 Module
    ├── [vorp]/      vorp_core, die VORP-Basis und die Ergänzungen aus VORP.md (ohne vorp_inventory)
    └── oxmysql/
```

Die eckigen Klammern sind FXServer-Kategorien: Der Server findet die Ressourcen darin, der Ordnername selbst wird nicht gestartet. Ein vorhandenes `vorp_inventory` aus dem Ordner entfernen oder zumindest nicht starten. ox_inventory stellt den Namen per `provide 'vorp_inventory'` selbst bereit. Dasselbe gilt für die übrigen VORP-Skripte aus den Raus-Listen in [VORP.md](VORP.md), etwa `vorp_paycheck` (zweites Gehalt) oder `vorp_banking` (zweite Bank).

## Datenbank anlegen

Einmal als Datenbank-Administrator ausführen. Name, Benutzer und Passwort sind Beispiele, das Passwort selbst wählen:

```sql
CREATE DATABASE matrisv CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'matris'@'localhost' IDENTIFIED BY 'EIGENES-PASSWORT';
GRANT ALL PRIVILEGES ON matrisv.* TO 'matris'@'localhost';
FLUSH PRIVILEGES;
```

Der Benutzer braucht `CREATE`, weil die Migrationen ihre Tabellen beim ersten Start selbst anlegen. `root` nicht verwenden, der Selbsttest warnt sonst. In der `server.cfg`:

```
set mysql_connection_string "mysql://matris:EIGENES-PASSWORT@localhost/matrisv?charset=utf8mb4"
```

Server und Datenbank brauchen dieselbe Uhrzeit (NTP). Fristen für Pacht, Auktionen, Wahlen und Kredite vergleichen Serverzeit mit Datenbankzeit. Der Selbsttest warnt ab zwei Minuten Abweichung.

## Geheimnisse

Zwei Werte gehören in die `server.cfg` und **nie** ins Repository, in Discord oder in Screenshots:

| Convar | Zweck | Erzeugen |
|---|---|---|
| `rm_document_secret` | HMAC-Siegel aller Dokumente: Rezepte, Quittungen, Scheine, Tierpapiere, Urteile, Fahrkarten, Eintrittskarten, Fotos, Testamente, Urkunden, Abschriften | `openssl rand -hex 32` |
| `rm_ballistics_secret` | Riefenbild-Kennungen der Waffen (eigener Wert, nicht derselbe) | `openssl rand -hex 32` |

```
set rm_document_secret "<Ausgabe von openssl rand -hex 32>"
set rm_ballistics_secret "<zweite, andere Ausgabe>"
```

- Mindestens 32 Zeichen. Der Platzhalter aus der Vorlage, unverändert kopierte Beispiele mit spitzen Klammern, Wörter wie `secret`, `geheim` oder `openssl` und eintönige Werte werden abgelehnt. Das Paket nutzt dann den Wert aus der Datenbank und meldet einen Fehler.
- Ohne Convar erzeugt das Paket beim ersten Start einen Wert in der Datenbank (`rm_kv`, `rm_ballistics_kv`). Das funktioniert, aber jeder Datenbank-Auszug enthält dann das Siegel. Deshalb die Convars **vor** dem Live-Start setzen.
- Ein späterer Wechsel macht alle bisher ausgestellten Dokumente ungültig. Sie gelten dann als gefälscht.

## Startreihenfolge

Die Reihenfolge folgt den Schichten aus der [Architektur](ARCHITEKTUR.md#schichten). Jede Ressource startet nach allem, was sie im `fxmanifest.lua` unter `dependencies` hart voraussetzt. Innerhalb einer Schicht sind die Module weich verbunden (`RM.SafeExport`): Fehlt ein Modul, entfällt nur die Verknüpfung, etwa Zahlung per Bank, Steuer oder Akteneintrag. Die Liste entspricht genau der [Vorlage](server.cfg.example), ein Test prüft beides gegeneinander.

```
# Fremdressourcen
ensure oxmysql
ensure require
ensure ox_lib
ensure vorp_menu
ensure vorp_lib
ensure vorp_core
ensure vorp_inputs
ensure vorp_progressbar
ensure ox_target
ensure ox_inventory
ensure vorp_character

# Schicht A: Basis
ensure rm_core_bridge
ensure rm_job_creator

# Schicht B: Kerndienste
ensure rm_seasons
ensure rm_banking
ensure rm_government
ensure rm_civil_licenses
ensure rm_archives

# Schicht C: Berufe & Betriebe
ensure rm_law
ensure rm_shops
ensure rm_doctor
ensure rm_economy_jobs
ensure rm_stables
ensure rm_companions
ensure rm_vet_breeding
ensure rm_wrangler
ensure rm_blacksmith
ensure rm_hunting_tanning
ensure rm_railroad
ensure rm_postal_stagecoach
ensure rm_steamboats
ensure rm_cartography
ensure rm_saloon
ensure rm_theater_boxing
ensure rm_fair_circus
ensure rm_tournaments
ensure rm_events_rush
ensure rm_photography
ensure rm_church_legacy

# Schicht D: Recht & Unterwelt
ensure rm_ballistics
ensure rm_aliases
ensure rm_justice_crime
ensure rm_gangs_turf
ensure rm_laundering
ensure rm_smuggler_tunnels
ensure rm_convoys

# Schicht E: Gesellschaft
ensure rm_housing
ensure rm_immersion
ensure rm_auctions
ensure rm_player_markets
ensure rm_elections
```

Harte Abhängigkeiten, auf die es ankommt:

| Ressource | braucht vorher |
|---|---|
| alle `rm_*` | `oxmysql`, `rm_core_bridge`; fast alle auch `rm_job_creator` |
| `rm_core_bridge` | `oxmysql` und das Framework (sonst erkennt die Bridge VORP nicht und läuft standalone) |
| `ox_inventory` | `oxmysql`, `ox_lib`, `vorp_core`; `ox_target` davor, wenn `inventory:target` an ist |
| Inventar-Module (`rm_shops`, `rm_law`, `rm_doctor`, `rm_banking`, `rm_stables` …) | `ox_inventory` |
| `rm_aliases`, `rm_justice_crime` | `rm_law` |
| `rm_vet_breeding`, `rm_wrangler`, `rm_convoys` | `rm_stables` |

Wer Module weglässt, streicht ihre `ensure`-Zeilen. Der Selbsttest nennt danach jedes Modul, das ein fehlendes hart braucht, und jede Verknüpfung, die entfällt.

## fxmanifest-Beispiele

Alle Manifeste des Pakets folgen demselben Aufbau. Die Bibliotheken der Bridge werden mit `@rm_core_bridge/...` eingebunden. Sie bringen Callbacks mit Rate-Limit, Migrationen, Abstandsprüfungen, NUI-Fokusverwaltung und die Export-Proxys `RM.Bridge`, `RM.Jobs` und `RM.Inventory` mit.

### A. Paketmodul mit Server, Client und NUI (Aufbau wie `rm_auctions`)

```lua
fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'

name 'rm_auctions'
author 'MatrisV Roleplay'
description 'RM Auktionen: schriftliche und Saal-Auktionen mit Treuhand und Sniping-Schutz'
version '1.0.0'

-- Reihenfolge: Bridge-Bibliothek zuerst, dann Konfiguration, dann reine Logik (testbar ohne Spiel)
shared_scripts {
    '@rm_core_bridge/lib/shared.lua',
    'config.lua',
    'shared/logic.lua',
}

-- oxmysql vor der Server-Bibliothek der Bridge, sie nutzt MySQL fuer Migrationen
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@rm_core_bridge/lib/server.lua',
    'server/main.lua',
    'server/live.lua',
    'server/merchants.lua',
}

client_scripts {
    '@rm_core_bridge/lib/client.lua',
    'client/main.lua',
}

-- Western-NUI: rm_theme.css und rm_ui.js kommen per https://cfx-nui-rm_core_bridge/html/ aus der Bridge
ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

-- Nur echte Voraussetzungen; alles andere wird weich ueber RM.SafeExport angebunden
dependencies {
    'oxmysql',
    'rm_core_bridge',
    'rm_job_creator',
}
```

Migrationen gehören nicht ins Manifest. Das Modul ruft sie beim Start auf und bleibt gesperrt, wenn sie scheitern:

```lua
CreateThread(function()
    RM.WaitForBridge()
    if not RM.RunMigrations({ 'sql/001_auctions.sql' }) then
        RM.Log('ERROR', 'rm_auctions: Migration fehlgeschlagen - Modul bleibt gesperrt (Datenbank pruefen, /rmcheck datenbank).')
        return
    end
    A.Ready = true
end)
```

### B. Eigene Erweiterung, nur Server und Client, mit eigenem Recht

Eine eigene Ressource (Beispielname `mv_wagenwaesche`) nutzt Bridge und Job-Creator, ohne das Paket zu verändern:

```lua
fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'

name 'mv_wagenwaesche'
author 'Eigener Server'
description 'Beispiel: Wagenwaesche als Beruf, Lohn nur nach Serverpruefung'
version '0.1.0'

shared_script '@rm_core_bridge/lib/shared.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@rm_core_bridge/lib/server.lua',
    'server.lua',
}

client_scripts {
    '@rm_core_bridge/lib/client.lua',
    'client.lua',
}

dependencies {
    'oxmysql',
    'rm_core_bridge',
    'rm_job_creator',
}
```

Der Server entscheidet alles: das Recht über den Job-Creator, den Abstand über OneSync, die Rate über den Callback und den Lohn über die Bridge.

```lua
-- server.lua
local WASH = vector3(-283.0, 804.0, 119.4)   -- Richtwert, auf der eigenen Karte pruefen

CreateThread(function()
    if not RM.WaitForBridge() then return RM.Log('ERROR', 'Bridge nicht bereit') end
    RM.SafeExport('rm_job_creator', 'RegisterCapability', false, 'wash.wagon',
        { label = 'Wagen waschen', category = 'custom', risk = 'low' })
end)

RM.RegisterCallback('mv_wagenwaesche:wash', function(src)
    if not RM.IsNear(src, WASH, 4.0) then return false, 'too_far' end
    local ok, why = RM.Jobs.UseCapability(src, 'wash.wagon', {})   -- Rang, Dienst, Zone, Quote
    if not ok then return false, why end
    local paid, err = RM.Bridge.AddMoney(src, 150, 'cash', 'wagon_wash')   -- Cent, mit Audit
    if not paid then return false, err end
    return true, { label = 'Wagen gewaschen: $1,50' }
end, { rate = 3, window = 10000, cooldown = 20000 })
```

```lua
-- client.lua
RM.Interact.Add({
    id = 'mv_wagenwaesche', coords = vector3(-283.0, 804.0, 119.4), radius = 2.0,
    label = 'Wagen waschen', title = 'Waschplatz',
    onUse = function()
        local ok, res = RM.TriggerCallback('mv_wagenwaesche:wash')
        RM.Notify(ok and res.label or ('Nicht moeglich: ' .. tostring(res)), ok and 'success' or 'error')
    end,
})
```

Das neue Recht vergibt der Admin danach im Editor (`/jobadmin`) an einen Beruf, mit Rang, Dienstpflicht, Zone oder Tagesquote nach Bedarf. Ein Client kann den Callback beliebig oft senden: Ohne Recht, Abstand und freie Quote gibt es kein Geld.

### C. Erweiterung mit eigener NUI im Paketstil

```lua
fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'

name 'mv_aushang'
author 'Eigener Server'
description 'Beispiel: Aushangbrett mit Western-NUI aus dem Bridge-Kit'
version '0.1.0'

shared_script '@rm_core_bridge/lib/shared.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', '@rm_core_bridge/lib/server.lua', 'server.lua' }
client_scripts { '@rm_core_bridge/lib/client.lua', 'client.lua' }

ui_page 'html/index.html'
files { 'html/index.html', 'html/app.js' }

dependencies { 'oxmysql', 'rm_core_bridge' }
```

In `html/index.html` reichen zwei Zeilen für Pergament, Messing, Leder, Tastatursteuerung und sauberes Schließen:

```html
<link rel="stylesheet" href="https://cfx-nui-rm_core_bridge/html/rm_theme.css">
<script src="https://cfx-nui-rm_core_bridge/html/rm_ui.js"></script>
```

Die NUI ruft Server-Callbacks nur über `rm:call` mit dem eigenen Ressourcen-Präfix auf. `RM.NUI.Open`/`RM.NUI.Close` geben den Fokus bei ESC, Backspace und beim Stopp der Ressource immer frei.

## Erster Start

Beim ersten Start passiert der Reihe nach:

1. `rm_core_bridge` legt `rm_migrations`, Audit-Protokoll, Stadtkassen und Dokumenttabellen an, erkennt VORP und meldet `Bereit. Framework-Adapter: vorp`.
2. `rm_job_creator` legt seine Tabellen an und schreibt die mitgelieferten Berufe (Sheriff, Marshal, Doktor, Behörden, Betriebe, Gericht, Kirche, Wahlausschuss, Archiv …) genau einmal in die Datenbank.
3. Jedes Modul führt seine Migration aus. Jede Migrationsdatei wird mit Prüfsumme in `rm_migrations` vermerkt und nie zweimal ausgeführt. Scheitert eine, meldet das Modul `Migration fehlgeschlagen - Modul bleibt gesperrt` und lehnt alle Anfragen mit `not_ready` ab.
4. Nach 90 Sekunden läuft der **Selbsttest** einmal und schreibt nur Warnungen und Fehler in die Konsole (`Config.SelfCheck` in `rm_core_bridge/config.lua`).

### Selbsttest `rmcheck`

```
rmcheck                    # Hinweise, Warnungen, Fehler
rmcheck voll               # zusaetzlich alle bestandenen Pruefungen
rmcheck datenbank rechte   # nur bestimmte Bereiche
```

Im Spiel steht derselbe Befehl als `/rmcheck` zur Verfügung (ACE `rm.admin`, Ausgabe in der F8-Konsole, 15 Sekunden Abstand). Er liest nur und ändert nichts.

| Bereich | prüft |
|---|---|
| `plattform` | `gamename rdr3`, OneSync, Lua 5.4, Bridge bereit, VORP erkannt und Version, `steam_webApiKey`, `inventory:framework`, `inventory:target`, Doppelsteuerung von Wetter/Zeit mit weathersync |
| `ressourcen` | oxmysql, ox_lib, ox_inventory, ox_target; `vorp_inventory` oder `rsg-inventory` daneben; VORP-Skripte, die doppelt arbeiten (zweites Gehalt, zweite Bank …, siehe [VORP.md](VORP.md)); jedes RM-Modul gestartet, bereit, harte Abhängigkeiten da; entfallende weiche Verknüpfungen; fremde `rm_`-Ressourcen |
| `datenbank` | Verbindung, Version (CHECK-fähig), Antwortzeit, Zeichensatz, Uhrzeit-Abweichung, Transaktionen, `root`/leeres Passwort, jede Migration angewendet und unverändert |
| `geheimnisse` | beide Convars gesetzt, nicht der Platzhalter, nicht gleich; Siegel geladen (Werte werden nie ausgegeben) |
| `items` | jedes Item, das ein gestartetes Modul nennt, existiert in ox_inventory; benutzbare Items haben ihre Verknüpfung (`server.export`) |
| `rechte` | Register der Rechte; Rechte, die bestehende Server nachtragen müssen; Berufe mit unbekannten Rechten; Banden ohne Vorlagenrechte |
| `abgaben` | jede Abgabeart der Module (`sales`, `trade`, `amusement`, `market`, `auction` …) gibt es in rm_government |
| `ace` | `group.admin` hat `rm.admin`; **kein** Admin-Recht an `builtin.everyone` |

Die Paketdaten des Selbsttests (Reihenfolge, Abhängigkeiten, Migrationen, Items, Abgaben) erzeugt `lua5.4 tools/gen_selfcheck_data.lua` aus dem Code. Ein Test schlägt fehl, wenn sie veraltet sind.

## Admin einrichten

```
add_ace group.admin rm.admin allow
add_ace group.jobadmin rm.jobcreator allow
add_ace group.admin rm.legacy.admin allow
add_principal identifier.license:<LIZENZ DES ADMINS> group.admin
```

| ACE | erlaubt |
|---|---|
| `rm.admin` | alle Admin-Befehle und Admin-Callbacks des Pakets, `/rmcheck` |
| `rm.jobcreator` | nur den Job-Creator-Editor (`/jobadmin`), Import/Export, Rollback |
| `rm.legacy.admin` | nur `legacy_declare`/`legacy_revoke` (Todeserklärung und Widerruf); `rm.admin` genügt ebenfalls |

Admin-Befehle: `rmcheck`, `/jobadmin`, `/saison [jahreszeit]` (nur wenn `Config.Season.Mode` nicht `cycle` ist), `/wetter <region> <TYP>`, `/kasse [stadt] [cent]`, `/rmgeld <id> <cent> [cash|gold]`, `/saisonereignis`, `/rausch`, `legacy_declare`, `legacy_revoke`. Jeder Admin-Befehl mit Wirkung landet im Audit-Protokoll (`rm_audit_log`). Ab Schwere 2, etwa bei `/rmgeld`, erscheint er auch in der Konsole. Die Befehle für Spieler stehen in der [README](../README.md#schnellstart).

Danach im Spiel `/jobadmin` öffnen: Berufe prüfen, Gehälter und Zonen anpassen, die ersten Mitglieder einsetzen (Sheriff, Doktor, Bürgermeisteramt). Rechte vergibt immer der Job-Creator. Kein Modul prüft Jobnamen direkt.

## Bestehende Server

**Umstieg von einem VORP-Server** mit vorhandenen Charakteren: Erst die Schritte in [VORP.md](VORP.md#umstieg-eines-bestehenden-vorp-servers) durchgehen. Der Job-Creator spiegelt seinen Beruf nach VORP. Ohne Übernahme (`rmvorpjobs`) stünde jeder Charakter nach dem ersten Login auf `unemployed`. Bankguthaben aus `vorp_banking` zahlt `rmvorpbank` als Bargeld aus. Inventare übernimmt `convertinventory vorp`.

Wer das Paket in Etappen eingespielt hat oder eine ältere Datenbank weiterführt:

- **Neue Berufe** legt der Job-Creator beim Start selbst an (`PresetLateSeed`), ebenso neue Rivalitätsquoten (`PresetLateRules`). Vorhandene Berufe überschreibt er nie.
- **Neue Rechte für vorhandene Berufe** trägt der Admin im Editor (`/jobadmin`) nach. Der Selbsttest (`rmcheck rechte`) zeigt jedes fehlende:

| Beruf | Rang | Recht | Modul |
|---|---|---|---|
| `sheriff` | 2 | `law.tunnel_seal`, `law.identify_alias` | rm_smuggler_tunnels, rm_aliases |
| `marshal` | 0 | `law.tunnel_seal`, `law.identify_alias`, `ballistics.register` | rm_smuggler_tunnels, rm_aliases, rm_ballistics |
| `customs` | 1 | `law.tunnel_seal` | rm_smuggler_tunnels |
| `tax_collector` | 1 | `economy.audit_company` | rm_laundering |
| `sheriff` | 1 | `hunt.warden` | rm_hunting_tanning |
| `marshal` | 0 | `hunt.warden` | rm_hunting_tanning |
| `sheriff` | 0 | `market.inspect` | rm_player_markets |
| `mayor_office` | 0 | `archive.write_official` | rm_archives |

- **Banden**, die vor Teil 5 angelegt wurden, haben die Rechte der Vorlage `tpl_gang` nicht (`crime.rob_store`, `crime.rob_bank`, `gang.turf_war`, `smuggle.tunnel_build`, `launder.operate`). Der Selbsttest nennt sie als Hinweis, weil ein Server Banden auch absichtlich beschränken kann.
- Ohne diese Rechte lehnen die Module mit `no_capability` ab, es entsteht kein Schaden.

## Items und Bilder

- Die RM-Items stehen in `resources/[ox]/ox_inventory/data/items.lua`. Wer ein eigenes ox_inventory nutzt, übernimmt sie von dort. `rmcheck items` listet jedes fehlende Item je Modul.
- Benutzbare Items (Marktstand-Kit, Tagebuch, Memoiren) brauchen `server = { export = 'rm_….fn' }`. Ohne die Verknüpfung passiert beim Benutzen nichts.
- Item-Bilder liegen **nicht** bei. ox_inventory sucht `web/images/<itemname>.png` und zeigt sonst einen Platzhalter. Eigene oder lizenzierte Bilder dort ablegen.
- `money` und `gold` zeigt ox_inventory nur gespiegelt an, der Stand liegt in VORP. RM-Module buchen Geld nur über die Konten-API. Der Inventar-Adapter der Bridge lehnt sie als Item ab (`use_money_api`).

## Anpassen

- Alle Einstellungen stehen in der `config.lua` des jeweiligen Moduls. Geldbeträge sind Cent (`100` = $1,00).
- Koordinaten, Wegpunkte, Tür-Hashes, Modelle, Props, Szenarien, Animationen und Blip-Sprites sind **Richtwerte**. Sie müssen auf der eigenen Karte geprüft werden. Sperrzonen des Marktes (Gleise, Banken, Sheriffbüros, Gefängnis) gehören dazu.
- Für die Jagd muss das native Häuten des Spiels abgeschaltet sein.
- Steuersätze ändert der Beruf mit dem passenden Recht im Spiel in der Amtsstube, mit Gegenzeichnung, Unter- und Obergrenze, größter Schrittweite und Wartezeit je Abgabe aus `rm_government/config.lua`.
- Angewendete Migrationsdateien (`sql/001_*.sql`) nie ändern. Änderungen gehören in eine neue Datei (`002_*.sql`), die das Modul in seinem `RM.RunMigrations`-Aufruf zusätzlich nennt. Der Selbsttest meldet veränderte Dateien.

## Update

1. Datenbank sichern (siehe unten) und den Server stoppen.
2. Neue Ressourcen über die alten kopieren. Eigene Änderungen an `config.lua` vorher sichern und danach vergleichen.
3. Starten. Neue Migrationen laufen automatisch, alte werden übersprungen.
4. `rmcheck voll` lesen: neue Rechte für vorhandene Berufe nachtragen, fehlende Items übernehmen.
5. Die Geheimnisse bleiben, wie sie sind. Ein Update ändert sie nie.

Seit Teil 10 lehnt das Paket schwache Siegel-Geheimnisse ab (Platzhalter, Wörter wie `secret`/`geheim`, zu wenig verschiedene Zeichen). Wer bisher so einen Wert gesetzt hat, sieht beim Start einen Fehler. Vor dem Live-Start einen neuen, zufälligen Wert setzen. Danach sind die mit dem alten Wert gesiegelten Testdokumente ungültig.

## Sicherung

```bash
mysqldump --single-transaction --routines --triggers -u matris -p matrisv > matrisv_$(date +%F).sql
```

- Immer die **ganze** Datenbank sichern und zurückspielen. Konten, Treuhand, Lager und Protokolle hängen zusammen. Eine Teilwiederherstellung erzeugt Geld oder Items doppelt.
- Ohne Convar-Geheimnisse liegt das Siegel in `rm_kv`. Sicherungen dann wie Passwörter behandeln.
- Vor dem Zurückspielen den Server stoppen. Laufende Saal-Auktionen, offene Wetten und Spielrunden erstattet der nächste Start aus der Datenbank.

## Leistung

- Kein Modul hält eine Dauer-Schleife mit `Wait(0)`. Bild-für-Bild-Schleifen laufen nur in aktiven Zuständen: offene Zustimmungsabfrage, gefesselt, Knochenbruch, laufende Behandlung, totes Tier in Reichweite, Platzieren eines Marktstands, Führerstand, eigenes Rennen, Bühnenlicht in Sichtweite. Interaktionspunkte schlafen adaptiv nach Abstand.
- State-Sync nur bei Änderung: Zustände wie Marktstand-Blips (`GlobalState.rm_markets`) setzt der Server nur, wenn sich etwas ändert. Clients fragen nicht im Takt nach.
- Protokolle und Buchungsjournale schreiben gebündelt (`RM.CreateBatchWriter`, Audit alle 5 s).
- Richtwert im Betrieb: Jede RM-Ressource sollte im `resmon` im Leerlauf nahe 0,00 ms Client-Zeit liegen. Ausreißer zuerst bei aktiven Zuständen suchen.
- Eine Datenbank mit über 250 ms Antwortzeit für eine leere Abfrage bremst jede Buchung. Der Selbsttest warnt davor.

## Fehlerbehebung

| Meldung oder Symptom | Ursache | Abhilfe |
|---|---|---|
| `Bereit. Framework-Adapter: standalone`, obwohl VORP läuft | `vorp_core` startet nach der Bridge | `ensure vorp_core` vor `ensure rm_core_bridge` |
| Modul antwortet mit `not_ready` | Migration gescheitert oder Bridge nicht bereit | Konsole beim Start lesen, `rmcheck datenbank` |
| `no_capability` bei Sheriff, Marshal, Amtsstube | Recht fehlt am vorhandenen Beruf | `rmcheck rechte`, im Editor nachtragen |
| Dokumente gelten plötzlich als gefälscht | `rm_document_secret` geändert oder Datenbank ohne `rm_kv` zurückgespielt | alten Wert wieder setzen bzw. vollständige Sicherung |
| `Convar rm_document_secret wird ignoriert` (bzw. `rm_ballistics_secret`) | Platzhalter oder schwacher Wert | `openssl rand -hex 32`, neu setzen |
| Doppelte Inventare, verschwundene Items | `vorp_inventory` läuft neben ox_inventory | `vorp_inventory` nicht starten |
| `inventory_not_running` | ox_inventory gestoppt oder startet nach den Modulen | Startreihenfolge, `rmcheck ressourcen` |
| Item lässt sich nicht benutzen | eigenes items.lua ohne `server.export` | Eintrag aus dem Paket übernehmen, `rmcheck items` |
| Fristen laufen zu früh oder zu spät ab | Server- und Datenbankuhr weichen ab | NTP auf beiden Rechnern |
| `Dieser Charakter ist bereits online.` | zweite Sitzung mit demselben Charakter | gewollt (Schutz gegen Dupes), alte Sitzung beenden |
| Maus bleibt nach einer Oberfläche sichtbar | Ressource während offener NUI neu gestartet | ESC drücken; beim Stopp gibt die Bridge den Fokus selbst frei |
| Wetter oder Zeit springen | weathersync und Bridge steuern beide | `Config.Weather.ApplyToClients` und `Config.Time.SyncClients` auf `false` lassen |
| Zahlung an einen abwesenden Charakter fehlt zunächst (VORP) | gewollt: VORP hält alle Charaktere eines Spielers im Speicher, die Bridge merkt die Gutschrift in `rm_money_pending` vor | Sie wird bei der nächsten Charakterwahl gebucht, der Spieler bekommt einen Hinweis mit der Summe. |
| Job springt nach `vorp_admin` oder einem anderen Skript zurück | Job-Wächter der Bridge (`security/framework_job_overridden` im Audit) | Berufe über `/jobadmin` vergeben; abschalten mit `Config.Vorp.RevertForeignJobChanges = false` |
| Spieler wird beim Verbinden abgewiesen (VORP) | keine Steam-Kennung | Steam beim Spieler starten, `steam_webApiKey` setzen |
| Ärzte bekommen doppelt Gehalt | `vorp_paycheck` läuft neben dem Job-Creator | `vorp_paycheck` nicht starten (`rmcheck ressourcen` warnt) |

## Abnahme

Nach der Installation den [Gesamt-Testplan](TESTPLAN_GESAMT.md) abarbeiten: automatische Tests, Rauchtest nach der Installation, modulübergreifende Abläufe und die Exploit-Tests zu allen geforderten Themen. Die Einzelheiten je Modul stehen in den Testplänen der Teile 1 bis 9.
