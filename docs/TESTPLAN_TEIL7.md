# Testplan Teil 7 – Eisenbahn, Post & Postkutschen, Flussdampfer, Trecks, Kartografie

Module: `rm_railroad`, `rm_postal_stagecoach`, `rm_steamboats`, `rm_convoys`, `rm_cartography`.
Dazu: Bridge 1.5 (`RM.Cargo`, `RM.Travel`, `RM.Routes`, `RM.EntitySpeed`), Export `GetWagonByNet` in rm_stables.

Ziel wie in den Teilen 1 bis 6: Ein manipulierter Client darf nichts erreichen, was das normale UI nicht erlaubt. Server-Autorität gilt besonders für:

- Fahrkarten, Fahrgeld, Nachlösen
- Fracht und Pakete in Treuhand, Abholen, Raub
- Briefe, Telegramme, Abschriften
- Spieler-Züge und Dampfer (Spawn)
- Ein- und Ausfuhr am Hafen, Zollsatz
- Trecklohn, Überfälle, Hehler
- Erkundung, Landmarken-Prämien, gezeichnete Karten

Jeder Angriff unten muss scheitern. Wo angegeben, muss er im Audit landen (`rm_audit_log`, ab Schwere 2 auch in der Konsole).

## 1. Automatische Tests (ohne Spiel)

```bash
lua5.4 tests/run_all.lua
```

Stand dieser Etappe: **1430 bestanden, 0 fehlgeschlagen**. Teil 7 bringt 111 neue Prüfungen in `tests/test_teil7.lua`.

| Bereich | Inhalt |
|---|---|
| Routen (Bridge) | Kürzester Weg mit Umstieg, lange Strecke über drei Linien, gleicher/unbekannter Halt ohne Route, schnellere Linie gewinnt, Abschnitte ohne Fahrzeit ignoriert |
| Eisenbahn | Fahrpreis (Minuten × Klasse, Mindestpreis), Reisedauer begrenzt, Frachtgebühr je angefangenem kg (Express teurer), Linienzug mindestens 1 Minute, Einnahmen-Aufteilung ohne Rundungsverlust, Direktverbindung, Streckensperre bis Ablauf, Fahrstufen, Linien nur über bekannte Bahnhöfe. Quelltext: Abholen per bedingtem `UPDATE` mit Rückbuchung, Raub einmal je Sendung und Zug, Rivalitätsquote mit **Zahl** der Beteiligten, `RM.EntitySpeed` statt `GetEntitySpeed`, Züge nur mit Spawn-Token und Besitzerprüfung |
| Post | Postfachnummer normalisiert, Brieftext ohne Steuerzeichen und `<>`, Betreff einzeilig, Telegramm je Wort mit Mindestpreis, Paket je angefangenem kg, Laufzeit (selbes Amt sofort, sonst mindestens 1 Minute), Brief-Schlüssel, Kutschfahrt, **Boten-Prämien unter dem Porto**, Ämter mit eindeutigem Kürzel und alle erreichbar. Quelltext: Übergabe erst nach bedingtem Statuswechsel, Abschrift nur mit Gegenzeichnung (Handler per `AddEventHandler`), Zustellung nur an den Empfänger |
| Dampfer | Fahrpreis mit Klasse, Zollsatz begrenzt, Einfuhr = Ware + Zoll, Ausfuhr = Erlös − Abgabe, Besuchspreis in der Spanne, Menge nach Bestand/Charakter-/Tagesgrenze, Schiffsfolge, Fahrgeld-Aufteilung ohne Überzahlung, **keine Kauf-Verkauf-Schleife zwischen Schiffen**. Quelltext: Boote nur mit Spawn-Token, Fahrzeugtyp, Besitzer und Modell, Hafenhandel unter Sperre, Fahrgeld nur mit Zustimmung |
| Trecks | Ladung je Wagenmodell, Mittelpunkt, Wegpunkte nur im Radius, Ereigniswahl, Lohnplan (Kisten, Begleiter nach Anwesenheit, Führerbonus nur bei Ankunft und Anwesenheit, Firmenanteil), Tagesgrenze, Ereignisabstand, Routen zwischen bekannten Büros, **Hehlerpreis unter dem Kistenlohn**. Quelltext: nur eigener Wagen auf dem Kutschbock, Überfall einmal je Wagen und nur im Stand, Beute gekennzeichnet, Hehler unter Sperre mit Tagesgrenze, Lohn nur aus dem Takt fahrender Trecks |
| Kartografie | Raster 50 × 35, Zellindex mit Rändern, Zellmitte, Nachbarn, Bitfeld setzt jede Zelle nur einmal, Hex-Kodierung verlustfrei, kaputte Daten ergeben ein leeres Feld, jede Zelle genau einer Region, Prozent und Meilensteine, Landmarken eindeutig und im Raster, Landmarkenliste passt in ein Dokumentfeld. Quelltext: Server liest die Position (kein Client-Melden), Reisen/Teleport zählen nicht, Prämien einmalig und aus der Staatskasse, gefälschte Karten lehren nichts |
| Job-Creator | Alle Teil-7-Capabilities vorhanden; Presets `railroad`, `postal`, `steamboat_line`, `trail_company` spät nachgetragen und nur mit bekannten Rechten; Telegraf-Abschrift nur mit Gegenzeichnung des Marshals; Rivalitätsquote `convoy_raid` spät nachgetragen |
| Querschnitt | Bridge 1.5 (Fracht, Reisen, Geschwindigkeit), `GetWagonByNet`, Einbruch (Teil 6) mit Zahl der Beteiligten, Manifeste, Migrationen nur `CREATE TABLE IF NOT EXISTS` ohne `DROP`, Lua-Quelltext nur ASCII, kein `GetEntitySpeed` im Servercode, alle Items vorhanden |

