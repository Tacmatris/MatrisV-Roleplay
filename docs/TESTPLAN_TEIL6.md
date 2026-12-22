# Testplan Teil 6 – Jahreszeiten, Immobilien, Schmiede, Jagd & Gerberei, Alltag

Module: `rm_seasons`, `rm_housing`, `rm_blacksmith`, `rm_hunting_tanning`, `rm_immersion`.

Ziel wie in den Teilen 1 bis 5: Ein manipulierter Client darf nichts erreichen, was das normale UI nicht erlaubt. Server-Autorität gilt besonders für:

- Kauf, Pacht, Miete, Räumung und Zwangsversteigerung von Immobilien
- Schlüssel, Türen und Hauslager
- Schmieden, Reparatur, Hufbeschlag, Bestellungen mit Treuhand
- Häuten, Fallen, Gerben und den Fellhandel (auch gewilderte Ware)
- Lieferungen an den Stadtbedarf
- Würfe, Namen, Bäder, Lagerfeuer und Kochen

Jeder Angriff unten muss scheitern. Wo angegeben, muss er im Audit landen (`rm_audit_log`, ab Schwere 2 auch in der Konsole).

## 1. Automatische Tests (ohne Spiel)

```bash
lua5.4 tests/run_all.lua
```

Stand dieser Etappe: **1319 bestanden, 0 fehlgeschlagen**. Teil 6 bringt 104 neue Prüfungen in `tests/test_teil6.lua`.

| Bereich | Inhalt |
|---|---|
| Jahreszeiten | Reihenfolge, Jahreswechsel, Kalender (Monat, Jahr, Tag der Saison), Wechsel erst nach voller Dauer, Kategorien über Liste und Präfix, Faktoren aus Saison × Ereignissen (gedeckelt), Nur-Ereignis-Faktor ohne Doppelzählung, Tages- zu Stundenchance, Ereigniskandidaten, Nachfragepreis **unter** dem Börsen-Einkauf, Liefermenge (Rest, Bestand, Tagesdeckel). Quelltext: Lieferung per bedingtem `UPDATE` mit Rückbuchung, Admin-Befehl nur für Admins |
| Immobilien | Lager-Kennung je Generation, Vorauszahlung schließt Rückstand nicht aus, Höchstvorauszahlung, Mietstatus (bezahlt, Rückstand, Räumung), Schlüssel nur mit aktueller Generation, Verkaufsabgabe, Ausbau (Voraussetzung, doppelt, nicht möglich), Lagergröße, Herd/Wanne, Rollen (Eigentümer, Vermieter, Mieter, Pächter), Grundsteuer-Perioden, Preisprüfung. Quelltext: Sperre je Immobilie, Räumung/Zwangsversteigerung mit Gegenzeichnung, Einbruch mit Rivalitätsquote und Alarm, Durchsuchung ohne Beschluss nur gegengezeichnet, neues Schloss und Lager beim Bewohnerwechsel, Räumungsgut genau einmal |
| Schmiede | Stufe, Qualität (Stufe, Geschick, Glück), Esse (Hitze addiert, Obergrenze), Material je Charge, nur abgenutzte Werkzeuge/Klingen reparierbar (auch ohne Metadaten kein Absturz), Reparatur bis zur Qualitätsgrenze, Verschleiß der Hufeisen, Ankauf nach Qualität mit Tagesdeckel. Quelltext: Bestellung nur per bedingtem Statuswechsel, Hufbeschlag mit Zustimmung und Zahlung des Besitzers, Rechnung in die Job-Kasse, Ankauf unter Sperre |
| Jagd | Fell-Namen, Fellqualität, Legalität (Schein, Schonzeit, Quote, geschützte Art, alle Gründe), Ertragsfaktor, Marktsättigung (Halbwertszeit, Untergrenze), Stückpreis, Tagesdeckel, Fallen (Köder, Ertrag 0), gewichtete Auswahl, leere Falle, Lederausbeute, Sperrzonen, Handelsware, Modell-Hash. Quelltext: Entity-Prüfung beim Häuten, kein Doppel-Häuten, Skript-Peds abgewiesen, Wilderei-Markierung, Händler/Hehler getrennt, Gerbgrube genau einmal, Fallen privat, Einziehen nur Gewildertes |
| Alltag | UTF-8-sicheres Kürzen, Freitext ohne Steuerzeichen und Tags, Rollenspiel-Namen, Würfelangaben, Summen, Hygiene, Kälte (Warnung, Erkältung, Auftauen), Kochen (roh → gegart → gewürzt), nächstes brennendes Feuer, Anzeigename (Maske schlägt Bekanntschaft). Quelltext: Server würfelt, keine fremden Charakter-IDs an den Client, kein Vorstellen mit Maske, Paar-Emotes mit Zustimmung, Badegebühr erst nach dem Bad, Seife nur über den ox-Hook, Grenzen für Lagerfeuer |
| Job-Creator | Alle Teil-6-Capabilities vorhanden; Presets `land_office` und `tannery` spät nachgetragen; Räumung mit Gegenzeichnung, Zwangsversteigerung nur mit dem Bürgermeisteramt; Sheriff mit `hunt.warden`; Rivalitätsquote `burglary` (Gesetz im Dienst) wird spät nachgetragen |
| Querschnitt | Manifeste (RedM, Lua 5.4, Bridge, oxmysql), Migrationen nur `CREATE TABLE IF NOT EXISTS` ohne `DROP`, alle benutzten Items und Waffen in ox_inventory vorhanden |

