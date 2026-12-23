# Gesamt-Testplan – MatrisV Roleplay (Teil 0–10)

Dieser Plan nimmt das ganze Paket ab, nachdem es nach der [Installationsanleitung](INSTALLATION.md) eingerichtet ist. Er ergänzt die Testpläne der einzelnen Teile (Liste am Ende) um vier Dinge:

- den Selbsttest `rmcheck`,
- einen Rauchtest direkt nach der Installation,
- Abläufe über mehrere Module hinweg,
- den geforderten Exploit-Testplan zu allen elf Themen, jeweils mit der Stelle im Code, die den Angriff abwehrt.

**Wichtig:** Im Spiel ist nichts davon bisher getestet. Die automatischen Tests prüfen Logik, Manifeste, Startreihenfolge, Migrationen und Dokumentation ohne Spiel. Alles, was Natives, Animationen, Koordinaten, Modelle oder NUI-Fokus im Spiel betrifft, muss dieser Plan auf einem Testserver erst bestätigen.

## 1. Automatische Tests (ohne Spiel)

```bash
lua5.4 tests/run_all.lua
```

Erwartung: `Ergebnis: 1771 bestanden, 0 fehlgeschlagen` (Stand VORP-Ausgabe). Teil 10 (`tests/test_teil10.lua`) prüft zusätzlich das Paket als Ganzes:

- Siegel-Geheimnisse: Der Platzhalter aus der Vorlage, jedes Siegel-Beispiel aus README und Doku und schwache Werte werden abgelehnt.
- Selbsttest: Auf einem simulierten, gesunden Server meldet er 0 Fehler und 0 Warnungen. Auf einem simulierten, kaputten Server findet er jeden eingebauten Fehler.
- Paketdaten: Die Selbsttest-Daten passen zum Code (`lua5.4 tools/gen_selfcheck_data.lua`).
- Manifeste: Alle 40 Manifeste sind vollständig, jede genannte Datei existiert.
- Startreihenfolge: `server.cfg` und INSTALLATION.md nennen dieselbe Reihenfolge, jede Abhängigkeit startet vorher.
- Migrationen: nur `CREATE TABLE IF NOT EXISTS`, jede Datei wird ausgeführt, jedes Modul prüft ihr Ergebnis.
- Code und Doku: Lua-Dateien nur in ASCII, keine TODOs, alle Doku-Links funktionieren, jede Schutzstelle aus Kapitel 5 steht im Code.

`tests/test_vorp.lua` stellt `vorp_core` 3.4 nach: Alle Charaktere eines Spielers liegen im Speicher, gespeichert wird der gewählte aus dem Speicher, vor der Wahl liefert VORP eine leere Tabelle. Geprüft werden Gutschriften an abwesende Charaktere (Vormerken, Buchen bei der Wahl, kein Doppelbuchen, Rückfall bei Fehlern), der Job-Wächter sowie `rmvorpbank` und `rmvorpjobs` (in `tests/test_jobs.lua`). Siehe [VORP.md](VORP.md).

Weitere Prüfungen ohne Spiel:

```bash
for f in $(find resources/\[rm\] -name '*.lua'); do luac5.4 -p "$f" || echo "FEHLER $f"; done
```

```bash
node tools/nui-preview/build.js && node tools/nui-preview/check.js
```

Die NUI-Vorschau (`docs/ui-preview/`) zeigt alle Oberflächen mit erfundenen Daten im Browser. `check.js` öffnet jede Seite mit Playwright, klickt alle Ansichten durch, prüft ESC (Fokus frei) und meldet JavaScript-Fehler. Er braucht Node.js und Chromium.

## 2. Selbsttest `rmcheck`

Auf dem frisch installierten Testserver in der Konsole:

```
rmcheck voll
```

Erwartung: `RM-Selbsttest: … OK, … Hinweise, 0 Warnungen, 0 Fehler`. Hinweise sind erlaubt, zum Beispiel weggelassene optionale Module oder ox_target ohne `inventory:target`. Danach wird der Selbsttest selbst geprüft. Jede Störung wird einzeln eingebaut und danach wieder entfernt:

| Nr. | Störung | Erwartete Meldung |
|---|---|---|
| SC-1 | `set rm_document_secret` mit dem Platzhalter aus der Vorlage | `[FEHLER]` beim Siegel. Das Paket nutzt den Datenbankwert, Dokumente bleiben gültig. |
| SC-2 | Beide Geheimnisse auf denselben Wert | `[WARNUNG]` „hat denselben Wert wie ein anderes Siegel-Geheimnis“ |
| SC-3 | `ensure vorp_inventory` zusätzlich | `[FEHLER]` doppeltes Inventar |
| SC-4 | Nach dem Start in der Konsole `stop rm_stables` | `[FEHLER]` „rm_stables ist installiert, aber nicht gestartet … Davon hängen ab: rm_vet_breeding, rm_wrangler, rm_convoys“. Hält der Server die abhängigen Module mit an, erscheinen sie zusätzlich als nicht gestartet. |
| SC-5 | Ordner `rm_archives` entfernen, Server neu starten | nur `[HINWEIS]`: „nicht installiert (optional)“ und je Modul die entfallenden Verknüpfungen |
| SC-6 | `ensure vorp_core` hinter `ensure rm_core_bridge` | `[FEHLER]` „Ein Framework läuft, die Bridge nutzt aber standalone“ |
| SC-7 | Item `market_stall_kit` aus `items.lua` entfernen | `[FEHLER]` bei items mit Itemname und Modul |
| SC-8 | `add_ace builtin.everyone rm.admin allow` | `[FEHLER]` bei ace. Zeile sofort wieder entfernen. |
| SC-9 | In der Datenbank `market.inspect` am Sheriff-Rang 0 entfernen | `[WARNUNG]` „sheriff fehlt market.inspect (Teil 9, rm_player_markets)“ |
| SC-10 | Eine angewendete `sql/001_*.sql` ändern (Kommentar anhängen) | `[WARNUNG]` „wurde nach dem Anwenden verändert“ |
| SC-11 | Datenbank-Benutzer `root` | `[WARNUNG]` bei datenbank |
| SC-12 | `/rmcheck` im Spiel ohne `rm.admin` | „Keine Berechtigung.“, keine Ausgabe. Mit `rm.admin`: Ausgabe in F8, ein zweiter Aufruf binnen 15 s wird abgelehnt. |
| SC-13 | `ensure vorp_paycheck` zusätzlich | `[WARNUNG]` „vorp_paycheck läuft neben rm_job_creator: …“. Ebenso für jedes Skript aus den Raus-Listen in [VORP.md](VORP.md). |
| SC-14 | `ensure vorp_fishing` zusätzlich | nur `[HINWEIS]` „vorp_fishing läuft neben rm_civil_licenses: …“ |
| SC-15 | `steam_webApiKey` leer lassen oder auf `none` | `[HINWEIS]` bei plattform „steam_webApiKey ist nicht gesetzt …“ |