Zusätzlich:

- `luac5.4 -p` auf alle Lua-Dateien und `node --check` auf alle NUI-Skripte.
- Die fünf neuen Oberflächen laufen in der Browser-Vorschau (`node tools/nui-preview/check.js`): jede Ansicht, jeder Reiter und jedes Ereignis ohne JS-Fehler, ESC gibt den Fokus frei.

## 2. Vorbereitung im Spiel

- `server.cfg` nach [`server.cfg.example`](./server.cfg.example). Bahn, Post, Dampfer und Kartografie gehören in Schicht C, `rm_convoys` in Schicht D (nach `rm_stables`).
- Teil 7 setzt Teil 1 bis 6 voraus:
  - rm_government: Stadtkassen (Anteile, Zoll, Trecklohn) und Staatskasse (Kartografie-Prämien)
  - rm_stables: eigene Wagen für Trecks
  - rm_law, rm_aliases: Alarm an das Gesetz, Ruchlosigkeit
  - rm_civil_licenses: Dokument-Siegel (Fahrkarten, Frachtbriefe, Karten)
- **Bestehende Server:** Der Job-Creator trägt beim Start nur **neue** Berufe und Regeln nach (hier `railroad`, `postal`, `steamboat_line`, `trail_company`, Regel `convoy_raid`). Der Telegraf (`telegraph`) und das Zollamt (`customs`) bestehen seit Teil 1.
- **Staatskasse befüllen:** Die Prämien der Kartografie kommen aus der Kasse `state`. Ist sie leer, gibt es nur den Eintrag im Buch.
- Konten:
  - **A** Admin
  - **B** Bürger, **C** zweiter Bürger, **E** dritter Bürger
  - **SF** Schaffner (`railroad`, `rail.conduct`), **LF** Lokführer (`rail.conduct` + `rail.freight_manage`), **FD** Fahrdienstleiter (`rail.dispatch`)
  - **PB** Postbote (`postal`, `post.deliver`), **KU** Kutscher (`post.stagecoach_drive`), **TG** Telegrafist (`telegraph`), **MA** Marshal ab Rang 1 (Gegenzeichnung)
  - **KP** Kapitän (`steamboat_line`, `steamboat.captain`), **HA** Hafenmeister (`customs`, `port.manage`)
  - **TF** Treckführer (`trail_company`, `convoy.lead`)
  - **D** zwei Gesetzeshüter im Dienst (Rivalitätsquoten)
- Executor bzw. Testressource, um `TriggerServerEvent('rm:cb:<res>:<name>', reqId, ...)` direkt zu senden und Fahrzeuge/Peds zu erzeugen.

## 3. Funktionstests

### rm_railroad (Fahrkarten, Fracht, Spielerzüge, Stellwerk)

