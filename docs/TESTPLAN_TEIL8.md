# Testplan Teil 8 – Saloon, Theater & Boxen, Jahrmarkt, Turniere, Rausch-Ereignisse, Fotografie & Zeitung

Module:

- `rm_saloon`
- `rm_theater_boxing`
- `rm_fair_circus`
- `rm_tournaments`
- `rm_events_rush`
- `rm_photography`

Dazu kommen:

- Bridge 1.6: Wett-Treuhand `RM.Wagers` und Totalisator-Aufteilung `RM.Pari`
- Vergnügungssteuer (`amusement`) in rm_government
- neue Rechte, Presets und Items im Job-Creator bzw. in ox_inventory

Ziel wie in den Teilen 1 bis 7: Ein manipulierter Client darf nichts erreichen, was das normale UI nicht erlaubt. Server-Autorität gilt besonders für:

- Ausschank, Lagerbestand, Preise
- Karten, Würfel und Einsätze (Blackjack, Poker)
- Eintrittskarten, Gagen, Trinkgeld
- Boxkämpfe, Wertung und Wetten
- Jahrmarktsspiele, Punkte, Preise, Tombola
- Turnier-Startgeld, Zeiten und Treffer, Preisgeld
- Claims, Funde, Ankauf
- Fotos, Presseausweise, Zeitungsausgaben

Jeder Angriff unten muss scheitern. Wo angegeben, muss er im Audit landen (`rm_audit_log`, ab Schwere 2 auch in der Konsole).

## 1. Automatische Tests (ohne Spiel)

```bash
lua5.4 tests/run_all.lua
```

Stand dieser Etappe: **1553 bestanden, 0 fehlgeschlagen**. Teil 8 bringt 95 neue Prüfungen in `tests/test_teil8.lua`.

| Bereich | Inhalt |
|---|---|
| Totalisator (Bridge) | Gewinner teilen den Topf nach Einsatz, Summe aus Auszahlungen und Hausanteil exakt gleich dem Topf; ohne richtigen Tipp alles zurück und kein Hausanteil; Hausanteil gedeckelt, kaputte Einsätze ignoriert |
| Saloon | Preis im erlaubten Rahmen, NPC-Aufschlag; Schlitten mit 6 × 52 verschiedenen Karten, Mischen behält alle Karten; Blackjack-Werte mit weichem Ass, Haus zieht bis 16 bzw. auf weicher 17, Abrechnung (3:2, Push, Bust, Haus-Blackjack); Poker-Bewertung (Royal Flush, Rad-Straße, Full House), Vergleich über die Beikarte, geteilter Topf mit Rest, Rake nur über den Antes und gedeckelt, Mindest-Stack gegen Nebentöpfe, erlaubte Aktionen, Abwerfen nur gültiger Positionen. Quelltext: Runde und Lager per bedingtem `UPDATE`, Pokerplatz verlassen nur mit passendem Stack |
| Theater & Boxen | Vorstellung prüfen (Titel, Beginn, Dauer, Preis, Plätze), Phasen nach Uhrzeit, Platznummern; 10-Punkte-Wertung, Punktentscheidung und Unentschieden, Elo nullsummig. Quelltext: Kartenverkauf ohne Überbuchung (`sold + ? <= capacity`), Gage genau einmal (`gage_paid = 0`), Wetten über die Treuhand mit Erstattung |
| Jahrmarkt | Zufall reproduzierbar aus dem Seed, Ziele im erlaubten Rahmen, Server rechnet Treffer nach, Abgaben geprüft (Anzahl, Zeit, Abstand), Kraftprobe 0–100 mit Bändern, Zeit-Plausibilität, Tagesgrenze der Punkte, Buden gedreht, Reiseroute, Tombola-Aufteilung; **Lua- und JS-Fassung rechnen identisch** (per `node`, sonst übersprungen). Quelltext: Ziehung genau einmal und beim Start nachgeholt |
| Turniere | Ausschreibung prüfen, Preise ohne Rundungsverlust (fehlende Plätze umverteilt), Rennwertung (Zeit, Gleichstand nach Meldung, DNF/DQ hinten), Schießwertung (Punkte, dann Treffer), Mehrspieler-Elo nullsummig, Kontrollpunkte nur in Reihenfolge, Teleport erkannt, Schusswertung nach Abstand, Zielplan, Waffenliste vorzeichenlos. Quelltext: Startgeld-Treuhand, Wetten getrennt von Teilnahme und Verband, bedingte Statuswechsel, Rennen misst der Server, Treffermeldung geprüft, Neustart erstattet |
| Rausch | Vorrat in 10-%-Stufen, gewichteter Fund mit Claim-Bonus, Claims mit Abstand und im Gebiet, Sättigung mit Halbwertszeit und Preisboden, jedes Stück erhöht die Sättigung, Adern laden gedeckelt nach, Planer-Chance je Prüfung, jede Art hat Orte, alle Funde ankaufbar. Quelltext: Vorrat per bedingtem `UPDATE` vor der Ware, fremder Claim sperrt, ein Claim je Charakter (Unique Key), Zeitaufwand/Abklingzeit/Tagesgrenze, Ware vor Geld mit Rückgabe, Admin-Befehl nur mit Recht |
| Fotografie & Zeitung | Blickkegel (Heading 0 = Norden), Motive nach Entfernung und begrenzt, Text bereinigt (Steuerzeichen, UTF-8, Länge), Bildbeschreibung, Ort und Sperrbereich, Ausgabe prüfen (doppelte Fotos zusammengefasst, Schlagzeile, Artikel, Fotos, Preis). Quelltext: Entwicklung genau einmal, Motive und Ort vom Server, Sperrbereich mit Recht und Ausweis, Portrait mit Zustimmung und Rückzahlung, nur gültige eigene Fotos, Lesen nur mit gültiger Zeitung |
| Job-Creator | Alle Rechte der sechs Module bekannt; Presets `saloon_valentine`, `theater_saint_denis`, `boxing_club`, `traveling_fair`, `tournament_league`, `newspaper` bekannt, spät nachgetragen und nur mit bekannten Rechten; Veröffentlichen mit Tagesquote |
| Querschnitt | Vergnügungssteuer, Bridge ab 1.6 (`RM.Wagers`, Migration `003_wagers.sql`), Manifeste, Migrationen nur `CREATE TABLE IF NOT EXISTS` ohne `DROP`, Logik-Dateien verweisen auf die Tests, Lua-Quelltext nur ASCII, jedes `Wait(0)` begründet, NUI mit Western-Thema, Tastatur-Schließen und ohne `innerHTML`, alle Items vorhanden |

