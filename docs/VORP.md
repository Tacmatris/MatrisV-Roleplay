# MatrisV Roleplay auf VORP

Das Paket läuft auf VORP. `vorp_core` bleibt das Framework für Konto, Charakter und Geld. Das Inventar übernimmt ox_inventory, die Spielsysteme übernehmen die 40 RM-Ressourcen. Diese Seite sagt, welche VORP-Skripte bleiben, welche raus müssen und wie ein bestehender VORP-Server umsteigt.

Grundlage ist der Code dieser Stände, gelesen und mit Tests nachgestellt, aber **nicht im Spiel getestet**:

| Quelle | Stand |
|---|---|
| `vorp_core` (VORPCORE/vorp_core-lua) | 3.4, Commit `cc7baab` vom 12.12.2026 |
| `vorp_inventory` (VORPCORE/vorp_inventory-v2) | Commit `9574c45` vom 19.12.2026 |
| Offizielles txAdmin-Rezept (VORPCORE/VORP_txAdmin) | Commit `74535e3` vom 12.11.2026: 51 `ensure`-Einträge, davon 36 VORP-Skripte |
| Die 34 übrigen VORP-Skripte des Rezepts | jeweils neuester Stand vom 23.12.2026 |

## Kurzfassung

| Gruppe | Anzahl | Was tun |
|---|---|---|
| [Pflicht](#pflicht) | 6 | starten |
| [Ergänzen das Paket](#ergänzen-das-paket) | 10 | können bleiben |
| [Raus: Konflikt](#raus-konflikt) | 5 | nicht starten (doppeltes Gehalt, doppelte Rechte, doppeltes Inventar) |
| [Raus: das Paket ersetzt es](#raus-das-paket-ersetzt-es) | 9 | nicht starten (zweite Bank, zweite Läden, zweites Pferderegister …) |
| [Eure Wahl](#eure-wahl) | 6 | Überschneidung, kann bewusst bleiben |
| [Fremdressourcen des Rezepts](#fremdressourcen-des-rezepts) | 15 | bleiben |

Der Selbsttest (`rmcheck`) meldet jedes laufende Skript aus den Raus-Listen und aus „Eure Wahl“ mit dem RM-Modul, das die Aufgabe übernimmt.

## Wer macht was

| Bereich | VORP | Paket |
|---|---|---|
| Konto, Charakter erstellen und wählen | `vorp_core`, `vorp_character` | Die Bridge lädt den Charakter beim Ereignis `vorp:SelectedCharacter`. |
| Bargeld und Gold | `vorp_core`, Spalten `characters.money` und `characters.gold`, bleibt die Wahrheit | Die Bridge bucht über `addCurrency`/`removeCurrency`, prüft vorher das Guthaben und schreibt jede Buchung ins Ledger (`rm_money_ledger`). |
| Berufe, Ränge, Dienst, Gehalt | `characters.job`/`jobgrade` werden **gespiegelt** | `rm_job_creator` ist die einzige Quelle. |
| Inventar, Lager, Waffen | entfällt (`vorp_inventory` nicht starten) | ox_inventory mit `provide 'vorp_inventory'` |
| Hunger und Durst | `vorp_metabolism` | Das Paket hat keins. Essen aus ox_inventory meldet seine Werte an `vorp_metabolism`. |
| Benachrichtigungen | `NotifyRightTip`, wenn `Config.Notify.UseFrameworkNotify = true` | sonst die Western-Hinweise des Pakets |

## Die Liste

### Pflicht

| Skript | Warum |
|---|---|
| `vorp_core` | Framework: Konto, Charakter, Geld. Die Bridge erkennt es selbst (`Config.Framework = 'auto'`). |
| `vorp_character` | Charaktererstellung und -auswahl. Ohne `vorp:SelectedCharacter` lädt kein Spieler. |
| `vorp_menu` | Menü-Bibliothek für `vorp_admin`, `vorp_character`, `vorp_walkanim` und andere |
| `vorp_lib` | Bibliothek für `vorp_admin`, `vorp_doorlocks`, `vorp_lootnpcs` und andere |
| `vorp_inputs` | Eingabefelder für `vorp_admin` und `vorp_character` |
| `vorp_progressbar` | Fortschrittsbalken für `vorp_crafting`, `vorp_crawfish`, `vorp_weaponsv2` |

### Ergänzen das Paket

Das Paket hat dafür nichts Eigenes. Alle Inventaraufrufe dieser Skripte bedient ox_inventory (siehe [Inventar](#inventar)).

| Skript | Hinweis |
|---|---|
| `vorp_admin` | Geld geben oder nehmen bucht direkt in VORP, ohne Ledger des Pakets. Einen Job, den es setzt, nimmt die Bridge zurück. Berufe über `/jobadmin` vergeben. |
| `vorp_metabolism` | Hunger und Durst. Vier Items gibt es in beiden Listen (`consumable_chocolate`, `consumable_coffee`, `consumable_peach`, `consumable_pear`): Dort gilt die Wirkung aus `vorp_metabolism`, weil ein per `registerUsableItem` angemeldetes Item ganz vom anmeldenden Skript benutzt wird. |
| `vorp_doorlocks` | Türen öffentlicher Gebäude. Die Rechte prüfen den VORP-Job, also den gespiegelten Schlüssel des Job-Creators. Die Vorlage nutzt `Police`: auf `sheriff`/`marshal` umstellen. `doctor` passt schon. Haustüren aus `rm_housing` nicht eintragen. In der Vorlage liegt keine Tür näher als 3 m an einer davon. |
| `vorp_barbershop` | Friseur |
| `vorp_walkanim` | Gangart speichern |
| `vorp_animations` | Animations-Bibliothek für andere Skripte |
| `vorp_zonenotify` | Ortsnamen beim Betreten |
| `vorp_outlaws` | NPC-Überfälle |
| `vorp_lootnpcs` | NPCs plündern. Geld kommt über VORP, ohne Ledger. |
| `vorp_crawfish` | Krebse fangen |

### Raus: Konflikt

| Skript | Problem | Stattdessen |
|---|---|---|
| `vorp_inventory` | zweites Inventar, Dupes | ox_inventory (stellt den Namen per `provide` selbst) |
| `vorp_paycheck` | **zweites Gehalt**. Der Job-Creator spiegelt seine Berufe nach VORP. Die Vorlage von `vorp_paycheck` bezahlt `doctor` pro Minute im Dienst von `vorp_medic`, und `doctor` ist auch ein Beruf des Pakets. | Gehalt aus `rm_job_creator` |
| `vorp_medic` | Die Vorlage gibt dem Job `doctor` ein zweites Arztmenü (Wiederbeleben, Heilen) an Rechnungen und Verletzungsakte vorbei. Sein Dienst-Status löst das zweite Gehalt in `vorp_paycheck` aus. | `rm_doctor` |
| `vorp_police` | zweites Gefängnis, Fesseln und Alarm. Rechte hängen am VORP-Job statt an den Rechten des Job-Creators. | `rm_law` |
| `vorp_utils` | Laut eigener Anleitung veraltet („DO NOT USE“). Kein Skript des Rezepts braucht es. | – |

### Raus: das Paket ersetzt es

| Skript | Problem neben dem Paket | Stattdessen |
|---|---|---|
| `vorp_banking` | zweite Bank mit eigenen Konten, ohne Ledger und Gebühren | `rm_banking`. Guthaben vorher mit `rmvorpbank` auszahlen ([Umstieg](#umstieg-eines-bestehenden-vorp-servers)). |
| `vorp_stores` | Läden ohne Steueranteil, Bestand und Betriebsläden | `rm_shops` und die ox-Läden |
| `vorp_stables` | zweites Pferderegister. Tierarzt, Zureiter und Konvois kennen nur `rm_stables`. | `rm_stables` |
| `vorp_wildhorse` | Wildpferde verkaufen ohne Tagesquote und Betriebskasse | `rm_wrangler` |
| `vorp_hunting` | Metzger ohne Jagdschein, Schonzeit und Marktsättigung | `rm_hunting_tanning`, Kadaver in `rm_civil_licenses` |
| `vorp_housing` | zweite Hausverwaltung und Türrechte | `rm_housing` |
| `vorp_mailbox` | zweite Post (Telegramme) | `rm_postal_stagecoach` |
| `vorp_postman` | zweiter Postboten-Beruf | `rm_postal_stagecoach` |
| `vorp_billing` | Rechnungen am Akten- und Kassensystem vorbei | Arztrechnungen in `rm_doctor`, Bußgelder in `rm_law` |

### Eure Wahl

Kein Schaden, aber dieselbe Aufgabe zweimal. Der Selbsttest nennt sie als Hinweis.

| Skript | Überschneidung |
|---|---|
| `vorp_fishing` | Angeln überall mit eigenen Ködern, ohne Angelschein und Fangkappe. Das Paket angelt an festen Stellen mit Schein, Köder und Jahreszeit (`rm_civil_licenses`). Wer den Angelschein durchsetzen will, nimmt `vorp_fishing` raus. |
| `vorp_herbs` | Kräuter überall, mit anderen Items als die Sammelstellen in `rm_civil_licenses` |
| `vorp_mining` | freier Bergbau mit Werkzeug neben den Abbaustellen der Minengesellschaft (`rm_economy_jobs`) |
| `vorp_lumberjack` | freies Holzfällen neben den Abbaustellen des Sägewerks (`rm_economy_jobs`) |
| `vorp_crafting` | zweites Handwerkssystem neben `rm_blacksmith`. Seine Job-Sperren nutzen die gespiegelten Schlüssel des Job-Creators. |
| `vorp_weaponsv2` | Waffen anpassen (Gravur, Teile) gibt es im Paket nicht. Der Kauf dort läuft aber ohne Waffenschein und ohne Steueranteil, der ox-Büchsenmacher verlangt beides. |

### Fremdressourcen des Rezepts

Bleiben alle: `mapmanager`, `chat`, `spawnmanager`, `redm-map-one`, `hardcap`, `loadingscreen`, `oxmysql`, `pma-voice`, `weathersync`, `redm-ipls`, `moonshine_interiors`, `female_body_fix`, `PolyZone`, `syn_minigame`, `lockpick`.

- `weathersync` bleibt für Wetter und Uhrzeit. Die Bridge setzt beides nur, wenn `Config.Weather.ApplyToClients` oder `Config.Time.SyncClients` an ist (Vorgabe: aus). Sind beide aktiv, warnt der Selbsttest.
- `lockpick` und `syn_minigame` nutzen VORP-Skripte. `rm_housing` knackt Schlösser mit eigenem Ablauf und dem Item `kit_lockpick`.

### Nicht im Rezept

Andere offizielle VORP-Skripte habe ich nicht im Code geprüft. Der Selbsttest kennt zusätzlich:

- `vorp_bossmanager`: stellt über VORP-Jobs ein und entlässt. Raus, weil die Bridge solche Wechsel zurücknimmt. Stattdessen das Chefmenü des Job-Creators.
- `vorp_saloons`: raus, weil `rm_saloon` den Betrieb übernimmt.

## Inventar

ox_inventory stellt `vorp_inventory` per `provide` bereit und baut **60 der 71** Server-Funktionen von `vorp_inventory-v2` nach, dazu die alte `vorp_inventoryApi()`-Tabelle und die `vorpCore:*`-Ereignisse.

- Es fehlen: `addAllowedContextMenuEvent`, `removeAllowedContextMenuEvent`, `addWeaponComponent`, `addWeaponComponents`, `subWeaponComponent`, `subWeaponComponents`, `deleteCustomInventory`, `setItemDurability`, `subAllItems`, `subAllWeapons`, `updateCustomInventoryItem`. Keines der 34 übrigen VORP-Skripte des Rezepts ruft eine davon auf. Eigene Skripte, die sie nutzen, brauchen eine Anpassung.
- Unterschiede: `item.id` ist der Slot im Inventar. Gewichte kommen in kg wie bei VORP. Eigene Inventare (`registerInventory`) werden ox-Lager, `limit` wird zur Slot-Zahl.
- Bestehende VORP-Inventare übernimmt `convertinventory vorp`, siehe [ox_inventory-Anleitung](../resources/%5Box%5D/ox_inventory/README.md).

## Was im VORP-Adapter geändert wurde

Beim Abgleich mit `vorp_core` 3.4 sind zwei Fehler im Adapter der Bridge aufgefallen. Beide sind behoben und in `tests/test_vorp.lua` nachgestellt.

1. **Offline-Gutschriften gingen verloren.** VORP lädt beim Betreten des Servers **alle** Charaktere eines Spielers in den Speicher (`LoadCharacters`). Später speichert es den gewählten Charakter aus diesem Speicher (`SaveCharacterInDb`). Der Adapter schrieb Geld für einen Charakter, der gerade nicht geladen war, direkt in `characters`. Stand der Spieler in dem Moment im Auswahlbildschirm, überschrieb VORP den Betrag beim nächsten Speichern. Das traf alle Zahlungen an abwesende Charaktere:
   - Auktionserlöse
   - Erbschaften
   - Erstattungen nach einem Neustart
   - Auszahlungen aus Wäsche und Wetten
   - Ähnliches traf Charaktere, deren Spieler gerade spielte, wenn die Bridge neu startete.

   Jetzt merkt die Bridge solche Gutschriften in `rm_money_pending` vor. Sie bucht sie bei der Charakterwahl über `addCurrency` und schreibt erst dann das Ledger. Jede Zeile wird vor der Buchung per `DELETE` beansprucht, zwei Läufe zahlen also nie doppelt. Scheitert die Buchung, kommt die Zeile zurück.
2. **Auswahlbildschirm galt als geladen.** Vor der Charakterwahl liefert VORP für den gespielten Charakter eine leere Tabelle statt `nil`. Startete die Bridge neu, während jemand im Auswahlbildschirm stand, hielt sie ihn für geladen, mit der Charakter-ID `nil`. Jetzt zählt nur ein Charakter mit `charIdentifier`.

Neu hinzugekommen:

- **Job-Wächter.** Setzt ein anderes Skript den VORP-Job an `rm_job_creator` vorbei, etwa `vorp_admin`, `vorp_bossmanager` oder ein eigenes `setJob`, nimmt die Bridge das im nächsten Tick zurück. Sie protokolliert das als `security/framework_job_overridden`. VORP-Skripte und ox_inventory-Gruppen sehen so immer denselben Beruf wie der Job-Creator. Abschalten: `Config.Vorp.RevertForeignJobChanges = false` in `rm_core_bridge/config.lua`.
- **Steam.** `vorp_core` weist jeden ab, der beim Verbinden keine Steam-Kennung hat (`server/whitelist.lua`). Steam muss beim Spieler laufen. Den `steam_webApiKey` braucht VORP laut Änderungsprotokoll von 3.4 für die Steam-Namen. Der Selbsttest meldet einen fehlenden Schlüssel als Hinweis.

## Umstieg eines bestehenden VORP-Servers

Wichtig vorab: Der Job-Creator spiegelt seinen Beruf nach VORP. Wer im Job-Creator keinen Beruf hat, steht nach dem nächsten Login auch in VORP auf `unemployed`. Alte VORP-Jobs deshalb **vor** dem ersten Login übernehmen.

1. Datenbank sichern.
2. `server.cfg` nach der [Vorlage](server.cfg.example) ordnen. Die Skripte aus [Raus: Konflikt](#raus-konflikt) und [Raus: das Paket ersetzt es](#raus-das-paket-ersetzt-es) nicht mehr starten.
3. In `rm_job_creator/config.lua` vorübergehend `Config.MirrorFrameworkJob = false` setzen.
4. Server starten, ohne Spieler hereinzulassen (z. B. Whitelist von VORP an). In der Konsole `rmcheck voll` lesen.
5. Inventare: `convertinventory vorp` (ohne Spieler auf dem Server).
6. Berufe: `rmvorpjobs` zeigt jeden VORP-Job, sein Ziel im Job-Creator und die Rangzuordnung.
   - Jobs ohne Ziel in `Config.VorpJobMap` (`rm_job_creator/config.lua`) eintragen.
   - Danach den Server neu starten und `rmvorpjobs import` ausführen.
   - Übernommen werden nur Charaktere ohne Beruf im Job-Creator. Ein zweiter Lauf überspringt sie.
   - Die Zuordnung ist mit den Jobnamen aus den Vorlagen der VORP-Skripte vorbelegt, etwa `ValSheriff` → `sheriff`, `headdoctor` → `doctor` Rang 3.
7. Bankguthaben: `rmvorpbank` zeigt Konten, Summen und belegte Bankfächer.
   - `rmvorpbank import` zahlt Dollar und Gold als Bargeld aus: an einen gespielten Charakter sofort, sonst bei der nächsten Charakterwahl.
   - Jede Zeile in `bank_users` steht danach auf 0. Ein zweiter Lauf zahlt nichts doppelt.
   - Die Spieler zahlen das Geld danach selbst bei `rm_banking` ein.
   - `vorp_banking` muss dafür gestoppt sein.
8. `Config.MirrorFrameworkJob = true` zurücksetzen, Server neu starten, Spieler hereinlassen.

Nicht übernommen werden:

- Pferde aus `vorp_stables` (Tabelle `stables`)
- Gegenstände in den Bankfächern (`bank_users.items`); `rmvorpbank` zählt sie
- Häuser aus `vorp_housing` (stehen dort in der Konfiguration)
- Lager anderer VORP-Skripte

Solche Werte von Hand neu vergeben oder erstatten.

## server.cfg

Der VORP-Teil der [Vorlage](server.cfg.example), in der Reihenfolge des offiziellen Rezepts:

```
set steam_webApiKey "EIGENER-SCHLUESSEL"   # https://steamcommunity.com/dev/apikey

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

# danach: Ergänzungen (vorp_admin, vorp_metabolism, vorp_doorlocks ...), dann die rm_-Schichten
```

Die vollständige Reihenfolge mit allen 40 RM-Ressourcen steht in der [Installationsanleitung](INSTALLATION.md#startreihenfolge).

## Selbsttest

`rmcheck plattform` und `rmcheck ressourcen` melden für VORP:

| Meldung | Stufe |
|---|---|
| `vorp_core <Version> (Adapter geprüft gegen 3.4)` | OK |
| `steam_webApiKey ist nicht gesetzt …` | Hinweis |
| `vorp_inventory läuft: …` (ohne Ersatz durch ox_inventory) | Fehler |
| `vorp_paycheck läuft neben rm_job_creator: zahlt ein zweites Gehalt …` und die übrigen Raus-Listen | Warnung |
| `vorp_fishing läuft neben rm_civil_licenses: …` und die übrigen aus „Eure Wahl“ | Hinweis |

Ein Eintrag mit RM-Gegenstück wird nur gemeldet, wenn dieses Modul auch läuft. Wer `rm_stables` weglässt, kann `vorp_stables` behalten.