Der Selbsttest liest nur. Er schreibt außer einem Audit-Eintrag (`selfcheck`) nichts in die Datenbank, auch nicht bei SC-1 bis SC-15.

## 3. Rauchtest nach der Installation

Rollen: **A** Admin, **B** und **C** Bürger, **S** Sheriff (Rang 2), **D** Doktor.

| Nr. | Schritt | Erwartung |
|---|---|---|
| I-1 | Server zum ersten Mal starten | Keine roten Zeilen der RM-Module. Die Bridge meldet `Framework-Adapter: vorp`. Der Job-Creator legt die Vorlagen an. |
| I-2 | Server ein zweites Mal starten | Keine Migration läuft erneut. Die Vorlagen werden nicht doppelt angelegt. |
| I-3 | B meldet sich an und wählt einen Charakter | Das Inventar (Taste aus `inventory:keys`, sonst I) öffnet sich im Western-Stil. Bargeld wird dort nur gespiegelt angezeigt, der Stand kommt aus VORP. |
| I-4 | B nutzt einen Laden (ox_target oder Prompt) und kauft Brot | Preis und Steuer vom Server, Brot im Inventar, Steuer in der Stadtkasse (`/kasse` als A) |
| I-5 | B öffnet eine RM-Oberfläche und schließt sie mit ESC, dann mit Backspace | Fokus frei, Maus weg, Bewegung sofort möglich |
| I-6 | A: `ensure rm_shops` neu starten, während B den Laden offen hat | B verliert die Oberfläche, der Fokus wird frei. Nach dem Neustart funktioniert der Laden wieder. |
| I-7 | A öffnet `/jobadmin`, setzt S als Sheriff Rang 2 und D als Doktor | Mitglieder gespeichert. S und D gehen in Dienst, ihre Rechte gelten sofort. |
| I-8 | B zahlt auf der Bank $10 ein | Girokonto plus $10, Bargeld minus $10, Eintrag in `rm_money_ledger` |
| I-9 | A: `rmcheck` | wie Kapitel 2, 0 Fehler |
| I-10 | 10 Minuten Leerlauf mit zwei Spielern, `resmon` | Keine RM-Ressource dauerhaft über 0,05 ms im Leerlauf |
| I-11 | B hat zwei Charaktere, spielt Charakter 1. Eine Auktion von Charakter 2 endet. B wechselt über den Auswahlbildschirm zu Charakter 2. | Die Zahlung steht in `rm_money_pending`, nicht in `characters`. Bei der Wahl von Charakter 2 wird sie gebucht, B bekommt den Hinweis „Gutschriften während deiner Abwesenheit: …“, die Zeile ist weg. Nach einem Neustart ist der Betrag noch da. |
| I-12 | A setzt B mit `vorp_admin` auf einen Job | Der Job springt im nächsten Tick auf den Beruf aus dem Job-Creator zurück. Im Audit steht `security/framework_job_overridden`. |

## 4. Abläufe über mehrere Module

Diese Abläufe prüfen die weichen Verknüpfungen zwischen den Schichten. Jeder Ablauf wird einmal mit allen Modulen gespielt und einmal mit einem gestoppten Glied. Dann muss das Glied sauber entfallen, ohne Fehler und ohne halbe Buchung.

