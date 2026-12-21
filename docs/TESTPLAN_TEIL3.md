# Testplan Teil 3 – rm_banking, rm_government, rm_civil_licenses, rm_economy_jobs

Ziel wie in Teil 1 und 2: Ein manipulierter Client darf nichts erreichen, was das normale UI nicht erlaubt. Geld, Items, Rechte, Scheine und Preise entscheidet nur der Server. Jeder Angriff unten muss scheitern. Wo angegeben, muss er im Audit landen (`rm_audit_log`, ab Schwere 2 auch in der Konsole).

## 1. Automatische Tests (ohne Spiel)

```bash
lua5.4 tests/run_all.lua
```

Stand dieser Etappe: **826 bestanden, 0 fehlgeschlagen**.

| Suite | Inhalt |
|---|---|
| `test_inventory` (erweitert) | Verwaltete Lager (`managed = true`): nur die registrierende Ressource öffnet sie, mehrere Zugangspunkte (bis 16 Koordinaten), Abstandsprüfung |
| `test_banking` | Kontonummern (Format), Gebühren und Tageslimits, Kreditangebot/Raten/Bonität, Zinsen, Schliessfach-Miete. Konfiguration: Filialen, Items, Capabilities, Presets |
| `test_government` | Steuerbetrag (Basispunkte, Rundung), Änderungsregeln (Bereich, maximaler Schritt, Sperrzeit), Preisdeckel, Säumniszuschläge, Gewerbescheine. Konfiguration: Amtsstuben (genau eine verwaltet die Staatskasse), Steuerarten, Items |
| `test_civil` | Scheine (Gültigkeit, Verlängerung, Voraussetzungen), Prüfungen (Server mischt, Client sieht keine Lösung), Verleih (Miete, Verspätung, Kaution, Verfall), Imkerei, Kräuterbeete, Beute, Verdienst-Kappen, Sammler, Botengänge, Führungen. Konfiguration: alle Items/Waffen existieren, Quiz-Indizes, Kaution ≥ Verspätungsgebühr, Wetter-Schlüssel, Preset `town_services`, Scheine in rm_law |
| `test_economy` | Eingaben (nur echte Ganzzahlen), Kurs folgt Lager, Verkauf senkt den Kurs, **keine Kauf-/Verkauf-Arbitrage für alle Waren und Lagerstände**, Drift, Tageskappe, Auftrags-Preisband, Nachwachsen, Beute, Felder (Jahreszeit, Verderb), Verarbeitung. Konfiguration: alle Items existieren, Kreislauf vollständig handelbar, **jede Verarbeitung schafft Wert**, IDs eindeutig und stash-tauglich, Städte, Scheine, Capabilities, Presets mit `max_amount`, Einstiegsrang ohne Geldrechte |

Zusätzlich:

- `luac5.4 -p` auf alle Lua-Dateien und `node --check` auf alle NUI-Skripte.
- NUIs im Headless-Chromium mit gestubbten Callbacks geöffnet: Bankschalter (Konto, Überweisung, Kredite, Schecks, Gemeinschaftskonten, Kassierer-Ansicht), Amtsstube (Steuern, Preisdeckel, Gewerbescheine, Schulden, Haushalt, Amtsblatt), Meldeamt (Scheine, Prüfung, Verleih, Aufträge), Papiere, Imkerei, Wäscherei, Führungen, Warenbörse (Börse, Aufträge, Großeinkauf, Verträge, Fracht), Betriebsbüro, Station, Feld.
  - Geprüft wurden: keine JS-Fehler, ESC schließt jede Ansicht und gibt den Fokus frei, Tasten 1–9 wechseln Reiter, HTML in Namen wird als Text angezeigt.
  - Geprüft wurde auch: jede Aktion sendet genau die erwarteten Argumente (z. B. Verkauf `item, Anzahl, Betrieb|false`), eigene Aufträge haben keinen „Liefern“-Knopf, Verkaufsware ohne Ankauf erscheint nicht im Großeinkauf, zeitgesteuerte Tätigkeiten schließen die NUI vor dem Fortschrittsbalken.

## 2. Vorbereitung im Spiel

