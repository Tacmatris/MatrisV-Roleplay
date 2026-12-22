# Testplan Teil 5 – Justiz, Banden, Schmuggel, Geldwäsche, Rufzeichen, Ballistik

Module: `rm_justice_crime`, `rm_gangs_turf`, `rm_smuggler_tunnels`, `rm_ballistics`, `rm_laundering`, `rm_aliases`.

Ziel wie in den Teilen 1 bis 4: Ein manipulierter Client darf nichts erreichen, was das normale UI nicht erlaubt. Server-Autorität gilt besonders für:

- Urteile, Kaution und Begnadigung
- Überfälle und Beute
- Reviere und Schutzgeld
- Tunnel (auch ihre Lage)
- Waschgeschäfte
- Kopfgelder und Spurenkennungen

Jeder Angriff unten muss scheitern. Wo angegeben, muss er im Audit landen (`rm_audit_log`, ab Schwere 2 auch in der Konsole).

## 1. Automatische Tests (ohne Spiel)

```bash
lua5.4 tests/run_all.lua
```

Stand dieser Etappe: **1207 bestanden, 0 fehlgeschlagen**. Teil 5 bringt 100 neue Prüfungen in `tests/test_teil5.lua`.

| Bereich | Inhalt |
|---|---|
| Ballistik | Feuerwaffen-Präfixe, Seriennummern (auch weggefeilt), Riefenbild-Format, Zusammenfassen von Spuren (jüngste passende, Radius, Alter), Spuren in Reichweite, Ablauf und Höchstzahl, Projektil-Liste. Quelltext: Kennung nur per HMAC mit Server-Geheimnis, Schuss-Meldungen mit Ratenbegrenzung, Beweisstück trägt nur eine ID |
| Rufzeichen | Namen (Leerzeichen, Umlaute, Markup, Ziffern, reservierte Wörter), Stufen, Punkte je Tat mit Deckel, Abbau nach Ruhephase. Kopfgeld: Schwelle, Deckel, kleine Schritte, Rückbuchung bei 0, nach Auslieferung. Regionen höchstens 8. Quelltext: Treuhand per bedingtem `UPDATE`, Selbst-Auslieferung gesperrt, Geld aus der Staatskasse |
| Justiz | Anklagepunkte (doppelt, unbekannt, zu viele), Urteil (Strafrahmen, jeder Punkt entschieden, keine fremden Punkte, Gesamthaft), Termin, Verhandlung (zu früh, abwesend, in Abwesenheit nach Wartefrist), Rollenkonflikte auch über Zweitcharakter (Lizenz), Beute für Laden und Bank. Quelltext: Urteil nur einmal, Kaution genau einmal, Begnadigung mit Gegenzeichnung, Ziele atomar gesperrt, Bankbeute aus der Reserve |
| Reviere | Einfluss (Präsenz, Deckel, Gesetzesdruck, Boden des Halters, Zerfall), Führung, Beanspruchen, Kriegswertung (Gleichstand hält der Verteidiger), Zonen, Perioden. Quelltext: Rivalitätsquote `turf_war`, Kasse zu Kasse, Zustimmung der Geschäftsleitung, atomare Perioden |
| Geldwäsche | Firmennamen, Aufteilung Gebühr/Steuer/Auszahlung (Summe stimmt, **kein Gewinn möglich**), Höchstbeträge, Verdacht (Zuwachs, Deckel, Zerfall), Prüfchance, Bußgeld. Quelltext: Auszahlung genau einmal, Schwarzgeld vor der Buchung entfernt, Tagesdeckel |
| Tunnel | Eingangs-Erkennung, nutzbar, Verschleiß bis Einsturz, Instandsetzen (fremd, frisch versiegelt, **entdeckt bleibt entdeckt**), Suchchance, Schlüssel-Generation, Schmuggel-Mindestdauer und Ablauf, Abnehmer > Händler. Quelltext: Eingänge nur in `server_config.lua` (serverseitig), Tunnelbuch ohne Koordinaten |
| Job-Creator | Alle Teil-5-Capabilities vorhanden; Preset `court` spät nachgetragen, Richter begrenzt, Begnadigung nur mit Gegenzeichnung; Bande ohne Gesetzes-/Justiz-Rechte, Taten mit Quote und Betragsgrenze; Rivalitätsquoten für Laden, Bank, Revierkrieg, Schmuggel |

Zusätzlich:

