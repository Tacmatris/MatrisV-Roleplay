# Testplan Teil 4 – rm_stables, rm_vet_breeding, rm_wrangler, rm_companions

Ziel wie in den Teilen 1 bis 3: Ein manipulierter Client darf nichts erreichen, was das normale UI nicht erlaubt. Besitz, Geld, Werte, Spawns und Rechte entscheidet nur der Server. Jeder Angriff unten muss scheitern. Wo angegeben, muss er im Audit landen (`rm_audit_log`, ab Schwere 2 auch in der Konsole).

## 1. Automatische Tests (ohne Spiel)

```bash
lua5.4 tests/run_all.lua
```

Stand dieser Etappe: **1107 bestanden, 0 fehlgeschlagen** (Teil 4: 253 neue Prüfungen).

| Suite | Inhalt |
|---|---|
| `test_inventory` (erweitert) | Satteltaschen und Ladeflächen: IDs, Zugriffsregeln (Besitzer, Freigaben, Job mit Recht, Gesetz), ohne Regel bleibt das ox-Verhalten |
| `test_stables` | Katalog und Rassen (auch Wildfang-Modelle), Werte (Deckel, NaN, Grundwerte), Wertfaktor, Alter, Leiden, Pflege-Verbrauch, NPC-Ankauf (gezüchtet weniger), Stall-Preisband, Umstell-Gebühr, Namen. Konfiguration: Items, Katalog schlüssig, Städte, Capabilities, Preset `stables` (Handel nur mit `max_amount`), **keine Ankauf-Arbitrage** |
| `test_vet` | Vererbung (Mittelwert, Mutation, Deckel Grundwert + 20, auch über 50 Generationen kein Hochzüchten), Fohlen (Modell, Geschlecht, Generation, Name ohne zerschnittenes UTF-8), Zucht-Voraussetzungen, **Selbst-Beurkundung** (gleiche cid oder Lizenz), Behandlungen. Konfiguration: Items, Praxen, Leiden aus rm_stables und rm_companions, Capabilities, Preset `vet` |
| `test_wrangler` | Gewichtete Auswahl (Grenzen, Verteilung), Wildpferd-Werte (Spanne, Deckel, mindestens 1), Spawnpunkte (im Kreis, gleichverteilt, Abstand zu Spielern), Preise, Zureiten, Ruhezeit, erlaubte Aktionen je Status. Konfiguration: alle Herden-Modelle in rm_stables bekannt, **Händler < Stall < Übernahme und Übernahme > NPC-Ankauf des Stalls**, gewöhnliche und seltene Wildpferde passen in die Händler-Kappe, Halfter und Lassos existieren, Koppeln mit Stall und Stadt, Preset `wranglers` (Fangen nur mit Tagesquote, Rang 0 ohne Zureiten/Verkauf) |
| `test_companions` | Pflege, Alter, Namen (Umlaute ja, Markup nein), Leiden, Wert (Ausbildung bis 1,5x, Welpe, Leiden), **Rückkauf bleibt unter dem Kaufpreis, auch voll ausgebildet**, jeder Rückkauf passt in die Tageskappe, Ausbildung (Lerntempo, Bindung, Deckel), freigeschaltete Befehle, Fährte (keine eigene Spur, keine frischen Punkte, Radius, Höhe, Höchstzahl, jüngste Spur gewinnt). Konfiguration: Rassen, Items, Zwinger-Städte, Capabilities, **jeder Beruf mit `law.k9` hat einen Hund im Dienst-Pool** |

Zusätzlich:

- `luac5.4 -p` auf alle Lua-Dateien und `node --check` auf alle NUI-Skripte.
- Die vier Oberflächen (Stall, Tierarzt, Koppel, Hundezwinger) laufen in der Browser-Vorschau (`node tools/nui-preview/check.js`): jede Ansicht, jeder Reiter und jedes Ereignis ohne JS-Fehler, ESC gibt den Fokus frei.
- Gegenprobe: Wird in der Konfiguration ein Übernahme- oder Rückkauf-Faktor über den NPC-Ankauf bzw. den Kaufpreis gesetzt, schlagen die Arbitrage-Prüfungen fehl.

## 2. Vorbereitung im Spiel