- `server.cfg` nach [`server.cfg.example`](./server.cfg.example). `rm_document_secret` muss gesetzt sein (Schecks, Scheine und Gewerbescheine sind gesiegelte Dokumente).
- Datenbank: **MySQL ≥ 8.0.16 oder MariaDB ≥ 10.2**. Ältere Versionen ignorieren die `CHECK`-Bedingungen (`balance >= 0`, `escrow_left >= 0`, `delivered <= quantity`), die als letzte Sicherung dienen.
- Konten:
  - **A** Admin
  - **B** Bürger ohne Job
  - **C** zweiter Bürger (andere Lizenz)
  - **K** Kassierer (`bank`, Rang 0), **KB** Kreditberater (Rang 1), **FL** Filialleiter (Rang 2)
  - **S** Stadtschreiber (`mayor_office`, Rang 0), **BM** Bürgermeister (Rang 1)
  - **T** Steuereintreiber (`tax_collector`, Rang 0), **TD** Steuerdirektor (Rang 2)
  - **M** Meldebeamter (`town_services`, Rang 1)
  - **H** Holzfäller (`lumber_mill`, Rang 0), **HV** Vorarbeiter (Rang 2)
  - **F** Landarbeiter (`farm_coop`, Rang 0)
- Executor bzw. Testressource, um `TriggerServerEvent('rm:cb:<res>:<name>', reqId, ...)` direkt zu senden. Die Anfrage-ID ist eine beliebige Ganzzahl.

## 3. Funktionstests

### rm_banking

| ID | Schritt | Erwartung |
|---|---|---|
| B1 | B eröffnet am Schalter (`/bank` in der Filiale) ein Girokonto, zahlt $50 ein und $20 aus | Bargeld und Saldo stimmen. Kontoauszug mit beiden Buchungen. |
| B2 | B überweist $10 an C (Kontonummer) | Eine Buchung, beide Salden in einem SQL-Befehl geändert. Unbekannte oder ungültige Nummer: `target_account_not_found`. |
| B3 | B schreibt einen Scheck über $15 an C; C löst ihn in einer anderen Filiale ein | Scheck ist ein gesiegeltes Dokument. Nach dem Einlösen ist er verbraucht. Nach `ValidDays` kann nur noch der Aussteller ihn zurückbuchen. |
| B4 | Gemeinschaftskonto: B lädt C ein | C muss zustimmen. Austritt des Besitzers erst, wenn das Konto aufgelöst ist (`owner_cannot_leave`). |
| B5 | B beantragt einen Kredit, KB genehmigt ihn (bis $5.000; darüber FL mit Gegenzeichnung) | Auszahlung aus der Bankreserve, wöchentliche Raten vom Girokonto. Verpasste Raten: Gebühr, Rückstand, nach N Raten Zahlungsausfall (Akte, Bonität). |
| B6 | B mietet ein Schliessfach und legt Items hinein | Miete vom Girokonto. Das Fach öffnet sich nur am Schliessfach-Raum der Filiale. |
| B7 | FL öffnet den Tresor (`bank.vault_open`) | Gegenzeichnung durch einen zweiten Bankangestellten (ab Rang 1). Danach öffnet sich das Tresorlager. |
| B8 | Gehaltszahlung aus dem Job-Creator | Mit Girokonto: Lohn auf das Konto, Lohnsteuer an die Staatskasse (rm_government). Ohne Konto: Bargeld. |

### rm_government

| ID | Schritt | Erwartung |
|---|---|---|
| R1 | TD ändert in der Amtsstube die Umsatzsteuer von 5 % auf 7 % | Gegenzeichnung durch das Bürgermeisteramt. Danach gilt der neue Satz sofort in rm_shops und der Warenbörse. Eintrag im Amtsblatt (`/amtsblatt`). |
| R2 | BM setzt einen Preisdeckel für Brot | Der Laden verkauft höchstens zum Deckel. Deckel unter 60 % der Referenz: `cap_too_low`. |
| R3 | B beantragt einen Gewerbeschein, S erteilt ihn | Gebühr in Treuhand. Erteilt: signierter Schein, wöchentliche Gewerbesteuer als Steuerschuld. Abgelehnt: Gebühr zurück. |
| R4 | Steuerschuld von B wird fällig | Einzug vom Girokonto, sonst Mahnlauf mit gedeckeltem Zuschlag, nach N Tagen Akteneintrag. |
| R5 | T treibt die Schuld vor Ort ein (`economy.collect_tax`) | B muss zustimmen. Zahlung geht in die Stadtkasse der Schuld. |
| R6 | BM weist der Sheriff-Dienststelle $200 aus der Stadtkasse zu | Gegenzeichnung durch das Bürgermeisteramt, danach Umbuchung Stadtkasse → Job-Kasse und Eintrag im Amtsblatt. |

