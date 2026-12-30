# ms_firejob

Feuerwehrjob für FiveM (Lua 5.4): Brände, Pumpen und Schläuche, Drehleiter, Atemschutz, neun Einsatzarten, Brandstiftung mit
Ermittlung, Brandmeldeanlagen, Wachen mit `/stationcreator`, dazu Trage, Rollstuhl und Krücken für Feuerwehr und Rettungsdienst.
Läuft mit ESX, QBCore, Qbox und ohne Framework.

**Braucht:** OneSync, `ox_lib`, `ox_target`, `ox_inventory`. **Nutzt, wenn vorhanden:** `oxmysql` (Fahrzeugkauf,
Einsatzberichte, Laborakte), `ms_frakkonto` oder eine andere Fraktionskasse, `ms_police` (Fingerabdrücke, Labor), `matrisv_tablet`, `ms_carkeys`.

## Installation

1. Die alten Resourcen stoppen und aus der `server.cfg` nehmen: `ms_stretcher`, `ms_stretcherscript`, `ms_wheelchair`, `ms_crutches`,
   `ms_firescript`, `ms_firehose`, `ms_firehosemodels`, `ms_firetools`.
2. `ms_firejob` nach `resources/[feuerwehr]/` legen. Für die eigenen Modelle siehe `ms_firejob_assets/README.md`.
3. Die Items aus `install/items.lua` in `ox_inventory/data/items.lua` einfügen.
4. ESX ohne Job `fire`: `install/esx_job.sql` einspielen.
5. In die `server.cfg`, nach Framework und ox-Resourcen:
   ```cfg
   add_ace resource.ox_lib command.add_ace allow
   ensure ms_firejob_assets
   ensure ms_firejob
   ```
   `add_ace` nur, wenn die Zeile noch fehlt. Damit gibt ox_lib der Gruppe `group.admin` die Befehle unten.
6. Im Spiel `/fwcheck`: listet Modelle und Effekte auf, die es auf dem Server nicht gibt.
7. `/stationcreator` öffnet ein Fenster, bedient wie der `/invcreator`. Links stehen Wachen, Fahrzeuge und Brandmelder.
   Wache anlegen, oben die Zone wählen (Garagen, Ausparkpunkte, Spinde, Alarm-Terminals, Deko), dann:
   - **NPC hinstellen** oder **Neues Prop hinstellen:** Modell in der Liste suchen oder eigenen Namen eintippen, danach im Spiel platzieren.
     `←` `→` anderes Modell, Mausrad dreht (mit `Shift` fein), `↑` `↓` Höhe, `E` hinstellen, `G` auf die eigene Position.
   - **Prop in der Umgebung wählen:** anschauen oder mit `←` `→` durchschalten, `E` nimmt es, `G` stellt eine Kopie davon hin. Auch NPCs lassen sich kopieren.
   - **Nur einen Punkt setzen:** am Boden mit Kreis, an Wänden und auf Möbeln ohne.

   - **Garage einrichten:** erst den Punkt setzen, an dem man sie öffnet, danach nacheinander die Ausparkpunkte. Rücktaste beendet.
     Ausgeparkt wird am nächsten freien Punkt zur Garage.
   - **Fahrzeuge:** Modell aus allen Fahrzeugen vom Server auswählen, auch eigene, dazu Name, Kaufpreis, Rang, Lackierung und auf Wunsch Pumpe mit
     Wasser und Schaummittel. Die Liste gilt für alle Garagen. Unter **Wachen, Garagen** stellt **Fahrzeug einsetzen** eins direkt und ohne
     Bezahlung in die Garage. Bei **Deko** lassen sich geparkte Fahrzeuge ohne Funktion hinstellen.

   Jede Änderung ist sofort gespeichert und bei allen Spielern da. Nach der ersten Änderung an der Fahrzeugliste gilt sie statt
   `Config.Garage.vehicles` aus der `config.lua`.

Vor dem ersten Dienst in der `config.lua` ansehen: `FireJobs`, `Outfits` (Nummern eurer Kleidung), `Vehicles`, `Garage`, `Locations`.
Meldungen bei Unfällen und brennenden Fahrzeugen und die Atemschutzflasche der Kleidung stehen in der `config_meldungen.lua`.
Die Vorschläge an NPCs und Props für den Creator stehen in der `config_creator.lua`.
Unfälle, Kasse, Berichte, Hydranten und Durchsage stehen in der `config_zusatz.lua`. Die Tabellen `ms_firejob_vehicles`,
`ms_firejob_reports` und `ms_firejob_report_crew` legt das Script selbst an.

