# Testplan Teil 9 – Auktionen, Marktstände, Wahlen, Kirche & Nachlass, Archiv

Module:

- `rm_auctions`
- `rm_player_markets`
- `rm_elections`
- `rm_church_legacy`
- `rm_archives`

Dazu kommen:

- `rm_banking`: Export `GetPersonalOwner` (Erben per Kontonummer)
- `rm_housing`: Export `TransferOwner` (Erbfolge mit Schlüsselwechsel)
- neue Rechte, Presets und Items im Job-Creator bzw. in ox_inventory

Ziel wie in den Teilen 1 bis 8: Ein manipulierter Client darf nichts erreichen, was das normale UI nicht erlaubt. Server-Autorität gilt besonders für:

- Einlieferung, Gebote, Treuhand, Zuschlag, Auszahlung
- Händlerangebot, Ankauf
- Standplatz, Sperrzonen, Ware, Preise, Kasse, Räumung
- Kandidatur, Unterschriften, Spenden, Stimmabgabe, Auszählung, Amtsantritt
- Testament, Zeugen, Depot, Todeserklärung, Nachlass, Ehe, Beisetzung
- Tagebuch, Druck, Hinterlegung, Register, Abschriften

Jeder Angriff unten muss scheitern. Wo angegeben, muss er im Audit landen (`rm_audit_log`, ab Schwere 2 auch in der Konsole).

## 1. Automatische Tests (ohne Spiel)

```bash
lua5.4 tests/run_all.lua
```

Stand dieser Etappe: **1655 bestanden, 0 fehlgeschlagen**. Teil 9 bringt 90 neue Prüfungen in `tests/test_teil9.lua`. Weitere 12 kommen aus den übergreifenden Tests früherer Teile, die jetzt auch die neuen Ressourcen und Items erfassen.