### rm_civil_licenses

| ID | Schritt | Erwartung |
|---|---|---|
| C1 | B legt am Meldeamt die Angelschein-Prüfung ab (`/scheine`) | Fragen und Antworten gemischt. Bestanden: Gebühr, Schein-Item mit Siegel, Eintrag im Register. Durchgefallen: 10 Minuten Sperrzeit. |
| C2 | M stellt B einen Ausweis aus | Nur mit `civil.issue_id` und höchstens 40 Ausweise am Tag. |
| C3 | B mietet eine Angelrute für 2 Std. | Miete + Kaution. Rückgabe rechtzeitig: Kaution zurück. Verspätet: Gebühr je angefangene Stunde, höchstens die Kaution. |
| C4 | B mietet einen Handkarren und gibt ihn am Meldeamt zurück | Nur genau dieser Karren (Netz-ID, Modell) und nur am Meldeamt. |
| C5 | B pachtet einen Bienenstock und erntet nach einigen Stunden | Ertrag hängt von Jahreszeit, Temperatur, Wetter und Pflege ab. |
| C6 | B bietet C eine Wäsche an | C stimmt zu und zahlt in Treuhand. Bei Abbruch bekommt C das Geld zurück. |
| C7 | B (Stadtführer-Schein) führt C durch Valentine | C stimmt zu. Erzählpunkte zählen nur am Punkt. Stadtbonus nur für verschiedene Gäste mit anderer Lizenz. |
| C8 | B arbeitet als Schuhputzer, sammelt Pilze, nimmt einen Tagelohn-Auftrag | Lohn nur nach Ablauf der serverseitig gemessenen Zeit. Kappen je Stunde/Tag. |

### rm_economy_jobs

| ID | Schritt | Erwartung |
|---|---|---|
| E1 | H (im Dienst, mit Axt) schlägt im Kiefernhain Holz | Fortschritt ~10 s, [X] bricht ab. Danach Holzstämme, Vorrat der Stelle sinkt und wächst nach. |
| E2 | B (Holzschein, Axt) schlägt im Big Valley Holz | Weniger Ertrag (Faktor 0,6). Ohne Schein: `no_license`. Mit abgelaufenem Schein: `license_expired`. |
| E3 | H sägt 5 Stämme zu Brettern | Zutaten werden zu Beginn entnommen, Bretter nach Ablauf. Abbruch: Stämme zurück. |
| E4 | F sät Weizen (Hacke, 2 Saatgut) und erntet (Sense) | Reifezeit hängt von der Jahreszeit ab. Im Winter: `wrong_season`. 24 Std. nach Reife: verdorben, nur „Feld räumen“. |
| E5 | B verkauft 20 Stämme an der Börse Strawberry | Kurs sinkt mit jedem Stück. Handelsabgabe an die Stadtkasse Strawberry. Tageslimit privat $600. |
| E6 | H verkauft auf die Firmenkasse | Nur im Dienst. Erlös an die Job-Kasse von `lumber_mill`. |
| E7 | HV kauft im Großeinkauf 10 Nägel | Kosten = Kurs + 15 % + Abgabe, aus der Job-Kasse. Ware landet im Betriebslager. |
| E8 | HV schreibt im Büro einen Auftrag aus (100 Eisenbarren zu $4,50) | Treuhand aus der Job-Kasse. C liefert an einer Börse: Ware ins Betriebslager, Lohn an C. Zurückziehen: Rest der Treuhand zurück. |
| E9 | Liefervertrag aus dem Job-Creator (Kunde `store_valentine`, Lieferant `farm_coop`) | F liefert im Dienst an einer Börse. Ware landet im Frachtlager des Kunden (an jeder Börse erreichbar), Fortschritt im Job-Creator. |
| E10 | Über Nacht nichts verkaufen | Kurse driften Richtung Ziel zurück (6 % des Abstands je Stunde). |

