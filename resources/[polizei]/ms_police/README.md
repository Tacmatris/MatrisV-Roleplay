# ms_police

Polizeijob ohne F6-Menü. Alles läuft über Items, die Taschenlampe und `ox_target`.

Braucht `es_extended`, `ox_lib`, `ox_target`, `ox_inventory`, `oxmysql` und OneSync.

## Einbau

1. Ordner `ms_police` nach `resources/[polizei]` kopieren.
2. In der `server.cfg` nach `ox_inventory` und `ox_target` eintragen:

   ```cfg
   ensure ms_police
   ```
3. Diese Items fehlen noch. In `ox_inventory/data/items.lua` ergänzen:

   ```lua
   ['gsr_test'] = { label = 'Schmauchspurentest', weight = 50, stack = true, close = true, client = { image = 'nui://ms_police/web/items/gsr_test.png' } },
   ['cleaning_cloth'] = { label = 'Putzlappen', weight = 50, stack = true, close = true, client = { image = 'nui://ms_police/web/items/cleaning_cloth.png' } },
   ['wheel_clamp'] = { label = 'Parkkralle', weight = 3000, stack = true, close = true, client = { image = 'nui://ms_police/web/items/wheel_clamp.png' } },
   ['flashbang'] = { label = 'Blendgranate', weight = 400, stack = true, close = true, client = { image = 'nui://ms_police/web/items/flashbang.png' } },
   ['door_camera'] = { label = 'Tür-Kamera', weight = 500, stack = true, close = true, client = { image = 'nui://ms_police/web/items/door_camera.png' } },
   ['cone'] = { label = 'Leitkegel', weight = 100, stack = true, close = true, client = { image = 'nui://ms_police/web/items/cone.png' } },
   ['cone_big'] = { label = 'Großer Leitkegel', weight = 300, stack = true, close = true, client = { image = 'nui://ms_police/web/items/cone_big.png' } },
   ['road_pole'] = { label = 'Leitpfosten', weight = 200, stack = true, close = true, client = { image = 'nui://ms_police/web/items/road_pole.png' } },
   ['warning_light'] = { label = 'Warnleuchte', weight = 300, stack = true, close = true, client = { image = 'nui://ms_police/web/items/warning_light.png' } },
   ['barrier_road'] = { label = 'Straßensperre', weight = 2000, stack = true, close = true, client = { image = 'nui://ms_police/web/items/barrier_road.png' } },
   ['barrier_arrow'] = { label = 'Pfeilsperre', weight = 2500, stack = true, close = true, client = { image = 'nui://ms_police/web/items/barrier_arrow.png' } },
   ['barrier_water'] = { label = 'Kunststoffsperre', weight = 3000, stack = true, close = true, client = { image = 'nui://ms_police/web/items/barrier_water.png' } },
   ['barrier_concrete'] = { label = 'Betonsperre', weight = 8000, stack = true, close = true, client = { image = 'nui://ms_police/web/items/barrier_concrete.png' } },
   ['flare'] = { label = 'Warnfackel', weight = 200, stack = true, close = true, client = { image = 'nui://ms_police/web/items/flare.png' } },
   ```
   `cone` steht schon in den Polizeishops, das Item dazu gibt es aber noch nicht.
   Die Hundepfeife `k9_whistle` und der Blitzer `speed_camera` sind schon da. Fehlt ein Item, meldet ms_police das beim Start in der Konsole.
4. In `ox_inventory/data/shops.lua` bei den Polizeishops ergänzen:

   ```lua
   { name = 'evidence_bag', price = 5 },
   { name = 'gsr_test', price = 25 },
   { name = 'police_raidram', price = 500 },
   { name = 'k9_whistle', price = 50 },
   { name = 'wheel_clamp', price = 150 },
   { name = 'flashbang', price = 200 },
   { name = 'door_camera', price = 400 },
   { name = 'speed_camera', price = 10 },
   { name = 'cone_big', price = 20 },
   { name = 'road_pole', price = 15 },
   { name = 'warning_light', price = 25 },
   { name = 'barrier_road', price = 60 },
   { name = 'barrier_arrow', price = 80 },
   { name = 'barrier_water', price = 70 },
   { name = 'barrier_concrete', price = 150 },
   { name = 'flare', price = 20 },
   ```
   Putzlappen und Bleiche für alle, zum Beispiel im 24/7:

   ```lua
   { name = 'cleaning_cloth', price = 10 },
   { name = 'bleach', price = 40 },
   ```