| Nr. | Ablauf | Module | Erwartung | ohne … |
|---|---|---|---|---|
| E2E-1 | B erwirbt einen Gewerbeschein, baut außerhalb der Stadt einen Marktstand auf und verkauft Honig an C. Danach lässt B den Schein im Archiv prüfen. | civil_licenses, player_markets, government, archives | Der Schein wird beim Aufbau geprüft. Pacht und Marktabgabe gehen in die Kasse. Das Archiv bestätigt den Schein als echt. | rm_archives: Stand funktioniert, keine Prüfung im Archiv |
| E2E-2 | Banküberfall, Hülse sichern, Waffe zuordnen, Festnahme, Urteil mit Kaution | justice_crime, ballistics, law, aliases, archives | Hülse trägt die Riefenkennung. Das Urteil ist gesiegelt, die Kaution liegt in Treuhand. | rm_ballistics: Überfall und Urteil gehen, Hülsen gibt es nicht |
| E2E-3 | Schwarzgeld aus dem Überfall im Kontor waschen; Steuerprüfer prüft und friert die Firma ein | justice_crime, laundering, government, banking | Offene Auszahlungen werden beschlagnahmt (`seized`). Bezahlt wird nur, was schon gereift war. | rm_government: Abgabe geht direkt in die Stadtkasse |
| E2E-4 | Wildpferd fangen, zureiten, verkaufen, decken lassen | wrangler, stables, vet_breeding | Werte vom Server, Deckschein gesiegelt, Fohlen genau einmal | rm_vet_breeding: Fang und Verkauf gehen |
| E2E-5 | Wahl zum Bürgermeister bis Amtsantritt, danach Steuersatz ändern | elections, job_creator, government | Ernennung über den Job-Creator. Die Steueränderung braucht eine Gegenzeichnung. | rm_government: Wahl geht, ohne Amtsgeschäfte |
| E2E-6 | Charakter stirbt endgültig: Totenschein, Todeserklärung, Testament, Nachlass | doctor, church_legacy, banking, housing, archives | Nachlass wird genau einmal verteilt, an die Erben laut gültigem Testament | rm_housing: Konten und Items verteilt, kein Hausübergang |
| E2E-7 | Reise: Fahrkarte, Zug, Dampfer, Brief mit Poststempel, Vermessung | railroad, steamboats, postal_stagecoach, cartography | Fahrkarten gesiegelt, Stempel prüfbar, Prämie für Erstentdecker nur einmal | rm_cartography: Reisen gehen |
| E2E-8 | Jahrmarkt mit Wette, Turnier, Rausch-Ereignis, Foto in der Zeitung | fair_circus, tournaments, events_rush, photography | Wetten über Treuhand, Auszahlung genau einmal, Foto gesiegelt | rm_photography: keine Bilder, sonst alles |
| E2E-9 | Saisonwechsel (`/saison winter`, nur mit `Config.Season.Mode` ungleich `cycle`) wirkt auf Jagd und Felder | seasons, hunting_tanning, economy_jobs | Preise und Erträge folgen der neuen Jahreszeit | rm_seasons: Module nutzen ihre Grundwerte |
| E2E-10 | Haus pachten, Lager füllen, Untervermietung, Räumung wegen Rückstand | housing, banking, government, archives | Räumung mit Gegenzeichnung. Hab des Mieters liegt zur Abholung bereit, alte Schlüssel gelten nicht mehr. | rm_banking: Zahlung nur bar |

## 5. Exploit-Testplan

**Werkzeug.** Ein manipulierter Client wird durch eine eigene Test-Ressource nachgestellt, die nur auf dem Testserver läuft. Sie sendet Callbacks direkt, zum Beispiel `TriggerServerEvent('rm:cb:rm_auctions:aBid', 1, lotId, -500)`, und setzt State-Bags oder Metadaten selbst. Callbacks heißen `rm:cb:<ressource>:<name>`, das erste Argument ist die Anfragenummer.

**Allgemeine Erwartung bei jedem Angriff:**

1. Der Server lehnt mit einem Grund ab (`no_capability`, `too_far`, `invalid_amount` …).
2. Geld, Items und Datenbank ändern sich nicht.
3. Sicherheitsrelevante Versuche stehen im Protokoll.

Die Schutzstellen sind als Datei und als Code-Auszug angegeben, ein Test prüft, dass sie existieren. Zum Nachprüfen eignen sich diese Abfragen:

```sql
SELECT created_at, cid, resource, action, data FROM rm_audit_log WHERE category = 'security' ORDER BY id DESC LIMIT 30;
SELECT cid, currency, delta, balance_after, reason, resource FROM rm_money_ledger ORDER BY id DESC LIMIT 30;
```

Vor jedem Test Bargeld, Kontostand und Inventar der beteiligten Figuren notieren und danach vergleichen. Doppelte Anfragen werden mit zwei Aufrufen im selben Frame gesendet. Gleichzeitige Anfragen kommen von zwei Clients mit derselben Testressource.

### 5.1 Dupe-Schutz

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GD-1 | Denselben Charakter auf einem zweiten Client laden (gleiche Lizenz, schneller Wechsel) | Zweite Sitzung wird getrennt: „Dieser Charakter ist bereits online.“ Audit mit Schwere 3 | `resources/[rm]/rm_core_bridge/server/main.lua`: `duplicate_character_session` |
| GD-2 | Zwei Clients kaufen gleichzeitig das letzte Stück eines Marktstands bzw. den letzten Vorrat eines Händlers | Nur einer bekommt die Ware. Der andere: `sold_out`, sein Geld wird nicht abgebucht oder zurückgegeben. | `resources/[rm]/rm_player_markets/server/main.lua`: `count >= ? AND price = ?` und `resources/[rm]/rm_auctions/server/merchants.lua`: `sold + ? <= ` |
| GD-3 | Gesiegeltes Dokument (Rezept, Scheck) per Inventar-Dupe verdoppeln und beide Kopien gleichzeitig einlösen | Einlösung reserviert die Seriennummer bedingt (`valid → redeemed`). Die zweite Kopie: `document_not_redeemable` | `resources/[rm]/rm_core_bridge/server/documents.lua`: `WHERE serial = ? AND status = 'valid'` |
| GD-4 | RM-Lager (Waffenkammer, Bankfach, Hauslager) direkt über `ox_inventory:openInventory('stash', …)` öffnen | Abgelehnt. RM-Lager öffnen nur über die Bridge mit Abstand und Recht. | `resources/[rm]/rm_core_bridge/server/inventory.lua`: `BlockClientStashOpen` |
| GD-5 | Wette zweimal gleichzeitig setzen bzw. Gewinn doppelt auszahlen lassen | Sperre je Pool und Charakter, Auszahlung nur aus `open` | `resources/[rm]/rm_core_bridge/lib/server.lua`: `function RM.WithLock` |
| GD-6 | Behandlung, Craft oder Verarbeitung abbrechen, nachdem das Material geprüft wurde, und erneut starten | Material wird erst nach der Arbeit im Lock erneut geprüft und genommen. Abbruch verbraucht nichts und bucht nichts. | `resources/[rm]/rm_laundering/server/main.lua`: `Arbeit zuerst (ohne Lock, ohne Verbrauch)` |
| GD-7 | Gutschrift an einen abwesenden Charakter zweimal buchen lassen: gleichzeitig zwei Charakterwahlen, oder Bridge-Neustart mitten in der Buchung (VORP) | Jede vorgemerkte Zeile wird vor der Buchung gelöscht. Nur wer sie löscht, bucht. Scheitert die Buchung, kommt die Zeile zurück. | `resources/[rm]/rm_core_bridge/server/money.lua`: `DELETE FROM rm_money_pending WHERE id = ?` |