| ID | Schritt | Erwartung |
|---|---|---|
| RR1 | B kauft am Schalter Rhodes eine Karte nach Annesburg (Zweite Klasse) | Preis nach Fahrminuten × Klasse, Route mit Umstieg in Saint Denis. Gesiegelte Fahrkarte, 1 Tag gültig. 10 % an die Stadtkasse, Rest an die Bahnkasse. Höchstens 6 ungenutzte Karten. |
| RR2 | B steigt am Bahnsteig Rhodes ein | Karte entwertet, Reise mit Blende, Ankunft am Zielbahnsteig. Falscher Bahnhof: `wrong_station`. Gesperrte Linie: `line_closed`. |
| RR3 | B gibt am Frachtschalter 3 Posten nach Saint Denis auf (Bahnfracht) | Ware weg, Gebühr in Treuhand, Frachtbrief. Ohne Spielerzug nach 2 Stunden per Linienzug, Ankunft nach Fahrzeit × 1,5. |
| RR4 | LF fordert am Depot Valentine einen Zug an, fährt mit [R]/[B]/[X]/[U] | Zug für LF, `GlobalState.rm_trains` aktualisiert. Höchstens 3 Spielerzüge, Abklingzeit 5 Min. |
| RR5 | LF verlädt in Rhodes, fährt nach Saint Denis, entlädt | Nur bei stehendem Zug am Bahnsteig. 15 % der Frachtgebühr aus der Bahnkasse an LF. B kann in Saint Denis abholen. |
| RR6 | SF prüft im Zug die Karte von C, locht sie; C ohne Karte | Lochen entwertet die Karte. Nachlösen bis $25 nur mit Zustimmung von C. |
| RR7 | FD sperrt die Nordlinie 30 Min. mit Grund, macht eine Ansage | Keine Karten und Buchungen über die Linie, Ansage an allen Bahnhöfen. Freigeben hebt die Sperre auf. |
| RR8 | C überfällt den stehenden Zug von LF mit Dynamit (genug Gesetz im Dienst) | Zeitgesteuert, höchstens 2 Sendungen geraubt, Gebühren an die Absender zurück, Alarm an das Gesetz, Ruchlosigkeit. Fahrender Zug: `train_moving`. |

### rm_postal_stagecoach (Postfach, Briefe, Telegramme, Pakete, Kutsche)

| ID | Schritt | Erwartung |
|---|---|---|
| PO1 | B öffnet das Postamt Valentine | Eigenes Postfach (z. B. `VAL-104`) wird angelegt. Verlegen an ein anderes Amt kostet $5, die Nummer bleibt. |
| PO2 | B schreibt C einen Brief (Papier dabei) | Papier und Porto weg. Ankunft nach der Kutschroute. C leert das Fach und liest den Brief mit Poststempel. Höchstens 8 Briefe je Stunde. |
| PO3 | B schickt ein Telegramm; TG morst es | Preis je Wort (mind. $1). TG bekommt $0,20 aus der Kasse des Telegrafenamts. Ohne TG sendet das Amt nach 3 Min. Eigene Telegramme darf TG nicht morsen (`own_telegram`). |
| PO4 | B schickt ein Paket (2 Posten) nach Rhodes | Ware weg, Gebühr nach kg und Strecke. Abholung nur im Fach des Empfängers. Briefe/Telegramme im Paket: abgelehnt. |
| PO5 | Brief mit Eilbote an C, C ist unterwegs | Ein NPC-Bote läuft zu C. [G] nimmt an, sonst Zustellung ins Fach. |
| PO6 | PB füllt die Tasche und übergibt C einen Brief | Nur an den Empfänger (`wrong_recipient`). PB bekommt $0,40 aus der Postkasse. |
| PO7 | KU lädt in Valentine, fährt nach Strawberry, gibt ab | Laden/Abgeben nur vom Kutschbock einer Postkutsche. Abgabe frühestens nach Fahrzeit × 15 s je Minute. $0,30 je Sendung. |
| PO8 | B kauft einen Kutschfahrschein und steigt ein | Wie RR1/RR2, Einnahmen an die Post. |
| PO9 | TG fragt eine Abschrift für `VAL-305` an | Gegenzeichnung durch MA nötig, danach 30 Min. lesbar. Höchstens 2 je Tag. Jeder Zugriff im Audit. |