Zusätzlich:

- `luac5.4 -p` auf alle Lua-Dateien und `node --check` auf alle NUI-Skripte.
- Die sechs neuen Oberflächen laufen in der Browser-Vorschau (`node tools/nui-preview/check.js`): jede Ansicht, jeder Reiter und jedes Ereignis ohne JS-Fehler, ESC gibt den Fokus frei.

## 2. Vorbereitung im Spiel

- `server.cfg` nach [`server.cfg.example`](./server.cfg.example). Alle sechs Module gehören in Schicht C. `rm_core_bridge` muss mindestens 1.6 sein, sonst fehlt die Wett-Treuhand.
- Teil 8 setzt Teil 1 bis 7 voraus:
  - rm_government: Stadtkassen und Vergnügungssteuer (Eintritt, Spiel, Wetten), Handelsabgabe (Probieramt), Umsatzsteuer (Ausschank, Portraits, Zeitung)
  - rm_civil_licenses: Dokument-Siegel (Eintrittskarten, Lose, Fotografien, Presseausweise, Zeitungen), Schürfschein (`mining`)
  - rm_seasons: Preisfaktor im Probieramt (optional)
  - rm_immersion: Namen auf Fotos nur für Bekannte (optional)
- **Bestehende Server:** Der Job-Creator trägt beim Start nur **neue** Berufe nach (hier `saloon_valentine`, `theater_saint_denis`, `boxing_club`, `traveling_fair`, `tournament_league`, `newspaper`). Die Saloons in Saint Denis, Blackwater und Rhodes laufen ohne Beruf als städtischer Betrieb (NPC-Wirt).
- Konten:
  - **A** Admin
  - **B** Bürger, **C** zweiter Bürger, **E** dritter Bürger
  - **SW** Saloonwirt (`saloon.manage`), **BD** Bedienung (`saloon.serve`), **CR** Croupier (`saloon.dealer`)
  - **TI** Intendanz (`theater.manage`), **DA** Darsteller im Theater
  - **RR** Ringrichter (`boxing.referee`), **PR** Promoter (`theater.manage` im Boxclub), **X1/X2** zwei Boxer
  - **JD** Jahrmarkt-Direktion (`fair.manage`), **AR** Artist (`fair.perform`)
  - **KR** Kampfrichter (`tournament.referee`)
  - **FG** Fotograf (`press.photograph`), **RP** Reporter (`press.photograph_restricted`), **CH** Chefredaktion (`press.publish`, `press.issue_pass`)