Ausführlich je Modul: Teil 2 D1–D8, Teil 3 D1–D8, Teil 4 D-1–D-6, Teil 5 D-1–D-5, Teil 9 D-1–D-13 und die Dupe-Abschnitte der Teile 6 bis 8.

### 5.2 Money-Spoofing

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GM-1 | Beträge `-500`, `0.5`, `'200'`, `NaN`, `1e309` an Bank, Laden, Gebot, Wette, Spende | `invalid_amount`. Nur ganze Cent zwischen 1 und der Obergrenze werden gebucht. | `resources/[rm]/rm_core_bridge/server/money.lua`: `amount = RM.V.Int(amount, 1, Config.Money.MaxTransaction)` und `resources/[rm]/rm_banking/server/main.lua`: `amount = RM.V.Int(amount, 1, 1000000000)` |
| GM-2 | Laden: `expectedTotal` niedriger senden oder alten Preis nach einer Preiserhöhung | `price_changed` mit dem echten Katalog. Gekauft wird nur zum Serverpreis. | `resources/[rm]/rm_shops/server/main.lua`: `'price_changed'` |
| GM-3 | Ein Modul oder ein Hook versucht `money` oder `gold` als Item hinzuzufügen | `use_money_api`. Geld läuft nur über die Konten-API mit Journal. | `resources/[rm]/rm_core_bridge/server/inventory.lua`: `use_money_api` |
| GM-4 | Wette über dem Limit oder ohne genug Bargeld | `bet_limit` bzw. `not_enough_money`, nichts gebucht | `resources/[rm]/rm_core_bridge/lib/server.lua`: `function RM.Wagers.Place` |
| GM-5 | Client setzt `LocalPlayer.state:set('rm_job', …, true)` oder einen anderen `rm_`-Schlüssel | Server setzt den Wert zurück, Audit `statebag_tamper` (Schwere 3). Rechte prüft der Server nie aus State-Bags. | `resources/[rm]/rm_core_bridge/server/main.lua`: `statebag_tamper` |
| GM-6 | Fremde Rechnung, fremdes Bußgeld oder fremdes Konto als Quelle angeben | `bill_not_found` (an den Charakter gebunden) bzw. `not_member` / `no_withdraw_right`. Geprüft wird immer der Charakter des Aufrufers. | Teil 2 M-3/M-5, Teil 3 M-2 |
| GM-7 | `rmvorpbank import` zweimal oder in zwei Konsolen gleichzeitig | Jede Zeile in `bank_users` wird bedingt auf 0 gesetzt, bevor sie ausgezahlt wird. Der zweite Lauf zahlt nichts. | `resources/[rm]/rm_core_bridge/server/vorp_migrate.lua`: `WHERE id = ? AND (money > 0 OR gold > 0)` |

Ausführlich: Teil 2 M-1–M-6, Teil 3 M-1–M-9, Teil 4 M-1–M-6, Teil 9 M-1–M-8 und die Money-Abschnitte der Teile 5 bis 8.

### 5.3 Job-Bypass

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GJ-1 | VORP-Job per Konsole auf `sheriff`, ohne Mitgliedschaft im Job-Creator, dann durchsuchen, fesseln, Waffenkammer | `no_capability`. Kein Modul liest den VORP-Job. | `resources/[rm]/rm_job_creator/server/caps.lua`: `'no_capability'` |
| GJ-2 | Echter Sheriff außer Dienst, suspendiert oder außerhalb seines Bezirks | `not_on_duty` / `suspended` / `outside_jurisdiction` | `resources/[rm]/rm_job_creator/server/caps.lua`: `'outside_jurisdiction'` |
| GJ-3 | Tagesquote eines Rechts überschreiten (31. Abschrift, Fang nach Quote) | `quota_exhausted` | `resources/[rm]/rm_job_creator/server/caps.lua`: `'quota_exhausted'` |
| GJ-4 | Admin-Callback (`adminSaveJob`, Kasse, Saison) als normaler Spieler | `no_permission`, Audit `admin_callback_denied` | `resources/[rm]/rm_core_bridge/lib/server.lua`: `admin_callback_denied` |
| GJ-5 | Berufshandlung aus 50 m Entfernung oder mit gefälschten Koordinaten | `too_far`. Der Server misst selbst über OneSync. | `resources/[rm]/rm_core_bridge/lib/server.lua`: `function RM.IsNear(src, coords, maxDist)` |
| GJ-6 | Dienstpferd oder Spürhund nach Dienstende weiter nutzen | Pool-Tiere gehören dem Beruf. Außer Dienst werden sie eingezogen. | `resources/[rm]/rm_stables/server/spawn.lua`: `Entity(ent).state:set('rm_pool', p.job, true)` |
| GJ-7 | VORP-Job mit `vorp_admin`, `vorp_bossmanager` oder einem eigenen `setJob` ändern, um ox_inventory-Gruppen (Waffenkammer-Läden) oder Türen von `vorp_doorlocks` zu öffnen | Die Bridge setzt den Beruf aus dem Job-Creator im nächsten Tick zurück, Audit mit Schwere 2 | `resources/[rm]/rm_core_bridge/server/adapters/vorp.lua`: `framework_job_overridden` |

