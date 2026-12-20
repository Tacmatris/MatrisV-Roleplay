# Testplan Teil 2 – rm_shops, rm_law, rm_doctor

Ziel wie in Teil 1: Ein manipulierter Client darf nichts erreichen, was das normale UI nicht erlaubt. Geld, Items, Heilung, Rechte und Dokumente entscheidet nur der Server. Jeder Angriff unten muss scheitern. Wo angegeben, muss er im Audit landen (`rm_audit_log`, ab Schwere 2 auch in der Konsole).

## 1. Automatische Tests (ohne Spiel)

```bash
lua5.4 tests/run_all.lua
```

| Suite | Inhalt |
|---|---|
| `test_documents` | Signierte Dokumente (HMAC-Siegel): Ausstellen, Prüfen, gefälscht / ohne Siegel / abgelaufen, Reservieren → Freigeben → Einlösen (einmalig), Widerruf, Eingabeprüfung |
| `test_shops` | Warenkorb (Preise nur vom Server, Grenzen, Mengen), Preisgrenzen, Ankauf-Obergrenze, Steuer, Konfiguration ohne Arbitrage (Ankauf < Verkauf, Großhandel < Verkauf) |
| `test_law` | Rechtsgrundlage der Durchsuchung (Beschluss / gefesselt / ohne Beschluss / Zustimmung), Bußgeld-Split ohne Cent-Verlust, Kopfgeld, Aufgebot, Haftzeit, Konfiguration |
| `test_doctor` | Schaden → Verletzung, Zusammenfassen und Obergrenze, Behandlungsplan (Capability/Material/Praxis), Rezept-Höchstmengen, Schalter-Gebühr, Todesursache, Selbstversorgung. Konfiguration: alle Items existieren in ox_inventory, alle Capabilities im Katalog, Rezeptpflicht deckungsgleich mit rm_shops |

Zusätzlich:

- `luac5.4 -p` auf alle Lua-Dateien und `node --check` auf alle NUI-Skripte.
- NUIs im Headless-Chromium mit gestubbten Callbacks geöffnet: Laden (Kunde und Personal), Dienstbuch, Papiere, Bußgeld, Haft-Dialog, eigene Bußgelder, Krankenblatt (lebend und bewusstlos), Verletzungen, Rechnungen, Schalter-Arzt, Obduktionsbericht, Praxisbuch, Menüs, Haft-, Fortschritts- und Quarantäne-Anzeige.
  - Geprüft wurden: keine JS-Fehler, ESC schließt jede Ansicht und gibt den Fokus frei, ESC im Dialog schließt nur den Dialog, HTML in Namen wird als Text angezeigt.
  - Geprüft wurde auch: „Behandeln“ sendet Ziel und Verletzung, Enter beim Schalter-Arzt löst genau einmal aus.

## 2. Vorbereitung im Spiel

- `server.cfg` nach [`server.cfg.example`](./server.cfg.example). Dabei **`set rm_document_secret "<mind. 32 zufällige Zeichen>"`** setzen. Ohne diesen Wert erzeugt die Bridge ein Geheimnis in `rm_kv` und warnt.
- Konten: **A** Admin; **B** Sheriff (Rang 0, später 2); **C** Bürger; **D** Arzt (Rang 1, später Chirurg Rang 2); **E** Gerichtsmediziner; **F** Quarantäne-Oberinspektor. Für die Gegenzeichnungen zusätzlich ein Marshal bzw. Chirurg.
- Executor bzw. Testressource, um `TriggerServerEvent('rm:cb:<res>:<name>', reqId, ...)` direkt zu senden. Die Anfrage-ID ist eine beliebige Ganzzahl.

## 3. Funktionstests

### rm_shops

| ID | Schritt | Erwartung |
|---|---|---|
| S1 | C kauft im Gemischtwarenladen (Prompt/ox_target) mit Quittung | Geld weg, Ware da. Steuer an die Stadtkasse, Netto an die Job-Kasse des Ladens. Quittung als signiertes Dokument. |
| S2 | C kauft Laudanum ohne Rezept, danach mit Rezept von D | Ohne: `prescription_required`. Mit Rezept: Kauf klappt, das Rezept ist eingelöst und aus dem Inventar entfernt. |
| S3 | Personal setzt Preis außerhalb der Grenzen; Großhandel über Tageslimit | `price_out_of_bounds` / `daily_limit`. |
| S4 | Kein Personal im Dienst, Laden mit Selbstbedienung | Verkauf mit Aufschlag. Laden ohne Selbstbedienung: geschlossen mit Grund. |
| S5 | ox-Laden „Arztpraxis“/„GeneralStore“ in Valentine, während Personal im Dienst ist | Kauf gesperrt mit Hinweis „beim Personal kaufen“. Ohne Personal möglich. 5 % Steuer an die Stadtkasse (minütlich gebucht). |