- Executor bzw. Testressource, um `TriggerServerEvent('rm:cb:<res>:<name>', reqId, ...)` direkt zu senden.

## 3. Funktionstests

### rm_saloon (Tresen, Blackjack, Poker)

| ID | Schritt | Erwartung |
|---|---|---|
| SA1 | B bestellt im Salon Lafayette (Saint Denis) 2 Whiskey | NPC-Wirt verlangt 25 % Aufschlag. Höchstens 5 je Bestellung. Bargeld weg, Ware im Inventar, Umsatzsteuer an die Stadt. |
| SA2 | Valentine: BD im Dienst, B öffnet die Karte | Bestellen beim Wirt gesperrt (`ask_staff`). BD bietet B 2 Bier an, B stimmt zu und zahlt. Betrag abzüglich Steuer in die Saloonkasse. Lagerbestand −2. |
| SA3 | SW setzt den Bierpreis auf 300 % | `price_out_of_range` (Rahmen 60–250 % des Richtpreises). |
| SA4 | SW kauft 20 Bier im Großhandel und lagert eigene Ware ein | Großhandel aus der Kasse, höchstens 50 je Auftrag und 200 im Lager. Einlagern nimmt die Ware aus dem Inventar. |
| SA5 | B spielt Siebzehn und Vier mit $10 Einsatz | Server teilt aus dem Schlitten (6 Decks, neu gemischt unter 30 %). Ohne Zug in 45 s automatisch Stehen. Blackjack zahlt 3:2. Kann die Kasse das Doppelte des Einsatzes nicht decken: `house_broke`. |
| SA6 | B, C, E setzen sich an den Pokertisch Valentine | Mindest-Stack (Ante + volle Setzrunden) verhindert Nebentöpfe. Feste Limits, höchstens 3 Erhöhungen, bis zu 3 Karten tauschen, 30 s je Zug. Rake an die Kasse, bei Croupier 30 % des Rake an CR. |
| SA7 | B steht während der Hand auf | Hand wird aufgegeben, Stack nach der Hand ausgezahlt. Wer sich über 6 m entfernt, steht nach der Hand automatisch auf. |

### rm_theater_boxing (Theater, Boxclub)

| ID | Schritt | Erwartung |
|---|---|---|
| TH1 | TI plant „Der Goldene Hahn“ in 60 Min., 45 Min., $3, 40 Plätze, und trägt DA in die Besetzung ein | Höchstens 6 geplante Vorstellungen, Besetzung höchstens 8 aus dem Haus. |
| TH2 | B kauft an der Theaterkasse 2 Karten | Gesiegelte Eintrittskarten mit Platznummer. Höchstens 4 je Kauf, nie mehr als die Platzzahl. |
| TH3 | B löst die Karte am Einlass ein (20 Min. vor Beginn) | Karte wird entwertet, B zählt zum Publikum. Vor dem Einlass: `not_doors`. |
| TH4 | TI hebt den Vorhang, beendet die Vorstellung, zahlt $20 Gage je Darsteller | Gage nur ab 3 zahlenden Gästen, höchstens $25 je Darsteller, genau einmal. |
| TH5 | B gibt DA Trinkgeld und bewertet mit 5 Sternen | Trinkgeld bis $20, 10 s Abklingzeit. Bewertung nur nach Einlass, einmal, bis 3 Std. nach Beginn. |
| TH6 | TI sagt eine Vorstellung mit verkauften Karten ab | Alle Karten aus der Kasse erstattet und gesperrt. |
| BX1 | PR setzt X1 gegen X2 an (3 Runden, Börsen $10/$3) | Beide Boxer stimmen zu. Höchstens 3 offene Kämpfe, Börsen höchstens $200 je Boxer. |
| BX2 | B wettet $5 auf X2; X1 und ein Clubmitglied versuchen zu wetten | B: Wette in Treuhand. X1: `boxer_cannot_bet`. Mitglied: `staff_cannot_bet`. Höchstens $100 je Kampf und Person. |
| BX3 | RR gibt den Ring frei, wertet jede Runde (10-Punkte-System) | Wettschluss mit dem ersten Gong. Runden 90 s, Pause 30 s. Ungewertete Runden zählen 10-10. |
| BX4 | X1 verlässt die Seile länger als 5 s bzw. zieht eine Waffe | Disqualifikation, X2 gewinnt. |
| BX5 | Kampf nach Punkten entschieden | Börsen aus der Clubkasse, Wetttopf minus 10 % an die richtigen Tipps, Rangliste (Elo) aktualisiert. „Ohne Wertung“ erstattet alle Wetten. |