Ausführlich: Teil 1 J1–J8 und I1–I7, Teil 2 J-1–J-10, Teil 3 J-1–J-8, Teil 9 J-1–J-7.

### 5.4 Auction-Sniping

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GA-1 | Skript bietet eine Sekunde vor Ablauf | Gebot verlängert auf mindestens 5 Minuten Restzeit, höchstens 12-mal je Los | `resources/[rm]/rm_auctions/shared/logic.lua`: `function L.Extend(endsAt, now, extensions, cfg)` und `resources/[rm]/rm_auctions/config.lua`: `SnipeWindow = 300` |
| GA-2 | Zwei Bieter gleichzeitig auf dasselbe Los | Höchstgebot wechselt nur, wenn das bisherige noch gilt. Der zweite: `outbid_race`, seine Treuhand wird zurückgebucht. | `resources/[rm]/rm_auctions/server/main.lua`: `'outbid_race'` |
| GA-3 | Eigenes Los bebieten (Preistreiberei) oder sich selbst überbieten | `own_lot` / `already_leading` | `resources/[rm]/rm_auctions/server/main.lua`: `'already_leading'` |
| GA-4 | Personal des Auktionshauses bietet im Saal mit | `staff_cannot_bid` | `resources/[rm]/rm_auctions/server/main.lua`: `'staff_cannot_bid'` |
| GA-5 | Los zurückziehen, nachdem Gebote eingegangen sind, um Bieter festzuhalten | Alle gehaltenen Gebote werden sofort erstattet | `resources/[rm]/rm_auctions/server/main.lua`: `function A.RefundAllHeld` |

Ausführlich: Teil 9 D-1–D-5, M-1–M-3, X-1 und X-2.

### 5.5 Election-Rigging

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GE-1 | Zweimal wählen: zwei Anfragen gleichzeitig, danach mit einem Zweitcharakter desselben Kontos | Sperre je Wahl und Konto. Wählerverzeichnis mit Charakter und Lizenz-Hash. Die zweite Stimme: `already_voted` | `resources/[rm]/rm_elections/server/main.lua`: `INSERT INTO rm_election_voters (election_id, cid, license_hash)` |
| GE-2 | Wählen ohne Wahlhelfer im Wahllokal | `no_supervisor` | `resources/[rm]/rm_elections/server/main.lua`: `'no_supervisor'` |
| GE-3 | Admin oder Ausschuss will herausfinden, wer wen gewählt hat | Stimmzettel ohne Charakter und ohne Zeit. Das Audit nennt keinen Kandidaten. | `resources/[rm]/rm_elections/server/main.lua`: `ohne Kandidat (Wahlgeheimnis)` |
| GE-4 | Wahlleiter zählt allein aus | `signoff_requested`. Ein zweites Ausschussmitglied muss gegenzeichnen. | `resources/[rm]/rm_elections/server/main.lua`: `RM.Jobs.RequestSignoff(src, C.Board.CountCap` |
| GE-5 | Frisch angelegte Charaktere wählen lassen | Mindestspielzeit aus der Bridge, sonst `too_new` | `resources/[rm]/rm_elections/server/main.lua`: `GetPlaytimeMinutes` und `resources/[rm]/rm_elections/shared/logic.lua`: `'too_new'` |

Ausführlich: Teil 9 E-1–E-7 und J-3, J-4.

### 5.6 Job-Capability-Escalation

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GC-1 | Rang 2 befördert sich selbst oder vergibt Rang 2 und höher bzw. entlässt einen Höheren | `grade_too_high` / `target_outranks` | `resources/[rm]/rm_job_creator/server/members.lua`: `'grade_too_high'` und `resources/[rm]/rm_job_creator/server/members.lua`: `'target_outranks'` |
| GC-2 | Recht mit Betragsgrenze über der Grenze nutzen (Auftrag über $5.000 bei Limit $1.000) | `amount_exceeds_limit` | `resources/[rm]/rm_job_creator/server/caps.lua`: `'amount_exceeds_limit'` |
| GC-3 | Im Editor einer Bande ein Staatsrecht geben (`law.search`) | Konfliktprüfung `faction_escalation` ist ein Fehler, Speichern wird verweigert | `resources/[rm]/rm_job_creator/server/conflicts.lua`: `'faction_escalation'` |
| GC-4 | Editor-Callbacks ohne `rm.jobcreator`/`rm.admin` | `no_permission` | `resources/[rm]/rm_job_creator/server/api.lua`: `local function isAdmin(src) return RM.IsAdmin(src, ADMIN) end` |
| GC-5 | Recht delegieren, das nicht delegierbar ist bzw. das der Delegierende nicht hat | `not_delegable` | `resources/[rm]/rm_job_creator/server/caps.lua`: `'not_delegable'` |
| GC-6 | Admin-Recht an alle (`builtin.everyone`) vergeben | Selbsttest meldet Fehler | `resources/[rm]/rm_core_bridge/server/selfcheck.lua`: `builtin.everyone` |