Zusätzlich:

- `luac5.4 -p` auf alle Lua-Dateien und `node --check` auf alle NUI-Skripte.
- Die fünf neuen Oberflächen laufen in der Browser-Vorschau (`node tools/nui-preview/check.js`): jede Ansicht, jeder Reiter und jedes Ereignis ohne JS-Fehler, ESC gibt den Fokus frei.

## 2. Vorbereitung im Spiel

- `server.cfg` nach [`server.cfg.example`](./server.cfg.example). `rm_seasons` startet in Schicht B (vor den Berufen), `rm_housing` und `rm_immersion` in Schicht E (zuletzt).
- Teil 6 setzt Teil 1 bis 5 voraus:
  - rm_government: Stadtkassen, Grundsteuer, Amtsblatt
  - rm_banking: Zahlung per Konto
  - rm_civil_licenses: Jagdschein (`hunting`)
  - rm_stables: Pferde (Hufbeschlag, Lahmheit)
  - rm_law, rm_aliases: Meldungen, Akte, Haftbefehle (`search`), Ruchlosigkeit
  - rm_doctor: Erkältung durch Kälte
- **Jahreszeit:** Standardmäßig folgt rm_seasons der Bridge (`Calendar.Drive = false`). Soll rm_seasons die Jahreszeit führen, `Calendar.Drive = true` setzen **und** in `rm_core_bridge/config.lua` `Config.Season.Mode = 'external'`.
- **Natives Häuten abschalten:** Das Spiel häutet Tiere sonst selbst und legt Felle in das eingebaute Inventar. Das Häuten über rm_hunting_tanning setzt voraus, dass das native Häuten/Aufsammeln per Server-Einstellung oder Skript deaktiviert ist.
- **Bestehende Server:** Der Job-Creator trägt beim Start nur **neue** Berufe und Regeln nach (hier `land_office`, `tannery`, Regel `burglary`). Neue Rechte für bestehende Berufe trägt der Admin im Editor (`/jobadmin`) nach:
  - `sheriff`, `marshal`: `hunt.warden`
- Konten:
  - **A** Admin
  - **B** Bürger, **C** zweiter Bürger, **E** dritter Bürger (Käufer/Mieter)
  - **MK** Makler (`land_office`, Rang 0), **GB** Grundbuchbeamter (Rang 1), **AL** Amtsleiter (Rang 2), **BM** Bürgermeisteramt (Gegenzeichnung)
  - **SL** Schmiedelehrling (`blacksmith`, Rang 0), **SG** Geselle (Rang 1), **SM** Schmiedemeister (Rang 2)
  - **AB** Abdecker (`tannery`, Rang 0), **GE** Gerber (Rang 1)
  - **D** Sergeant (`sheriff`, Rang 2, `law.search` Stufe 3), **SH** Sheriff (`law.search_warrantless`), **D2** zweiter Gesetzeshüter ab Rang 2 (Gegenzeichnung)