### rm_law

| ID | Schritt | Erwartung |
|---|---|---|
| L1 | B (im Dienst, mit Handschellen) fesselt C, führt ab, sperrt in der Dienststelle ein | Steuerung von C gesperrt, Inventar beschlagnahmt, Haft-Anzeige läuft. Fluchtversuch bringt C zurück. Nach Ablauf: entlassen, Inventar zurück. |
| L2 | B tastet C ab (Stufe 1, ohne Beschluss) | C bekommt die Zustimmungsfrage ([G]/[X]). Ohne Zustimmung: nichts. |
| L3 | B stellt C ein Bußgeld aus; C bezahlt am Schalter | Split Stadtkasse/Job-Kasse, Quittung, Akteneintrag. Überfällige Bußgelder führen zur Fahndung. |
| L4 | Haftbefehl beantragen (Gegenzeichnung durch Marshal) | Nach Freigabe: Haftbefehl-Dokument, Cache, Meldung an das Gesetz. Bei Festnahme wird der Haftbefehl vollstreckt. |
| L5 | Kopfgeld aussetzen, Kopfgeldjäger liefert C gefesselt ab | Auszahlung aus der Treuhand. Rest bzw. Storno zurück an die Job-Kasse. |
| L6 | Dienstausrüstung empfangen, abgeben, Verlust melden | Seriennummern, nur ein Stück je Item, Verlust im Audit und als Flag im Job-Creator. |
| L7 | C loggt in Fesseln aus und wieder ein (< 30 min) | C ist erneut gefesselt, Akteneintrag `combat_log`. |

### rm_doctor

| ID | Schritt | Erwartung |
|---|---|---|
| M1 | C wird angeschossen | Server legt Schusswunde (+ Blutung) an, `/verletzungen` zeigt sie. Blutung zieht langsam Lebenspunkte ab (nie unter 20). |
| M2 | D untersucht C (ox_target „Untersuchen“ oder `/patient`) | C wird gefragt. Danach öffnet sich das Krankenblatt mit Plan, Material und fehlenden Gegenständen. |
| M3 | D behandelt die Blutung im Feld | Fortschritt ~6 s, [X] bricht ab. Verband wird erst am Ende verbraucht, die Verletzung ist geheilt, Lebenspunkte steigen. |
| M4 | Schusswunde mittel im Feld | Knopf gesperrt („nur in der Praxis“). In der Praxis als Chirurg (Rang 2): Skill-Check, danach OP. |
| M5 | C stirbt, D belebt mit Riechsalz wieder | Todesfall wird erfasst, Wiederbelebung verbraucht das Riechsalz, Todesfall ist „wiederbelebt“. Die Verletzungen bleiben bis zur Behandlung. |
| M6 | C stirbt, E macht die Leichenschau, D stellt den Totenschein aus | Bericht mit Ursache, Werkzeug und Einwirkung. Je Todesfall genau ein Bericht und ein Totenschein. |
| M7 | Kein Arzt im Dienst: C geht zum Schalter | Angebot mit Gebühr. Nach Bestätigung und Stillhalten: alles geheilt, Gebühr an die Stadtkasse. Mit Arzt im Dienst: `doctors_available`. |
| M8 | D stellt C eine Rechnung aus | C wird gefragt: Sofort bezahlen (Geld an die Job-Kasse, Quittung) oder später am Schalter (`/arztrechnung`). |
| M9 | F verhängt Quarantäne | Gegenzeichnung durch einen Chirurgen. Danach erneut ausführen. C landet im Quarantäneraum, Timer läuft nur online, Flucht bringt C zurück, Aufhebung im Praxisbuch. |
| M10 | C stirbt und respawnt per Framework im Krankenhaus (≥ 40 m vom Sterbeort) | Verletzungen gelöscht, Todesfall „respawned“. Wiederbelebung am Sterbeort heilt dagegen nichts. |

## 4. Exploit-Tests (manipulierter Client)

### Dupe-Schutz

