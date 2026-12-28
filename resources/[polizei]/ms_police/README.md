# ms_police

Polizeijob ohne F6-Menü. Alles läuft über Items, die Taschenlampe und `ox_target`.

Braucht `es_extended`, `ox_lib`, `ox_target`, `ox_inventory`, `oxmysql` und OneSync.

## Einbau

1. Ordner `ms_police` nach `resources/[polizei]` kopieren.
2. In der `server.cfg` nach `ox_inventory` und `ox_target` eintragen:

   ```cfg
   ensure ms_police
   ```
3. Beweisbeutel verkaufen, sonst kommt niemand an welche. In `ox_inventory/data/shops.lua` bei `PoliceArmoury2` ergänzen:

   ```lua
   { name = 'evidence_bag', price = 5 },
   ```
4. ElectronAC: Oben in die `fxmanifest.lua` dieselben ElectronAC-Zeilen setzen wie in den anderen Scripts auf dem Server.
5. Server neu starten.

Die Tabellen legt das Script selbst an. Die `items.lua` bleibt unverändert, alle Items gibt es dort schon.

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

## Spuren

| Spur | Entsteht | Das Labor verrät |
|---|---|---|
| Patronenhülsen | beim Schießen, Revolver werfen keine aus | Ballistik-Code, bei registrierten Waffen Nummer und Halter |
| Blut | bei Treffern, danach 25 Sekunden Tropfspur, beim Tod eine Lache | DNA-Code |
| Abdruck an Waffen | wer sie in der Hand hatte | Fingerabdruck-Codes und Ballistik |
| Abdruck am Auto | an der Tür des benutzten Sitzes, am Kofferraum | Fingerabdruck-Codes |
| Abdruck an Gegenständen | Geldautomat, Kasse, Tresor, Lager, Müllcontainer | Fingerabdruck-Codes |

- **Handschuhe** verhindern Fingerabdrücke. Welche Arme als nackt gelten, steht in `Config.BareHands`.
- **Namen** nennt das Labor nur, wenn die Person vorher mit dem Scanner erfasst wurde. Sonst steht dort nur der Code.
  Alte Beutel lassen sich jederzeit neu mit der Kartei abgleichen.
- Gleiche Codes in mehreren Beweisen verknüpft das Labor von selbst („auch in B-00012“).
- Eine Waffe am Boden zeigt ihre Abdrücke unter der Taschenlampe. Wer sie ohne Handschuhe in die Hand nimmt, hinterlässt eigene.
- Abdrücke an Waffen und gesicherte Beweise überstehen einen Neustart, Spuren in der Welt nicht.

## Andere Scripts anbinden (Server)

```lua
exports.ms_police:LeavePrint(source, coords, 'Tresor') -- false, wenn der Spieler Handschuhe trägt
exports.ms_police:LeaveBlood(source, true)             -- true = Lache, sonst Tropfen
```

## Neue Garage

Im Spiel hinstellen oder ins Auto setzen, `/polpos` eingeben (nur `group.admin`). Die `vec4` liegt dann in der Zwischenablage.
Eine Vorlage steht in der `config.lua` unter `Config.Garages`.

## Test ohne Spiel

```bash
lua5.4 tools/ms_police/test.lua
```