- Executor bzw. Testressource, um `TriggerServerEvent('rm:cb:<res>:<name>', reqId, ...)` direkt zu senden und Peds/Objekte zu erzeugen.

## 3. Funktionstests

### rm_seasons (Almanach, Ereignisse, Stadtbedarf)

| ID | Schritt | Erwartung |
|---|---|---|
| SE1 | B öffnet `/almanach` | Datum, Saison mit Fortschritt, Wetter je Region, Ereignisse, Preis- und Ertragsfaktoren. |
| SE2 | A startet `/saisonereignis start <schluessel> 12` | Ereignis aktiv, Amtsblatt-Eintrag und Hinweis. Zweiter Start desselben: `already_active`. `/saisonereignis stop <schluessel>` beendet es. B kann den Befehl nicht nutzen. |
| SE3 | Ereignis mit Preisfaktor auf Felle, dann Warenbörse und Pelzhändler öffnen | Ankauf und Verkauf an der Börse steigen mit demselben Faktor, ebenso der Pelzhändler. |
| SE4 | Winter: Feld abernten (rm_economy_jobs), Fallen leeren | Der Ertrag folgt den eigenen Saisontabellen der Module. Aktive Ereignisse (z. B. Dürre) wirken zusätzlich, die Jahreszeit wird nicht doppelt gezählt. |
| SE5 | B liefert am Stadtlager eine ausgeschriebene Ware | Ware weg, Geld aus der Stadtkasse, Rest der Ausschreibung sinkt. Nur am Lager der Stadt (`not_at_depot`). |
| SE6 | B liefert über den Tagesdeckel | Menge wird gekürzt bzw. `daily_cap`. Leere Stadtkasse: `treasury_empty`, Ware zurück. |

### rm_housing (Grundbuchamt, Haus, Miete, Einbruch)

| ID | Schritt | Erwartung |
|---|---|---|
| HO1 | B kauft am Grundbuchamt ein freies Haus | Geld an die Stadtkasse, gesiegelte Besitzurkunde, neues Schloss, Tür verschlossen. Bewohner brauchen keinen Schlüssel (Zugang über den Charakter). Höchstens 3 Eigentum und 2 Pacht je Charakter. |
| HO2 | C pachtet ein Zimmer für 2 Wochen | Bezahlt bis heute + 14 Tage. Vorauszahlung höchstens 4 Wochen (`prepay_limit`). |
| HO3 | MK vermittelt E ein Haus | E muss zustimmen und zahlt. 5 % Provision gehen aus dem Preis an die Amtskasse, kein Aufschlag. |
| HO4 | B schließt auf/ab, macht einen Schlüssel nach, tauscht das Schloss | Höchstens 4 Schlüssel. Nach dem Schlosstausch öffnen alte Schlüssel nicht mehr (`no_key`). |
| HO5 | B baut Vorratskammer, Kellerlager, Herd und Badezuber | Geld und Material weg, Lager wächst. Kellerlager erst nach der Vorratskammer. Herd und Wanne funktionieren für Kochen und Baden (rm_immersion). |
| HO6 | B vermietet an E unter (Zustimmung, Vorauszahlung) | E wohnt dort, B ist Vermieter. Das Lager muss vorher leer sein. B kündigt: Ende nach Ablauf der bezahlten Zeit. |
| HO7 | C zahlt nicht; Rückstand länger als 3 Tage | Automatische Räumung: neues Schloss, neues Lager, das alte Lager wird Räumungsgut (14 Tage am Amt abholbar). |
| HO8 | GB räumt einen Mieter mit Rückstand | Gegenzeichnung durch AL nötig (`signoff_requested`), danach Räumung wie HO7. |
| HO9 | B bleibt die Grundsteuer schuldig (über $500), AL zieht das Haus ein | Gegenzeichnung durch BM nötig, danach Eigentum weg, Lager wird Räumungsgut, 50 % Erstattung aus der Stadtkasse. |
| HO10 | B gibt das Haus an die Stadt zurück bzw. verkauft es an E | Stadt zahlt 70 % des Kaufpreises. Bei Verkauf an E: Zustimmung, 3 % Abgabe an die Stadtkasse, neue Urkunde, alte Schlüssel ungültig. |
| HO11 | C bricht mit Dietrich bei B ein (B online, genug Gesetz im Dienst) | Zeitgesteuert, Chance; bei Erfolg bleibt die Tür 5 Min. offen. Alarm mit 60 % an das Gesetz und den Bewohner. Ohne Gesetz im Dienst: `not_enough_rivals`. B offline: `occupant_offline`. |
| HO12 | D öffnet B's Tür mit Durchsuchungsbeschluss gegen B | Tür 5 Min. offen. Ohne Beschluss: `no_warrant`; nur SH darf ohne Beschluss, mit Gegenzeichnung durch D2. |

