# ms_police

Polizeijob ohne F6-Menü. Alles läuft über Items, die Taschenlampe und `ox_target`.

Braucht `es_extended`, `ox_lib`, `ox_target`, `ox_inventory`, `oxmysql` und OneSync.

## Einbau

1. Ordner `ms_police` nach `resources/[polizei]` kopieren.
2. In der `server.cfg` nach `ox_inventory` und `ox_target` eintragen:

   ```cfg
   ensure ms_police
   ```
3. Drei Items fehlen noch. In `ox_inventory/data/items.lua` ergänzen:

   ```lua
   ['gsr_test'] = { label = 'Schmauchspurentest', weight = 50, stack = true, close = true },
   ['cleaning_cloth'] = { label = 'Putzlappen', weight = 50, stack = true, close = true },
   ['cone'] = { label = 'Leitkegel', weight = 100, stack = true, close = true },
   ```
   `cone` steht schon in den Polizeishops, das Item dazu gibt es aber noch nicht.
4. In `ox_inventory/data/shops.lua` bei den Polizeishops ergänzen:

   ```lua
   { name = 'evidence_bag', price = 5 },
   { name = 'gsr_test', price = 25 },
   { name = 'police_raidram', price = 500 },
   ```
   Putzlappen und Bleiche für alle, zum Beispiel im 24/7:

   ```lua
   { name = 'cleaning_cloth', price = 10 },
   { name = 'bleach', price = 40 },
   ```
5. ElectronAC: Oben in die `fxmanifest.lua` dieselben ElectronAC-Zeilen setzen wie in den anderen Scripts auf dem Server.
6. Server neu starten.

Die Tabellen legt das Script selbst an.

## Bedienung

| Was | Wie |
|---|---|
| Dienstfahrzeug holen | NPC an der Garage mit `ox_target` anklicken |
| Einparken | am Steuer auf den blauen Kreis fahren, **E** |
| Nagelband auslegen | Item `spike_strips` benutzen (ohne Waffe in der Hand), es liegt in Blickrichtung |
| Nagelband einrollen | mit `ox_target` anklicken |
| Schild hoch / runter | Item `metal_riot_shield` oder `glass_riot_shield` benutzen |
| Spuren suchen | `WEAPON_FLASHLIGHT` in die Hand nehmen |
| Spur sichern | nah heran, **E** (braucht einen leeren `evidence_bag`) |
| Spuren auswerten | im Labor mit `ox_target` „Spuren auswerten“ |
| Fingerabdruck und DNA einer Person aufnehmen | Item `fingerprint_scanner` benutzen, nimmt die nächste Person |
| Auf Schmauchspuren testen | Item `gsr_test` benutzen, nimmt die nächste Person |
| Alkoholtest | Item `breathalyzer` benutzen, nimmt die nächste Person |
| Absperrung, Kegel, Scheinwerfer aufstellen | Item `barrier`, `cone` oder `worklight` benutzen |
| wieder abbauen | mit `ox_target` anklicken |
| Tür auframmen | Item `police_raidram` vor der verschlossenen Tür benutzen |
| Tatort reinigen (jeder) | Item `cleaning_cloth` oder `bleach` benutzen |

## Spuren

| Spur | Entsteht | Das Labor verrät |
|---|---|---|
| Patronenhülsen | beim Schießen, Revolver werfen keine aus | Ballistik-Code, bei registrierten Waffen Nummer und Halter |
| Einschusslöcher | wo die Kugel eine Wand oder ein Fahrzeug trifft, auch bei Revolvern | Kaliber und Ballistik-Code, also auch Treffer zu Hülsen und Waffen |
| Blut | bei Treffern, danach 25 Sekunden Tropfspur, beim Tod eine Lache | DNA-Code |
| Abdruck an Waffen | wer sie in der Hand hatte | Fingerabdruck-Codes und Ballistik |
| Abdruck am Auto | an der Tür des benutzten Sitzes, am Kofferraum | Fingerabdruck-Codes |
| Abdruck an Gegenständen | Geldautomat, Kasse, Tresor, Lager, Müllcontainer | Fingerabdruck-Codes |

- **Reinigen:** Der Putzlappen wischt im Umkreis von 2 m Blut und Abdrücke weg, Bleiche im Umkreis von 4,5 m und dazu den Schmauch
  an den eigenen Händen. Das gilt auch für das Auto daneben, die eigenen Waffen und Waffen am Boden. Hülsen und Projektile bleiben.
  Ob überhaupt etwas da war, erfährt der Täter nicht. `rag` benutzt das Script nicht, der Lappen bleibt frei für Graffiti.
- **Schmauchspuren** bleiben 45 Minuten nach dem letzten Schuss an den Händen, im ersten Drittel deutlich, danach schwach.
  Fünf Sekunden Schwimmen wäscht sie ab.
- **Handschuhe** verhindern Fingerabdrücke. Welche Arme als nackt gelten, steht in `Config.BareHands`.
- **Namen** nennt das Labor nur, wenn die Person vorher mit dem Scanner erfasst wurde. Sonst steht dort nur der Code.
  Alte Beutel lassen sich jederzeit neu mit der Kartei abgleichen.
- Gleiche Codes in mehreren Beweisen verknüpft das Labor von selbst („auch in B-00012“).
- Eine Waffe am Boden zeigt ihre Abdrücke unter der Taschenlampe. Wer sie ohne Handschuhe in die Hand nimmt, hinterlässt eigene.
- Abdrücke an Waffen und gesicherte Beweise überstehen einen Neustart, Spuren in der Welt nicht.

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
```

## Neue Garage

Im Spiel hinstellen oder ins Auto setzen, `/polpos` eingeben (nur `group.admin`). Die `vec4` liegt dann in der Zwischenablage.
Eine Vorlage steht in der `config.lua` unter `Config.Garages`.

## Test ohne Spiel

```bash
lua5.4 tools/ms_police/test.lua
```