| ID | Angriff | Erwartung |
|---|---|---|
| D1 | Ein Rezept-Item duplizieren (z. B. Inventar-Dupe) und in zwei Läden gleichzeitig einlösen | Das Register reserviert die Seriennummer atomar. Der zweite Kauf scheitert mit `prescription_invalid`, Audit `prescription_reuse_blocked` (Schwere 2). |
| D2 | Ein eingelöstes oder widerrufenes Rezept erneut vorlegen | Status `redeemed`/`revoked`. Der Laden findet es nicht als gültig. |
| D3 | `rm_shops:buy` zweimal parallel mit demselben Warenkorb | Lock je Laden. Bestand und Geld werden für jede Anfrage einzeln geprüft, kein Überverkauf. Bei Fehlern Rollback-Kette (Audit `buy_rollback`). |
| D4 | Dienstausrüstung zweimal abholen, abgeben und erneut abholen | Ein Stück je Item. Abgabe nur mit passender Seriennummer (`rm_issued`), Lock je Charakter. |
| D5 | Kopfgeld zweimal gleichzeitig abliefern (zwei Jäger) | Lock je Ziel, atomares `UPDATE … WHERE status = 'open'`. Nur einer wird bezahlt. |
| D6 | Totenschein/Obduktion zweimal für denselben Todesfall (zwei Ärzte gleichzeitig) | Atomare Reservierung (`certificate = 'PENDING'` bzw. `autopsy_by`). Der zweite bekommt `already_certified`/`already_examined`. |
| D7 | Behandlung abbrechen ([X], weglaufen), nachdem das Material geprüft wurde | Material wird erst nach Ablauf verbraucht. Abbruch = nichts verbraucht, nichts geheilt. Scheitert der Abschluss, werden entnommene Items zurückgebucht. |
| D8 | Verband benutzen und die ox-Animation abbrechen | Heilung nur im Post-Event mit `success = true`. Abbruch heilt nichts. |

### Money-Spoofing

| ID | Angriff | Erwartung |
|---|---|---|
| M-1 | `rm_shops:buy` mit erfundenem `expectedTotal` oder negativen Mengen | Server rechnet selbst. Abweichung: `price_changed` mit neuem Katalog. Negative oder Bruch-Mengen: `invalid_count`. |
| M-2 | `rm_shops:sell` mit eigenem Ankaufpreis | Preis kommt aus dem Katalog (≤ 80 % des Verkaufspreises), Tageslimit je Kunde. |
| M-3 | `rm_law:finePay` für eine fremde Bußgeld-ID oder außerhalb des Schalters | Nur eigene Bußgelder, nur am Schalter. Atomares Update mit Rückbuchung. |
| M-4 | `rm_doctor:npcTreat` mit Gebühr 0 | `price_changed` mit echter Gebühr. Bezahlt wird nur der Serverbetrag. |
| M-5 | `rm_doctor:billPay` für eine fremde Rechnung bzw. `billIssue` mit 1 Mio. | `bill_not_found` (cid-gebunden) bzw. `invalid_amount` (Min/Max) und Capability-Limit `amount`. |
| M-6 | Bußgeld/Rechnung bezahlen und gleichzeitig ein zweites Mal | Lock je ID, `UPDATE … WHERE status = 'open'`. Der zweite Versuch bekommt Geld zurück bzw. `bill_not_found`. |

### Job-Bypass und Capability-Escalation

| ID | Angriff | Erwartung |
|---|---|---|
| J-1 | VORP-Job per Konsole auf `sheriff`/`doctor`, ohne Job-Creator-Mitgliedschaft; dann `rm_law:cuff`, `rm_doctor:treat`, `rm_doctor:revive` | `no_capability`. Rechte kommen nur aus `HasJobCapability`/`UseCapability`. |
| J-2 | Krankenpfleger (Rang 0) ruft `rm_doctor:treat` für eine OP-Verletzung | Serverplan verlangt `medical.surgery` → `no_capability`. Der Client kann den Plan nicht wählen. |
| J-3 | Arzt außer Dienst / außerhalb seiner Zone | `not_on_duty` / `outside_jurisdiction` (Job-Creator). |
| J-4 | Aufgebots-Mitglied versucht zu durchsuchen oder einzusperren | Nur erlaubte Handlungen (Fesseln/Abführen), Anführer im Dienst und in der Nähe. Sonst `no_capability`. |
| J-5 | `rm_law:search` mit Stufe 3/4 oder `warrantless = true` ohne Recht | `invalid_level` bzw. `level_exceeds_limit`. Ohne Beschluss nur mit Gegenzeichnung. |
| J-6 | Kopfgeldjäger, der Mitglied des aussetzenden Jobs ist, liefert ab (Job-Kasse waschen) | Keine Auszahlung, Betrag zurück an die Job-Kasse. Eigenes Konto (gleiche Lizenz) ist gesperrt: Audit `bounty_self_handover`. |
| J-7 | `rm_doctor:reportDamage` ohne Schaden (volle Lebenspunkte) bzw. 100× pro Minute | `implausible` (Audit `damage_implausible`), Rate-Limit 6/min, Verletzungen begrenzt (max. 8, Schwere max. 3). Wirkung nur auf den eigenen Charakter. |
| J-8 | `rm_doctor:alive` ohne Tod bzw. am Sterbeort, um Verletzungen zu löschen | Ohne offenen Todesfall passiert nichts. Am Sterbeort (< 40 m) wird der Fall geschlossen, aber nichts geheilt. |
| J-9 | `rm_doctor:died` lebend | `implausible`, Audit `death_report_alive`. |
| J-10 | Behandlung ohne Zustimmung (`treat` direkt, ohne `chart`) | `consent_required`. Ausnahme: Patient bewusstlos. |