### rm_blacksmith (Esse, Rezepte, Reparatur, Hufbeschlag, Bestellungen)

| ID | Schritt | Erwartung |
|---|---|---|
| BS1 | SL legt Kohle nach und schmiedet 3 Durchgänge Nägel | Hitze steigt, Material für alle Durchgänge weg, Nägel im Inventar. Kalte Esse: `forge_cold`. |
| BS2 | SL versucht Waffen zu schmieden | `no_capability` (erst Rang 2). |
| BS3 | SG schmiedet Hufeisen mit Skill-Check | Qualität grob bis Meisterstück nach Erfahrung, Geschick und Glück. Erfahrung steigt. |
| BS4 | SL bessert ein abgenutztes Messer aus | Material nach Abnutzung, Haltbarkeit bis zur Qualitätsgrenze. Volles Werkzeug: `not_repairable`. |
| BS5 | SG beschlägt das Pferd von B | B muss zustimmen und zahlt an die Kasse der Schmiede; 4 Hufeisen und 8 Nägel weg. Eigenes Pferd ohne Preis. |
| BS6 | Hufeisen laufen ab | Das Pferd lahmt (rm_stables), genau einmal gemeldet. |
| BS7 | B bestellt 2 Häutemesser; SM liefert aus; B holt ab | Geld in Treuhand, bei Auslieferung in die Kasse, Abholung genau einmal. Storno nur offen und mit voller Erstattung; nach Fristablauf automatisch erstattet. |
| BS8 | SG verkauft Hufeisen an den Großhändler | Preis nach Qualität, höchstens $300 je Charakter und Tag. |
| BS9 | SG stellt B eine Rechnung | B muss zustimmen. Geld in die Kasse der Schmiede, nicht an SG. |

### rm_hunting_tanning (Häuten, Fallen, Gerberei, Handel, Wildhut)

| ID | Schritt | Erwartung |
|---|---|---|
| HT1 | B (mit Jagdschein) erlegt einen Hirsch und häutet ihn | Fell nach Qualität, Fleisch, Kadaver verschwindet. Quote für heute steigt. |
| HT2 | B häutet ohne Schein, in der Schonzeit oder über der Quote | Ware gilt als gewildert (`poached`). Mit 25 % Meldung an das Gesetz und Ruchlosigkeit. |
| HT3 | B stellt eine Kleintierfalle mit Köder auf, wartet, leert sie | Nicht in Ortschaften, Abstand 10 m, höchstens 4. Fang nach Zeit und Saison, die Falle sieht nur B. |
| HT4 | GE legt 3 gute Hirschfelle mit Salz ein, holt nach 45 Min. ab | 6 Leder (ordentlich). Gewilderte Felle ergeben gewildertes Leder. |
| HT5 | AB nimmt Kaninchen und Fasan aus | Fleisch, Fell, Federn. Gewilderte Kadaver ergeben gewilderte Ware. |
| HT6 | B verkauft Felle beim Pelzhändler | Preis nach Qualität, Saison und Marktsättigung, Tagesdeckel $600. Gewildertes nimmt er nicht. |
| HT7 | B verkauft gewildertes Fell beim Hehler | Nur Gewildertes, 60 % des Preises, Tagesdeckel $250. |
| HT8 | D kontrolliert B | Liste der Jagdbeute mit Markierung. D zieht Gewildertes ein, Eintrag `poaching` in der Akte. |
| HT9 | D sucht fremde Fallen | Fallen im Umkreis von 40 m, kurz auf der Karte markiert. Einziehen direkt an der Falle. |