5. Für die Schlüssel des ganzen Jobs `ms_carkeys` durch die mitgelieferte Version 2.1.0 ersetzen. Mit der alten bekommt nur der Fahrer einen Schlüssel.
   Eigene Änderungen an deren `config.lua` vorher sichern.
6. Jeder Job braucht eine Firmenkasse `society_<job>`, damit bezahlte Rechnungen ankommen und er Fahrzeuge kaufen kann. Fehlt eine, steht beim Start
   der fertige SQL-Befehl in der Konsole.
7. ElectronAC: Oben in die `fxmanifest.lua` dieselben ElectronAC-Zeilen setzen wie in den anderen Scripts auf dem Server.
8. Server neu starten.

Die Tabellen legt das Script selbst an.

## Bedienung

| Was | Wie |
|---|---|
| Dienstfahrzeug holen | NPC an der Garage mit `ox_target` anklicken |
| Dienstfahrzeuge kaufen, umbenennen, verkaufen | dort unter „Fahrzeug kaufen“ und „Fuhrpark verwalten“ (nur die Leitung) |
| Auf- und abschließen | Fahrzeug mit `ox_target` anklicken oder den Schlüsselbund benutzen |
| Einparken | am Steuer auf den blauen Kreis fahren, **E** |
| Nagelband auslegen | Item `spike_strips` benutzen (ohne Waffe in der Hand), es liegt in Blickrichtung |
| Nagelband einrollen | mit `ox_target` anklicken |
| Schild hoch / runter | Item `metal_riot_shield` oder `glass_riot_shield` benutzen |
| Mit Schild schießen | Pistole, Taser oder Schlagwaffe wie gewohnt ziehen, zielen und schießen. Der Schild bleibt links, die Waffe rechts |
| Spuren suchen | `WEAPON_FLASHLIGHT` in die Hand nehmen |
| Spur sichern | nah heran, **E** (braucht einen leeren `evidence_bag`) |
| Spuren auswerten | im Labor mit `ox_target` „Spuren auswerten“ |
| Fingerabdruck und DNA einer Person aufnehmen | mit `fingerprint_scanner` im Inventar die Person mit `ox_target` anklicken, oder das Item benutzen (nimmt die nächste Person) |
| Auf Schmauchspuren testen | genauso mit `gsr_test` |
| Alkoholtest | genauso mit `breathalyzer` |
| Absperrungen aufstellen | Item benutzen, mit Vorschau platzieren: **E** setzen, Mausrad oder Pfeiltasten drehen, Rücktaste fertig |
| Absperrung oder Fackel aufheben | mit `ox_target` anklicken, „aufheben“. Das Item kommt zurück |
| Tür auframmen | Item `police_raidram` vor der verschlossenen Tür benutzen |
| Spürhund rufen / wegschicken | Item `k9_whistle` benutzen |
| Spürhund ansetzen | Fahrzeug oder Person mit `ox_target` anklicken, „Spürhund ansetzen“ |
| Parkkralle anlegen | Item `wheel_clamp` am stehenden Fahrzeug benutzen |
| Parkkralle lösen, abschleppen lassen | Fahrzeug mit Kralle mit `ox_target` anklicken |
| Blitzer aufstellen | Item `speed_camera` benutzen, erlaubtes Tempo eingeben, er misst in Blickrichtung |
| Messungen ansehen, Blitzer abbauen | Blitzer mit `ox_target` anklicken |
| Blendgranate werfen | Item `flashbang` benutzen (ohne Waffe in der Hand), sie fliegt in Blickrichtung |
| Unter der Tür durchschauen | Item `door_camera` vor der Tür benutzen, Maus zum Umsehen, **E** beendet |
| Tatort reinigen (jeder) | Item `cleaning_cloth` oder `bleach` benutzen |

## Fuhrpark

- **Kaufen:** Ein Job startet ohne Fahrzeuge. Die Leitung kauft sie an der Garage, die Fraktionskasse zahlt den Preis aus `Config.Garages` oder dem
  `/policecreator`. Danach gehören sie dem Job. Preis 0 heißt kostenlos, angeschafft werden müssen sie trotzdem einmal.
- **Wer kaufen darf:** Ränge mit dem Namen `boss` und der höchste Rang. Ein anderer Rang geht im `/policecreator` beim Job unter „Dienstfahrzeuge kaufen“.
- **Fraktionskasse:** Hat der Job eine Kasse in `ms_frakkonto` (ab 2.3.0), zahlt die. Sonst zahlt die Firmenkasse `society_<job>` aus `esx_addonaccount`.
  Fest einstellen lässt sich das mit `Config.Fleet.treasury`. Fehlt einem Job die Firmenkasse, einmal in der Datenbank ausführen und den Server neu starten:

  ```sql
  INSERT INTO addon_account (name, label, shared) VALUES ('society_lssd', 'LSSD', 1);
  ```