### rm_fair_circus (Jahrmarkt & Zirkus)

| ID | Schritt | Erwartung |
|---|---|---|
| FC1 | B kauft am Tor einen Tagespass | $1, gilt bis Mitternacht. Mitglieder des Jahrmarkts brauchen keinen. |
| FC2 | B spielt Schießbude und Hau den Lukas | Der Server schickt den Seed, die Oberfläche nur Zeitstempel und Klickpunkte. Der Server rechnet nach. Höchstens 300 Punkte je Tag. |
| FC3 | B tauscht 120 Punkte gegen eine Stoffpuppe | Punkte abgezogen, Sammelstück ohne Händlerwert. |
| FC4 | B kauft 5 Tombola-Lose | Gesiegelte Lose mit Nummer. Höchstens 20 je Person und 500 je Aufenthalt. |
| FC5 | AR tritt 10 Min. in der Manege auf, C und E schauen zu | Prämie $1,50 je fremdem Zuschauer (höchstens $15) aus der Jahrmarktskasse, ab 2 Zuschauern mit halber Zeit. Trinkgeld in den Hut bis $20. |
| FC6 | JD ordnet nach 12 Std. den Abbau an | Tombola wird gezogen (20 % an den Jahrmarkt, Rest an den Gewinner). Aufbau am gewählten Ort. Vorher: `too_early_move`. Ohne Eingriff zieht der Jahrmarkt nach 72 Std. weiter. |

### rm_tournaments (Rennen, Zielschießen, Ranglisten)

| ID | Schritt | Erwartung |
|---|---|---|
| TU1 | KR schreibt am Verbandsbrett ein Rennen aus („Ritt um Valentine“, $5 Startgeld, Treppchen, Sponsor $50) | Höchstens 4 offene Turniere. Sponsor muss in der Verbandskasse sein. |
| TU2 | B und C melden sich an, E wettet $5 auf B | Startgeld in Treuhand. Starter und Verbandsmitglieder wetten nicht. Abmelden erstattet, solange niemand auf den Starter gewettet hat. |
| TU3 | KR startet an der Strecke | Wettschluss. Wer nicht am Start ist, bekommt „ohne Wertung“. Countdown 10 s. Losreiten vor dem Startschuss: Frühstart (DQ). |
| TU4 | B und C reiten die Kontrollpunkte ab | Der Server misst die Zeit, Kontrollpunkte nur in Reihenfolge. Teleport oder unmögliche Geschwindigkeit: DQ. Zeitlimit: ohne Wertung. |
| TU5 | Ergebnis | Topf minus 10 % nach Treppchen verteilt, fehlende Plätze rückverteilt. Wetten auf den Sieger, Ranglisten (Elo, Bestzeit) aktualisiert. |
| TU6 | Zielschießen „Schießstand Valentine“ mit B, C, E | Reihenfolge ausgelost, 8 Ziele je Schütze, 4 s je Ziel. Treffer zählen nach Abstand zur Mitte, nur vom Stand und mit erlaubter Waffe. KR bestätigt, sonst automatisch nach 15 Min. |
| TU7 | Niemand startet innerhalb von 30 Min. nach dem Beginn | Automatische Absage, Startgelder und Wetten zurück. |

### rm_events_rush (Gold-, Silber-, Kupfer- und Edelsteinrausch, Probieramt)