### rm_immersion (Rollenspiel und Alltag)

| ID | Schritt | Erwartung |
|---|---|---|
| IM1 | B: `/me`, `/do`, `/wuerfeln 2w6`, `/muenze` | Text über dem Kopf und im Chat für Spieler im Umkreis. Würfe und Münze bestimmt der Server. |
| IM2 | B stellt sich C mit `/vorstellen` vor; C nutzt `/namen` | C sieht B's Namen über dem Kopf, alle anderen „Fremde Person“. Mit Maske: „Maskierte Person“, kein Vorstellen (`masked`). |
| IM3 | B öffnet `/rp`, nutzt Emotes und fragt C nach einem Händedruck | Einzel-Emotes sofort, Paar-Emote erst nach Zustimmung von C. `/stopp` beendet alles. |
| IM4 | B schreibt eine Beschreibung, C nutzt `/ansehen` | C sieht Beschreibung und sichtbaren Zustand (schmutzig, friert, verletzt). Mit Maske: kein Name. |
| IM5 | B wird schmutzig (Zeit, Häuten), badet im Badehaus | Gebühr erst nach dem Bad an die Stadtkasse, danach sauber. Seife wirkt überall, mit Abklingzeit. |
| IM6 | B macht ein Lagerfeuer außerhalb der Stadt, brät Fleisch und würzt es | Feuer für alle sichtbar, etwa 30 Min. Roh → gegart → gewürzt (mit Kraut). In der Stadt: `in_town`. |
| IM7 | B bleibt im Winter lange draußen ohne Feuer | Warnung, später Erkältung (rm_doctor). Am Feuer oder im Haus taut B wieder auf. |

## 4. Exploit-Tests

### Dupe

| ID | Angriff | Erwartung |
|---|---|---|
| D-1 | Denselben Kadaver zweimal (oder von zwei Spielern gleichzeitig) häuten | Sperre je Entity, Liste gehäuteter Entities, Kadaver wird gelöscht. Der zweite bekommt `already_skinned`. |
| D-2 | Gerbgrube zweimal abholen | `curing → collected` per bedingtem `UPDATE`. Die zweite Abholung bekommt `already_collected`. |
| D-3 | Bestellung zweimal ausliefern/abholen oder nach der Auslieferung stornieren | `open → ready`, `ready → collected`, `open → refunded`, jeweils bedingt. Nur der erste Übergang wirkt. |
| D-4 | Falle zweimal leeren (zwei Anfragen gleichzeitig) | Bedingtes `UPDATE … AND ready_at = ?`. Nur eine Anfrage bekommt Beute. |
| D-5 | Hauslager nach Räumung/Verkauf über die alte Lager-ID öffnen | Neue Lager-Generation; die alte ID gehört niemandem mehr. Räumungsgut nur am Amt und nur für den früheren Bewohner. |
| D-6 | Räumungsgut zweimal als erledigt melden bzw. abholen | Status per bedingtem `UPDATE` (`open`). Nicht leer: `claim_not_empty`. |
| D-7 | Stadtbedarf von zwei Spielern gleichzeitig über die Menge hinaus beliefern | `UPDATE … WHERE delivered + ? <= qty`. Der zweite bekommt `demand_full`, Ware zurück. |

### Money-Spoofing