- `server.cfg` nach [`server.cfg.example`](./server.cfg.example). `rm_document_secret` muss gesetzt sein (Pferdepapiere, Hundepapiere und Deckscheine sind gesiegelte Dokumente).
- Teil 4 setzt Teil 1 bis 3 voraus (Steuern über rm_government, Job-Kassen über den Job-Creator, Bankzahlung über rm_banking).
- Konten:
  - **A** Admin
  - **B** Bürger ohne Job, **C** zweiter Bürger (andere Lizenz), **B2** zweiter Charakter derselben Lizenz wie B
  - **SB** Stallbursche (`stables`, Rang 0), **PH** Pferdehändler (Rang 1), **SM** Stallmeister (Rang 2)
  - **TG** Tierarzt-Gehilfe (`vet`, Rang 0), **TA** Tierarzt (Rang 1)
  - **WF** Fänger (`wranglers`, Rang 0), **WZ** Zureiter (Rang 1)
  - **D** Deputy (`sheriff`, Rang 1), **HS** Hilfssheriff (Rang 0)
- Executor bzw. Testressource, um `TriggerServerEvent('rm:cb:<res>:<name>', reqId, ...)` direkt zu senden und Entitäten zu erzeugen.

## 3. Funktionstests

### rm_stables

| ID | Schritt | Erwartung |
|---|---|---|
| S1 | B kauft am Mietstall Valentine ein Pferd aus dem Katalog | Preis vom Server, Steuer an die Stadtkasse. Pferd steht im Stall, Pferdepapiere (gesiegelt) im Inventar. Nur Stufen, die dieser Stall führt. |
| S2 | B holt das Pferd heraus, ruft es (`/pferd` oder Pfeifen), schickt es weg (`/pferdweg`) | Höchstens ein Pferd gleichzeitig draußen. Rufen hat eine Abklingzeit. Weggeschickt steht es wieder im Stall. |
| S3 | B füttert und bürstet das Pferd | Hunger und Sauberkeit steigen nur über echte ox-Items (werden verbraucht). Bindung wächst, solange Reiter und Pferd zusammen sind. |
| S4 | B lässt das Pferd draußen verwahrlosen | Verbrauch nur draußen. Hunger 0 bzw. Sauberkeit 0 kann zu Kolik bzw. Entzündung führen. |
| S5 | Pferd wird niedergestreckt | Wiederbeleben vor Ort mit dem Tonikum oder Abtransport in den nächsten Stall. Erholung gegen Gebühr; SB im Dienst geht günstiger und sofort, aber nicht bei eigenen Pferden (`self_approval`). |
| S6 | B stellt das Pferd in einen anderen Stall um | Gebühr nach Entfernung (gedeckelt), Ankunft nach der eingestellten Zeit. |
| S7 | B verkauft das Pferd an C (Spieler) | C stimmt zu und zahlt zuerst. Besitzwechsel per bedingtem `UPDATE`, B erhält den Preis abzüglich Handelsabgabe. Alte Papiere widerrufen, C erhält neue. |
| S8 | B verkauft ein Pferd an den Stall (NPC) | Erst nach 24 h Besitz (`too_new`), höchstens 50 % des Werts (gezüchtet 30 %), Tageskappe je Charakter. |
| S9 | PH kauft ein Pferd von B in den Stall-Bestand, setzt einen Verkaufspreis | Aus der Job-Kasse, höchstens 90 % des Werts und `max_amount`. Verkaufspreis nur im Band 70–160 % des Werts (`price_out_of_band`). |
| S10 | B kauft ein Pferd aus dem Stall-Bestand | Geld in die Job-Kasse. Mitglieder des Stall-Jobs können nicht aus dem eigenen Bestand kaufen (`self_approval`). |
| S11 | B legt Items in die Satteltasche, C versucht sie zu öffnen | Nur B (und freigegebene Charaktere), sonst Meldung „Das ist nicht dein Gepäck.“ und Audit. D öffnet mit `law.search` (Stufe wie bei der Personendurchsuchung), ebenfalls im Audit. |
| S12 | B meldet das Pferd als gestohlen, D prüft das Brandzeichen (`/brandzeichen`) | D sieht Besitzer, Papier-Seriennummer und „gestohlen“ (Audit `brand_inspect`). Ein fremder Bürger sieht nur Rasse und Geschlecht. |
| S13 | B kauft einen Wagen, legt Ladung hinein, holt und stellt ihn ein | Ladefläche ist an den Besitzer gebunden. Höchstens zwei Wagen je Charakter. |
| S14 | Dienst-Fuhrpark: SB holt den Futterkarren, D das Dienstpferd | Nur aus dem Job-Pool des Job-Creators, mit Mindestrang und `maxOut`. Rückgabe am Stall. |

### rm_vet_breeding