| Bereich | Inhalt |
|---|---|
| Auktionen | Einlieferung geprüft (Preis, Mindestpreis über Ausruf, Dauer, Saal abschaltbar), Gebühr mit Grenzen, Mindestgebot (+5 %, mindestens 1 $), Sniping-Verlängerung begrenzt, Zuschlag nur ab Mindestpreis, Provision und Netto, Saal-Aufrufe erst nach Ruhe, Zuschlag erst nach dem zweiten Aufruf, gesperrte Waren, Händlerangebot deterministisch und ohne Doppelte, alle Händlerwaren existieren. Quelltext: Höchstgebot bedingt (`high_bid_id`), Treuhand mit Rückgabe beim Start, Händlerverkauf bedingt vor der Ausgabe, Raritäten genau einmal je Aufenthalt |
| Marktstände | Sperrzonen (Bank, Sisika, Bahnhof, Gleise), Marktplätze und Marktmeister liegen außerhalb, Abstand zur Strecke, Mindestabstand zwischen Ständen, Aufbau-Eingaben, Kosten (Standgeld, Pacht, Lohn), Höchstdauer, Preise und gesperrte Waren, Räumung nur mit Grund, Kassengrenze, Abgabe, Warenbörse. Quelltext: Aufbau unter globaler Sperre, Kauf bedingt auf Menge **und** Preis, Rückgaben per Transaktion, Räumung für Sheriff und Bürgermeister |
| Wahlen | Fristen (auch Stichwahl), Phase nach Zeit, Wahl- und Kandidaturbedingungen, Spendengrenzen, Auszählung nur zugelassener Kandidaten, Ergebnis (Sieger, Stichwahl, Los, Quorum), Los reproduzierbar, Kaution, automatische Ausschreibung, Textbereinigung. Schema: Stimmzettel ohne `cid` und ohne Zeitstempel, Wählerverzeichnis eindeutig je Charakter, gehashte Spielerkennung. Quelltext: Stimmabgabe als eine Transaktion, Auszählung mit Gegenzeichnung, Amtswechsel über den Job-Creator, Stichwahl genau einmal |
| Kirche & Nachlass | Erben (100 %, keine Doppelten, nicht man selbst), Aufteilung exakt mit Rundungsrest, Zeugenregeln (zwei, ein Geistlicher, keine Erben), Fristen, Begünstigte (verstorbene Erben fallen weg, Ehepartner, erblos), Reihenfolge der Haus-Erben, Ehebedingungen (auch derselbe Spieler), Scheidungsgebühr, Blumen-Abklingzeit. Quelltext: Todeserklärung nur mit Recht, erfasstem Tod und Zustimmung; Sperren bei Tod; Nachlass mit Fortschritt je Schritt; Depot mit Versionszähler; ein Grab je Charakter; Zustimmung aller Beteiligten |
| Archiv | Seiten nur der Reihe nach, versiegelt gesperrt, Suchmuster entschärft (`%`, `_`, `\`), Druckkosten und Auflage, hinterlegbar nur Gesiegeltes und Tagebücher/Bücher, Kategorien, Seitenversatz, Textbereinigung. Quelltext: `AddRecord` mit eindeutigem `ref`, versiegelte Akten nur mit Gegenzeichnung, Hinterlegung und Abholung in sicherer Reihenfolge, Abschrift nur von gültigen Dokumenten, Fälschungen im Audit, nur der Verfasser schreibt, Filter ohne `nil`-Löcher, Item-Exporte |
| Job-Creator | Alle Rechte der fünf Module bekannt; Presets `parish`, `election_board`, `state_archive` bekannt, spät nachgetragen und nur mit bekannten Rechten; Auszählen nur mit Gegenzeichnung; Wahlausschuss und Bürgermeisteramt schließen sich aus; Bürgermeister räumt, Sheriff kontrolliert; versiegelte Akten mit Gegenzeichnung, Abschriften und Zeugnisse mit Quote |
| Querschnitt | Abgaben `market` und `auction` vorhanden, Items und Item-Exporte, Bank- und Haus-Exports (Schlüsselwechsel, Hausgrenze), Manifeste, Migrationen nur `CREATE TABLE IF NOT EXISTS` ohne `DROP`, Logik-Dateien verweisen auf die Tests, Lua-Quelltext nur ASCII, jedes `Wait(0)` begründet, keine `nil`-Werte in SQL-Parameterlisten, NUI mit Theme, `installKeys` und ohne `innerHTML` |

Zusätzlich:

- `luac5.4 -p` auf alle Lua-Dateien und `node --check` auf alle NUI-Skripte.
- Die fünf neuen Oberflächen laufen in der Browser-Vorschau (`node tools/nui-preview/check.js`): jede Ansicht, jeder Reiter und jedes Ereignis ohne JS-Fehler, ESC gibt den Fokus frei.

## 2. Vorbereitung im Spiel

- `server.cfg` nach [`server.cfg.example`](./server.cfg.example): `rm_archives` in Schicht B, `rm_church_legacy` in Schicht C, `rm_auctions`, `rm_player_markets`, `rm_elections` in Schicht E.
- Teil 9 setzt Teil 1 bis 8 voraus:
  - rm_banking: Treuhand-Gebote vom Konto, Erben per Kontonummer, Kontosperre und Auszahlung im Erbfall
  - rm_government: Abgaben (`auction`, `market`, Umsatzsteuer im Kirchenladen), Stadtkassen, Amtsblatt, optional Gewerbeschein für Stände
  - rm_civil_licenses: Dokument-Siegel (Testament, Totenschein, Urkunden, Abschriften), Handels- & Marktschein (`trade`), Ausweis
  - rm_doctor: erfasster Todesfall (`GetLastDeath`)
  - rm_housing: Häuser im Erbfall
  - rm_law: Haft (Wahlrecht, Marktstand)
- **Bestehende Server:**
  - Der Job-Creator trägt beim Start nur **neue** Berufe nach (hier `parish`, `election_board`, `state_archive`).
  - Im Editor nachtragen: `market.inspect` beim Sheriff (Rang 0) und `archive.write_official` bei der Amtsstube des Bürgermeisters (Rang 0). `market.remove_stall` hat das Bürgermeisteramt schon.
- ACE für Admins: `add_ace group.admin rm.legacy.admin allow` (Todeserklärung und Widerruf per Befehl). `rm.admin` genügt ebenfalls.
- Konten:
  - **A** Admin
  - **B** Bürger, **C** zweiter Bürger, **E** dritter Bürger, **C2** Zweitcharakter des Spielers von C
  - **AU** Auktionator (`auction.hammer`)
  - **SH** Sheriff (`market.inspect`), **BM** Bürgermeister (`market.remove_stall`)
  - **WH** Wahlhelfer (`election.supervise`), **WL** Wahlleiter (`election.count`)
  - **DR** Doktor (`medical.death_certificate`), **PF** Pfarrer (`church.marry`, `church.funeral`, `church.testament_witness`), **NO** Notar (`justice.testament_certify`, `justice.notary_seal`)
  - **AV** Archivar (`archive.write_official`, `archive.certify`), **AD** Archivdirektor (`archive.read_sealed`), **RI** Richter (`court` ab Rang 3, Gegenzeichnung)
- Executor bzw. Testressource, um `TriggerServerEvent('rm:cb:<res>:<name>', reqId, ...)` direkt zu senden.

## 3. Funktionstests

### rm_auctions (Auktionshaus, Saal, fahrende Händler)

| ID | Schritt | Erwartung |
|---|---|---|
| AU1 | B liefert in Saint Denis eine Taschenuhr und 4 Hirschfelle ein (Ausruf $25, Mindestpreis $40, 24 Std.) | Gebühr 2 % (mindestens $0,50, höchstens $25), nicht erstattbar. Ware aus dem Inventar, Los im Katalog. Höchstens 5 Stapel je Los und 6 offene Lose je Charakter (`too_many_lots`). |
| AU2 | B versucht Geld, einen Revolver oder einen Ausweis einzuliefern | `item_not_allowed`. Bücher, Karten und Fotografien sind erlaubt. |
| AU3 | C bietet $25, E bietet $26 | E: `bid_too_low` (Mindestgebot $26,25). Mit $27 klappt es: Betrag einbehalten (Konto, sonst Bargeld), C bekommt sein Geld sofort zurück. |
| AU4 | C bietet 3 Min. vor Schluss | Restzeit wird auf 5 Min. verlängert, höchstens 12-mal. |
| AU5 | Auktion endet über bzw. unter dem Mindestpreis | Über: Zuschlag, 10 % Provision (darin die Abgabe), Rest an B (Konto, auch offline). Unter: unverkauft, Gebot erstattet, B holt die Ware an der Theke ab. |
| AU6 | Gewinner holt nach 21 Tagen nicht ab | Das Haus versteigert das Los neu (Ausruf 50 %), der Erlös geht ans Haus. |
| AU7 | AU eröffnet den Saal, ruft ein Saal-Los auf, B und C bieten | „Zum Ersten“ erst 5 s nach dem letzten Gebot (`too_soon`). Ein neues Gebot setzt die Aufrufe zurück. Zuschlag erst nach „Zum Zweiten“ (`not_called`). Mitarbeitende des Hauses: `staff_cannot_bid`. |
| AU8 | AU lässt ein Los 20 Min. ohne Zuschlag stehen bzw. schließt den Saal | Los geht zurück in die Warteschlange, alle Gebote darauf werden erstattet. |
| AU9 | B kauft beim fahrenden Händler 2 Kaffee und verkauft 6 Biberfelle | Angebot und Standort sind je Aufenthalt fest (auch nach Neustart). Ankauf höchstens $200 je Tag und Charakter (`daily_cap`) und $1.500 je Aufenthalt (`merchant_broke`). |
| AU10 | `/auktionen` an beliebigem Ort | Katalog nur zum Lesen, eigene Gebote und Abholungen. |

### rm_player_markets (Marktstände)

| ID | Schritt | Erwartung |
|---|---|---|
| PM1 | B benutzt auf dem Markt Valentine das `market_stall_kit`, Name „Honig & Wachs“, 4 Std., Selbstbedienung | Standgeld aus dem Bargeld. Vorschau vor B, Pfeiltasten drehen, Enter stellt auf. Der Server prüft Abstand zur Figur (5 m), Höhe, Sperrzonen und Abstand. Kit wird verbraucht, Blip erscheint bei allen. |
| PM2 | B versucht, vor der Bank Valentine, am Bahnhof, auf den Gleisen oder in Sisika aufzustellen | Das Aufstell-Fenster nennt die Sperrzone vorab. Eine Platzierung dort scheitert am Server mit `forbidden_zone`. |
| PM3 | B stellt einen zweiten Stand auf bzw. baut ab und gleich wieder auf | `stall_limit` bzw. `place_cooldown` (15 Min.). Neben einem fremden Stand (unter 7 m): `too_close`. Platz voll: `zone_full`. |
| PM4 | C stellt außerhalb der Marktplätze ohne Handels- & Marktschein auf | `no_trade_license`. Mit eigenem gültigem Schein: Pacht an die Stadt bzw. Staatskasse. |
| PM5 | B legt 12 Honig zu $1,80 und einen Gedichtband aus, ändert einen Preis | Ware aus dem Inventar, höchstens 12 Fächer, Preise $0,01–$10.000. Kit, Waffen, Geld, Urkunden und Leihgaben: `item_not_allowed`. |
| PM6 | E kauft 2 Honig | Bargeld weg, Ware im Inventar, Abgabe an die Stadt, Rest in die Kasse. Volle Kasse (höchstens $5.000): `till_full`, bis B leert. |
| PM7 | B stellt einen Stand mit NPC-Verkäufer auf | Lohn je Stunde vorab. Einnahmen abzüglich Abgabe direkt auf das Konto von B. |
| PM8 | B verlängert über 72 Std. hinaus bzw. benennt zweimal in 30 Min. um | `max_duration` bzw. `rename_cooldown`. |
| PM9 | B baut ab, ein anderer Stand läuft ab | Blip und Prop verschwinden sofort. Ware, Kasse und Kit liegen beim Marktmeister (30 Tage). Nicht abgeholtes Bargeld geht danach an die Stadt. |
| PM10 | SH kontrolliert den Stand von C (ohne Schein, außerhalb), BM räumt ihn | Kontrolle zeigt Schein, Sperrzone und Laufzeit. Räumung mit Begründung und Audit, Rückgabe beim Marktmeister. Bei einem ordnungsgemäßen Stand: `removal_not_allowed`. |

### rm_elections (Wahlen)

| ID | Schritt | Erwartung |
|---|---|---|
| EL1 | Amtszeit des Bürgermeisters von Valentine endet bald, bzw. WH schreibt aus | Wahl mit Aufstellung 48 Std., Wahlkampf 48 Std., Abstimmung 24 Std. Meldung im Amtsblatt. Während einer laufenden Wahl: `election_running`. |
| EL2 | B kandidiert (Kaution $50, Programm) | Bedingungen: 10 Std. Spielzeit, Ausweis, nicht in Haft, nicht im Ausschuss. WH: `board_member`. Ohne Programm: `platform_required`. |
| EL3 | C und E unterschreiben für B, B für sich selbst | B: `self_support`. Jeder Bürger unterschreibt genau einmal je Wahl (`already_supported`). Mit 3 Unterschriften ist B zugelassen, ohne bis zum Ende der Aufstellung: Kaution zurück, nicht zugelassen. |
| EL4 | E spendet $10 an B, B schlägt ein Plakat an | Spenden öffentlich, $1–$200 je Spender (`donor_cap`), Kasse bis $2.000 (`fund_cap`). Plakat $5 aus der Kasse, eines je Tafel. |
| EL5 | C wählt B | Bestätigung, dann geheim gespeichert. Zweite Stimme: `already_voted`. Mit C2 (derselbe Spieler): ebenfalls `already_voted` (gehashte Spielerkennung). In Haft: `jailed`. |
| EL6 | WL zählt aus | Gegenzeichnung eines zweiten Ausschussmitglieds nötig (`signoff_requested`). Ohne Auszählung zählt der Server nach 12 Std. selbst. |
| EL7 | Ergebnis Gleichstand zwischen zwei Kandidaten | Genau eine Stichwahl (Abstimmung 24 Std.). Gleichstand dort: Los, als „Gewählt (Losentscheid)“ vermerkt. Unter 3 Stimmen: ungültig, neue Wahl nach 24 Std. |
| EL8 | Sieger steht fest | Sieger wird über den Job-Creator ins Bürgermeisteramt (Rang 1) gesetzt, der bisherige Inhaber entfernt. Kaution ab 10 % der Stimmen zurück, Restmittel an die Stadt. Ernennungsurkunde abholbar, Ergebnis im Archiv und im Amtsblatt. |
| EL9 | Amtsantritt scheitert (z. B. Job-Creator kurz nicht erreichbar) | `appoint_failed`, der Ausschuss sieht „Amtsantritt erneut versuchen“. |
| EL10 | `/wahlen` | Übersicht aller Ämter mit Inhaber, Amtszeit, laufender Wahl und letztem Ergebnis. |

### rm_church_legacy (Testament, Depot, Tod, Nachlass, Ehe, Friedhof)

| ID | Schritt | Erwartung |
|---|---|---|
| CL1 | B setzt ein Testament auf: C 60 %, E (per Kontonummer) 40 %, Depot an C, Häuser an E | Entwurf gespeichert. Summe ≠ 100 %: `shares_not_100`. B als eigener Erbe: `self_heir`. Unbekannte Kontonummer: `unknown_account`. |
| CL2 | NO beglaubigt den Entwurf (Gebühr $5) | NO wird gefragt und muss zustimmen. Testament gültig, gesiegelte Abschrift für B, altes Testament ersetzt und widerrufen. |
| CL3 | Statt NO bezeugen zwei Personen, eine davon PF | Ohne Geistlichen: `need_clergy`. Ein Erbe als Zeuge: `heir_as_witness`. Alle werden gefragt (`declined`). |
| CL4 | B legt Gegenstände und $120 ins Depot und entnimmt sie wieder | Höchstens 10 Posten, Gewicht und Bargeld begrenzt. Zwei gleichzeitige Änderungen: `depot_changed`. |
| CL5 | B stirbt, DR stellt mit `/todesfeststellung <id>` den Tod fest | Nur nach erfasstem Todesfall (`no_recorded_death`) und mit Zustimmung von B. Totenschein an DR. Konto eingefroren, Depot gesperrt, Ehe verwitwet, Berufe beendet. Meldung im Amtsblatt und im Kirchenbuch. |
| CL6 | NO eröffnet den Nachlass nach 48 Std. | Vorher: `too_early`. Konto anteilig an C und E, Depot als Erbstück für C (60 Tage), Häuser an E (neue Schlüssel), Hinterlegungen im Archiv an C. Ohne NO automatisch nach 96 Std. |
| CL7 | Ohne Testament: Ehepartner bzw. erblos | Ehepartner erbt alles. Ohne Ehepartner geht der Nachlass nach 14 Tagen an die Stadt. |
| CL8 | PF traut C und E | Beide werden gefragt, C zahlt $20. Urkunde für beide. C mit C2: `same_player`. Bereits verheiratet: `already_married`. |
| CL9 | C lässt sich ohne E scheiden | Einseitig zur doppelten Gebühr ($60). Urkunden widerrufen. Nennt C den Partner, muss er da sein (`partner_not_present`). |
| CL10 | PF bestattet B an Grab v2 (Sarg, Inschrift) | Sarg wird verbraucht. Belegt: `plot_taken`. Zweites Grab: `already_buried`. Grabstein erscheint bei allen im Umkreis. |
| CL11 | C legt Blumen nieder | Strauß wird verbraucht, Blumen-Prop am Grab. Erneut innerhalb 12 Std.: `flower_cooldown`. |
| CL12 | A widerruft eine Todeserklärung (`legacy_revoke`) | Nur solange der Nachlass nicht eröffnet ist (`not_revocable`). Konto und Depot werden wieder freigegeben. |

### rm_archives (Register, Tagebuch, Memoiren, Hinterlegung, Prüfung, Abschrift)

| ID | Schritt | Erwartung |
|---|---|---|
| AR1 | B kauft ein Tagebuch und benutzt es | Beim ersten Öffnen an B gebunden. Seiten bis 1.500 Zeichen, höchstens 40, nur der Reihe nach (`skip_page`). |
| AR2 | C liest das Tagebuch von B und versucht zu schreiben | Lesen ja, Schreiben `not_author`. Nach dem Versiegeln: `journal_sealed`, auch für B. |
| AR3 | B lässt 3 Memoiren drucken | Ab 3 Seiten (`too_few_pages`), $15 je Exemplar, höchstens 10, ein Auftrag je Stunde (`print_cooldown`). Inhalt als Schnappschuss, das Buch steht danach auch im Lesesaal. |
| AR4 | B hinterlegt eine gesiegelte Besitzurkunde und holt sie wieder ab | Gebühr $2, höchstens 12 je Charakter. Ungesiegeltes: `not_depositable`. Abholung nur im selben Archiv (`other_archive`). |
| AR5 | B lässt eine Urkunde und einen gefälschten Gewerbeschein prüfen | Echt: Aussteller, Inhaber, Gültigkeit, Registerstatus. Fälschung: „Fälschung“, Audit Schwere 2. |
| AR6 | AV legt einen Eintrag „Stadtchronik“ an | Nur mit `archive.write_official`. Einträge können nicht geändert werden. |
| AR7 | B sucht im Register nach `50%_` | Sonderzeichen werden maskiert, unter 2 Zeichen wird die Suche ignoriert. |
| AR8 | AD will eine versiegelte Akte lesen | `signoff_requested`, RI zeichnet gegen. Danach 30 Min. Einsicht. Ohne Recht: `record_sealed`. |
| AR9 | AV stellt C eine beglaubigte Abschrift eines Registereintrags bzw. des Gewerbescheins von C aus | C wird gefragt und zahlt $4. Ungültiges Dokument: `document_not_valid`. Höchstens 30 Abschriften je Tag. |

## 4. Exploit-Tests

### Dupe

| ID | Angriff | Erwartung |
|---|---|---|
| D-1 | Zwei Gebote gleichzeitig auf dasselbe Los | Sperre je Los und Wechsel des Höchstgebots nur bedingt auf das bisherige (`high_bid_id`). Das verlorene Gebot wird sofort erstattet (`outbid_race`). |
| D-2 | Los zweimal abschließen (Ablauf + Neustart, Zuschlag doppelt) | Statuswechsel nur aus `open`. Erstattung und Auszahlung nur aus `held`. `RefundAllHeld` beim Start erstattet nur, was noch hängt. |
| D-3 | Gewinn oder Rückgabe zweimal abholen | Abholung wechselt den Status bedingt vor der Ausgabe, die zweite: `nothing_to_collect`. |
| D-4 | Den letzten Vorrat eines Händlers zweimal kaufen | `sold + ? <= qty` im `UPDATE`, dann erst die Ware. Die zweite: `sold_out`. |
| D-5 | Raritäten eines Händlers doppelt ins Auktionshaus (Neustart im Aufenthalt) | `INSERT IGNORE` auf `source_ref` (`npc:<händler>:<aufenthalt>`). |
| D-6 | Zwei Käufer kaufen gleichzeitig den letzten Honig | `count >= ?` im `UPDATE`. Die zweite: `sold_out`, Geld zurück. |
| D-7 | Stand abbauen und gleichzeitig kaufen bzw. Kasse leeren | Abbau schließt bedingt (`status = 'open'`) und überführt Ware und Kasse in einer Transaktion. Danach: `stall_closed`. |
| D-8 | Rückgabe beim Marktmeister zweimal abholen | Löschen bzw. Statuswechsel bedingt, dann Ausgabe. |
| D-9 | Depot gleichzeitig von zwei Fenstern leeren | Versionszähler (`version = ?`). Der zweite: `depot_changed`, Ware zurück. |
| D-10 | Nachlass doppelt verteilen (Notar + Automatik, Neustart mittendrin) | `declared → executing` bedingt. Fortschritt je Schritt gespeichert, Konto je Erbe einzeln (`paid`). Erbstücke eindeutig je Nachlass und Erbe. |
| D-11 | Zwei Beisetzungen gleichzeitig an derselben Grabstelle bzw. derselben Person | Grabstelle ist Primärschlüssel, Charakter eindeutig. Der Sarg der verlorenen Anfrage kommt zurück. |
| D-12 | Hinterlegung zweimal abholen | `stored → returned` bedingt, dann erst die Ausgabe. |
| D-13 | Memoiren-Druck doppelt (zwei Anfragen) | Abklingzeit und Sperre je Charakter, bezahlt wird vor der Ausgabe, bei Fehler Rückbuchung. |

### Money-Spoofing

| ID | Angriff | Erwartung |
|---|---|---|
| M-1 | `aBid` mit negativem oder zu kleinem Betrag, `aConsign` mit Ausruf unter $1 | `invalid_bid` / `bid_too_low` / `invalid_price`. Ganze Cent, Grenzen aus der Konfiguration. |
| M-2 | `mBuy`/`mSell` mit eigenem Preis oder mehr als im Inventar | Preis aus dem Angebot des Servers, Menge gegen Vorrat, Inventar und Grenzen. |
| M-3 | `sBuy` mit altem Preis, nachdem der Betreiber den Preis erhöht hat | `price_changed`. Gekauft wird nur zum Preis, den der Käufer gesehen hat **und** der noch gilt. |
| M-4 | `pPlace` mit erfundenem Standgeld oder ausgedachter Zone | Zone, Stadt, Standgeld und Pacht bestimmt der Server aus der Position. |
| M-5 | `eDonate` über der Grenze, an nicht zugelassene Kandidaten oder an sich selbst | `donor_cap` / `fund_cap` / `invalid_candidate`. |
| M-6 | `tSave` mit Anteilen über 100 % oder negativen Anteilen | `shares_not_100` / `invalid_share`. Die Aufteilung ist exakt, der Rest geht an den größten Anteil. |
| M-7 | `pWithdraw` mit mehr Bargeld als im Depot | `not_enough_money`, Betrag gegen die Obergrenze gekappt, versionierter `UPDATE`. |
| M-8 | `cCopy` mit Gebühr für einen anderen ohne dessen Zustimmung | Zustimmung des Empfängers, er zahlt (`customer_no_money`). |

### Job-Bypass und Capability-Escalation

| ID | Angriff | Erwartung |
|---|---|---|
| J-1 | B ruft `lOpen`, `lHammer`, `aWithdraw`, `lRemove`, `eAnnounce`, `eCount`, `eAppoint`, `xDeclare`, `xExecute`, `tNotary`, `mMarry`, `gBury`, `rWrite`, `cCopy` direkt auf | `no_capability` (Job-Creator: Dienst, Zone, Rang, Suspendierung). |
| J-2 | SH räumt einen ordnungsgemäßen Stand | `removal_not_allowed`. Räumung nur bei fehlendem Schein, in einer Sperrzone oder nach Ablauf. |
| J-3 | WL zählt ohne Gegenzeichnung bzw. zeichnet sich selbst gegen | `signoff_requested`. Gegenzeichnen muss ein anderes Ausschussmitglied. |
| J-4 | Bürgermeister tritt in den Wahlausschuss ein | Doppeljob-Matrix: verboten. |
| J-5 | AV stellt die 31. Abschrift am Tag aus, PF bezeugt das 11. Testament | Quote des Job-Creators: `quota_exhausted`. |
| J-6 | AD liest eine versiegelte Akte ohne Richter | `signoff_requested`, keine Einsicht. |
| J-7 | DR erklärt einen lebenden Charakter für tot | Ohne erfassten Todesfall: `no_recorded_death`. Ohne Zustimmung: `declined`. |

### Wahlmanipulation (Election-Rigging)

| ID | Angriff | Erwartung |
|---|---|---|
| E-1 | Zweimal wählen (zwei Anfragen gleichzeitig, Zweitcharakter) | Wählerverzeichnis mit Primärschlüssel `(election_id, cid)` und gehashter Spielerkennung, Stimmzettel in derselben Transaktion. |
| E-2 | `eVote` für einen nicht zugelassenen oder zurückgezogenen Kandidaten | `invalid_candidate`. |
| E-3 | Wahl außerhalb der Abstimmung oder fern vom Wahllokal | `not_voting` / `not_at_station`. |
| E-4 | Ausschuss oder Admin will sehen, wer wen gewählt hat | Unmöglich: Stimmzettel ohne `cid` und ohne Zeitstempel, nur zufälliges Token. |
| E-5 | Unterschriften fälschen (fremde ID, eigene Kandidatur) | Unterschrift nur vom Aufrufer selbst, `self_support`, `already_supported`. |
| E-6 | Ausschussmitglied kandidiert oder wählt den Ausgang durch Nicht-Auszählen | `board_member`. Ohne Auszählung zählt der Server nach 12 Std. automatisch. |
| E-7 | Stichwahl mehrfach erzeugen (Auszählung + Automatik) | `INSERT IGNORE` mit eindeutiger Herkunft (`parent_id`). |

### Gefälschte Dokumente (Forged-License-Bypass)

| ID | Angriff | Erwartung |
|---|---|---|
| F-1 | Marktstand außerhalb mit gefälschtem oder fremdem Handelsschein | Siegel geprüft, nur ein **eigener** gültiger Schein zählt (`no_trade_license`). |
| F-2 | Gefälschtes Testament oder fremde Abschrift beim Nachlass vorlegen | Der Nachlass liest nur das gültige Testament aus der Datenbank, nicht das Dokument. |
| F-3 | Gefälschtes Dokument hinterlegen oder abschreiben lassen | Hinterlegung nur mit Siegel, Abschrift nur bei Prüfstatus „gültig“ (`document_not_valid`). Prüfung meldet die Fälschung ins Audit. |
| F-4 | Gefälschte Ernennungs- oder Heiratsurkunde | Siegel und Register. Widerrufene Urkunden (Scheidung) gelten nicht mehr. |

### Markt-Blip-Spam und Mietmissbrauch (Market-Blip-Spam, Rental-Exploit)

| ID | Angriff | Erwartung |
|---|---|---|
| B-1 | Viele Kits nacheinander platzieren | Ein offener Stand je Charakter, 15 Min. zwischen zwei Aufbauten, höchstens 40 auf dem Server, Abstand 7 m. |
| B-2 | Stände dicht nebeneinander, um Blips zu stapeln | `too_close`. Blips nur für offene Stände, verschwinden beim Schließen sofort. |
| B-3 | Stand mit 2 Std. bezahlen und dauerhaft stehen lassen | Ablauf schließt den Stand automatisch. Verlängern nur gegen Bezahlung und bis höchstens 72 Std. |
| B-4 | Platzierung mit erfundener Position (weit weg, unter der Karte, in der Luft) | Höchstens 5 m von der Figur, Höhenunterschied höchstens 3 m (`too_far` / `invalid_position`). |
| B-5 | Einen Stand in der Sperrzone einer Bank „hineinschieben“ (Platz knapp außerhalb wählen, dann erneut platzieren) | Prüfung bei jeder Platzierung auf dem Server, der Stand bewegt sich danach nicht mehr. |
| B-6 | `GlobalState.rm_markets` vom Client setzen | `rm_*`-Schlüssel sind geschützt (Zurücksetzen und Audit). |

### Weitere Angriffe

| ID | Angriff | Erwartung |
|---|---|---|
| X-1 | Auction-Sniping per Skript in der letzten Sekunde | Gebot verlängert auf 5 Min. Restzeit, höchstens 12-mal. Gebote je Charakter mit 3 s Abklingzeit. |
| X-2 | Saal: Zuschlag sofort nach dem eigenen Gebot (Absprache mit dem Auktionator) | Aufrufe frühestens 5 s nach dem letzten Gebot, Zuschlag erst nach zwei Aufrufen. Der Auktionator kann nicht selbst bieten. |
| X-3 | Spam auf Ansichten, Suche und Prüfung | Rate-Limits je Callback, Abklingzeiten (Gebote, Käufe, Schreiben, Prüfen, Druck). |
| X-4 | SQL-Muster in der Registersuche (`%`, `_`, `\`) | Maskiert, Parameter statt Text im SQL. |
| X-5 | NUI offen lassen, Fokus hängen lassen | ESC/Rücktaste und ✕ schließen, der Fokus wird freigegeben. Jede Aktion prüft Ort und Recht am Server neu. |
| X-6 | Nach dem Tod mit dem Charakter weiterspielen | Beim Login Hinweis bzw. Trennung (einstellbar). Konto gesperrt, Depot gesperrt, keine Berufe. |

## 5. Bekannte Grenzen / im Spiel zu prüfen

- **Nur Richtwerte, auf der eigenen Karte zu prüfen:**
  - Koordinaten: Auktionshäuser (Theke, Saal), Händlerplätze, Marktplätze und Marktmeister, Sperrzonen und Gleisstrecken, Wahllokale und Anschlagtafeln, Kirchen- und Notariatspulte, Friedhöfe und Grabstellen, Archive
  - Modelle und Props (Marktstand, NPC-Verkäufer, Händler, Grabstein, Blumen), Blip-Sprites, Szenarien
- Natives (Platzierungsvorschau, Props, Radius-Blips) sind nicht im Spiel getestet.
- Die Sperrzonen sind Kreise und Strecken. Gleise außerhalb der eingetragenen Strecken sind nicht gesperrt und müssen bei Bedarf ergänzt werden.
- Die geheime Wahl verhindert die Zuordnung in der Datenbank. Wer Server-Logs oder den Datenbankverkehr live mitliest, könnte zeitlich korrelieren. Das Log des Servers schreibt bei der Stimmabgabe keinen Kandidaten.
- Ein erfasster Todesfall setzt `rm_doctor` voraus. Ohne `rm_doctor` geht die Todeserklärung nur per Admin-Befehl.
- Die Erbfolge überträgt Häuser nur, wenn der Erbe seine Hausgrenze nicht überschreitet. Sonst bekommt der nächste Erbe das Haus. Ohne passenden Erben (und bei erblosem Nachlass) bleibt es auf den Verstorbenen eingetragen. Das steht im Nachlassprotokoll, das Grundbuchamt muss es von Hand bearbeiten.
- Die Vorschau im Browser ersetzt keinen Test im Spiel.

## 6. Abnahme

- Alle automatischen Tests grün, Syntax-Checks ohne Fehler.
- Funktionstests AU1–AR9 im Spiel durchgespielt.
- Exploit-Tests: jeder Angriff scheitert, Audit-Einträge vorhanden.
- Abgaben `auction` und `market` gesetzt, neue Rechte bei Sheriff und Amtsstube nachgetragen (bestehende Server), Ränge der neuen Berufe im Editor geprüft, ACE `rm.legacy.admin` vergeben.