### rm_steamboats (Dampferkarten, Kapitän, Hafenhandel, Zoll)

| ID | Schritt | Erwartung |
|---|---|---|
| SB1 | B kauft in Saint Denis eine Kajütenkarte nach Van Horn und geht an Bord | Wie RR1/RR2, Preis × 2,2. |
| SB2 | KP fordert am Liegeplatz einen Dampfer an | Boot für KP. Höchstens 4 Boote, Abklingzeit 5 Min. Verlässt KP das Boot 10 Min., wird es abgebaut. |
| SB3 | KP locht die Karte von C und kassiert von E das Fahrgeld | Lochen gibt KP 40 % des Kartenpreises aus der Reedereikasse. Fahrgeld nur mit Zustimmung, Preis vom nächsten Anleger. |
| SB4 | Handelsschiff im Hafen: B kauft 3 Kaffeesäcke | Preis + Zoll, Zoll an die Stadtkasse. Höchstens 20 je Ware und Schiff. |
| SB5 | B verkauft 20 Tabakblätter | Erlös − Ausfuhrabgabe (halber Zollsatz). Höchstens $600 Ausfuhrerlös je Charakter und Tag. |
| SB6 | HA setzt den Zollsatz auf 12 % | Nur 0–25 %. Danach 6 Std. gesperrt (`cooldown`). Hafenbuch zeigt alle Geschäfte und die Wochensumme. |

### rm_convoys (Trecks, Ereignisse, Überfall, Hehler)

| ID | Schritt | Erwartung |
|---|---|---|
| CV1 | TF schreibt am Treckbüro Valentine einen Treck nach Strawberry aus (Abfahrt in 5 Min.) | Treck sammelt sich. Nur im Dienst. |
| CV2 | B tritt am Sammelplatz mit dem eigenen Planwagen bei, C als Begleitreiter | B: Ladung nach Wagenmodell. Fremder Wagen: `not_own_wagon`. Nicht auf dem Kutschbock: `not_driver`. |
| CV3 | TF bricht auf, alle folgen den Wegpunkten | GPS zum nächsten Wegpunkt. Wer mehr als 250 m vom Treck weg ist, hat 90 s, sonst fällt er zurück und verliert die Ladung. |
| CV4 | Achsbruch am Wagen von B | Der Wagen steht. Ein Mitglied mit Wagenrad hält [G] am Wagen (20 s). Ohne Reparatur in 10 Min. scheidet der Wagen aus. |
| CV5 | Furt und Hinterhalt | Furt: ohne Begleitreiter in der Nähe geht je Wagen 1 Kiste verloren. Hinterhalt: Banditen; ist ein Fahrer nach 90 s tot, gehen 2 Kisten verloren. |
| CV6 | Ankunft nach der Mindestfahrzeit | Lohn je Kiste aus der Kasse der Zielstadt, Begleiter 25 % (bei mind. 50 % Anwesenheit), TF Bonus. Höchstens $500 je Charakter und Tag. |
| CV7 | E überfällt einen stehenden Treckwagen (genug Gesetz im Dienst) | 30 s, 2 gekennzeichnete Kisten, Alarm an das Gesetz, Ruchlosigkeit. Einmal je Wagen und Treck, 30 Min. Abklingzeit für E. |
| CV8 | E verkauft die Kisten beim Hehler am Fluss | $2 je Kiste, höchstens 10 je Tag. Nur gestohlene Kisten. |

### rm_cartography (Erkundung, Landmarken, Karten)

| ID | Schritt | Erwartung |
|---|---|---|
| CA1 | B reitet von Valentine nach Strawberry und öffnet `/entdeckerbuch` | Skizzenkarte zeigt die durchrittenen Felder. Mit Kompass zählen die Nachbarfelder mit. |
| CA2 | B erreicht als Erster Mount Shann | Hinweis an alle, Eintrag in der Tafel der Erstentdecker, $1,50 + $10 aus der Staatskasse. Blip erscheint nur für B. |
| CA3 | C erreicht Mount Shann danach | $1,50, kein Erstentdecker-Bonus. |
| CA4 | B erreicht 10 % von West Elizabeth | Meilenstein-Prämie genau einmal. |
| CA5 | B zeichnet am Zeichentisch eine Karte von West Elizabeth | Ab 20 % Abdeckung, mit Feder, Papier und Tinte. Gesiegelte Karte mit den bekannten Landmarken. |
| CA6 | C studiert die Karte von B | C lernt die Landmarken (Blips, Buch), bekommt dafür keine Prämie. Erreicht C sie später selbst, zahlt die Gesellschaft. |