| ID | Schritt | Erwartung |
|---|---|---|
| V1 | TG untersucht ein Pferd und einen Hund (`/untersuchen`) | Werte und Leiden kommen vom Server (rm_stables bzw. rm_companions). |
| V2 | TG behandelt eine Kolik vor Ort | Nur mit `vet.treat` im Dienst, passendes Item wird verbraucht. Dauer misst der Server. Bewegt sich TG oder das Tier, bricht es ab und das Item bleibt erhalten. |
| V3 | TG behandelt ein Pferd im Stall (ohne Entität) | Nur in der Praxis bzw. am Stall des Pferdes. |
| V4 | TG stellt B eine Rechnung über $30 | Über `max_amount` (Rang 0: $25) → `amount_exceeds_limit`. B stimmt zu, Geld geht in die Praxis-Kasse. Höchstens 5 offene Rechnungen je Besitzer. |
| V5 | NPC-Tierarzt, während TG im Dienst ist | `vet_on_duty`. Ohne Tierarzt im Dienst: Gebühr je Leiden an die Stadtkasse. |
| V6 | TA beurkundet den Deckakt zwischen Stute von B und Hengst von C | Beide Tiere vor Ort und nah beieinander, beide Besitzer stimmen zu. Stuten-Seite zahlt Deckgeld und Gebühr zuerst. Deckschein (gesiegelt), Stute trächtig. |
| V7 | Nach Ablauf holt B das Fohlen ab | Genau einmal (`already_claimed`). Werte nach Vererbung, gedeckelt. Fohlen kann erst ausgewachsen geritten werden. |
| V8 | TA legt einen Hengst (Wallach) | Nur in der Praxis, Besitzer stimmt zu. Danach nicht mehr zuchtfähig. |

### rm_wrangler

| ID | Schritt | Erwartung |
|---|---|---|
| W1 | WF reitet in die Heartlands | Wildherde erscheint erst, wenn ein Spieler in der Nähe ist. Ohne Spieler verschwinden die Tiere nach der eingestellten Zeit. |
| W2 | WF fängt ein Wildpferd (Lasso, dann `/halfter` oder Zielauswahl) | Lasso und Halfter im Inventar, Halfter wird verbraucht. Geschicklichkeitstest. Fehlversuch: kurze Sperre für WF, das Tier lässt sich eine Weile nicht fangen. Tagesquote zählt erst nach Erfolg. |
| W3 | WF führt das Pferd zur Koppel und liefert ab (`/abliefern`) | Spieler und Tier an der Koppel. Nach Ablauf der Zeit (15 min) reißt das Tier aus. `/loslassen` gibt es frei. |
| W4 | WZ reitet das Pferd in mehreren Einheiten zu | Ruhezeit zwischen den Einheiten (`horse_tired`). WF (Rang 0) kann nicht zureiten. |
| W5 | WZ verkauft ein zugerittenes Pferd an den Händler | Geld in die Betriebskasse, gedeckelt je Betrieb und Verkäufer in 24 h (`daily_cap`). Sehr seltene Tiere über der Kappe: Knopf gesperrt, Server antwortet `too_valuable`. |
| W6 | WZ verkauft an den Stall-Betrieb | Fester Satz aus der Stall-Kasse (Reserve bleibt), Pferd steht danach im Stall-Bestand. |
| W7 | WZ übernimmt ein Pferd selbst | Zahlt den festen Satz in die Betriebskasse, Pferd und Papiere auf seinen Namen. Pferde-Limit gilt (`horse_limit`). |
| W8 | WZ lässt ein Pferd frei | Endgültig, kein Geld. |

### rm_companions

| ID | Schritt | Erwartung |
|---|---|---|
| H1 | B kauft am Hundezwinger einen Hund | Höchstens zwei Hunde, einer draußen. Hundepapiere (gesiegelt). |
| H2 | B führt den Hund aus, ruft ihn (`/hund`), schickt ihn heim (`/hundweg`) | Weiter als die Rufweite: Hund wird hinter B neu ausgesetzt (Abklingzeit). |
| H3 | B füttert, bürstet, streichelt | Werte nur über echte ox-Items bzw. mit Abklingzeit. |
| H4 | B bildet den eigenen Hund aus | Leckerli wird verbraucht, Pause zwischen den Einheiten. Gehorsam schaltet Fuß, Sitz, Bleib, Wache frei. |
| H5 | SB bildet den Hund von C aus | Nur mit `companion.train`, C stimmt zu und ist in der Nähe (`owner_not_here`). |
| H6 | B verkauft den Hund an den Zwinger bzw. an C | Zwinger: erst nach 24 h Besitz, 40 % des Werts, Tageskappe. An C: Zustimmung, C zahlt zuerst, neue Papiere. |
| H7 | Hund wird bewusstlos | B päppelt ihn mit Arznei auf, sonst kommt er verletzt in den Zwinger. Erholung gegen Gebühr nach Ablauf (`not_ready_yet`) oder beim Tierarzt. |
| H8 | D holt den Spürhund (`/k9`) an der Sheriff-Station und nimmt eine Fährte auf (`/faehrte`) | Nur im Dienst mit `law.k9` aus dem Job-Pool. Markierungen zeigen den Weg eines anderen Spielers, der vor mindestens 30 s hier war, ohne Namen und ohne Live-Position. Jede Aufnahme steht im Audit. |