## 4. Exploit-Tests (manipulierter Client)

### Dupe-Schutz

| ID | Angriff | Erwartung |
|---|---|---|
| D1 | Scheck duplizieren (Inventar-Dupe) und beide Kopien gleichzeitig in zwei Filialen einlösen | Dokument-Register löst die Seriennummer einmal ein, dazu `UPDATE … WHERE status = 'open'`. Die zweite Kopie: `cheque_invalid`. |
| D2 | `rm_economy_jobs:process` zweimal parallel mit denselben Zutaten | Zutaten werden vor der Arbeit entnommen. Der zweite Aufruf findet sie nicht mehr bzw. scheitert an `busy` und bekommt seine Zutaten zurück. |
| D3 | `orderDeliver` zweimal parallel für dieselben Items | Lock je Auftrag. Items werden vor der Zahlung entnommen. Die Zahlung läuft über ein bedingtes `UPDATE` (`delivered + n <= quantity AND escrow_left >= Lohn`). Scheitert es, gehen Items aus dem Lager zurück an den Spieler. |
| D4 | Auftrag zurückziehen, während jemand liefert | Gleicher Lock. Rückbuchung nur einmal: `UPDATE … WHERE escrow_left = <gelesener Wert>`. |
| D5 | `gather` an einer leeren Stelle mehrfach parallel | Vorrat wird im Lock erneut geprüft. Laufende Tätigkeit sperrt weitere (`busy`). |
| D6 | Leihgut doppelt zurückgeben, weitergeben, ablegen oder einlagern | Statuswechsel `active → returning → returned` nur bedingt. Weitergeben/Ablegen/Einlagern blockiert ein ox-Hook. |
| D7 | Schliessfach und Tresor über `ox_inventory:openInventory('stash', 'rm_bank_…')` öffnen | Lager ist `managed`. Nur rm_banking öffnet es nach eigener Prüfung → `managed_stash`, Audit. |
| D8 | Erntefeld gleichzeitig mit zwei Bauern ernten | Lock je Feld, Zustand wird im Lock erneut geprüft. Nur einer bekommt die Ernte. |

### Money-Spoofing

| ID | Angriff | Erwartung |
|---|---|---|
| M-1 | `rm_banking:withdraw` mit negativem Betrag, Bruchzahl oder Text | `invalid_amount`. |
| M-2 | `rm_banking:transfer` vom Konto eines anderen | Quellkonto muss dem Charakter gehören bzw. er muss Mitglied mit Abhebe-Recht sein (`not_member` / `no_withdraw_right`). |
| M-3 | Gesperrtes Konto (`economy.freeze_account`) benutzen | `account_frozen`. |
| M-4 | `rm_economy_jobs:sell` mit erfundenem Preis oder `count = '200'` | Der Client sendet keinen Preis, nur Ware und Anzahl. Text als Anzahl: `invalid_amount`. Mehr als 200: `invalid_amount`. |
| M-5 | Tausende Stämme verkaufen, um Geld zu drucken | Kurs fällt mit jedem Stück (bis 40 % der Basis). Tageslimit je Charakter bzw. Betrieb, das Neustarts überlebt (`rm_eco_caps`). Gerät die Grenze in Sicht, wird nur der passende Teil verkauft. |
| M-6 | Großeinkauf und sofort wieder verkaufen (Arbitrage) | Einkauf kostet Kurs + 15 % und hebt den Kurs. Unit-Test prüft das für alle Waren und Lagerstände. |
| M-7 | `sell` ohne Items im Inventar | `missing_items`. Erst entnehmen, dann zahlen. Scheitert die Zahlung, gehen die Items zurück. |
| M-8 | Tagelohn-/Botengang-Lohn zweimal kassieren, Bezahlung aus leerer Stadtkasse | Lohn wird bei Annahme reserviert. Bei Abbruch zurück. Abschluss nur einmal. |
| M-9 | `rm_civil_licenses:rent` mit `hours = '2'` oder 0,5 | `invalid_hours` (nur echte Ganzzahlen). |

### Job-Bypass und Capability-Escalation