**Update von 1.0:** Alles ersetzen außer den eigenen `config*.lua` und dem Ordner `data`. In der eigenen `config.lua` bei `Config.Garage.vehicles` den
Kaufpreis ergänzen, zum Beispiel `price = 35000`. Ohne Preis ist ein Fahrzeug kostenlos. Vor dem ersten Dienst kauft die Leitung an der
Garage die Fahrzeuge, bis dahin ist die Halle leer. Wer das nicht will, setzt `Config.Fleet.enabled = false`.

**Update auf 1.4:** Alles ersetzen außer den eigenen `config*.lua` und dem Ordner `data`. Neu ist die `config_meldungen.lua`, sie muss mit.

## Bedienung

| Was | Wie |
| --- | --- |
| Löschen | Heck des Fahrzeugs: **Pumpe bedienen**, dann **C-Leitung abnehmen**. Linke Maus spritzt, `G` wechselt Voll- und Sprühstrahl, `X` rollt auf. Braucht Schlauch und Strahlrohr. |
| Wasser holen | Am Hydranten **Standrohr setzen**, am Fahrzeug **Wasserversorgung anschließen**. Am Ufer **Saugschlauch ins Wasser legen**. |
| Verteiler | Item benutzen, B-Leitung vom Fahrzeug anschließen, zwei C-Leitungen abnehmen |
| Schaum | Am Pumpenbedienstand zumischen. Pflicht bei Fett, Kraftstoff und Chemikalien, Wasser facht Fettbrände an. |
| Elektrobrand | Feuerlöscher. Vollstrahl aus der Nähe gibt einen Stromschlag. |
| Drehleiter | **Drehleiter klarmachen**, **In den Korb steigen**. `W/S` heben, `A/D` drehen, Pfeile ausfahren, `H` Wenderohr, `E` Person aufnehmen, `F` aussteigen |
| Atemschutz | Item benutzen. Die Luft läuft sofort. Bei 55 bar pfeift das Gerät. Flasche wechseln mit `scba_bottle` oder am Spind. |
| Atemschutzüberwachung | Am Löschfahrzeug oder mit dem Item `scba_board`: Tafel mit Druck, Restzeit und Trupp aller Geräte im Funkbereich. Über das Menü Trupps eintragen und den Rückzug befehlen. |
| Totmannwarner | Steckt in jedem Atemschutzgerät. 30 Sekunden ohne Bewegung: Voralarm. 12 Sekunden später heult es, alle im Dienst sehen die Stelle auf der Karte. `J` quittiert, `/mayday` löst sofort aus. Bei Bewusstlosen stellt ihn eine andere Feuerwehrkraft am Körper ab. |
| Unfall | Abstützen, Tür spreizen, versorgen, schneiden, befreien. Jeder Schritt braucht sein Item. |
| Echter Unfall | Wer mit über 90 km/h schwer aufprallt, klemmt im Auto fest, solange Feuerwehr im Dienst ist. Der Alarm kommt von selbst. Abstützen, Tür aufspreizen, Karosserie aufschneiden, herausziehen. Nach 10 Minuten, oder wenn niemand mehr im Dienst ist, befreit man sich mit `X` selbst. Unfälle ab 50 km/h ohne Eingeklemmte kommen als Meldung „Verkehrsunfall“. |
| Echter Brand | Brennt oder explodiert ein Fahrzeug oder eine Zapfsäule, wird daraus ein Brand mit Alarm, solange Feuerwehr im Dienst ist. |
| Fuhrpark | An der **Fahrzeughalle**: ausparken, zurückholen. Die Leitung kauft und verkauft über die Fraktionskasse und ändert Name und Rang. Tuning wird gespeichert. |
| Einsatzberichte | Entstehen von selbst mit Zeiten und Beteiligten. `/einsatzberichte` oder am Alarm-Terminal: Text ergänzen darf, wer dabei war, und die Leitung. `/einsatzstatistik` zeigt Einsätze, Ankunftszeit und Rangliste. |
| Hydrantenkarte | `/hydranten` blendet sie ein. Wer im Dienst an einem Hydranten vorbeikommt, trägt ihn von selbst ein. Die nächsten drei stehen auch in den Einsatzdetails. |
| Durchsage | Nach dem Gong: Löschzug, Stichwort, Priorität. Eigene Stimme: Dateien in `web/voice` ersetzen, Namen behalten. |
| Person retten | **Person tragen**, am Rettungsfahrzeug `E`, oder mit `G` auf eine Trage und in den Rettungswagen |
| Gefahrgut | Sperrzone aufstellen, ABC-Anzug und Atemschutz, messen, abdichten, binden. Danach im Dekon-Zelt sauber machen. |
| Ermittlung | Nach dem Löschen mit Forensik-Koffer und leerem Beweismittelbeutel zum Brandort |
| Einsätze | `/einsatz` oder Melder benutzen: Route, Status, Löschzug wechseln |
| Trage | Item benutzen, **Schieben**, am Heck des Rettungswagens `E`. `X` lässt los. |