| ID | Schritt | Erwartung |
|---|---|---|
| RU1 | A startet `/rausch start gold_rush dakota_bend 4` | Meldung an alle und im Amtsblatt. Gebiet und Fundstellen auf der Karte. Ohne Admin: ab 6 Spielern plant der Server selbst (höchstens 2 gleichzeitig, mindestens 3 Std. Abstand). |
| RU2 | B (Schürfschein, Claim-Pflöcke) steckt mit `/claim` einen Claim ab | 8 s Arbeit, Pflöcke weg, $15 an die Stadtkasse. Kreis 10 m, mindestens 24 m zum nächsten Claim, ein Claim je Rausch. |
| RU3 | B wäscht an einer Fundstelle im eigenen Claim | 14 s, Fund nach Gewicht, im eigenen Claim 25 % weniger Nieten. Stelle 45 s Pause, Werkzeug verschleißt selten. Höchstens 120 Einheiten je Tag. |
| RU4 | C arbeitet im Claim von B | `foreign_claim`, B bekommt Bescheid (höchstens alle 2 Min.). |
| RU5 | Vorrat erschöpft | Rausch endet für alle, Meldung. |
| RU6 | B verkauft beim Probieramt 23 Goldstaub | Preis sinkt mit der verkauften Menge (nie unter 25 %, Halbwertszeit 18 Std.). Handelsabgabe an die Stadt. Höchstens 50 Stück je Verkauf und $600 je Tag. |

### rm_photography (Kamera, Dunkelkammer, Portrait, Presseausweis, Zeitung)

| ID | Schritt | Erwartung |
|---|---|---|
| PH1 | FG belichtet mit `/kamera Viehauktion` eine Szene | 6 s stillhalten, Platte weg, belichtete Platte mit Nummer. Motive (Blickkegel 40°, 30 m, höchstens 6), Ort und Wetter bestimmt der Server. 20 s Abklingzeit. |
| PH2 | FG entwickelt die Platte in der Dunkelkammer | 20 s, 1 Chemikalie. Gesiegelte Fotografie mit Ort, Wetter, Motiven, Bildunterschrift und Fotograf. Eine Platte entwickelt sich genau einmal. |
| PH3 | FG macht einen Abzug | Original muss im Inventar sein, $0,50 und 1 Chemikalie, Kennzeichnung „Abzug“. |
| PH4 | FG bietet B am Portrait-Platz ein Portrait für $12 an | B stimmt zu und zahlt vorab. Misslingt die Aufnahme, gibt es das Geld zurück. Portrait auf den Namen von B. |
| PH5 | CH stellt RP einen Presseausweis aus, RP fotografiert vor Sisika | Ausweis 30 Tage gültig. Im Sperrbereich nur mit `press.photograph_restricted` und gültigem eigenem Ausweis (`no_press_pass`). Widerruf macht ihn sofort ungültig. |
| PH6 | CH veröffentlicht Ausgabe Nr. 24 mit 2 Artikeln und 2 Fotos | Fotos müssen gültige Fotografien im Inventar von CH sein. Höchstens 4 Ausgaben je Tag (Quote). Meldung an alle. |
| PH7 | B kauft am Zeitungsstand die aktuelle und eine ältere Ausgabe und liest mit `/zeitung` | Gesiegelte Zeitung. Lesen nur mit gültiger Zeitung dieser Ausgabe. Archiv der letzten 12 Ausgaben. |

## 4. Exploit-Tests

### Dupe

| ID | Angriff | Erwartung |
|---|---|---|
| D-1 | Zwei Bestellungen gleichzeitig auf den letzten Whiskey | Lager per `qty >= ?` im `UPDATE`. Die zweite bekommt `out_of_stock`, Geld zurück. |
| D-2 | Blackjack-Runde zweimal abrechnen (Stehen + Zeitablauf gleichzeitig) | Abschluss nur per `WHERE id = ? AND status = 'open'`. |
| D-3 | Pokerplatz zweimal verlassen | `DELETE … WHERE table_id = ? AND cid = ? AND stack = ?`. Nur der erste zahlt aus. |
| D-4 | Mehr Karten verkaufen als Plätze (viele Käufer gleichzeitig) | `sold + ? <= capacity` im `UPDATE`. Wer zu spät kommt, bekommt `sold_out`. |
| D-5 | Gage doppelt auszahlen | `gage_paid = 0 → 1` per bedingtem `UPDATE`. |
| D-6 | Eintrittskarte, Los oder Zeitung kopieren | `RedeemDocument` bzw. Siegel und Datenbankeintrag. Kopien scheitern. |
| D-7 | Tombola zweimal ziehen (Weiterzug + Neustart) | `drawn = 0 → 1`. Offene Ziehungen werden beim Start genau einmal nachgeholt. |
| D-8 | Turnier zweimal abschließen bzw. Startgeld doppelt erstatten | Statuswechsel nur aus dem erwarteten Zustand. Einträge `paid → refunded/settled` nur einmal. |
| D-9 | Dieselbe Fundstelle von zwei Spielern gleichzeitig, letzte Einheit im Vorrat | `pool_left >= ?` im `UPDATE`, dann erst die Ware. Scheitert die Ausgabe, kommt der Vorrat zurück. |
| D-10 | Platte zweimal entwickeln (zwei Anfragen) | `WHERE id = ? AND status = 'exposed'`. Die zweite: `plate_spoiled`. |