Ausführlich: Teil 1 J1, J3, J4, J6, J7 und X1–X6, Teil 3 J-3, Teil 4 J-1–J-3.

### 5.7 Double-Signoff-Bypass

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GS-1 | Eigenen Antrag selbst gegenzeichnen (auch als Mitglied des Gegenzeichner-Berufs) | `self_approval` | `resources/[rm]/rm_job_creator/server/signoff.lua`: `'self_approval'` |
| GS-2 | Gegenzeichnen mit einem Zweitcharakter desselben Kontos | `same_account` | `resources/[rm]/rm_job_creator/server/signoff.lua`: `'same_account'` |
| GS-3 | Bei zwei nötigen Gegenzeichnungen zweimal mit derselben Person zeichnen | `already_voted` | `resources/[rm]/rm_job_creator/server/signoff.lua`: `'already_voted'` |
| GS-4 | Freigabe-Token zweimal nutzen, für ein anderes Ziel oder nach Ablauf | Token gilt einmal, nur für diesen Charakter und dieses Recht. Danach: `invalid_token` | `resources/[rm]/rm_job_creator/server/signoff.lua`: `function S.ConsumeToken(token, cid, cap)` |
| GS-5 | Beim Antrag ein selbst erfundenes `signoffToken` im Kontext mitschicken | Wird verworfen, bevor das Recht geprüft wird | `resources/[rm]/rm_job_creator/server/signoff.lua`: `ctx.signoffToken = nil` |
| GS-6 | Viele Anträge gleichzeitig stellen, bis einer durchrutscht | Höchstens 3 offene Anträge je Charakter: `too_many_pending` | `resources/[rm]/rm_job_creator/server/signoff.lua`: `'too_many_pending'` |
| GS-7 | Gegenzeichner ist außer Dienst oder zu weit weg | `not_on_duty` / `too_far` | `resources/[rm]/rm_job_creator/server/signoff.lua`: `RM.ArePlayersNear(rsrc, src2, s.radius)` |

Ausführlich: Teil 1 J2, Teil 2 G-1–G-5, Teil 3 G-1–G-4, Teil 5 S-1–S-3, Teil 6 S-1–S-3, Teil 7 S-1–S-2, Teil 9 J-3 und J-6.

### 5.8 Forged-License-Bypass

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GF-1 | Dokument-Item per Admin-Give mit selbst gebauten Metadaten (Schein, Rezept, Urteil, Fahrkarte, Testament) | `forged`, die Papierprüfung zeigt „GEFÄLSCHT“, Audit | `resources/[rm]/rm_core_bridge/server/documents.lua`: `if not RM.Crypto.Equals(sealOf(item, d), metadata.rm_seal) then return 'forged'` |
| GF-2 | Server läuft mit dem Platzhalter aus der Vorlage als Siegel. Wer die Vorlage kennt, könnte sonst Siegel rechnen. | Platzhalter wird abgelehnt, das Paket nutzt den zufälligen Datenbankwert, `rmcheck` meldet Fehler | `resources/[rm]/rm_core_bridge/lib/shared.lua`: `function RM.Crypto.CheckSecret(s, minLen)` |
| GF-3 | Widerrufenen oder ersetzten Schein weiter vorzeigen | `revoked`. Ersetzte Scheine haben eine neue Seriennummer. | `resources/[rm]/rm_core_bridge/server/documents.lua`: `if st == 'revoked' then return 'revoked'` |
| GF-4 | Echten Handelsschein eines anderen für einen Marktstand außerhalb benutzen | Nur ein eigener gültiger Schein zählt | `resources/[rm]/rm_player_markets/server/main.lua`: `'HasValidLicense'` |
| GF-5 | Sheriff prüft ein gefälschtes Papier | Prüfung über das Siegel der Bridge, Ergebnis „GEFÄLSCHT“ | `resources/[rm]/rm_law/server/actions.lua`: `RM.Bridge.VerifyDocument(s.metadata` |
| GF-6 | Gefälschtes Dokument im Archiv abschreiben oder hinterlegen lassen | Abschrift nur von gültig gesiegelten Dokumenten | `resources/[rm]/rm_archives/server/main.lua`: `'VerifyDocument'` |

Ausführlich: Teil 2 F-1–F-5, Teil 3 F-1–F-6, Teil 4 F-3, Teil 5 F-2, Teil 6 F-1, Teil 7 F-1–F-3, Teil 9 F-1–F-4.