| Befehl (Admin) | |
| --- | --- |
| `/stationcreator` | Wachen, Garagen, Fahrzeuge und Brandmeldeanlagen einrichten |
| `/feuer start [art] [größe]`, `/feuer stop`, `/feuer alle` | Brand legen, nächsten Brand löschen, alle löschen |
| `/feuereinsatz <art>` | `fire`, `rescue_fire`, `accident`, `tree`, `oil`, `hazmat`, `cat`, `crane`, `hiker`, `zufall`, `stop` |
| `/unfall [id]` | klemmt dich oder eine andere Person im Auto ein, zum Testen |
| `/fwcheck` | fehlende Modelle und Effekte, dazu die Nummern der Kleidung, die du gerade trägst |

## Für andere Scripts (Server)

```lua
-- Brand legen, zum Beispiel aus einem Housing-Script. Gibt die ID zurück.
local id = exports.ms_firejob:StartFire({ coords = vec3(x, y, z), type = 'normal', size = 5, max = 20, label = 'Wohnung 12', metadata = { house = 12 } })

-- brand = { id, coords, type, label, cause, nodes, damage, started, source, metadata, helpers }
AddEventHandler('ms_firejob:onFireStarted', function(id, brand) end)
AddEventHandler('ms_firejob:onFireSpread', function(id, brand) end)
AddEventHandler('ms_firejob:onFireExtinguished', function(id, brand, grund) end)   -- 'extinguished' | 'burnedOut' | 'stopped'
```

| Export | |
| --- | --- |
| `StartFire`, `StopFire(id)`, `StopAllFires()`, `GetFire(id)`, `GetFires()`, `IsFireNear(coords, radius)` | Brände. `damage` ist die Schadenssumme für Versicherungen. |
| `TriggerAlarm({ title, text, coords, group, prio })`, `CloseAlarm(id)` | Alarmierung. `group`: `A`, `B`, `all` oder leer für die nächste Wache |
| `StartMission(art, coords, label)` | Einsatz starten |
| `IsTrapped(source)`, `FreeTrapped(source)` | eingeklemmte Spieler abfragen und befreien, zum Beispiel aus einem Respawn-Script |
| `RegisterBMA({ label, coords, radius })`, `RemoveBMA(id)`, `TriggerBMA(id, ursache)` | Brandmeldeanlagen |
| `GetOnDutyCount(group)`, `IsFirefighter(source)`, `GetAir(source)`, `GetTruckTank(netId)` | Abfragen |
| `SetCrutch(source, minuten)`, `SetCrutch(source, false)` | Krücken für Krankenhaus-Scripts |
| `GetFingerprintCode(source)` | Abgleich mit `metadata.fingerprint` auf dem Beweismittelbeutel |

Weitere Events: `onCrash(source, netId, coords)`, `onCrashReleased(source, art)`, `onReport(id, bericht)`, `onMayday(source, coords, grund)`, `onAlarm`, `onMissionStarted`, `onMissionEnded`, `onArsonEvidence`, `onBMA`, alle mit `ms_firejob:` davor.

**matrisv_tablet:** Das Tablet nimmt Einsätze für `fire` erst an, wenn der Job dort in `NAMES` und `Config.Base.kinds` steht. Bis dahin
kommen Einsätze über Meldung, Blip und `/einsatz`. Fälle mit Verletzten gehen schon jetzt an den Rettungsdienst.

## Aufbau und Leistung

Der Server rechnet Brände, Tanks, Druck, Atemluft und Einsätze. `server/scope.lua` schickt Einzelheiten nur an Spieler im Umkreis
(`Config.LOD`), alle anderen bekommen höchstens Alarm und Blip. Flammen, Licht, Schläuche und Einsatzobjekte baut jeder Client lokal auf,
sie belasten das Netzwerk nicht. Ohne Einsatz in der Nähe schlafen die Schleifen.

| Ordner | |
| --- | --- |
| `bridge/` | `framework.lua` (ESX, QBCore, Qbox, Standalone) und `inventory.lua`, die einzigen Stellen mit fremden Schnittstellen |
| `server/`, `client/` | je Thema eine Datei, auf beiden Seiten gleich benannt: `fires`, `water`, `ladder`, `gear`, `missions` … |
| `data/hydrants.json` | gefundene Hydranten |
| `web/voice/` | Durchsagen, erzeugt mit [Piper](https://github.com/OHF-Voice/piper1-gpl) und der freien Stimme „Thorsten“ |
| `data/stations.json` | Wachen, Anlagen und Fahrzeugliste, geschrieben vom `/stationcreator`. Die vorige Fassung liegt in `stations.backup.json`. |

Test ohne Spiel, vom Hauptordner aus: `lua5.4 tools/ms_firejob/test.lua 1` (Teile 1 bis 14, 10 und 11 mit einer leeren MariaDB, siehe `tools/ms_firejob/db.lua`).