### Money-Spoofing

| ID | Angriff | Erwartung |
|---|---|---|
| M-1 | `buy`/`serve` mit eigenem Preis oder eigener Menge | Preis aus der Karte des Servers, Menge 1–5. |
| M-2 | `bjDeal` über dem Höchsteinsatz, `pkSit` mit eigenem Stack | `invalid_bet` / `invalid_buyin`. Einsätze in Cent als ganze Zahl, Bargeld wird abgezogen. |
| M-3 | `fGameEnd` mit erfundenen Treffern, unmöglichen Zeiten oder zu vielen Schüssen | Der Server simuliert aus dem eigenen Seed: `too_many_shots`, `shot_out_of_time`, `shots_too_fast`, `too_late`, `too_early`. Punkte gedeckelt (300 je Tag). |
| M-4 | `tBet` mit Pick außerhalb der Starter, Betrag über dem Limit | `invalid_pick` / `bet_limit`. Totalisator verteilt nur den echten Topf. |
| M-5 | `aSell` mit eigenem Preis, mehr als im Inventar | Preis aus Sättigung und Saison, Menge gegen Inventar und Tagesgrenze gekappt. Bei Zahlungsfehler Ware zurück und Steuer rückgebucht. |
| M-6 | `pPortrait`/`pBuy` mit eigenem Preis | Portrait im Rahmen $1–$25, Zeitungspreis aus der Ausgabe. Zustimmung nötig. |
| M-7 | Trinkgeld an sich selbst, an Nicht-Bedienung oder über der Grenze (Saloon, Theater, Manege) | `invalid_target`, `not_staff`/`not_performer`, `invalid_amount`. Trinkgeld ist eine Überweisung aus dem eigenen Bargeld, Abklingzeit 10 s. |

### Job-Bypass und Capability-Escalation

| ID | Angriff | Erwartung |
|---|---|---|
| J-1 | B ruft `serve`, `setPrice`, `wholesale`, `thPlan`, `thGage`, `bxCreate`, `bxScore`, `fMove`, `fPerformStart`, `tCreate`, `tStart`, `pDevelop`, `pPortrait`, `pPublish`, `pIssuePass` direkt auf | `no_capability` bzw. `not_on_duty`. |
| J-2 | FG veröffentlicht eine Ausgabe, RP stellt Ausweise aus | `no_capability`. |
| J-3 | CH veröffentlicht die fünfte Ausgabe am Tag | Quote des Job-Creators: `quota_exhausted`. |
| J-4 | KR meldet sich zum eigenen Turnier an oder startet als Teilnehmer | `own_tournament`. |
| J-5 | X1 wertet als Ringrichter den eigenen Kampf | `own_fight`. |

### Wettbetrug und Absprachen

| ID | Angriff | Erwartung |
|---|---|---|
| W-1 | Boxer wettet auf den Gegner und verliert absichtlich | Boxer wetten gar nicht (`boxer_cannot_bet`), Clubmitglieder auch nicht. |
| W-2 | Turnierstarter wettet auf einen Mitstarter, Kampfrichter auf seinen Favoriten | `entrant_cannot_bet`, `staff_cannot_bet`. |
| W-3 | Auf einen Starter wetten und ihn dann abmelden lassen | Abmelden mit Wetten gesperrt (`has_bets`). Absage erstattet alle Wetten. |
| W-4 | Nach Wettschluss noch wetten | Wetten nur im Status `open` bzw. bis zum ersten Gong (`bets_closed`). |
| W-5 | Neustart während eines Kampfes oder Turniers | Laufende Turniere werden abgebrochen und erstattet, offene Wett-Töpfe aufgelöst. |

### Position, Zeit und Treffer