### 5.9 Laundering-Dupe

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GL-1 | Zwei `wash`-Anfragen gleichzeitig mit demselben Schwarzgeld | Sperre je Firma, erneute Prüfung im Lock. Das Schwarzgeld wird vor der Buchung vollständig entfernt. Die zweite Anfrage: `not_enough_dirty` | `resources/[rm]/rm_laundering/server/main.lua`: `RM.WithLock('launder:co:' .. cidN` und `resources/[rm]/rm_laundering/server/main.lua`: `Schwarzgeld sofort und vollstaendig entfernen` |
| GL-2 | Auszahlung zweimal auslösen (doppelter Tick, Neustart während der Auszahlung) | `pending → paid` nur bedingt. Schlägt die Zahlung fehl, geht der Posten zurück auf `pending`. | `resources/[rm]/rm_laundering/server/main.lua`: `UPDATE rm_launder_batches SET status = 'paid' WHERE id = ? AND status = 'pending'` |
| GL-3 | Firma wird eingefroren, während eine Auszahlung reift | Offene Posten werden beschlagnahmt, keine Auszahlung | `resources/[rm]/rm_laundering/server/main.lua`: `UPDATE rm_launder_batches SET status = 'seized' WHERE id = ? AND status = 'pending'` |
| GL-4 | Tagesgrenze mit mehreren Firmen oder Strohmännern umgehen | Grenze je Firma und je waschender Person | `resources/[rm]/rm_laundering/config.lua`: `DailyChar = 300000` |
| GL-5 | Firma mit offenen Posten auflösen und neu gründen | `pending_batches` | `resources/[rm]/rm_laundering/server/main.lua`: `'pending_batches'` |
| GL-6 | Legale Wege missbrauchen: Aufträge zu Fantasiepreisen, Schecks an sich selbst, Stadtbonus mit Zweitcharakteren | Teil 3 W-1–W-5: Preisgrenzen, Ausschluss eigener Mitarbeiter und Konten, nachverfolgbare Schecks | Teil 3 W-1–W-5 |

Ausführlich: Teil 3 W-1–W-5, Teil 5 D-1, D-2, M-3, X-9, X-10.

### 5.10 Market-Blip-Spam

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GB-1 | Viele Marktstand-Kits nacheinander platzieren | Ein offener Stand je Charakter, 15 Minuten Abstand zwischen zwei Aufbauten, Obergrenze je Markt und Zone: `stall_limit` / `place_cooldown` / `market_full` / `zone_full` | `resources/[rm]/rm_player_markets/server/main.lua`: `'stall_limit'` und `resources/[rm]/rm_player_markets/server/main.lua`: `'place_cooldown'` |
| GB-2 | Stände dicht nebeneinander, um Blips zu stapeln | `too_close` | `resources/[rm]/rm_player_markets/server/main.lua`: `'too_close'` |
| GB-3 | Stand in der Sperrzone (Gleise, Bank, Sheriffbüro) | `forbidden_zone` | `resources/[rm]/rm_player_markets/server/main.lua`: `'forbidden_zone'` |
| GB-4 | Stand ständig umbenennen (Blip-Text als Werbung oder Beleidigung) | `rename_cooldown`. Namen werden gefiltert. | `resources/[rm]/rm_player_markets/server/main.lua`: `'rename_cooldown'` |
| GB-5 | Blips über Zustand fluten | Nur der Server schreibt `GlobalState.rm_markets`, nur bei Änderung. Clients können GlobalState nicht schreiben. Spieler-State-Bags mit `rm_`-Schlüsseln setzt die Bridge zurück. | `resources/[rm]/rm_player_markets/server/main.lua`: `GlobalState.rm_markets = out` |
| GB-6 | Andere Blip-Quellen fluten (Reviere, Tunnel, Züge, Ereignisse) | Zustand nur bei Änderung, gebündelt | Teil 5 X-8, Teil 6 X-8, Teil 7 X-4, Teil 8 X-3 |

Ausführlich: Teil 9 B-1–B-6.

### 5.11 Rental-Exploit

| Nr. | Angriff | Erwartung | Schutzstelle |
|---|---|---|---|
| GR-1 | Spitzhacke mieten und behalten | Kaution mindestens Warenwert. Nach Ablauf verfällt sie, das Leihgut wird eingezogen, auch beim nächsten Login. | `resources/[rm]/rm_civil_licenses/server/rentals.lua`: `L.RentalForfeited(due, now, R.ForfeitAfterHours)` |
| GR-2 | Leihgut zweimal gleichzeitig zurückgeben | `active → returning → returned` nur bedingt. Die zweite Rückgabe scheitert. | `resources/[rm]/rm_civil_licenses/server/rentals.lua`: `UPDATE rm_civil_rentals SET status = 'returning' WHERE id = ? AND status = 'active'` |
| GR-3 | Gekaufte Axt statt der gemieteten zurückgeben | Rückgabe nur mit dem Stück, das die Mietnummer trägt | `resources/[rm]/rm_civil_licenses/server/rentals.lua`: `V.FindSlot(src, cfg.item, { rm_rental = id })` |
| GR-4 | Handkarren zurückgeben, der woanders steht oder ein anderer ist | Der Server prüft Netz-ID, Modell und Mietnummer am Fahrzeug | `resources/[rm]/rm_civil_licenses/server/rentals.lua`: `Entity(ent).state:set('rm_rental', id, true)` |
| GR-5 | Bankschliessfach ohne bezahlte Miete öffnen | `box_locked` nach der Schonfrist | `resources/[rm]/rm_banking/server/vault.lua`: `'box_locked'` |
| GR-6 | Pacht über das Maximum vorauszahlen, ausziehen und Erstattung verlangen; alter Mieter behält Schlüssel und Lager | Vorauszahlung gedeckelt, keine Erstattung beim Auszug. Neuer Pächter: neue Schlüssel-Generation. Räumung: neue Lager-Generation. | `resources/[rm]/rm_housing/server/market.lua`: `RM.V.Int(periods, 1, C.Rent.MaxPrepayPeriods)` und `resources/[rm]/rm_housing/server/main.lua`: `row.stash_gen = row.stash_gen + 1` |
| GR-7 | Marktstand für 2 Stunden bezahlen und dauerhaft stehen lassen | Ablauf schließt den Stand. Verlängern nur bis zur Höchstdauer: `max_duration` | `resources/[rm]/rm_player_markets/server/main.lua`: `'max_duration'` |
| GR-8 | Mietzüge, Dampfer oder Dienstfahrzeuge horten bzw. verlassen | Höchstzahl, Abklingzeit, Abbau nach Leerlauf | Teil 7 X-5, Teil 4 X-1–X-2 |