| ID | Angriff | Erwartung |
|---|---|---|
| M-1 | `sell` beim Pelzhändler/Großhändler mit eigenem Preis oder Menge | Preis rechnet nur der Server (Qualität, Saison, Sättigung). Zusätzliche Argumente werden ignoriert. Tagesdeckel je Charakter. |
| M-2 | `shoe` mit negativem oder zu hohem Preis | `invalid_price` (0..$500). Bei fremden Pferden gilt der Mindestpreis. |
| M-3 | `bill` über $1.000 oder mit Bruch | `invalid_amount`. Zahlung nur mit Zustimmung. |
| M-4 | `deliver` mit erfundenem Stückpreis | Stückpreis steht in der Datenbank. Er liegt immer unter dem Börsen-Einkauf (keine Kauf-Liefer-Schleife). |
| M-5 | `buy`/`lease` mit eigenem Preis, `sellPlayer` mit Preis 0 | Preis aus der Server-Konfiguration bzw. `invalid_price` (Mindestpreis). |
| M-6 | `bathe` und sofort weglaufen | Gebühr erst nach dem Bad, bei Abbruch keine Zahlung und keine Wirkung. |

### Job-Bypass und Capability-Escalation

| ID | Angriff | Erwartung |
|---|---|---|
| J-1 | B (ohne Job) ruft `craft`, `repair`, `shoe`, `tanStart`, `butcher`, `inspect`, `official` direkt auf | `no_capability`. |
| J-2 | SL schmiedet Waffen, AB gerbt | `no_capability` (Rezept-Recht bzw. `hunt.tan` erst ab Rang 1). |
| J-3 | Gesetz kontrolliert eine Person mit Immunität (`search`) | Der Job-Creator lehnt ab (Immunität gegen `hunt.warden`). |
| J-4 | Mitglied eines Nicht-Gesetzes-Berufs bekommt per Editor `hunt.warden` | Wirkt nur mit Dienst, Rang und Zone laut Job-Creator. Die Kontrolle bleibt ein Audit-Eintrag. |
| J-5 | MK räumt oder zieht ein | `no_capability` (erst Rang 1 bzw. 2). |
| J-6 | Einbruch ohne genug Gesetz im Dienst | `not_enough_rivals` aus `CheckActivityRule('burglary')`. |

### Double-Signoff- und Selbst-Genehmigung

| ID | Angriff | Erwartung |
|---|---|---|
| S-1 | GB räumt zweimal schnell (zwei Gegenzeichnungen) | Jede Anfrage braucht eine eigene Gegenzeichnung. Die Ausführung prüft den Zustand unter der Sperre neu (`no_tenant` bzw. `rent_paid`), es wird nur einmal geräumt. |
| S-2 | AL zeichnet die eigene Zwangsversteigerung gegen | Gegenzeichnung nur durch das Bürgermeisteramt. Selbst-Gegenzeichnung lehnt der Job-Creator ab (Teil 1). |
| S-3 | SH gegenzeichnet die eigene Durchsuchung ohne Beschluss | Selbst-Gegenzeichnung gesperrt. Einmal-Token. |
| S-4 | AL zieht ein Haus mit kleiner Steuerschuld ein | `no_overdue_tax` (unter $500 überfällig). |

### Gefälschte Dokumente und Schlüssel

| ID | Angriff | Erwartung |
|---|---|---|
| F-1 | Besitzurkunde oder Pachtvertrag mit fremder Immobilie erzeugen | Siegel stimmt nicht (`rm_document_secret`). Rechte hat nur, wer in `rm_properties` steht. |
| F-2 | `house_key` mit erfundener Immobilie oder Generation | Gilt nur bei passender Immobilie **und** aktueller `key_gen`. Die Metadaten setzt nur der Server über den Bridge-Adapter. |
| F-3 | Fell-Metadaten `poached` per Item-Spawn entfernen | Item-Metadaten setzt nur der Server. Ohne Admin-Rechte kein Spawn. |

### Weitere Angriffe