## 4. Exploit-Tests

### Dupe

| ID | Angriff | Erwartung |
|---|---|---|
| D-1 | Pferd mit voller Satteltasche an C verkaufen, Tasche danach weiter benutzen | `saddlebag_not_empty`. Verkauf erst mit leerer Tasche. Ebenso Wagen (`wagon_not_empty`). |
| D-2 | Pferd gleichzeitig an den NPC und an C verkaufen (zwei Anfragen) | Sperre je Pferd und bedingtes `UPDATE`: nur eine gewinnt, die andere bekommt `horse_changed`. Geld des Käufers wird bei Fehlschlag erstattet. |
| D-3 | Pferd zweimal ausgeben (zwei Spawn-Meldungen mit demselben Token) | Token ist einmalig (`invalid_token`). Die zweite Entität wird gelöscht, Vorfall im Audit. |
| D-4 | Fohlen zweimal abholen | `already_claimed`, bedingtes `UPDATE` `pregnant → born`. |
| D-5 | Wildpferd an Koppel abliefern und gleichzeitig an den Händler verkaufen | Statuskette `leading → corral → broken → sold/kept/released`. Jeder Schritt ist ein bedingtes `UPDATE` (`wrong_status`). |
| D-6 | Hund gleichzeitig an den Zwinger und an C verkaufen | `dog_changed`, wie D-2. |

### Money-Spoofing

| ID | Angriff | Erwartung |
|---|---|---|
| M-1 | `sellNpc` mit eigenem Preis | Preise rechnet nur der Server aus dem Wert. Zusätzliche Argumente werden ignoriert. |
| M-2 | `buyStock` mit niedrigerem Preis als angezeigt | Der Client schickt den erwarteten Preis mit. Weicht er ab: `price_changed`, kein Kauf. |
| M-3 | Wildpferd mit gefälschten Werten melden (`wildSpawned`) | Werte vergibt der Server beim Spawn. Gemeldet wird nur die Netz-ID, geprüft werden Modell, Typ, Netz-Besitzer und Abstand zum vergebenen Punkt (`invalid_spawn`). |
| M-4 | Kaufen, voll ausbilden, an den Zwinger zurückverkaufen | Rückkauf höchstens 40 % von 1,5x Preis = 60 % des Kaufpreises (Test). |
| M-5 | Wildpferd übernehmen und sofort an den NPC-Stall verkaufen | Übernahme kostet 70 % des Werts, der NPC-Ankauf zahlt 50 %, und erst nach 24 h (Test). |
| M-6 | Deckgeld über `MaxStudFee`, negativ oder als Bruch | `invalid_input`, kein Deckakt. |

### Job-Bypass und Capability-Escalation

| ID | Angriff | Erwartung |
|---|---|---|
| J-1 | B (ohne Job) ruft `capture`, `breakIn`, `treat`, `bill`, `jobBuy` direkt auf | `no_capability` bzw. `not_member`. |
| J-2 | WF (Rang 0) ruft `breakIn`, `sellNpc`, `keep` auf | `no_capability` (`wrangler.break` erst ab Rang 1). |
| J-3 | WF fängt nach Erreichen der Tagesquote weiter | `quota_exhausted` aus dem Job-Creator. |
| J-4 | HS (Probezeit) holt den Spürhund | Kein `law.k9` auf Rang 0 → `no_capability`. Pool-Mindestrang 1. |
| J-5 | D nimmt außer Dienst eine Fährte auf | `not_on_duty`. |
| J-6 | TG rechnet über $25 ab | `amount_exceeds_limit`. |
| J-7 | Fremden Wagen öffnen (Ladefläche) bzw. fremde Satteltasche per ox-Event | Die Bridge prüft den Zugriff serverseitig im ox-Hook `openInventory`. Abgelehnt, Audit `entity_inventory_blocked`. |