| ID | Angriff | Erwartung |
|---|---|---|
| P-1 | Rennen: Kontrollpunkt per Teleport, Abkürzung, Frühstart | Server liest die Position (500-ms-Takt): DQ wegen unmöglicher Geschwindigkeit bzw. Frühstart, Kontrollpunkte nur in Reihenfolge. |
| P-2 | Zielschießen: `tHit` für fremde Ziele, außerhalb des Fensters, doppelt, aus der Nähe, mit verbotener Waffe | `not_your_turn`, `target_gone`, `already_hit`, `too_close`, `weapon_not_allowed`, `not_at_stand`. Abgelehnte Treffer werden gezählt und im Audit vermerkt. |
| P-3 | Claim außerhalb des Gebiets oder auf einem fremden Claim abstecken | `outside_rush` / `too_close_to_claim`. |
| P-4 | Foto mit erfundenen Motiven, Ort oder Wetter | Kein Client-Wert zählt. Motive aus der Position und Blickrichtung des Servers, Ort und Wetter aus der Bridge. |
| P-5 | Arbeit (Schürfen, Abstecken, Belichten, Entwickeln, Portrait) abbrechen und trotzdem zählen lassen | Bewegung, Tod oder Abbruch [X] beendet ohne Wirkung. Zustandsänderung erst nach dem Timer. |

### Gefälschte Dokumente

| ID | Angriff | Erwartung |
|---|---|---|
| F-1 | Eintrittskarte oder Los mit erfundener Nummer | Siegel stimmt nicht, Einlass bzw. Gewinn abgelehnt, Audit. |
| F-2 | Fotografie mit erfundenen Daten in eine Ausgabe setzen | `photo_not_valid`. |
| F-3 | Presseausweis eines anderen nutzen | Nur ein **eigener** gültiger Ausweis zählt (`holder_cid`). |

### Weitere Angriffe

| ID | Angriff | Erwartung |
|---|---|---|
| X-1 | Spam auf Ansichten und Käufe | Rate-Limits je Callback, Abklingzeiten (Trinkgeld, Zeitungskauf, Kamera, Fundstellen). |
| X-2 | NUI offen lassen, Fokus hängen lassen | ESC/Rücktaste und ✕ schließen, der Fokus wird freigegeben. Jede Aktion prüft Ort und Recht am Server neu, ein offenes Fenster nützt nichts. |
| X-3 | State-Spam | `GlobalState.rm_rush` und `rm_paper` nur bei Änderung (gebündelt alle 2 s). Rennen-Marker nur während des eigenen Rennens mit `Wait(0)`. |

## 5. Bekannte Grenzen / im Spiel zu prüfen

- **Nur Richtwerte, auf der eigenen Karte zu prüfen:**
  - Koordinaten: Tresen, Spieltische, Theaterkasse, Einlass, Bühne, Ring, Wettschalter, Jahrmarktsplätze und Buden, Verbandsbretter, Rennstrecken und Kontrollpunkte, Schießstand und Zielpositionen, Rausch-Gebiete und Fundstellen, Probierämter, Fotostudios, Dunkelkammern, Zeitungsstände, Sperrbereiche
  - Modelle der Zielscheiben und Requisiten, Blip-Sprites, Szenarien und Animationen
- Natives (Zieltreffer per `HasEntityBeenDamagedByEntity` und Einschlagpunkt, Waffe des Peds, Gesundheit für K.o., Licht im Theater, Radius-Blips) sind nicht im Spiel getestet.
- Beim Zielschießen meldet der Client den Einschlag. Der Server prüft Fenster, Stand, Abstand und Waffe, kann aber einen gefälschten Einschlagpunkt innerhalb des Fensters nicht ausschließen. Deshalb bestätigt der Kampfrichter das Ergebnis.
- Stürzt der Server während der Auszahlung eines Turniers ab (Status `settling`), wird beim Start erstattet statt ausgezahlt.
- Kartenspiele sind Spiel um Bargeld. Ob das auf dem Server erlaubt ist, entscheidet die Serverleitung (Tische lassen sich schließen).
- Die Vorschau im Browser ersetzt keinen Test im Spiel.

## 6. Abnahme

- Alle automatischen Tests grün, Syntax-Checks ohne Fehler.
- Funktionstests SA1–PH7 im Spiel durchgespielt.
- Exploit-Tests: jeder Angriff scheitert, Audit-Einträge vorhanden.
- Vergnügungssteuer in den Städten gesetzt, Ränge der neuen Berufe im Editor geprüft, Verbands- und Clubkassen für Sponsoren und Börsen befüllt.