| ID | Angriff | Erwartung |
|---|---|---|
| X-1 | `skin` mit der Netz-ID eines Spielers, eines lebenden Tiers, eines Skript-Peds oder aus 50 m | Abgelehnt: Spieler, lebend, Populationstyp „Skript“ (einstellbar) und Abstand prüft der Server. |
| X-2 | `skin` mit gespawntem Tier eines erlaubten Modells | Skript-Peds sind abgewiesen (`RejectScriptPeds`). Ein Executor-Ped mit anderem Populationstyp bleibt ein Restrisiko (siehe Grenzen). |
| X-3 | Fremde Fallen über Callbacks finden | `traps` liefert nur eigene Fallen. Fremde nur für die Wildhut im Umkreis. |
| X-4 | Name eines Bekannten auf fremde Charakter-ID zurückführen | Die Bekanntenliste enthält nur Zeilen-IDs und Namen, nie Charakter-IDs. Namen über Köpfen schickt der Server je Betrachter. |
| X-5 | Über `/vorstellen` mit Maske ein Rufzeichen mit dem Namen verknüpfen | `masked`. |
| X-6 | Würfe/Münze per Client-Event fälschen | Würfe bestimmt nur der Server. Die Ausgabe an andere kommt nur vom Server. |
| X-7 | Lagerfeuer-Spam (viele Sets, enge Abstände) | Höchstens 1 je Charakter, 80 gesamt, 6 m Abstand, nicht in Ortschaften. `GlobalState.rm_campfires` nur bei Änderung. |
| X-8 | Markt-/Blip-Spam: Ereignisse, Türen, Fallen | GlobalState für Türen, Feuer und Wetter nur bei Änderung. Fallen-Blips der Wildhut nur auf Anfrage und zeitlich begrenzt. |
| X-9 | Lange Arbeit (Häuten, Gerben, Schmieden, Baden, Einbruch) abbrechen und doppelt zählen lassen | Abbruch bei Bewegung > 2,25 m, Tod, Verlassen und `cancel`. Zustandsänderung erst nach dem Timer, erneut geprüft. |
| X-10 | Mietbetrug: Wochen vorauszahlen, ausziehen, Miete zurück | Keine Erstattung beim Auszug. Vorauszahlung schließt einen Rückstand nicht aus (kein Gratis-Zeitraum). |
| X-11 | Seife spammen | Abklingzeit im Vorab-Hook von ox_inventory. Die Wirkung kommt erst nach der Benutzung. |

## 5. Bekannte Grenzen / im Spiel zu prüfen

- **Nur Richtwerte, auf der eigenen Karte zu prüfen:**
  - Koordinaten: Grundbuchämter, Immobilien (Eingang, Lager, Türen), Schmieden, Gerbereien, Händler, Hehler, Badehäuser, Stadtlager, Ortschafts-Zonen
  - Tür-Hashes, Ped-Modelle der Tiere, Prop-Modelle (Fallen, Lagerfeuer), Blip-Sprites, Szenario- und Animationsnamen
- Natives (Türsystem, Populationstyp, Text über Köpfen, Innenraum-Erkennung, Animationen) sind nicht im Spiel getestet.
- Das native Häuten des Spiels muss abgeschaltet sein. Sonst entstehen Felle doppelt (Spiel und Skript).
- Ein per Executor erzeugtes Tier mit vom Spiel vergebenem Populationstyp lässt sich nicht von Wild unterscheiden. Häuten bleibt gedeckelt (Quote, Abstand, Tagesdeckel beim Händler).
- „Im Haus“ für die Kälte meldet der Client (geringe Tragweite: nur Wärme, keine Belohnung).
- Lagerfeuer leben nur im Speicher und erlöschen beim Neustart.
- Großhändler (Schmiede), Pelzhändler und Hehler zahlen NPC-Geld. Das ist neues Geld in der Wirtschaft, nur durch Tagesdeckel und Sättigung begrenzt.
- Die Vorschau im Browser ersetzt keinen Test im Spiel.

## 6. Abnahme

- Alle automatischen Tests grün, Syntax-Checks ohne Fehler.
- Funktionstests SE1–IM7 im Spiel durchgespielt.
- Exploit-Tests: jeder Angriff scheitert, Audit-Einträge vorhanden.
- Admin hat `hunt.warden` für `sheriff` und `marshal` auf bestehenden Servern nachgetragen.