### Double-Signoff- und Selbst-Genehmigung

| ID | Angriff | Erwartung |
|---|---|---|
| G-1 | TA beurkundet den Deckakt der eigenen Stute oder des Hengstes eines Zweitcharakters (B2) | `self_approval` (gleiche cid oder gleiche Lizenz), Audit Schwere 2. |
| G-2 | Deckakt ohne Zustimmung eines Besitzers | `declined` bzw. Zeitablauf. Kein Geld fließt. |
| G-3 | PH kauft ein Pferd des eigenen Stall-Händlers bzw. das eigene Pferd in den Bestand | `self_approval`. |
| G-4 | SB setzt die Erholung des eigenen Pferdes auf sofort | `self_approval`. |

### Forged-License / gefälschte Papiere

| ID | Angriff | Erwartung |
|---|---|---|
| F-1 | Pferdepapiere per Admin-Give mit selbst gebauten Metadaten | Papierprüfung (rm_law) zeigt „GEFÄLSCHT“ (Siegel). Das Brandzeichen zeigt den echten Besitzer. |
| F-2 | Alte Papiere nach Verkauf oder Neuausstellung vorzeigen | Seriennummer widerrufen → ungültig. |
| F-3 | Gefälschter Deckschein bzw. Hundepapiere | Siegel passt nicht → „GEFÄLSCHT“. Die Zucht selbst steht im Register, nicht im Item. |
| F-4 | Gestohlenes Pferd an den NPC verkaufen | Nur der eingetragene Besitzer verkauft (`not_owner`). Ein Pferd, das der Besitzer als gestohlen gemeldet hat, zeigt das beim Brandzeichen. |

### Rental-Exploit (Dienst-Pool)

| ID | Angriff | Erwartung |
|---|---|---|
| X-1 | Dienstpferd oder Spürhund holen und behalten bzw. verkaufen | Pool-Tiere stehen in keinem Besitz. Verkauf unmöglich, Rückgabe am Stall bzw. Zwinger. `maxOut` je Pool, `pool_exhausted`. |
| X-2 | Dienstpferd oder Spürhund nach Dienstende bzw. Kündigung weiter nutzen | Der Server prüft regelmäßig: außer Dienst oder offline verschwindet das Pool-Tier, der Spürhund zusätzlich ohne `law.k9`. Das Brandzeichen zeigt „Dienstpferd, Eigentum: <Job>“. |

### Weitere Angriffe aus der Aufgabenliste

Auktions-Sniping, Wahl-Manipulation, Laundering-Dupe und Markt-Blip-Spam betreffen spätere Module (`rm_auctions`, `rm_elections`, `rm_laundering`, `rm_player_markets`). Für Teil 4 gilt: Alle Tierverkäufe sind über `rm_stable_trades`, `rm_companion_trades` und `rm_wrangler_horses` nachverfolgbar (Verkäufer, Käufer, Preis, Abgabe).

## 5. Bekannte Grenzen / im Spiel zu prüfen

- **Noch nicht im Spiel getestet.** Diese Werte sind Richtwerte und müssen geprüft werden:
  - alle Koordinaten (Ställe, Praxen, Koppeln, Herden, Zwinger, Sheriff-Stationen) und Spawnpunkte
  - Szenario-Namen, Blip-Sprites und die Natives für Lasso, Führen und Hundebefehle
  - ob alle Pferde- und Hundemodelle auf dem eigenen Server ladbar sind
- Sehr seltene Wildpferde (Araber, Turkmene) sind teurer als die Händler-Kappe. Der Händler lehnt sie immer ab (`too_valuable`). Sie gehen an den Stall-Betrieb oder werden übernommen. Wer das nicht will, erhöht `Config.Sale.NpcDailyCapChar` in `rm_wrangler/config.lua`.
- Die Fährte nutzt Positionen, die der Server alle 10 s sammelt. Spieler, die sich schneller als die Abtastung bewegen, hinterlassen grobe Spuren.
- Wildherden werden vom nächsten Spieler erzeugt (Host). Verlässt er das Gebiet, wechselt der Besitz der Entitäten; das ist im Spiel zu beobachten.

## 6. Abnahme

- Alle automatischen Tests grün, keine Lua-/JS-Fehler.
- Alle S/V/W/H-Funktionstests erfüllt.
- Alle Angriffe aus Abschnitt 4 scheitern und landen, wo angegeben, im Audit.
- Kein hängender NUI-Fokus nach Zustimmung, Abbruch, Geschicklichkeitstest oder Fortschrittsbalken.