| ID | Angriff | Erwartung |
|---|---|---|
| J-1 | VORP-Job per Konsole auf `lumber_mill`/`bank`, ohne Job-Creator-Mitgliedschaft; danach `gather` an einer Betriebsstelle, `process`, `loanDecide`, `vaultOpen` | `no_capability`. Rechte kommen nur aus dem Job-Creator. |
| J-2 | Holzfäller (Rang 0) ruft `wholesale` oder `orderPost` | `no_capability`. Einstiegsrang hat keine Geldrechte (Unit-Test). |
| J-3 | Vorarbeiter (Rang 2, `max_amount` $1.000) schreibt einen Auftrag über $5.000 aus | `amount_exceeds_limit` (Job-Creator prüft `ctx.amount` = Treuhand). |
| J-4 | Fremde Job-ID beim Verkauf auf die Firmenkasse (`sell(item, n, 'bank')`) | Nur Betriebe aus der Konfiguration. Mitglied im Dienst nötig: `not_member`/`not_on_duty`. |
| J-5 | Betriebslager über das ox-Inventar öffnen | Lager mit `job` + `cap = 'job.storage'`. Die Bridge prüft Abstand und Recht. Client-Anfragen blockiert der Hook. |
| J-6 | TD ruft `setTax` für eine Stadt, die seine Amtsstube nicht verwaltet / erhöht um 20 Prozentpunkte / ändert zweimal am Tag | `not_responsible` / `step_too_large` / `cooldown`. Die Lohnsteuer ist nur in der Staatskasse änderbar (`state_tax`). |
| J-7 | `licenseDecide` für den eigenen Gewerbeschein-Antrag (bzw. zweiter Charakter derselben Lizenz) | `self_approval`. |
| J-8 | Kreditantrag mit neuem Charakter (< 120 min Spielzeit) | `playtime_too_low`. |

### Double-Signoff-Bypass

| ID | Angriff | Erwartung |
|---|---|---|
| G-1 | Tresor öffnen (`vaultOpen`), dann mit der Freigabe den Tresor einer anderen Filiale öffnen | Die Filiale steht serverseitig in der Freigabe. Geöffnet wird nur dieser Tresor, und nur wenn der Antragsteller davor steht (`not_at_vault`). |
| G-2 | FL genehmigt einen Kredit über $5.000 direkt per `loanDecide` | `signoff_requested`. Erst nach Freigabe eines zweiten Berechtigten. Über dem Rang-Limit: `amount_exceeds_limit`. |
| G-3 | Kreditberater genehmigt den eigenen Kredit / den Kredit eines Charakters derselben Lizenz | `self_approval`. |
| G-4 | Haushaltsmittel (`budgetMove`) mit einer verbrauchten oder abgelaufenen Freigabe | Token einmalig, läuft ab → `signoff_invalid`. |

### Forged-License-Bypass

| ID | Angriff | Erwartung |
|---|---|---|
| F-1 | Item `document_logging_license` per Admin-Give mit selbst gebauten Metadaten, dann im Big Valley Holz schlagen | Ohne Registereintrag: `no_license`. Mit echtem Registereintrag, aber falschem Siegel: `license_invalid`. Kein Holz. |
| F-2 | Echten Holzschein von C leihen und selbst benutzen | Gesucht werden nur Scheine mit eigenem Inhaber (`holder_cid`) → `no_license` bzw. `license_not_carried`. |
| F-3 | Alten Schein nach Ersatz oder Widerruf weiter benutzen | Ersetzt: Seriennummer passt nicht mehr zum Register → `license_invalid`. Widerrufen: `license_revoked`. |
| F-4 | Prüfung: Lösung aus dem Client-Paket lesen bzw. Antworten als Text senden | Client bekommt keine Lösung, nur gemischte Antworten. Bewertung serverseitig nach Originalindex. Text/Bruch zählt nicht. |
| F-5 | Gefälschter Scheck (Metadaten mit hoher Summe) | Siegel passt nicht → `cheque_forged`, Audit. |
| F-6 | Gefälschter Gewerbeschein vor einem Sheriff | Papierprüfung (rm_law) zeigt „GEFÄLSCHT“. Entzogene Scheine sind im Register ungültig. |