- **Schlüssel:** Alle im Dienst können die Fahrzeuge ihres Jobs auf- und abschließen und starten, ohne eigenes Item. Dietrich und Kurzschließen gehen
  daran nicht (`Config.JobVehicles` in `ms_carkeys`). Jobs aus `Config.AllAccessJobs` in `ms_carkeys`, ab Werk `hls`, kommen in jedes Fahrzeug.
- **Tuning:** Motor, Anbauteile, Lack, Felgen, Neon, Scheiben, Livery und Extras werden gespeichert, sobald sich am Steuer etwas ändert, beim Aussteigen
  und beim Einparken. Schaden, Schmutz und Tank nicht: Aus der Garage kommt das Fahrzeug repariert und vollgetankt.
- **Verloren oder abgeschleppt:** Es steht danach wieder in der Garage. Nach einem Neustart des Servers auch.
- **Verkaufen** bringt die Hälfte des Kaufpreises in die Kasse zurück (`Config.Fleet.sellShare`).
- Garagen mit `jg = …` öffnen die Garage von jg. Dort gelten Kauf, Schlüssel und Tuning von jg, nicht dieser Fuhrpark.

## Spuren

| Spur | Entsteht | Das Labor verrät |
|---|---|---|
| Patronenhülsen | beim Schießen, Revolver werfen keine aus | Ballistik-Code, bei registrierten Waffen Nummer und Halter |
| Einschusslöcher | wo die Kugel eine Wand oder ein Fahrzeug trifft, auch bei Revolvern | Kaliber und Ballistik-Code, also auch Treffer zu Hülsen und Waffen |
| Blut | bei Treffern, danach 25 Sekunden Tropfspur, beim Tod eine Lache | DNA-Code |
| Abdruck an Waffen | wer sie in der Hand hatte | Fingerabdruck-Codes und Ballistik |
| Abdruck am Auto | an der Tür des benutzten Sitzes, am Kofferraum | Fingerabdruck-Codes |
| Schuhabdruck | auf Gras, Sand, Erde, Schlamm und Schnee, nach einem Schuss oder Treffer 40 Sekunden lang überall | Schuhmodell, Farbe und Sohlen-Code |
| Reifenspur | beim Driften, Bremsen und Durchdrehen, auf weichem Boden immer | Reifentyp, Fahrzeugklasse und Profil-Code |
| Abdruck an Gegenständen | Geldautomat, Kasse, Tresor, Lager, Müllcontainer | Fingerabdruck-Codes |

- **Reinigen:** Der Putzlappen wischt im Umkreis von 2 m Blut, Finger- und Schuhabdrücke weg, Bleiche im Umkreis von 4,5 m und dazu den Schmauch
  an den eigenen Händen. Das gilt auch für das Auto daneben, die eigenen Waffen und Waffen am Boden. Hülsen, Projektile und Reifenspuren bleiben.
  Ob überhaupt etwas da war, erfährt der Täter nicht. `rag` benutzt das Script nicht, der Lappen bleibt frei für Graffiti.
- **Schmauchspuren** bleiben 45 Minuten nach dem letzten Schuss an den Händen, im ersten Drittel deutlich, danach schwach.
  Fünf Sekunden Schwimmen wäscht sie ab.
- **Schuhe:** Der Scanner vergleicht auch die Schuhe, die jemand gerade trägt, mit den ausgewerteten Abdrücken. Eigene Namen für
  Schuhmodelle kommen in `Config.Tracks.shoeNames`. Beamte im Dienst hinterlassen keine Schuh- und Reifenspuren.
- **Handschuhe** verhindern Fingerabdrücke. Welche Arme als nackt gelten, steht in `Config.BareHands`.
- **Namen** nennt das Labor nur, wenn die Person vorher mit dem Scanner erfasst wurde. Sonst steht dort nur der Code.
  Alte Beutel lassen sich jederzeit neu mit der Kartei abgleichen.
- Gleiche Codes in mehreren Beweisen verknüpft das Labor von selbst („auch in B-00012“).
- Eine Waffe am Boden zeigt ihre Abdrücke unter der Taschenlampe. Wer sie ohne Handschuhe in die Hand nimmt, hinterlässt eigene.
- Abdrücke an Waffen und gesicherte Beweise überstehen einen Neustart, Spuren in der Welt nicht.