### Double-Signoff-Bypass

| ID | Angriff | Erwartung |
|---|---|---|
| G-1 | Durchsuchung ohne Beschluss: Token einer anderen Freigabe (anderes Ziel) verwenden | Freigaben liegen serverseitig unter `Capability:Ziel-cid`. Für ein anderes Ziel gibt es kein Token → neue Anfrage. |
| G-2 | Quarantäne: Freigabe abwarten, dann eine andere Person in Quarantäne stecken | Wie G-1, die Freigabe ist an `medical.quarantine:<cid>` gebunden. |
| G-3 | Freigabe zweimal benutzen bzw. nach 85 s | Token ist einmalig (Job-Creator verbraucht es) und läuft ab → `signoff_invalid`. |
| G-4 | Eigenen Antrag selbst gegenzeichnen / zweiter Charakter desselben Kontos | Job-Creator lehnt ab (`self_approval`/`same_account`). |
| G-5 | Haftbefehl-Daten nach der Freigabe ändern | Daten liegen serverseitig beim Antrag. Der Client kann nach der Freigabe nichts mehr ändern. |

### Forged-License-Bypass

| ID | Angriff | Erwartung |
|---|---|---|
| F-1 | Item `document_medical_note` per Admin-Give mit selbst gebauten Metadaten (`rm_doc` mit Typ `prescription`) | Siegel fehlt oder passt nicht → `forged`/`no_seal`. Der Laden akzeptiert es nicht. Die Papierprüfung des Sheriffs zeigt „GEFÄLSCHT“, Akteneintrag `forgery` und Audit `forged_documents_found` (Schwere 2). |
| F-2 | Echtes Rezept eines anderen Patienten vorlegen | Laden sucht nur Rezepte mit `holder_cid` = Käufer. |
| F-3 | Rezept über die Höchstmenge (z. B. 10× Morphium) | Arzt kann es nicht ausstellen (`qty_exceeds_limit`). Der Laden prüft zusätzlich `data.qty` ≥ Menge. |
| F-4 | Mehr als 3 offene Rezepte für einen Patienten | `too_many_prescriptions`. |
| F-5 | Eingezogenes Dokument (Sheriff) weiterverwenden | Beim Einziehen widerrufen (`revoked`). |

## 5. Bekannte Grenzen / im Spiel zu prüfen

- **Noch nicht im Spiel getestet.** Diese Natives und Werte sind Richtwerte und müssen geprüft werden:
  - Handschellen `0xDF1AF8B5D56542FA`, `AttachEntityToEntity` beim Abführen, `TASK_START_SCENARIO_IN_PLACE_HASH`
  - `HasEntityBeenDamagedByWeapon`/`CLEAR_ENTITY_LAST_WEAPON_DAMAGE`, `GetPedLastDamageBone` (Knochen-IDs in `Config.BoneGroups`)
  - Serverseitig `GetPedCauseOfDeath`/`GetPedSourceOfDeath` (Rückfall: Client-Hinweis, im Audit als `trusted = false`)
  - Alle Koordinaten (Dienststellen, Praxen, Zellen, Quarantäneräume)
- ox_inventory-Laden `SheriffArmory` ist gesperrt (`Config.OxArmory.Mode = 'block'`). Dienstwaffen gibt es nur über die nachverfolgte Ausgabe in rm_law.
- ox_inventory-Laden `Doctor` verkauft frei verkäufliche Mittel (Verband, Salbe, Riechsalz …). Laudanum und Morphium gibt es nur in rm_shops gegen Rezept. In Saint Denis und Strawberry liegen ox-Laden und Praxisschalter am selben Punkt, ox_target zeigt dann beide Optionen.
- Asservaten: rm_law nutzt eigene Lager (`rm_law_evidence_<station>`, Capability `law.seize`). Die eingebauten Beweisschränke von ox_inventory (`evidence.lua`, `shared.police`) sind davon unabhängig.
- Quarantäne- und Haftzeit laufen nur, solange die Person online ist (gewollt: kein Absitzen im Offline-Modus).

## 6. Abnahme

- Alle automatischen Tests grün, keine Lua-/JS-Fehler.
- Alle S/L/M-Funktionstests erfüllt.
- Alle Angriffe aus Abschnitt 4 scheitern und landen, wo angegeben, im Audit.
- Kein hängender NUI-Fokus nach Behandlung, Abbruch, Zustimmung und Rechnung.