- `luac5.4 -p` auf alle Lua-Dateien und `node --check` auf alle NUI-Skripte.
- Die sechs neuen Oberflächen laufen in der Browser-Vorschau (`node tools/nui-preview/check.js`): jede Ansicht, jeder Reiter und jedes Ereignis ohne JS-Fehler, ESC gibt den Fokus frei.

## 2. Vorbereitung im Spiel

- `server.cfg` nach [`server.cfg.example`](./server.cfg.example). Zwei Geheimnisse setzen:
  - `rm_document_secret` siegelt Ladung, Urteil, Kautionsquittung, Begnadigung, Gründungsurkunde, Waffenbesitzkarte und Steckbrief.
  - `rm_ballistics_secret` erzeugt die Riefenbild-Kennungen.
  - Beide jeweils mit mindestens 32 zufälligen Zeichen. Fehlt `rm_ballistics_secret`, wird eines in der Datenbank erzeugt (Warnung in der Konsole).
- Teil 5 setzt Teil 1 bis 4 voraus:
  - rm_law: Akte, Bußgeld, Haft, Fahndung, Dienststellen
  - rm_banking: Reserve, Zahlung
  - rm_government: Steuern, Stadtkassen
- **Bestehende Server:** Der Job-Creator trägt beim Start nur **neue** Berufe nach (hier `court`). Die neuen Rechte bestehender Berufe trägt der Admin im Editor (`/jobadmin`) nach (siehe [ARCHITEKTUR.md](./ARCHITEKTUR.md#teil-5-recht-und-unterwelt)):
  - Banden: `crime.rob_store`, `crime.rob_bank`, `gang.turf_war`, `smuggle.tunnel_build`, `launder.operate`
  - Gesetz: `law.tunnel_seal`, `law.identify_alias` (Sheriff, Marshal), `ballistics.register` (Marshal), `law.tunnel_seal` (Zoll)
  - Steuer: `economy.audit_company`
- Konten:
  - **A** Admin
  - **B** Bürger, **C** zweiter Bürger (andere Lizenz), **B2** Zweitcharakter von B
  - **G0/G1/G2** Bandenmitglieder (`tpl_gang`-Beruf, Rang 0/1/2), **R** Mitglied einer zweiten Bande
  - **D** Deputy (`sheriff`, Rang 1), **M** Marshal, **Z** Zöllner (`customs`), **ST** Steuerprüfer (`tax_collector`)
  - **K** Kanzlei (`court`, Rang 0), **AW** Anwalt (Rang 1), **SA** Staatsanwalt (Rang 2), **RI** Richter (Rang 3), **OR** Oberrichter (Rang 4)
  - **BM** Bürgermeisteramt (Gegenzeichnung), **GL** Geschäftsleitung eines Betriebs (`commerce`/`craft`/`transport`, Boss), **KJ** lizenzierter Kopfgeldjäger
- Executor bzw. Testressource, um `TriggerServerEvent('rm:cb:<res>:<name>', reqId, ...)` direkt zu senden und Schüsse auszulösen.

## 3. Funktionstests

### rm_justice_crime (Gericht und Überfälle)

| ID | Schritt | Erwartung |
|---|---|---|
| JC1 | SA erhebt in der Kanzlei Anklage gegen B (2 Punkte, Sachverhalt) | Akte `filed`, Eintrag in der rm_law-Akte. Höchstens 3 offene Verfahren je Person (`too_many_cases`). |
| JC2 | K setzt einen Termin in 30 Min. | Gesiegelte Ladung für B, nur im erlaubten Zeitraum (`invalid_hearing`). |
| JC3 | AW übernimmt die Verteidigung | B muss zustimmen (Anfrage am Bildschirm). |
| JC4 | RI setzt Kaution, B zahlt in der Kanzlei | Kaution `held`, Quittung. Sitzt B in Haft, wird B entlassen. Betrag nur innerhalb des Rahmens von RI (`amount_exceeds_limit`). |
| JC5 | Verhandlung mit B im Saal, RI am Richtertisch spricht das Urteil | Höchstens 5 Min. vor Termin (`too_early`). Je Punkt Strafe im Rahmen. Bußgeld über rm_law, Haft über rm_law (gedeckelt durch `justice.judge` des Rangs: RI 60 Min./$500). Kaution zurück, Urteil als Dokument. |
| JC6 | B erscheint nicht | Erst 15 Min. nach Termin (`defendant_absent`), Urteil in Abwesenheit, Kaution verfällt. |
| JC7 | B reicht Gnadengesuch ein, OR bewilligt | Gegenzeichnung durch BM. Erst danach Entlassung, Fahndung aufgehoben, Begnadigung als Dokument. Bußgelder bleiben. |
| JC8 | G0 überfällt den Gemischtwarenladen mit Waffe und Dietrich | Ohne Waffe `need_weapon`, ohne Dietrich `need_lockpick`. Skill-Check (Dietrich bricht bei Fehlschlag mit 35 %). Gesetz alarmiert, Laden 45 Min. gesperrt. Beute Schwarzgeld, gedeckelt je Bande und Person und Tag. |
| JC9 | G1 sprengt den Banktresor (Ladung, Zünder, Zündschnur 30 s) | Nur mit genug Gesetz im Dienst (`bank_robbery`: 3, Quote 1,5). Plündern in 3 Runden, je 4 % der Bankreserve (höchstens $4.000), aus `rm_banking`-Reserve. Bank 3 h, alle Banken 45 Min. gesperrt. |

### rm_gangs_turf

| ID | Schritt | Erwartung |
|---|---|---|
| GT1 | G0–G2 halten sich im Dienst im freien Revier auf | Einfluss steigt alle 5 Min. (je Mitglied, gedeckelt). D im Revier drückt ihn. |
| GT2 | G2 beansprucht das Revier | Ab 250 Einfluss und Führung. Die Karte zeigt den neuen Halter (GlobalState nur bei Änderung). |
| GT3 | R sagt Krieg um das Revier an | Ab 200 Einfluss, Rivalitätsquote `turf_war`, 10 Min. Vorlauf, 20 Min. Wertung nach Anwesenheit. Beide Banden und das Gesetz werden benachrichtigt. Danach 24 h Waffenruhe. |
| GT4 | G2 bietet GL Schutz an (`/schutzgeld` vor der Person) | GL wählt zu; erste Zahlung sofort von der Betriebskasse an die Bandenkasse. Höchstens 8 Verträge je Bande. |
| GT5 | Fälligkeit, Betriebskasse leer | `missed` +1; nach 2 Ausfällen endet der Vertrag. Verliert die Bande das Revier, endet der Vertrag ebenfalls. |
| GT6 | G0 erpresst einen Laden (ohne Vertrag) | 1× täglich je Laden, Schwarzgeld 40–110, Meldung an das Gesetz mit 50 %, Ruchlosigkeit `protection`. |

### rm_smuggler_tunnels

| ID | Schritt | Erwartung |
|---|---|---|
| ST1 | G1 öffnet `/tunnel` | Nur eigene und herrenlose Tunnel (als Gerücht), **ohne Koordinaten**. Die Eingänge erscheinen nur als Punkte in der Welt. |
| ST2 | G1 legt einen herrenlosen, eingestürzten Tunnel frei | Material (10 Bretter, 6 Steine, 2 Seile) wird verbraucht. Danach `hidden`, Zustand 100, Halter = Bande. |
| ST3 | G1 gibt einen Schlüssel aus, B geht mit dem Schlüssel hindurch | Schlüssel mit Tunnel und Generation. Durchgang 20 s, vorher absitzen (prüft der Client), Verschleiß 1 je Durchgang. |
| ST4 | G1 tauscht die Schlösser | Alle alten Schlüssel sind ungültig (`key_gen` + 1). |
| ST5 | D sucht mit `/tunnelsuche` in der Nähe eines Eingangs | Chance steigt mit Nähe und Benutzung in 24 h. Fund: `discovered`, Meldung an das Gesetz, Blip für alle mit `law.tunnel_seal`. |
| ST6 | D versiegelt den entdeckten Tunnel | 30 s. Danach `sealed`, alle Schlüssel ungültig. Die Bande kann ihn erst nach 24 h wieder freilegen (`sealed_recently`). |
| ST7 | G0 kauft beim Händler 4 Kisten, nimmt den Tunnel, verkauft beim Abnehmer | Kauf gegen Schwarzgeld, Rivalitätsquote `smuggling_run` (Zoll). Verkauf frühestens nach 6 Min., spätestens nach 120 Min. Mit Tunnel keine Meldung, ohne Tunnel 35 % Meldung an das Gesetz. |

### rm_ballistics

| ID | Schritt | Erwartung |
|---|---|---|
| BA1 | B schießt mehrmals an derselben Stelle | Eine Spur mit Hülsenzahl (zusammengefasst). Kennung vom Server (HMAC aus Seriennummer und Geheimnis). |
| BA2 | D sichert die Hülsen (`/spuren`) mit Beweisbeutel | Item mit Beweis-ID (ohne Riefenbild). Ohne Beutel `no_bag`. |
| BA3 | Arzt/D entnimmt ein Projektil aus dem Opfer (`/projektil`) | Nur frische Treffer am Opfer, höchstens 3 je Person. |
| BA4 | M wertet im Labor aus, vergleicht, macht einen Testschuss | Treffer im Register nennen den Halter (gestohlen gemeldete Waffen nicht als Täter). Der Testschuss findet auch weggefeilte Waffen. |
| BA5 | B feilt die Nummer weg (`/feilen`, Feile) | Nummer `ENTFERNT`. Eintragen unmöglich (`serial_removed`). Das Riefenbild bleibt gleich. |
| BA6 | D trägt die Waffe von C ein | C stimmt zu, zahlt $5 an die Stadtkasse und erhält eine Waffenbesitzkarte. |

### rm_laundering

| ID | Schritt | Erwartung |
|---|---|---|
| LA1 | B gründet im Handelsregister eine Firma | $250 an die Stadtkasse, Gründungsurkunde, eindeutiger Name (`name_taken`). Neugründung erst 7 Tage nach Auflösung. |
| LA2 | G1 wäscht im Kontor $1.000 über die Firma | Schwarzgeld wird sofort entfernt. 25 % Gebühr, Umsatzsteuer an die Stadt. Auszahlung an den Inhaber nach 2–6 h, Verdacht steigt. |
| LA3 | Tagesgrenzen | Firma $5.000, Person $3.000 je Tag (`company_daily_cap`, `char_daily_cap`). |
| LA4 | ST prüft die Firma | Chance nach Verdacht (5–90 %). Treffer: Firma eingefroren, offene Umsätze an den Staat, Bußgeld 50 % (höchstens $5.000), Akteneintrag. Gleiche Firma erst nach 24 h wieder prüfbar. |
| LA5 | B überträgt die Firma an C | C muss zustimmen und darf keine eigene Firma haben. |

### rm_aliases

| ID | Schritt | Erwartung |
|---|---|---|
| AL1 | B wählt ein Rufzeichen und maskiert sich (Halstuch) | Taten maskiert zählen auf das Rufzeichen, unmaskiert als Fahndung auf den echten Namen. |
| AL2 | B begeht maskiert mehrere Taten | Ruchlosigkeit steigt (je Tat gedeckelt), Kopfgeld ab 150 Punkten ($2 je Punkt, höchstens $5.000). Die Treuhand kommt aus der Staatskasse. |
| AL3 | D nimmt der gefesselten, maskierten B die Maske ab (`/demaskieren`) | Rufzeichen ist B zugeordnet (enttarnt). Das Fahndungsbuch zeigt den Namen. |
| AL4 | KJ bringt B gefesselt in eine Dienststelle (`/kopfgeld`) | Auszahlung genau einmal. Ruchlosigkeit sinkt auf 25 %, 90 Min. Schutz, Rufzeichen enttarnt, Akteneintrag. |
| AL5 | D druckt einen Steckbrief | Gesiegeltes Dokument mit Rufzeichen und Kopfgeld. |

## 4. Exploit-Tests

### Dupe

| ID | Angriff | Erwartung |
|---|---|---|
| D-1 | Zwei `wash`-Anfragen gleichzeitig mit demselben Schwarzgeld | Vorprüfung, dann Sperre je Firma mit erneuter Prüfung. `RemoveItem` vor der Buchung: Die zweite scheitert mit `not_enough_dirty`. |
| D-2 | Umsatz zweimal auszahlen lassen (Tick doppelt, Neustart) | `pending → paid` per bedingtem `UPDATE`. Schlägt die Auszahlung fehl, wird der Status zurückgesetzt, nie doppelt. |
| D-3 | Bank zweimal plündern (zwei Spieler, gleiche Runde) | Runde wird vor dem Timer reserviert. `TakeReserve` schlägt fehl → Runde zurück, kein Item. |
| D-4 | Kisten verkaufen und gleichzeitig noch einmal verkaufen | Sperre je Charakter, `open → sold` bedingt. Die zweite Anfrage bekommt `no_run`. |
| D-5 | Kaution zweimal zurückzahlen lassen (Urteil + Einstellung) | `bail_status = 'held'` als Bedingung. Nur die erste Abrechnung zahlt. |
| D-6 | Schlüssel nach dem Schlosstausch weiter benutzen | Generation passt nicht mehr (`no_access`). Der Tunnel taucht im Tunnelbuch des Schlüsselträgers nicht mehr auf. |

### Money-Spoofing

| ID | Angriff | Erwartung |
|---|---|---|
| M-1 | `rob` mit eigenem Beutebetrag | Beute rechnet nur der Server (Spanne, Tagesdeckel, Prozent der Reserve). Zusätzliche Argumente werden ignoriert. |
| M-2 | `verdict` mit Bußgeld oder Haft außerhalb des Strafrahmens | `out_of_range`. Gesamthaft über 240 Min.: `jail_too_long`. Über dem Rang-Rahmen: `amount_exceeds_limit` / `minutes_exceeds_limit`. |
| M-3 | `wash` mit negativem Betrag, Bruch oder über Tagesgrenze | `invalid_amount` bzw. Tagesdeckel. Auszahlung immer unter dem Eingang (Test „kein Gewinn möglich“). |
| M-4 | `offer` (Schutzgeld) über `max_amount` des Rangs | `amount_exceeds_limit`. Betrag zusätzlich im Konfig-Band ($10–$500). |
| M-5 | `buy` mit 0, 99 oder `-1` Kisten | `invalid_amount` (1..4). Preis kommt aus der Server-Konfiguration. |
| M-6 | Kopfgeld durch viele kleine Taten aufpumpen | Punkte je Tat gedeckelt, Kopfgeld gedeckelt ($5.000). Treuhand bucht in Schritten ≥ $10 und gibt bei 0 alles an die Kasse zurück. |

### Job-Bypass und Capability-Escalation

| ID | Angriff | Erwartung |
|---|---|---|
| J-1 | B (ohne Job) ruft `rob`, `declareWar`, `claim`, `extort`, `wash`, `repair`, `buy` direkt auf | `no_capability`. |
| J-2 | G0 (Rang 0) sprengt die Bank | `no_capability` (`crime.rob_bank` erst ab Rang 1). |
| J-3 | G0 überfällt nach 4 Läden am Tag einen fünften | `quota_exhausted`. |
| J-4 | Mitglied eines Nicht-Kriminellen-Berufs bekommt per Editor `gang.turf_war` | Reviere zählen nur Berufe der Fraktion `criminal`; Revier-Callbacks lehnen andere ab. |
| J-5 | AW (Anwalt) ruft `verdict` auf; SA verurteilt im eigenen Verfahren | `no_capability` bzw. `role_conflict`. Niemand richtet in eigener Sache, auch nicht über den Zweitcharakter (`self_case`). |
| J-6 | D ruft `seal` an einem verborgenen (nicht entdeckten) Tunnel auf | `not_discovered`. Erst die Suche macht ihn bekannt. |
| J-7 | Überfall ohne genug Gesetz im Dienst | `not_enough_rivals` aus `CheckActivityRule`. Gleiches für Revierkrieg und Schmuggel. |

### Double-Signoff- und Selbst-Genehmigung

| ID | Angriff | Erwartung |
|---|---|---|
| S-1 | OR ruft `pardonDecide(id, true)` zweimal schnell | Die erste fordert die Gegenzeichnung an (`signoff_requested`). Die zweite bekommt für 5 Min. `cooldown`. Selbst bei zwei bestätigten Gegenzeichnungen wirkt nur eine (`requested → granted` bedingt, danach `not_found`). |
| S-2 | OR gegenzeichnet seine eigene Begnadigung (zusätzlich `mayor_office`-Mitglied) | Der Job-Creator lehnt Selbst-Gegenzeichnung ab (Teil 1). |
| S-3 | Gegenzeichnungs-Token wiederverwenden | Einmal-Token, `invalid_token` im Job-Creator. |
| S-4 | B stellt ein Gnadengesuch für sich und bewilligt es als OR | Rollenkonflikt (`self_case`). |
| S-5 | GL bietet ihrem eigenen Betrieb als Bandenmitglied Schutz an | `own_business`. |

### Gefälschte Dokumente

| ID | Angriff | Erwartung |
|---|---|---|
| F-1 | Waffenbesitzkarte mit fremder Seriennummer per Item-Metadaten erzeugen | Siegel stimmt nicht (`rm_document_secret`). Die Abfrage liest nur die Datenbank, nie das Item. |
| F-2 | Urteil, Kautionsquittung, Begnadigung oder Gründungsurkunde fälschen | Ungültiges Siegel. Rechtswirkung haben nur Datenbank-Einträge (Akte, Status). |
| F-3 | Beweisbeutel mit erfundener Beweis-ID oder fremdem Riefenbild | Item trägt nur die Beweis-ID. Das Riefenbild steht nur in der Datenbank (`evidence_invalid`). |
| F-4 | `tunnel_key` mit erfundener Generation | Generation muss der aktuellen `key_gen` entsprechen. Die Metadaten setzt nur der Server über den Bridge-Adapter. |

### Weitere Angriffe

| ID | Angriff | Erwartung |
|---|---|---|
| X-1 | Kopfgeld doppelt einlösen (zwei KJ gleichzeitig) | Sperre `alias:<cid>` und `UPDATE … WHERE escrow = ?`. Nur einer bekommt Geld, der andere `no_bounty`. |
| X-2 | Selbst-Auslieferung (B2 liefert B aus) | `self_claim` (gleiche Lizenz). |
| X-3 | Zwei Überfälle gleichzeitig auf denselben Laden oder dieselbe Bank | `rm_crime_targets` per bedingtem `UPDATE`. Nur einer startet, der andere bekommt `target_cooldown` bzw. `heist_running`. |
| X-4 | Einfluss erschleichen (Teleport ins Revier, Spoof von Koordinaten) | Gezählt werden nur Spieler im Dienst, serverseitig per Ped-Position, je Seite gedeckelt. Tote zählen nicht. |
| X-5 | Tunnel-Koordinaten auslesen (Client-Dateien, NUI, Callbacks) | Die Eingänge stehen nur in `server_config.lua`, das ist kein Client-Skript. `mine` liefert sie nur Berechtigten, das Tunnelbuch gar nicht. |
| X-6 | Tunnel-Durchgang per `TriggerClientEvent`-Spoof (eigener Teleport) | Das Teleport-Event sendet nur der Server, mit dem Ziel aus der Server-Konfig. Ein eigener Teleport umgeht nur die Bewegung und erzeugt keinen Durchgang, keine Schmuggel-Markierung. |
| X-7 | Schüsse spammen, um Spuren zu fluten | Ratenbegrenzung je Spieler, Zusammenfassen nah beieinander, Höchstzahl aktiver Spuren (älteste fallen weg). |
| X-8 | Markt-/Blip-Spam: Reviere und Tunnel-Blips | GlobalState `rm_turf` nur bei Änderung (JSON-Vergleich). Tunnel-Blips nur für Gesetz, Neuaufbau nur alle 5 Min. bzw. nach Handlung. |
| X-9 | Lange Arbeit (Plündern, Waschen, Prüfen) abbrechen und doppelt zählen lassen | Abbruch bei Bewegung > 2,25 m, Tod, Verlassen und `cancel`. Zustandsänderung erst nach dem Timer, erneut geprüft. |
| X-10 | Gesperrte Firma weiter benutzen | `company_unavailable` nach Einfrieren. Auflösen nur ohne offene Umsätze. |

## 5. Bekannte Grenzen / im Spiel zu prüfen

- **Nur Richtwerte, auf der eigenen Karte zu prüfen:**
  - Koordinaten: Gerichte, Läden, Tresore, Reviere, Handelsregister, Kontore, Tunnel, Händler
  - Blip-Hashes, Szenario-Namen, Explosionstyp und -radius
- Natives (Fade, Mount-Prüfung, Explosion, Blips) und `weaponDamageEvent` sind nicht im Spiel getestet. Aufbau und Felder des Schadensereignisses unterscheiden sich je nach Server-Build.
- Die Ballistik erkennt Treffer am Opfer über `weaponDamageEvent`. Fehlt das Ereignis oder ist es gefiltert, entstehen nur Hülsen-Spuren, keine Projektile.
- Die Präsenz-Wertung in Revieren und Kriegen zählt Spieler im Dienst laut Job-Creator. Undercover-Gesetz zählt nicht als Druck.
- Absitzen vor dem Tunnel prüft nur der Client. Der Server kennt keinen Reittier-Native; ein Reiter wird beim Versetzen in der Regel abgeworfen.
- Die Vorschau im Browser ersetzt keinen Test im Spiel.

## 6. Abnahme

- Alle automatischen Tests grün, Syntax-Checks ohne Fehler.
- Funktionstests JC1–AL5 im Spiel durchgespielt.
- Exploit-Tests: jeder Angriff scheitert, Audit-Einträge vorhanden.
- Admin hat die neuen Capabilities bestehender Berufe geprüft (siehe Vorbereitung).