## Absperrungen

Elf Sorten: `flare`, `barrier`, `cone`, `cone_big`, `road_pole`, `worklight`, `warning_light`, `barrier_road`, `barrier_arrow`, `barrier_water` und
`barrier_concrete`. Nach dem Setzen geht es gleich mit dem nächsten Stück weiter, solange noch eins im Inventar ist. Ein Beamter darf 30 Stück
stehen haben, nach zwei Stunden verschwinden sie. Weitere Sorten: in `Config.Props.items` eine Zeile mit Modell ergänzen und das Item anlegen.

Aufheben geht mit `ox_target`, bei dünnen und kleinen Teilen reicht der Blick knapp daneben. Das darf jeder Beamte im Dienst.

Die Warnfackel `flare` brennt 20 Minuten mit Funken, Rauch und rotem Licht und verschwindet dann. Dauer: `lifetime` bei `flare` in
`Config.Props.items`. `WEAPON_FLARE` ist etwas anderes, das ist die Wurffackel von GTA.

## Spürhund

Sucht neun Sekunden und zeigt dann Drogen, Waffen oder beides an, aber nicht welche und wie viel. Er riecht Inventar, Taschen im Inventar,
Kofferraum und Handschuhfach. Steigt der Beamte ein, fährt der Hund unsichtbar mit. Was nach Drogen riecht, steht in `Config.Dog`:
Wörter im Item-Namen (`weed`, `joint`, …), einzelne Items und Ausnahmen.

## Parkkralle und Abschleppen

Das Fahrzeug springt nicht an, bis ein Beamter die Kralle löst. Abschleppen geht nur mit Kralle und ohne Insassen, die Kralle kommt zurück.
Mit `jg-advancedgarages` öffnet sich dessen Formular (Grund, Gebühr, Wartezeit), jg holt das Fahrzeug dann selbst ab. Mit `esx_garage`
steht es danach auf dem Hof Los Santos. Bei jeder anderen Garage verschwindet es nur von der Straße, bis der passende Eintrag in
`Config.Tow.impound` steht.

## jg-advancedgarages

- **Abschleppen** ist ohne Einstellung verbunden. Wer verwahren darf, steht bei jg: Dort alle Polizeijobs eintragen, ab Werk darf es nur
  `police`. Außerdem muss es mindestens einen Verwahrplatz geben. Autos ohne Besitzer verschwinden ohne Formular.
- **Dienstgaragen** laufen weiter über ms_police. Soll eine davon die Jobgarage von jg öffnen, in `Config.Garages` ergänzen:

  ```lua
  jg = { id = 'Name der Garage bei jg', type = 'car' }, -- 'car', 'air' oder 'sea'
  ```
  NPC und Einparkpunkt müssen dann nah an dieser Garage liegen, jg prüft den Abstand.

## Blitzer

Er misst Fahrzeuge, die bis 25 m vor ihm vorbeifahren, und verschwindet nach einer Stunde. Das Bußgeld geht als Rechnung (`esx_billing`,
`ic3d_billing`, Tabelle `billing`) an den Halter, bei Fahrzeugen ohne Halter und bei Firmenwagen an den Fahrer. Beamte im Dienst und der
Rettungsdienst werden nicht geblitzt. Toleranz und feste Blitzer stehen in `Config.SpeedCamera`.

- **Modell:** Das Radargerät auf dem Stativ kommt aus der Resource `BzZz_Pdradar` (Prop von BzZz, liegt nicht in diesem Repo). Sie gehört in die
  `server.cfg` vor `ms_police`. Ohne sie steht dort eine Filmkamera aus dem Spiel. Andere Modelle: `Config.SpeedCamera.model`.
- **Bußgelder:** `/policecreator` → „Bußgelder“ oder `Config.SpeedCamera.fines`. Jede Stufe gilt ab einer Überschreitung (nach Abzug der Toleranz):
  Betrag und ob der Führerschein weg ist. Ohne Anpassung kostet es ab 61 km/h zu viel 1800 $ und den Führerschein.
- **Führerschein:** Gelöscht wird der des Fahrers, nicht der des Halters. Welche Klassen, steht in `Config.SpeedCamera.licences`. Danach muss er die
  Prüfung neu machen.