## 4. Exploit-Tests

### Dupe

| ID | Angriff | Erwartung |
|---|---|---|
| D-1 | Frachtbrief zweimal einlösen (zwei Anfragen gleichzeitig) | `arrived → collected` per bedingtem `UPDATE`. Die zweite Anfrage bekommt `not_arrived`. Scheitert die Ausgabe, Rückbuchung auf `arrived`. |
| D-2 | Denselben Zug zweimal ausrauben bzw. eine Sendung im selben Moment ausladen und rauben | `loaded → robbed` nur mit passendem `train_net`. Nur ein Übergang wirkt. |
| D-3 | Postfach zweimal leeren, Brief zweimal zustellen | Jede Sendung wechselt per bedingtem `UPDATE` den Status, erst dann wird sie ausgegeben. |
| D-4 | Postsack zweimal abgeben | `bagged → ready` nur mit eigener `carrier_cid`. Die Prämie gibt es je Sendung einmal. |
| D-5 | Fahrkarte zweimal nutzen (zwei Bahnsteige gleichzeitig) | `RedeemDocument` entwertet die Karte serverseitig, das zweite Einsteigen bekommt `ticket_invalid`. |
| D-6 | Hehler: zwei Verkäufe gleichzeitig | Sperre je Charakter, Entnahme nach Slot, Tagesgrenze im Ledger. Bei Zahlungsfehler Ware zurück. |
| D-7 | Landmarke zweimal belohnen lassen (Neuverbindung, zwei Server-Takte) | `rewarded = 0 → 1` per bedingtem `UPDATE`. Erstentdecker per Primärschlüssel. |

### Money-Spoofing

| ID | Angriff | Erwartung |
|---|---|---|
| M-1 | `buyTicket` mit eigenem Preis oder unbekannter Klasse | Preis aus Route und Klasse am Server. `invalid_class`. |
| M-2 | `fine` über $25 oder negativ, `collectFare` mit eigenem Preis | `invalid_amount`. Fahrgeld rechnet der Server vom nächsten Anleger, Zustimmung nötig. |
| M-3 | `buyImport`/`sellExport` mit eigener Menge und eigenem Preis | Preis aus dem Schiffsbesuch, Menge gedeckelt (Bestand, Charakter, Tag). |
| M-4 | `setDuty` auf 90 % | `duty_out_of_range`. |
| M-5 | Treck mit leerem Wagen, eigener Kistenzahl oder ohne Mindestfahrzeit | Kisten aus dem Wagenmodell, Lohn nur am Ziel nach `minMinutes`, Tagesgrenze. |
| M-6 | Eigenen Treck ausrauben und beim Hehler verkaufen | Hehlerpreis ($2) liegt unter jedem Kistenlohn (≥ $3). Mitglieder können nicht rauben (`own_convoy`). |
| M-7 | Post: Prämien für eigene Briefe kassieren | Boten-Prämien liegen unter dem Porto. Eigene Post lädt der Kutscher nicht. Eigene Telegramme morst niemand selbst. |

### Job-Bypass und Capability-Escalation

| ID | Angriff | Erwartung |
|---|---|---|
| J-1 | B ruft `requestTrain`, `load`, `punch`, `closeLine`, `transmit`, `fillBag`, `loadMail`, `requestBoat`, `setDuty`, `plan` direkt auf | `no_capability` bzw. `not_on_duty`. |
| J-2 | SF sperrt Strecken | `no_capability` (nur `rail.dispatch`). |
| J-3 | Raub, Überfall ohne genug Gesetz im Dienst | `not_enough_rivals` aus `CheckActivityRule('train_robbery' / 'convoy_raid')`. Die Zahl der Beteiligten (Spieler im Umkreis) zählt mit. |

### Double-Signoff und Abschriften