### Laundering-Dupe

| ID | Angriff | Erwartung |
|---|---|---|
| W-1 | Betrieb schreibt einen Auftrag zu $1.000 je Brett aus, um die Kasse an einen Freund auszuzahlen | Stückpreis nur im Band 50–150 % des Basispreises → `price_out_of_band`. |
| W-2 | Eigene Mitarbeiter, der Aussteller selbst oder ein zweiter Charakter derselben Lizenz beliefern den Auftrag | `own_business`. |
| W-3 | Auftrag ausschreiben, beliefern, Items aus dem Lager nehmen, wieder beliefern (Kreislauf) | Jede Lieferung kostet die Treuhand, die Ware landet im Lager des Ausstellers. Der Gewinn je Runde ist durch das Preisband begrenzt. Jede Lieferung steht in `rm_eco_trades` und im Audit. |
| W-4 | Stadtführer kassiert den Stadtbonus mit eigenen Zweitcharakteren als Gästen | Bonus nur für Gäste mit anderer Lizenz, je Guide und Tag einmal, gedeckelt. |
| W-5 | Bargeld über Schecks an sich selbst „waschen“ | Schecks sind nachverfolgbar (Aussteller, Empfänger, Gebühr), Höchstzahl offener Schecks. |

### Rental-Exploit

| ID | Angriff | Erwartung |
|---|---|---|
| X-1 | Spitzhacke mieten und behalten | Kaution ≥ Warenwert. Nach `ForfeitAfterHours` verfällt die Kaution an die Stadtkasse und das Leihgut wird eingezogen, auch beim nächsten Login. |
| X-2 | Gemietete Axt an C geben bzw. in ein Lager legen | Blockiert (ox-Hook `swapItems`). |
| X-3 | Eine gekaufte Axt statt der gemieteten zurückgeben | Rückgabe nur mit dem Stück, dessen Metadaten `rm_rental` die Mietnummer tragen. |
| X-4 | Handkarren zurückgeben, der woanders steht oder ein anderer ist | Server prüft Netz-ID, Modell und Abstand zum Meldeamt. |
| X-5 | Schliessfach-Miete umgehen (Miete nicht bezahlt, Fach öffnen) | `box_locked`. |

### Weitere Angriffe aus der Aufgabenliste

Auktions-Sniping, Wahl-Manipulation und Markt-Blip-Spam betreffen spätere Module (`rm_auctions`, `rm_elections`, `rm_player_markets`). Sie werden in ihren Etappen getestet. Die Bausteine dafür gibt es schon: Steuer-Änderungsregeln (Schritt, Sperrzeit, Amtsblatt) und die Exports `GetQuote`/`AdjustStock` der Warenbörse.

## 5. Bekannte Grenzen / im Spiel zu prüfen

- **Noch nicht im Spiel getestet.** Diese Werte sind Richtwerte und müssen geprüft werden:
  - Alle Koordinaten (Filialen, Amtsstuben, Meldeämter, Börsen, Büros, Stellen, Felder, Stationen, Bienenstöcke, Beete)
  - Szenario-Namen (`WORLD_HUMAN_*`); ein ungültiger Name bewirkt nur „keine Animation“
  - Blip-Sprites und Handkarren-Modell
- Geld in Bargeld (VORP). Ist ein Spieler beim Auszahlen nicht erreichbar, geht der Lohn auf das Girokonto bzw. offline über die Bridge.
- Die Börse ist ein gemeinsamer Markt für alle Städte. Nur die Handelsabgabe ist je Stadt unterschiedlich.
- Frachtlager werden erst bei der ersten Lieferung oder beim ersten Öffnen registriert.
- Die Lohnsteuer wird nur bei Gehaltszahlungen des Job-Creators einbehalten, nicht bei Börsenerlösen (dort gilt die Handelsabgabe).

## 6. Abnahme

- Alle automatischen Tests grün, keine Lua-/JS-Fehler.
- Alle B/R/C/E-Funktionstests erfüllt.
- Alle Angriffe aus Abschnitt 4 scheitern und landen, wo angegeben, im Audit.
- Kein hängender NUI-Fokus nach Prüfung, Zustimmung, Abbruch oder Fortschrittsbalken.