- **Kasse:** Das Geld geht an den Job, der den Blitzer aufgestellt hat. Bei festen Blitzern wählt man den Job im `/policecreator`.
- **CAD:** Läuft `ms_cad` ab 1.1.0, stehen dort unter „Blitzer“ alle Treffer mit Foto, Kennzeichen und Tempo. Die Behörden bekommen die Meldung
  „Ein Auto fuhr zu schnell [Name des Blitzers]“. Fotos brauchen `screenshot-basic`. Ohne `ms_cad` blitzt ms_police wie bisher.

`matrisv_tablet` hat eigene feste Blitzer. Den mobilen nicht direkt daneben aufstellen, sonst zahlt man zweimal.

## Blendgranate und Tür-Kamera

Die Blendgranate blendet bis 14 m bei freier Sicht, auch Kollegen und den Werfer selbst. Wer wegschaut, ist deutlich kürzer geblendet, hinter einer
Wand hört man nur den Knall. Die Tür-Kamera braucht keine verschlossene Tür und wird nicht verbraucht.

## Alkoholtest

`ms_police` zählt selbst mit, was jemand trinkt: Jedes Getränk mit `status = { drunk = … }` in der `items.lua` hebt den Pegel,
150000 sind 0,45 ‰. Ein voller Pegel (3,0 ‰) ist nach 60 Minuten abgebaut. `esx_status` braucht es dafür nicht.
Nach einem Neustart des Scripts sind alle wieder nüchtern. Grenze und Abbau stehen in `Config.Breathalyzer`.

## Ramme

Öffnet Türen aus `ox_doorlock` und alle Türen, die ein Script über das Türsystem von GTA abschließt. Das zweite gilt für die meisten
Türscripts, einzutragen ist nichts. Solche Türen stehen fünf Minuten offen (`Config.Ram.openTime`) und sind dann wieder zu.
Türen, die nie nachgeben sollen, kommen in `Config.Ram.protected`. Nur wenn ein Script seine Türen anders festhält und die Ramme
„Hier ist keine verschlossene Tür“ meldet, braucht es `Config.Ram.findDoor`.
`police_ram` bleibt frei, das Item ist laut Beschreibung für die Labore gedacht.

## Andere Scripts anbinden (Server)

```lua
exports.ms_police:LeavePrint(source, coords, 'Tresor') -- false, wenn der Spieler Handschuhe trägt
exports.ms_police:LeaveBlood(source, true)             -- true = Lache, sonst Tropfen

AddEventHandler('ms_police:doorRammed', function(source, coords) end)
AddEventHandler('ms_police:vehicleTowed', function(source, plate) end)
AddEventHandler('ms_police:speeding', function(source, plate, speed, limit, amount) end)
```

## Police Creator

`/policecreator` (nur `group.admin`) richtet alles im Spiel ein. Änderungen gelten sofort für alle, ohne Neustart.

- **Jobs:** vorhandene ESX-Jobs als Polizei eintragen, neue Jobs mit Rängen anlegen, Ränge und Gehälter ändern, Kaufrecht für Dienstfahrzeuge
- **Garagen:** neue anlegen oder die vorhandenen bearbeiten: NPC, Stellplätze, Einparkpunkte, Zugriff je Job und Rang, Fahrzeuge mit Preis, Kartensymbol
- **Labore und feste Blitzer**
- **Bußgelder:** ab welcher Überschreitung was zu zahlen ist und wann der Führerschein weg ist

Beim Platzieren zeigt eine Vorschau, wo etwas landet: `E` setzen, Mausrad oder Pfeiltasten drehen, `G` eigene Position nehmen, Rücktaste fertig.
Stellplätze und Einparkpunkte setzt man beliebig viele hintereinander.

Farben, Lackierung und Extras: Fahrzeug so herrichten, wie es sein soll, hineinsetzen und unter „Fahrzeuge“ übernehmen.

Sobald etwas gespeichert ist, gilt der Stand aus der Tabelle `ms_police_setup` (wird automatisch angelegt) statt `Config.Jobs`,
`Config.Garages`, `Config.Lab.locations`, `Config.SpeedCamera.fixed` und `Config.SpeedCamera.fines`. „Auf config.lua zurücksetzen“ kehrt das um.
Alle anderen Einstellungen bleiben in der `config.lua`.

Geänderte Gehälter gelten für Spieler, die gerade online sind, eventuell erst nach dem nächsten Einloggen. Firmenkasse und Bossmenü eines neuen
Jobs legt der Creator nicht an. Ohne Kasse kann der Job nur Fahrzeuge mit Preis 0 anschaffen.

## Test ohne Spiel

```bash
lua5.4 tools/ms_police/test.lua
```