| ID | Angriff | Erwartung |
|---|---|---|
| S-1 | TG liest Telegramme ohne Gegenzeichnung | `UseCapability` meldet `signoff_required`. Freigabe erst über den Handler nach Gegenzeichnung durch MA. |
| S-2 | TG zeichnet selbst gegen bzw. nutzt das Token doppelt | Selbst-Gegenzeichnung gesperrt, Einmal-Token (Teil 1). Höchstens 2 Abschriften je Tag. |
| S-3 | `interceptRead` nach Ablauf der 30 Min. | `no_intercept`. |

### Gefälschte Dokumente

| ID | Angriff | Erwartung |
|---|---|---|
| F-1 | Fahrkarte, Frachtbrief oder Dampferkarte mit erfundener Route erzeugen | Siegel stimmt nicht: `ticket_forged` / `waybill_forged`, Audit Schwere 2. |
| F-2 | Brief mit Poststempel fälschen (Metadaten `rm_mail` kopieren) | Stempel nur, wenn Schlüssel und Datenbankeintrag passen; sonst „ohne Poststempel“. |
| F-3 | Gefälschte Vermessungskarte studieren | `map_forged`, Audit. Nichts gelernt. |

### Weitere Angriffe

| ID | Angriff | Erwartung |
|---|---|---|
| X-1 | `trainSpawned`/`boatSpawned` mit fremder Netz-ID, anderem Modell, falschem Ort oder ohne Token | `invalid_token`, `not_owner`, `invalid_model`, `invalid_position`. Token einmalig. |
| X-2 | Erkundung per Teleport oder Schnellreise | Sprünge über 2 km je Takt und laufende Reisen (`RM.Travel`) zählen nicht. |
| X-3 | Client meldet Positionen oder Landmarken | Kein Netz-Event dafür; der Server liest die Position selbst. |
| X-4 | Markt-/Blip-Spam | `GlobalState.rm_trains`, `rm_boats`, `rm_harbor`, `rm_convoys` nur bei Änderung. Landmarken-Blips nur für entdeckte Orte. |
| X-5 | Mietfahrzeuge (Züge, Dampfer) horten oder verlassen | Höchstzahl, Abklingzeit, Abbau nach 10 Min. ohne Führer. Fracht an Bord geht zurück an den Ursprungsbahnhof. |
| X-6 | Lange Arbeit (Morsen, Verladen, Rad wechseln, Überfall, Zeichnen) abbrechen und doppelt zählen | Abbruch bei Bewegung > 2,25 m, Verlassen und `cancel`. Zustandsänderung erst nach dem Timer. |
| X-7 | Treck: fremden Wagen anmelden, Wagen tauschen | Nur eigener Stall-Wagen (`GetWagonByNet`), Fahrersitz. Jeder Wagen nur in einem Treck. |

## 5. Bekannte Grenzen / im Spiel zu prüfen

- **Nur Richtwerte, auf der eigenen Karte zu prüfen:**
  - Koordinaten: Bahnhöfe, Depots, Postämter, Kutschhalte, Anleger, Liegeplätze, Hafenkontore, Treckbüros, Sammelplätze, Wegpunkte, Hehler, Zeichentische, Landmarken
  - Raster- und Regionsgrenzen
  - Zug-Konfigurationen (`0x3D72571D`), Lok-, Boot-, Kutschen- und Wagenmodelle, Ped-Modelle, Blip-Sprites, Szenarien
- Natives (Zug-Erzeugung und -Steuerung, GPS-Mehrfachroute, Fahrzeugsitze, Geschwindigkeit, Kampf-Tasks) sind nicht im Spiel getestet.
- Linienzüge und Dampfer-Reisen sind Blenden mit Teleport (`RM.Travel`), keine fahrenden NPC-Züge.
- Trecks leben im Speicher. Beim Neustart werden laufende Trecks als abgebrochen markiert, die Ladung verfällt.
- Hafen-Ausfuhr, Trecklohn (aus Stadtkassen) und Kartografie-Prämien (aus der Staatskasse) sind Geldquellen, begrenzt durch Tages- und Einmalgrenzen.
- Die Vorschau im Browser ersetzt keinen Test im Spiel.

## 6. Abnahme

- Alle automatischen Tests grün, Syntax-Checks ohne Fehler.
- Funktionstests RR1–CA6 im Spiel durchgespielt.
- Exploit-Tests: jeder Angriff scheitert, Audit-Einträge vorhanden.
- Staatskasse für die Kartografie befüllt, Ränge der neuen Berufe im Editor geprüft.