Ausführlich: Teil 3 X-1–X-5 und M-9, Teil 4 X-1–X-2, Teil 6 X-10, Teil 7 X-5, Teil 9 B-3.

## 6. Last und Leistung

| Nr. | Test | Erwartung |
|---|---|---|
| P-1 | 30 Minuten mit möglichst vielen Spielern, normale Rollenspiel-Last, `resmon` mitschneiden | Keine RM-Ressource dauerhaft über 0,10 ms Client-Zeit. Spitzen nur in aktiven Zuständen. |
| P-2 | Server-Konsole während P-1 | Keine Warnungen über langsame Abfragen der RM-Module. Audit und Journale schreiben gebündelt. |
| P-3 | 50 Anfragen pro Sekunde an einen Callback (Testressource) | Ab der Grenze `rate_limited`. Server-Thread-Zeit bleibt stabil, Audit nach wiederholten Verstößen. |
| P-4 | Server-Neustart mit laufender Saal-Auktion, offenen Wetten (Boxen, Turnier), Blackjack-Runde, Mietgut, reifenden Wäschen | Saal-Auktion zurück in die Warteschlange, Gebote erstattet. Wetten und Runden erstattet. Schriftliche Auktionen, Miete und Wäschen laufen weiter. Nichts doppelt. |
| P-5 | Datenbank kurz trennen (Dienst stoppen, 30 s, starten) | Laufende Buchungen scheitern mit Fehlermeldung, ohne halbe Buchungen (Geld und Ware zusammen oder gar nicht). Danach arbeiten die Module weiter. |

## 7. Abnahme vor dem Live-Start

- [ ] `lua5.4 tests/run_all.lua` ohne Fehler, `rmcheck voll` mit 0 Fehlern und 0 Warnungen
- [ ] Beide Geheimnisse gesetzt, zufällig, verschieden, nicht im Repository und in keinem Screenshot
- [ ] Datenbank-Benutzer ohne `root`, Sicherung eingerichtet und einmal zurückgespielt
- [ ] Admin-ACE nur an `group.admin`/`group.jobadmin`, keine Rechte an `builtin.everyone`
- [ ] Koordinaten, Türen, Sperrzonen und Prompts auf der eigenen Karte geprüft (alle Werte sind Richtwerte)
- [ ] Natives Häuten des Spiels für die Jagd abgeschaltet
- [ ] Item-Bilder in `ox_inventory/web/images/` abgelegt
- [ ] VORP: keine Skripte aus den Raus-Listen in [VORP.md](VORP.md) gestartet, `steam_webApiKey` gesetzt. Bei einem Umstieg: `rmvorpjobs import`, `rmvorpbank import` und `convertinventory vorp` vor dem ersten Login gelaufen.
- [ ] Rauchtest (Kapitel 3) und die Exploit-Tests (Kapitel 5) auf dem Testserver bestanden
- [ ] Die mit dem Testserver ausgestellten Dokumente vor dem Live-Start verworfen, wenn das Geheimnis neu gesetzt wurde

## 8. Nach jedem Update

1. `lua5.4 tests/run_all.lua`. Nach Änderungen an Modulen zuerst `lua5.4 tools/gen_selfcheck_data.lua`.
2. Auf dem Testserver: Start, `rmcheck voll`, neue Rechte und Items nachtragen.
3. Die Exploit-Abschnitte der geänderten Module aus Kapitel 5 und aus dem jeweiligen Teil-Testplan wiederholen.
4. Rauchtest I-1 bis I-9.

## 9. Testpläne der Teile

| Teil | Module | Plan |
|---|---|---|
| 0/1 | rm_core_bridge, rm_job_creator, ox_inventory, ox_target | [TESTPLAN_TEIL1.md](TESTPLAN_TEIL1.md) |
| 2 | rm_shops, rm_law, rm_doctor | [TESTPLAN_TEIL2.md](TESTPLAN_TEIL2.md) |
| 3 | rm_banking, rm_government, rm_civil_licenses, rm_economy_jobs | [TESTPLAN_TEIL3.md](TESTPLAN_TEIL3.md) |
| 4 | rm_stables, rm_vet_breeding, rm_wrangler, rm_companions | [TESTPLAN_TEIL4.md](TESTPLAN_TEIL4.md) |
| 5 | rm_ballistics, rm_aliases, rm_justice_crime, rm_gangs_turf, rm_laundering, rm_smuggler_tunnels | [TESTPLAN_TEIL5.md](TESTPLAN_TEIL5.md) |
| 6 | rm_seasons, rm_housing, rm_blacksmith, rm_hunting_tanning, rm_immersion | [TESTPLAN_TEIL6.md](TESTPLAN_TEIL6.md) |
| 7 | rm_railroad, rm_postal_stagecoach, rm_steamboats, rm_convoys, rm_cartography | [TESTPLAN_TEIL7.md](TESTPLAN_TEIL7.md) |
| 8 | rm_saloon, rm_theater_boxing, rm_fair_circus, rm_tournaments, rm_events_rush, rm_photography | [TESTPLAN_TEIL8.md](TESTPLAN_TEIL8.md) |
| 9 | rm_auctions, rm_player_markets, rm_elections, rm_church_legacy, rm_archives | [TESTPLAN_TEIL9.md](TESTPLAN_TEIL9.md) |
| 10 | Selbsttest, Installation, Gesamtabnahme | dieser Plan, [INSTALLATION.md](INSTALLATION.md) |
