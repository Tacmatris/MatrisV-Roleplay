# Architektur – MatrisV Roleplay (RedM)

Kompakter Überblick über das Skriptpaket. Er gilt für alle 41 Module und wird mit jeder Etappe fortgeschrieben.

## Schichten

```
┌──────────────────────────────────────────────────────────────────────────┐
│ E  Gesellschaft            housing, immersion, auctions, player_markets,   │
│                            elections                                       │
├──────────────────────────────────────────────────────────────────────────┤
│ D  Recht & Unterwelt       justice_crime, ballistics, aliases, gangs_turf, │
│                            smuggler_tunnels, laundering, convoys           │
├──────────────────────────────────────────────────────────────────────────┤
│ C  Berufe & Betriebe       shops, law, doctor, economy_jobs, stables,      │
│                            companions, vet_breeding, wrangler, blacksmith, │
│                            hunting_tanning, railroad, postal_stagecoach,   │
│                            steamboats, cartography, saloon,                │
│                            theater_boxing, fair_circus, tournaments,       │
│                            events_rush, photography, church_legacy         │
├──────────────────────────────────────────────────────────────────────────┤
│ B  Kerndienste             seasons, banking, government, civil_licenses,   │
│                            archives                                        │
├──────────────────────────────────────────────────────────────────────────┤
│ A  Basis                   rm_core_bridge (inkl. ox_inventory-Adapter)     │
│                            rm_job_creator (Single Source of Truth Berufe)  │
├──────────────────────────────────────────────────────────────────────────┤
│    Fremdressourcen         oxmysql, require, ox_lib, vorp_core (+ VORP),   │
│                            ox_target (RedM, eigene Umsetzung),             │
│                            ox_inventory (RedM/VORP-Port)                   │
└──────────────────────────────────────────────────────────────────────────┘
```

Regel: Ein Modul darf nur Schichten **unter** sich hart voraussetzen. Querverbindungen auf derselben Schicht laufen über `RM.SafeExport` (weiche Abhängigkeit: Funktion fehlt → definierter Fallback) oder über Events.

## Start-Reihenfolge

1. `oxmysql` → `require` → `ox_lib` → `vorp_core` (+ übrige VORP-Basis außer `vorp_inventory`)
2. `ox_target` → `ox_inventory` (ox_inventory warnt, wenn ox_target fehlt)
3. Schicht A: `rm_core_bridge` → `rm_job_creator`
4. Schicht B → C → D → E. Innerhalb einer Schicht ist die Reihenfolge frei, solange harte Abhängigkeiten vorher starten (`rm_stables` vor rm_vet_breeding, rm_wrangler und rm_convoys, `rm_law` vor rm_aliases und rm_justice_crime).

Vollständige Liste: [`server.cfg.example`](./server.cfg.example) und [INSTALLATION.md](INSTALLATION.md#startreihenfolge). Beide prüft ein Test gegeneinander und gegen die Manifeste. Auf dem Server zeigt `rmcheck ressourcen` jede verletzte Abhängigkeit.

## Lieferetappen

| Teil | Inhalt | Status |
|---|---|---|
| 0/1 | Job-Creator, Core-Bridge, Datenbank, Inventar-Anbindung (ox_inventory), ox_target (RedM) | **fertig** |
| 2 | rm_shops, rm_law, rm_doctor (+ Bridge: signierte Dokumente, Dienste, NUI-Kit) | **fertig** |
| 3 | rm_economy_jobs, rm_banking, rm_government, rm_civil_licenses (+ Bridge: verwaltete Lager) | **fertig** |
| 4 | rm_stables, rm_vet_breeding, rm_wrangler, rm_companions (+ Bridge: Satteltaschen und Ladeflächen) | **fertig** |
| 5 | rm_justice_crime, rm_gangs_turf, rm_smuggler_tunnels, rm_laundering, rm_aliases, rm_ballistics (+ rm_law: Gerichts-Exports) | **fertig** |
| 6 | rm_seasons, rm_housing, rm_blacksmith, rm_hunting_tanning, rm_immersion (+ Bridge: Interaktionspunkte, Lagergröße) | **fertig** |
| 7 | rm_railroad, rm_postal_stagecoach, rm_steamboats, rm_convoys, rm_cartography (+ Bridge: Fracht, Schnellreise, Routen) | **fertig** |
| 8 | rm_saloon, rm_theater_boxing, rm_fair_circus, rm_tournaments, rm_events_rush, rm_photography (+ Bridge: Wett-Treuhand) | **fertig** |
| 9 | rm_auctions, rm_player_markets, rm_elections, rm_church_legacy, rm_archives (+ Bank: Kontoinhaber, Housing: Eigentumsübertragung) | **fertig** |
| 10 | Installation und Gesamttest: [INSTALLATION.md](INSTALLATION.md), [TESTPLAN_GESAMT.md](TESTPLAN_GESAMT.md), server.cfg nach Schichten (+ Bridge: Selbsttest `rmcheck`, strengere Siegel-Geheimnisse) | **fertig** |

Module einer späteren Etappe, die eine Schicht-B-Funktion früher brauchen (z. B. Shops mit Bankzahlung), binden sie weich über `RM.SafeExport` an.

## Basis-Bausteine

### rm_core_bridge
- **Framework-Adapter** `standalone`, `vorp`, `rsg` (`Config.Framework = 'auto'`). Mit dem ox_inventory-Port ist **VORP Pflicht**, weil der Port `vorp_core` voraussetzt.
- **VORP-Adapter** (geprüft gegen `vorp_core` 3.4, Bridge 1.8.0):
  - Gutschriften an abwesende Charaktere landen in `rm_money_pending` und werden bei der Charakterwahl gebucht. VORP hält alle Charaktere eines Spielers im Speicher und würde einen direkten Eintrag in `characters` beim Speichern überschreiben.
  - Vor der Charakterwahl gilt niemand als geladen.
  - Der Job-Wächter nimmt fremde Jobwechsel zurück (`Config.Vorp.RevertForeignJobChanges`).
  - Umstiegsbefehl `rmvorpbank` für Guthaben aus `vorp_banking`.
  - Liste der VORP-Skripte: [VORP.md](VORP.md).
- **Bridge-API** (Exports und `RM.Bridge.*`): `GetPlayer`, `GetCid`, `AddMoney`, `RemoveMoney`, `TransferMoney`, `GetJob`, `SetJob`, `Notify`, `GetWeatherTemp`, `GetSeason`, `AddCityTreasury`, `HasJobCapability`, `Audit` …
- **Inventar-Adapter** (`server/inventory.lua`, `RM.Inventory.*` = `RM.Bridge.*`):
  - Items: `AddItem`, `RemoveItem`, `GetItemCount`, `HasItem`, `CanCarryItem`, `SearchItems`, `ItemExists`, `GetItemData`, `SetItemMetadata`, `GetInventoryItems`
  - Lager: `RegisterStash`, `GetStash`, `CanAccessStash`, `OpenStash`
  - Fremde Spielerinventare: `OpenPlayerInventory`, `InspectPlayerInventory`
  - Haft: `ConfiscateInventory`, `ReturnInventory`, `ClearInventory`
- **Sicherheits-Lib** (`lib/*.lua`, von allen Modulen eingebunden):
  - Callbacks `rm:cb:*` mit Rate-Limit und `(true, data)`/`(false, Grund)`
  - NUI-Proxy `rm:call` (nur eigenes Präfix)
  - Validatoren `RM.V.*`, `RM.RateLimit`, `RM.Cooldown`
  - Kryptografie (SHA-256/HMAC, Tokens), kanonisches JSON, SQL-Migrationen
- **Welt**: Wetter je Region, Saison, Spielzeit, Stadtkassen.
- **Audit**: gepuffertes Schreiben (`rm_audit_log`), ab einstellbarer Schwere auch auf der Konsole.

### rm_job_creator (Single Source of Truth)
- Berufe mit Rängen und **Capabilities** (KÖNNEN/DÜRFEN/SOLLEN): Vererbung, Parameter (Limits, Zonen, Wetter, Uhrzeit, Eskalation, Quoten, Stufen), Immunitäten, Gegenzeichnung, Mentorpflicht, Undercover, Delegationen, Vetos.
- Abfrage für alle Module ausschließlich über `HasJobCapability(src, cap, ctx)`. **Nie** über Jobnamen im Code.
- Dienst, Gehalt aus mehreren Quellen, Pflichten/Quoten, Doppeljob-Matrix, Versionierung, YAML-Import/Export, Konfliktprüfung, Western-NUI (Beruf, Leitung, Gegenzeichnung, Admin-Editor).
- Spiegelt den aktiven Job nach VORP (`Config.MirrorFrameworkJob = true`). Damit folgen die ox_inventory-Gruppen (Shops, Polizei) dem Job-Creator.
- Übernimmt alte VORP-Jobs einmalig mit `rmvorpjobs` (Zuordnung in `Config.VorpJobMap`, Job-Creator 1.1.0).

### Fremdressourcen
- **ox_inventory (RedM/VORP-Port)**: Inventar, Läden, Lager, Satteltaschen, Wagen. Geld und Gold werden als Items gespiegelt; die Wahrheit liegt in VORP. RM-Module verändern Geld deshalb **nur** über `AddMoney`/`RemoveMoney`. Der Adapter sperrt `money`/`gold` als Item.
- **ox_target (RedM)**: eigene Umsetzung mit der ox_target-API (`addModel`, `addGlobalPed`, `addBoxZone` …) im 1889-Stil. Gruppen kommen aus dem Job-Creator, Items aus ox_inventory. Siehe [`resources/[ox]/ox_target/README.md`](../resources/%5Box%5D/ox_target/README.md).
- **ox_lib**: unverändert übernommen (1889-Theme).

## Teil 2: Fachmodule und Bridge-Erweiterungen

### Bridge-Erweiterungen (rm_core_bridge 1.1)
- **Signierte Dokumente** (`server/documents.lua`, Tabelle `rm_documents`): Ein Dokument ist ein ox-Item mit Metadaten `rm_doc` und einem HMAC-SHA-256-Siegel. Das Geheimnis kommt aus `rm_document_secret`. Das Register kennt den Status `valid`, `redeemed` oder `revoked`, damit lassen sich Kopien nicht zweimal einlösen.
  - Exports: `IssueDocument`, `SignDocument`, `VerifyDocument`, `FindDocuments`, `ReserveDocument`/`ReleaseDocument`/`RedeemDocument`, `RevokeDocument`, `GetDocument`, `ListDocuments`.
  - Nutzung: Rezepte, Quittungen, Haftbefehle, Steckbriefe, Atteste, Totenscheine, Obduktionsberichte. Spätere Lizenzen und Urkunden nutzen dasselbe Verfahren.
- **Dienste** (`server/services.lua`): `IsDead`, `Revive`, `Heal` (Framework-Event oder Bridge-Fallback) und `Dispatch`. Dispatch sendet Einsatzmeldungen mit temporärem Blip an Dienst-Gruppen des Job-Creators. `GetCityAt`/`GetPlayerCity` ordnen Koordinaten einer Stadtkasse zu.
- **NUI-Kit** `html/rm_ui.js` (`window.RMUI`): DOM-Bau nur per `textContent`, Formularfelder, Dialoge, Toasts, NUI→Server-Proxy, einheitliche Tastatur (ESC/Rücktaste, Fokus-Freigabe). Alle Teil-2-Oberflächen bauen darauf auf.

### rm_shops
- Läden aus der Konfiguration (NPC- und Betriebsläden). Preise, Bestand, Steuer und Rezeptpflicht liegen nur auf dem Server, der Client schickt einen Warenkorb.
- Kauf mit Rollback-Kette: Rezepte reservieren → Bestand → Geld → Items → Rezepte einlösen.
- Geldfluss: Steuer an die Stadtkasse, Netto an die Job-Kasse des Betriebs. Ankauf mit Tageslimit, Großhandel aus der Job-Kasse, Kassenbuch.
- Personal braucht die Capabilities `shop.manage`, `shop.restock` und `shop.set_price` (Grenzen aus dem Rang). Sperre für ox-Läden am selben Ort, solange Personal im Dienst ist. Die ox-Ladensteuer geht an die Stadtkasse.

### rm_law
- Fesseln, Abführen, Durchsuchen (Stufe 1/2, Rechtsgrundlage: Beschluss, gefesselt/bewusstlos, Zustimmung oder ohne Beschluss mit Gegenzeichnung), Papiere prüfen und einziehen, Bußgelder, Fahndungen, Haftbefehle (Gegenzeichnung), Kopfgelder mit Treuhand, Haft mit Beschlagnahme, Aufgebot, Immunität aufheben, Dienstausrüstung mit Seriennummern, Bürger-Notruf `/sheriff`.
- Rechte ausschließlich über `law.*`/`bounty.*`. Exports: `IsCuffed`, `IsEscorted`, `AddRecord`, `GetWantedLevel`, `HasActiveWarrant`, `GetOpenFinesTotal`.

### rm_doctor
- Verletzungen (Blutung, Schusswunde, Bruch, Verbrennung, Vergiftung, Krankheit; Schwere 1–3) liegen in der Datenbank. Der Client meldet nur Schadens-Hinweise, der Server prüft Plausibilität und Rate-Limit.
- Behandlung nach serverseitigem Plan: Capability, Material und Praxis-Pflicht. Ablauf: Zustimmung → Skill-Check (Operation) → getaktete Behandlung mit Abbruch → Material verbrauchen mit Rückbuchung → atomar heilen.
- Wiederbelebung, Schalter-Arzt (nur ohne Mediziner im Dienst, Gebühr an die Stadtkasse), Selbstversorgung über den ox-Hook `usingItem`.
- Papiere: Rezepte (passend zu rm_shops), Atteste, Totenschein und Obduktion (je Todesfall einmal; Ursache serverseitig aus den Todes-Natives). Dazu Arztrechnungen an die Job-Kasse und Quarantäne mit Gegenzeichnung. Praxisbuch und Notruf `/arzt`.
- Exports: `AddInjury`, `GetInjuries`, `HealInjuries`, `IsInQuarantine`, `GetLastDeath`. Serverevents: `rm_doctor:playerDied`, `rm_doctor:autopsy` (für rm_justice_crime/rm_ballistics).

## Teil 3: Kerndienste und Wirtschaft

### Bridge-Erweiterungen (rm_core_bridge 1.2)
- **Verwaltete Lager** (`RegisterStash(id, { managed = true, coords = {…} })`): Nur die registrierende Ressource öffnet sie über `OpenStash(src, id, { managed = true })` – nach eigener Prüfung (Schliessfach-Miete, Tresor-Gegenzeichnung). Die Bridge prüft zusätzlich den Abstand. Ein Lager kann bis zu 16 Zugangspunkte haben (Frachtlager an allen Börsen).

### Job-Creator-Erweiterungen
- Presets `bank`, `lumber_mill`, `mining_company`, `farm_coop`, `town_services` sowie Vorlage `tpl_producer`. Sie werden auch auf bestehenden Servern nachträglich angelegt (`PresetLateSeed`).
- Gehalt: Lohnsteuer über `rm_government:WithholdIncomeTax`, Auszahlung aufs Girokonto (`rm_banking:PaySalary`), sonst bar.
- Liefervertrag-Exports `GetOpenContracts(job)` und `DeliverToContract(id, lieferant, menge, src)`: bedingtes `UPDATE`, Abschluss über die bestehende Vertragsabrechnung.

### rm_banking
- Girokonto je Charakter, Gemeinschaftskonten (Mitglieder nur mit Zustimmung), Ein-/Auszahlung mit Tageslimit, Überweisung, Kontoauszug, Schecks als gesiegelte Dokumente.
- Kredite: Antrag → Genehmigung (Schalter oder `bank.loan_approve` mit Betragslimit/Gegenzeichnung) → Auszahlung aus der Bankreserve → wöchentliche Raten, Verzug, Bonität. Kein Selbst-Genehmigen (gleicher Charakter oder gleiche Lizenz).
- Schliessfächer (Miete vom Konto) und Tresor je Filiale (`bank.vault_open` mit Gegenzeichnung) als verwaltete Lager. Kontosperre (`economy.freeze_account`), Sparzinsen aus der Reserve.
- Jede Buchung ist ein bedingtes `UPDATE` unter Sperre je Konto, Umbuchungen sind ein SQL-Befehl. `CHECK (balance >= 0)` als letzte Sicherung.
- Exports: `GetAccount`, `GetBalance`, `Deposit`, `Charge`, `ChargeOrCash`, `PaySalary`, `TransferToNumber`, `DepositToNumber`, `GetAccountInfo`, `IsFrozen`, `FreezeAccount`, `GetCreditScore`, `HasDefaultedLoan`, `GetReserve`, `AddReserve`, `TakeReserve`.

### rm_government
- Steuern je Stadt bzw. Staat in Basispunkten: Umsatzsteuer (rm_shops), Lohnsteuer (Job-Creator), Handelsabgabe (Warenbörse). Änderungen nur in der zuständigen Amtsstube, mit maximalem Schritt, Sperrzeit und Eintrag im Amtsblatt.
- Preisdeckel (rm_shops), Gewerbescheine mit Gebühr in Treuhand und wöchentlicher Gewerbesteuer, Steuerschulden mit Mahnlauf, Eintreiber vor Ort (Zustimmung), Haushalt (Zuweisungen, Subventionen) mit Gegenzeichnung.
- Exports: `GetTaxRate`, `GetTaxRateBp`, `CalcTax`, `BookTax`, `ApplyTax`, `WithholdIncomeTax`, `GetPriceCaps`, `HasBusinessLicense`, `GetBusinessLicenses`, `PostGazette`, `AddTaxDebt`, `GetOpenTaxDebt`.

### rm_civil_licenses
- Scheine & Ausweise mit dreistufigem Fälschungsschutz: Siegel (HMAC), Inhaber (`holder_cid`), Register (Seriennummer). Prüfungen werden serverseitig gemischt und bewertet. Voraussetzungen (Vorschein, Spielzeit, Führungszeugnis über `rm_law:GetRecordCount`) sind fail-closed.
- Geräteverleih mit Kaution in Treuhand, Verspätungsgebühr und Verfall; Leihgut ist an die Mietnummer gebunden und lässt sich nicht weitergeben.
- Grundverdienst ohne Festjob: Angeln, Sammeln, Tagelohn, Straßenmusik, Botengänge, Schuhputzer, Zeitungsjunge, Sanitätsdienst, Imkerei und Kräuterbeete, Wäscherei, Sammlerhändler, Stadtführungen. Alle Töpfe sind je Charakter gedeckelt, Lohn aus der Stadtkasse wird bei Annahme reserviert.
- Exports: `HasLicenseItem`, `HasValidLicense`, `GetLicenses`, `RevokeLicense`, `IsBoundItem`, `GetActiveRentals`, `GetPlot`, `GetCleanliness`.

### rm_economy_jobs
- Kreislauf: Rohstoff (Holz, Erz, Feldfrucht) → Verarbeitung (Sägewerk, Schmelze, Mühle) → Warenbörse, Aufträge oder Lieferverträge. Betriebe sind Jobs aus dem Job-Creator; Rechte nur über `eco.*` und `job.storage`.
- Freie Stellen (ohne Job) verlangen einen echten Schein aus rm_civil_licenses und geben weniger Ertrag. Stellen haben Vorrat und wachsen nach, Aktionen je Stunde sind gedeckelt.
- Warenbörse: gemeinsamer Markt, Kurs folgt dem Lagerbestand und driftet zurück zum Ziel. Großeinkauf kostet 15 % Aufschlag (keine Arbitrage). NPC-Erlöse sind je Charakter und Betrieb und Tag gedeckelt. Handelsabgabe an die Stadtkasse.
- Aufträge: Treuhand aus der Job-Kasse, Stückpreis nur im Band 50–150 % des Basispreises, eigene Mitarbeiter und gleiche Lizenz können nicht liefern, Auszahlung nur über ein bedingtes `UPDATE`.
- Exports: `GetQuote`, `AdjustStock`, `GetOpenOrders`, `GetFieldStates`.

## Teil 4: Tiere

### Bridge-Erweiterungen (rm_core_bridge 1.3)
- **Satteltaschen und Ladeflächen**: `SetEntityInventory(netId, 'saddlebag'|'wagon', id, regel)` bindet ein dauerhaftes ox-Lager (`glove…`/`trunk…`) an die Entität. Die Regel nennt Besitzer, freigegebene Charaktere, Job mit Recht und das Gesetz (`law.search`). Der ox-Hook `openInventory` prüft jeden Zugriff serverseitig; Ablehnungen und Zugriffe des Gesetzes stehen im Audit. Ohne Regel (NPC-Pferde) bleibt das ox-Verhalten unverändert.

### Job-Creator-Erweiterungen
- Neue Rechte `stable.care`, `stable.trade` (mit `max_amount`), `vet.bill` (mit `max_amount`), `companion.train`, `law.k9`. Genutzt werden außerdem die schon vorhandenen `stable.manage`, `vet.treat`, `vet.breed_certify`, `wrangler.capture` (im Preset mit Tagesquote) und `wrangler.break`.
- Presets `stables`, `vet`, `wranglers` (auf bestehenden Servern nachträglich über `PresetLateSeed`). Der Sheriff hat einen Spürhund im Dienst-Pool (ab Rang 1, wie `law.k9`).
- Dienst-Pools (`GetPool`) liefern Dienstpferde, Wagen und den Spürhund. Pool-Tiere gehören niemandem und verschwinden außer Dienst.

### Abhängigkeiten innerhalb der Schicht
`rm_stables` ist das Register für Pferde. `rm_vet_breeding` und `rm_wrangler` setzen es deshalb hart voraus (`dependencies`), rufen es aber trotzdem nur über `RM.SafeExport` auf. `rm_companions` ist für den Tierarzt eine weiche Abhängigkeit (ohne sie gibt es nur Pferde-Patienten). Reihenfolge in der `server.cfg`: `rm_stables` → `rm_companions` → `rm_vet_breeding` → `rm_wrangler`.

### rm_stables
- Pferde und Wagen je Charakter mit Limit, Kauf aus dem Katalog des jeweiligen Stalls (Umsatzsteuer an die Stadt), Pflege über ox-Items, Bindung, Vernachlässigung führt zu Leiden, Niederstrecken mit Wiederbeleben oder Abtransport.
- Ausgabe mit Einmal-Token: Der Server prüft Netz-ID, Modell, Typ, Netz-Besitzer und Abstand zum Spawnpunkt; erst dann setzt ein bedingtes `UPDATE` den Status.
- Handel: Spieler an Spieler (Käufer zahlt zuerst, neue Papiere, alte widerrufen), NPC-Ankauf (≤ 50 % des Werts, gezüchtet 30 %, nach 24 h, Tageskappe), Stall-Bestand des Jobs (Ankauf ≤ 90 % und `max_amount`, Verkauf im Preisband). Volle Satteltasche oder Ladefläche blockiert den Verkauf.
- Brandzeichen: Besitzer und Gesetz sehen Besitzer, Papiere und „gestohlen“, Fremde nur Rasse und Geschlecht.
- Exports: `GetHorse`, `GetHorseByNet`, `GetHorsesOf`, `CountHorses`, `CanOwnMore`, `IsHorseNear`, `GetStables`, `StableAt`, `HorseValue`, `EstimateValue`, `GetBreedInfo`, `AddAilment`, `RemoveAilment`, `ReviveHorse`, `GeldHorse`, `CreateHorse`, `IssuePapers`.

### rm_vet_breeding
- Untersuchen und Behandeln von Pferden und Hunden (Item wird verbraucht, Dauer misst der Server, Bewegung bricht ab), Behandlung im Stall, Rechnungen mit Zustimmung, NPC-Tierarzt nur ohne Tierarzt im Dienst.
- Zucht: Deckschein nur durch einen Tierarzt, der keines der Tiere besitzt (auch nicht über eine andere Figur derselben Lizenz), beide Besitzer stimmen zu, Stuten-Seite zahlt zuerst. Vererbung mit Mutation, gedeckelt auf Rassen-Grundwert + 20, damit sich Werte nicht über Generationen hochzüchten lassen. Das Fohlen entsteht genau einmal.

### rm_wrangler
- Wildherden erscheinen nur bei Spielern in der Nähe. Der Server vergibt Modell, Werte und Punkt, ein Spieler erzeugt die Entität, der Server prüft sie. Nur so registrierte Tiere lassen sich fangen.
- Fangen mit `wrangler.capture` (Tagesquote zählt nach Erfolg), Lasso und Halfter, Geschicklichkeitstest; Führen zur Koppel mit Zeitlimit; Zureiten in Einheiten mit Ruhezeit.
- Verkauf: Händler (Geld in die Betriebskasse, Tageskappen je Betrieb und Verkäufer), Stall-Betrieb (fester Satz, Pferd in den Stall-Bestand) oder Übernahme durch ein Mitglied. Faktoren 0,4 < 0,6 < 0,7 des Werts, die Übernahme liegt über dem NPC-Ankauf des Stalls (keine Arbitrage). Sehr seltene Tiere über der Händler-Kappe lehnt der Händler mit `too_valuable` ab.

### rm_companions
- Hunde je Charakter mit Limit, Kauf und Ausgabe am Zwinger, Pflege, Streicheln, Ausbildung (eigene Hunde jeder, fremde nur mit `companion.train` und Zustimmung). Gehorsam schaltet die Befehle frei; Befehle sind reine Darstellung beim Besitzer.
- Handel an Spieler und Zwinger (Rückkauf 40 % nach 24 h, Tageskappe; auch voll ausgebildet unter dem Kaufpreis).
- Spürhund: aus dem Job-Pool mit `law.k9` im Dienst. Der Server sammelt alle 10 s die Positionen der Spieler (10 Minuten lang). Die Fährte liefert nur Wegpunkte einer fremden Spur, die mindestens 30 s alt ist, ohne Namen und ohne Live-Position.
- Exports: `GetCompanion`, `GetCompanionByNet`, `GetCompanionsOf`, `CountCompanions`, `AddAilment`, `RemoveAilment`.

## Teil 5: Recht und Unterwelt

### Erweiterungen in rm_law
- Neue Exports für Gericht und Unterwelt:
  - `IssueFine(cid, betrag, grund, job, stadt)`, `Imprison(cid, minuten, grund, station)`, `IsJailed`, `ReleaseFromJail(cid, grund)`
  - `AddWanted`, `ClearWanted(cid, grund)`, `InStation(src, radius)`, `NotifyLaw(titel, text, coords)`
  - Zusätzlich genutzt: `AddRecord`, `IsCuffed`, `GetWantedLevel`, `HasActiveWarrant`, `GetOpenFinesTotal`.
- Haft läuft weiter über das Haftsystem von rm_law. Das Gericht verhängt nur.

### Job-Creator-Erweiterungen
- Neue Rechte:
  - Justiz: `justice.prosecute`, `justice.defend`, `justice.bail` (mit `max_amount`), `justice.clerk`
  - Banden: `gang.turf_war`, `smuggle.tunnel_build`, `crime.rob_store`, `crime.rob_bank`
  - Gesetz und Steuer: `law.tunnel_seal`, `law.identify_alias`, `economy.audit_company`
- Genutzt werden außerdem die schon vorhandenen Rechte:
  - `justice.judge` (mit `max_minutes` und `max_amount`) und `justice.pardon` (Gegenzeichnung durch `mayor_office`)
  - `gang.claim_turf`, `gang.collect_protection`, `smuggle.tunnel_use`, `launder.operate`
  - `ballistics.register`, `ballistics.analyze`, `bounty.hunt_licensed`
- Neues Preset `court`:
  - Ränge: Kanzlei, Anwalt, Staatsanwalt (mit `job.signoff_approve`), Richter (60 Min./$500), Oberrichter (240 Min./$5.000, Begnadigung)
  - Auf bestehenden Servern wird es über `PresetLateSeed` nachgetragen.
  - Doppeljob-Sperre gegen `sheriff` und `marshal`.
- Bandenvorlage `tpl_gang`:
  - Rang 0: Laden 4×/Tag
  - Rang 1: Bank 1×/Tag
  - Rang 2: Revierkrieg 2×/Tag, Schutzgeld bis $500, Tunnelbau, Waschen bis $5.000 je Gang und 6×/Tag
- Gesetzes- und Steuer-Presets: Sheriff/Marshal `law.tunnel_seal` und `law.identify_alias`, Marshal `ballistics.register`, Zoll `law.tunnel_seal`, Steuerprüfer `economy.audit_company` (6×/Tag).
- Rivalitätsquoten (`CheckActivityRule`):
  - `store_robbery`, `bank_robbery`, `turf_war` gegen das Gesetz im Dienst
  - `smuggling_run` gegen den Zoll
- **Bestehende Server:** Der Spätstart (`PresetLateSeed`) legt nur neue Berufe an. Die neuen Rechte bestehender Berufe trägt der Admin im Editor (`/jobadmin`) nach:
  - Banden: `crime.rob_store`, `crime.rob_bank`, `gang.turf_war`, `smuggle.tunnel_build`, `launder.operate`
  - `sheriff`, `marshal`: `law.tunnel_seal`, `law.identify_alias`; zusätzlich `marshal`: `ballistics.register`; `customs`: `law.tunnel_seal`
  - `tax_collector`: `economy.audit_company`
- Ohne diese Rechte lehnen die Module mit `no_capability` ab.

### Neue Items (ox_inventory)
- `money_dirty`: Schwarzgeld, 1 Stück = $1, ein Item und keine Währung
- Spuren und Werkzeuge: `evidence_casing`, `evidence_bullet`, `kit_evidence_bag`, `kit_file`, `kit_bandana`
- Schmuggel und Überfall: `contraband_crate`, `tunnel_key`, `crime_dynamite_charge`
- Gesiegelte Dokumente: `document_weapon_registration`, `document_court_summons`, `document_verdict`, `document_bail_receipt`, `document_pardon`, `document_company_charter`

### Abhängigkeiten innerhalb der Schicht
- `rm_aliases` ist für alle anderen eine weiche Abhängigkeit (`AddNotoriety`). Fehlt es, gibt es keine Ruchlosigkeit und kein Kopfgeld.
- `rm_justice_crime` und `rm_aliases` setzen `rm_law` hart voraus (`dependencies`). `rm_ballistics`, `rm_gangs_turf`, `rm_laundering` und `rm_smuggler_tunnels` nutzen rm_law (Akte, Meldungen, Bußgeld) und `rm_government` (Steuer) weich.
- Reihenfolge in der `server.cfg`: `rm_ballistics` → `rm_aliases` → `rm_justice_crime` → `rm_gangs_turf` → `rm_laundering` → `rm_smuggler_tunnels`.

### rm_justice_crime
- Verfahren:
  - Ablauf: Anklage, Termin mit gesiegelter Ladung, Verteidigung mit Zustimmung, Kaution, Verhandlung im Saal und Urteil je Anklagepunkt innerhalb des Strafkatalogs.
  - In Abwesenheit erst nach einer Wartefrist; dann verfällt die Kaution.
  - Vollzug über rm_law (Bußgeld, Haft, Akte). Das Urteil gilt genau einmal (`scheduled → closed` bedingt).
  - Rollenkonflikte (eigene Sache, auch über Zweitcharakter, Ankläger/Verteidiger/Richter getrennt) prüft der Server.
- Begnadigung: Gesuch, Entscheidung mit Gegenzeichnung, dann Entlassung und Aufhebung der Fahndung.
- Überfälle:
  - Laden: Waffe und Dietrich, Skill-Check, Beute als Schwarzgeld mit Tagesdeckel je Bande und Person.
  - Bank: Sprengladung mit Zünder, Zündschnur, Tresor offen für einige Minuten, Plündern in Runden aus der **Bankreserve** (`rm_banking:TakeReserve`).
  - Ziele sperrt ein bedingtes `UPDATE` auf `rm_crime_targets` (keine langen Sperren).

### rm_gangs_turf
- Reviere:
  - Einfluss alle 5 Min. aus Anwesenheit (Mitglieder im Dienst, lebend, gedeckelt) und Gesetzesdruck.
  - Beanspruchen ab Schwelle und mit Führung.
  - Revierkrieg mit Vorlauf, Wertung nach Anwesenheit (Gleichstand hält der Verteidiger), danach Waffenruhe.
  - Die Karte bekommt den Zustand über `GlobalState.rm_turf`, gesetzt nur bei Änderung.
- Schutzgeld: Vertrag mit der Geschäftsleitung (Zustimmung), Zahlung je Periode von der Betriebs- an die Bandenkasse (`RemoveJobFunds`/`AddJobFunds`, kein neues Geld). Zwei Ausfälle beenden den Vertrag.
- Erpressung eines Ladens: 1× täglich, Schwarzgeld, Meldung an das Gesetz mit Wahrscheinlichkeit.
- Exports: `GetZoneAt`, `GetOwner`, `AddInfluence`, `IsAtWar`.

### rm_smuggler_tunnels
- Lage der Eingänge:
  - Sie stehen in `server_config.lua`, einem reinen Server-Skript, das nicht an Clients verteilt wird.
  - Der Server nennt Eingänge nur Berechtigten: Halter-Bande, Schlüsselträger, Erbauer (auch herrenlose), Gesetz (entdeckte und versiegelte).
- Tunnel-Lebenslauf:
  - Zustand: eingestürzt → freigelegt (Material) → verborgen → entdeckt (Tunnelsuche, Chance nach Nähe und Benutzung) → versiegelt.
  - Versiegeln und Schlosstausch erhöhen die Schlüssel-Generation.
  - Jeder Durchgang nutzt den Tunnel ab. Abstützen versteckt einen entdeckten Tunnel nicht wieder.
- Schmuggel:
  - Kisten gegen Schwarzgeld beim Händler, Verkauf beim Abnehmer mit Mindestdauer und Ablauf.
  - Wer keinen Tunnel nimmt, wird mit Wahrscheinlichkeit gemeldet.
  - Rivalitätsquote `smuggling_run` gegen den Zoll.

### rm_ballistics
- Riefenbild:
  - Jede Waffe hat eine Kennung `HMAC(rm_ballistics_secret, Seriennummer)`. Der Client sieht sie nie.
  - Weggefeilte Nummern ändern die Kennung nicht: Ein Testschuss im Labor findet die Waffe trotzdem.
- Spuren:
  - Schüsse (ratenbegrenzt) erzeugen Hülsen-Spuren; nahe Schüsse derselben Waffe werden zusammengefasst, es gibt eine Höchstzahl.
  - Treffer am Opfer erzeugen Projektile.
  - Gesichert wird mit dem Beweisbeutel. Das Item trägt nur eine Beweis-ID.
- Waffenregister: Eintragen mit Zustimmung und Gebühr, Diebstahlmeldung, Abfrage und Verlauf.
- Exports: `GetFingerprint`, `CountTracesNear`.

### rm_laundering
- Briefkastenfirmen: im Handelsregister mit Gebühr (Stadtkasse), eindeutigem Namen und Urkunde gegründet. Übertragen mit Zustimmung, Auflösen nur ohne offene Umsätze.
- Waschen im Kontor:
  - Aufteilung: Gebühr (Geldsenke), Umsatzsteuer der Stadt (`rm_government`), Rest nach Reifezeit an den Inhaber.
  - Tagesdeckel je Firma und Person. Jeder Gang erhöht den Verdacht, der mit der Zeit zerfällt.
- Betriebsprüfung durch die Steuer:
  - Chance nach Verdacht.
  - Bei Treffer: Firma eingefroren, offene Umsätze an den Staat, Bußgeld und Akteneintrag.
- Export: `GetCompany`.

### rm_aliases
- Rufzeichen und Maske: Maskiert begangene Taten zählen auf das Rufzeichen (Ruchlosigkeit mit Regionen), unmaskiert auf den echten Namen.
- Kopfgeld:
  - Aus der Ruchlosigkeit; die Treuhand kommt aus der Staatskasse.
  - Auslieferung: lebend, gefesselt, in einer Dienststelle, genau einmal (`escrow` bedingt).
  - Selbst-Auslieferung über eine andere Figur derselben Lizenz ist gesperrt.
- Demaskieren durch das Gesetz ordnet ein Rufzeichen einer Person zu. Steckbriefe sind gesiegelte Dokumente.
- Exports: `AddNotoriety`, `IsMasked`, `PublicName`, `GetAlias`, `RevealAlias`.

## Teil 6: Jahreszeiten, Immobilien, Handwerk und Alltag

### Bridge-Erweiterungen (rm_core_bridge 1.4)
- Client: `RM.Interact.Add/Remove/UseTarget` legt Interaktionspunkte wahlweise über ox_target oder als Prompt-Punkte an (`UseTarget = 'auto' | true | false` je Modul). `RM.AddBlip(coords, sprite, name)`.
- Server: `ResizeStash` passt die Größe eines verwalteten Lagers an (Hausausbau).

### Job-Creator-Erweiterungen
- Neue Rechte: `housing.registry`, `housing.broker`, `housing.evict`, `housing.foreclose`, `hunt.warden` (Kategorie Gesetz, Immunität `search`).
- Genutzt werden außerdem die schon vorhandenen Rechte `smith.craft_tool`, `smith.craft_weapon`, `smith.horseshoe`, `smith.repair`, `hunt.tan`, `hunt.butcher` und `job.manage_contracts` (Preisliste der Schmiede).
- Neue Presets (auf bestehenden Servern über `PresetLateSeed` nachgetragen):
  - `land_office` (Grundbuchamt): Makler (Vermitteln, Grundbuch), Grundbuchbeamter (Räumung mit Gegenzeichnung ab Rang 2, 3×/Tag), Amtsleiter (Zwangsversteigerung nur mit Gegenzeichnung des `mayor_office`, 2×/Tag).
  - `tannery` (Gerberei): Abdecker (`hunt.butcher`), Gerber (`hunt.tan` 30×/Tag), Gerbermeister.
- Sheriff und Marshal bekommen `hunt.warden`. **Bestehende Server:** Der Admin trägt das Recht im Editor (`/jobadmin`) nach.
- Rivalitätsquote `burglary` (Gesetz im Dienst). Neu ist `PresetLateRules`: Aktivitätsregeln späterer Etappen werden auf bestehenden Servern genau einmal nachgetragen (`rm_job_kv.seeded_rules`).

### Neue Items (ox_inventory)
- `house_key` (Metadaten: Immobilie und Schloss-Generation), `document_property_deed`, `document_lease`, `kit_skinning_knife`.
- Alle übrigen benutzten Items (Felle, Fleisch, Leder, Salz, Fallen, Lagerfeuer, Seife, Material) gab es schon; die Tests prüfen, dass jedes vorhanden ist.

### Abhängigkeiten innerhalb und zwischen den Schichten
- `rm_seasons` liegt in Schicht B und startet vor den Berufen. Alle anderen fragen es weich ab:
  - `rm_economy_jobs`: Warenbörse (Grundpreis × `GetPriceFactor`; Kauf, Verkauf und Aufträge mit demselben Faktor, also kein Kreislauf). Erträge von Feld, Holz, Erz nur mit dem Ereignisanteil (`GetYieldFactor(…, true)`), weil die Saison schon in den eigenen Tabellen steckt.
  - `rm_civil_licenses`: Angeln, Kräuter, Imkerei ebenso nur mit dem Ereignisanteil.
  - `rm_hunting_tanning`: Fallenfang (Ertrag) und Fellpreise.
- `rm_housing` (Schicht E) bietet `HasFeature(src, 'stove' | 'tub')`; `rm_immersion` kocht und badet damit zu Hause.
- `rm_hunting_tanning` → `rm_immersion:AddDirt` (Häuten macht schmutzig), `rm_civil_licenses:HasLicenseItem('hunting')`, `rm_law` (Meldung, Akte), `rm_aliases` (Ruchlosigkeit bei Wilderei).
- `rm_blacksmith` → `rm_stables` (Pferd erkennen, Lahmheit), `rm_immersion` → `rm_doctor` (Erkältung).
- Reihenfolge in der `server.cfg`: `rm_seasons` in Schicht B; `rm_blacksmith`, `rm_hunting_tanning` in C; `rm_housing`, `rm_immersion` in E.

### rm_seasons
- Kalender: Jahr, Jahreszeit, Tag der Jahreszeit. Standard: folgt der Bridge (`Calendar.Drive = false`). Mit `Drive = true` und Bridge-Modus `external` führt rm_seasons die Jahreszeit selbst. Zustand in `rm_kv` (Namespace `seasons`).
- Faktoren: Kategorien (Präfixe und Listen) × Jahreszeit für Preise und Erträge; aktive Ereignisse multiplizieren, gedeckelt auf 0,25–3,0.
- Ereignisse: Pool je Jahreszeit mit Tageschance, Dauer und optionaler Region; höchstens 2 gleichzeitig. Ankündigung im Amtsblatt (`rm_government`) und als Hinweis. Admin: `/saisonereignis start|stop|liste`.
- Stadtbedarf: Ausschreibungen je Stadt und Jahreszeit. Lieferung am Stadtlager, Bezahlung aus der Stadtkasse. Der Stückpreis liegt unter dem Börsen-Einkauf. Mengen per bedingtem `UPDATE`, Tagesdeckel je Charakter.
- Almanach (`/almanach`): Datum, Wetter je Region, Ereignisse, Preis- und Ertragstrends, Stadtbedarf.
- Exports: `GetCalendar`, `GetSeasonDay`, `GetModifier`, `GetPriceFactor`, `GetYieldFactor`, `GetCategory`, `GetActiveEvents`, `IsEventActive`, `StartEvent`, `StopEvent`.

### rm_housing
- Immobilien in der Konfiguration (Eingang, Lager, Türen, Stufe, Preis, Pacht). Zustände: frei, Eigentum, Pacht; Eigentum mit Untermieter.
- Kauf und Pacht am Grundbuchamt (Selbstbedienung, abschaltbar) oder über Makler (Zustimmung, Provision aus dem Preis an die Amtskasse). Besitzurkunde und Pachtvertrag sind gesiegelte Dokumente; alte werden widerrufen.
- Miete: Vorauszahlung in Wochen, höchstens 4. Rückstand nach Ablauf, nach 3 Tagen automatische Räumung. Räumungsgut 14 Tage am Amt.
- Grundsteuer wöchentlich als Steuerschuld (`rm_government`). Zwangsversteigerung ab $500 überfälliger Schuld, mit Gegenzeichnung des Bürgermeisteramts.
- Zugang: Bewohner über den Charakter, sonst `house_key` mit aktueller Schloss-Generation. Jeder Bewohnerwechsel tauscht Schloss **und** Lager (`key_gen`, `stash_gen`).
- Türen: Zustand über `GlobalState.rm_house_doors`, nur bei Änderung. Der Client setzt das Türsystem nur im Umkreis.
- Lager: verwaltetes Lager `house_<id>_<gen>`, Größe nach Stufe und Ausbau. Ausbau (Vorratskammer, Kellerlager, Herd, Badezuber) mit Geld und Material.
- Einbruch: Dietrich, Rivalitätsquote `burglary`, ein Bewohner muss online sein, Sperren je Einbrecher und Immobilie, Alarm an das Gesetz. Gesetz: Durchsuchung mit Beschluss (`HasActiveWarrant(cid, 'search')`) oder gegengezeichnet ohne.
- Exports: `GetPropertyAt`, `HasAccess`, `HasFeature`, `GetProperties`, `LivesThere`.

### rm_blacksmith
- Esse je Schmiede: Brennstoff hält sie eine Zeit lang heiß (`GlobalState.rm_forges`, nur bei Änderung). Kalte Esse: kein Schmieden.
- Rezepte mit eigenem Recht je Rezept, Chargen bis 5. Qualität aus Erfahrung, Skill-Check und Glück (grob bis Meisterstück); bessere Stücke halten länger.
- Reparatur eigener Werkzeuge und Klingen bis zur Qualitätsgrenze.
- Hufbeschlag: Pferd in der Nähe (`rm_stables`), Zustimmung und Zahlung des Besitzers an die Kasse der Schmiede. Eisen nutzen sich ab; abgelaufene führen einmal zu Lahmheit.
- Bestellungen mit Treuhand: Preisliste des Meisters, Geld bei Bestellung gesperrt, bei Auslieferung in die Kasse, nach Frist automatisch erstattet.
- Rechnungen an Kunden (Zustimmung, Job-Kasse). Großhändler-Ankauf mit Tagesdeckel.
- Exports: `GetShoeState`, `GetSmithLevel`, `GetForgeHeat`.

### rm_hunting_tanning
- Häuten: Der Client meldet nur die Netz-ID. Der Server prüft Entity, Ped, kein Spieler, tot, Modell aus der Beutetabelle, Populationstyp (Skript-Peds abgewiesen) und Abstand, sperrt die Entity und löscht den Kadaver. Qualität würfelt der Server (Erfahrung, Messer).
- Legalität: Jagdschein, Schonzeit je Art und Jahreszeit, Tagesquote, geschützte Arten. Sonst gilt die Beute als gewildert (`poached` in den Metadaten, bleibt durch Gerben und Ausnehmen erhalten). Mit Wahrscheinlichkeit Meldung an das Gesetz und Ruchlosigkeit.
- Fallen: privat (nur eigene werden gesendet, Props nur lokal), nicht in Ortschaften, Höchstzahl und Abstand, Köder, Fang nach Zeit und Saisonertrag.
- Gerberei (`hunt.tan`): Felle und Salz in die Grube, Leder nach Reifezeit. Metzger (`hunt.butcher`): Kleinwild und Vögel.
- Handel: Pelzhändler nach Qualität × Saison × Marktsättigung (Halbwertszeit), nur saubere Ware. Hehler nur gewilderte Ware mit Abschlag. Beide mit Tagesdeckel.
- Wildhut (`hunt.warden`): Jagdbeute einer Person prüfen, Gewildertes einziehen (Akte `poaching`), fremde Fallen im Umkreis finden und einziehen.
- Exports: `GetHunterLevel`, `GetTakenToday`, `IsPoached`.

### rm_immersion
- Chat-Rollenspiel: `/me`, `/do`, `/wuerfeln`, `/muenze`. Der Server verteilt im Umkreis und würfelt selbst. Text über dem Kopf zeichnet der Client nur, solange etwas anzuzeigen ist.
- Bekanntschaften: `/vorstellen [Name]` speichert beim Gegenüber einen Namen (frei oder echt). Anzeige je Betrachter; Maskierte erscheinen als „Maskierte Person“ und können sich nicht vorstellen. Der Client bekommt nie fremde Charakter-IDs.
- Emotes allein (Szenarien, Animationen) und zu zweit (mit Zustimmung). Beschreibung (`/beschreibung`) und `/ansehen` mit sichtbarem Zustand.
- Hygiene: sinkt mit der Zeit und bei schmutziger Arbeit (`AddDirt`). Badehaus (Gebühr an die Stadtkasse nach dem Bad), Wanne zu Hause, Seife (ox_inventory-Hook mit Abklingzeit). Zustand über State-Bags, nur bei Änderung.
- Lagerfeuer: `GlobalState.rm_campfires`, nur bei Änderung, nicht dauerhaft. Kochen am Feuer oder Herd: roh → gegart → gewürzt.
- Kälte: Temperatur aus der Bridge, Wärme durch Feuer oder Innenraum; zu lange Kälte führt zu einer Erkältung (`rm_doctor`).
- Exports: `GetDisplayName`, `GetHygiene`, `AddDirt`, `IsNearFire`.

### Neues Geld in der Wirtschaft
NPC-Ankäufe schöpfen Geld: Großhändler der Schmiede, Pelzhändler und Hehler. Sie sind durch Tagesdeckel je Charakter und (beim Pelzhandel) durch Marktsättigung begrenzt. Alle anderen Zahlungen in Teil 6 laufen zwischen Spielern, Job-Kassen und Stadtkassen.

## Teil 7: Verkehr, Post und Erkundung

### Bridge-Erweiterungen (rm_core_bridge 1.5)
- Shared: `RM.Routes.Build(lines, nodeKey)` baut aus Linien ein Netz (bei mehreren Linien zwischen zwei Halten gilt die schnellere), `RM.Routes.Find(g, from, to)` sucht die kürzeste Route (Dijkstra) mit Umstiegen und Abschnitten. Genutzt von Bahn, Post und Dampfern.
- Server: `RM.Cargo.*` nimmt ausgewählte Inventar-Posten als Fracht (kein Geld, keine Behälter, dazu eine Sperrliste je Modul, Gewichts- und Postengrenze), speichert sie als JSON und gibt sie unverändert zurück (`Take`, `CanGive`, `Give`, `Weight`, `Summary`).
- Server: `RM.Travel.Start(src, dest, seconds, label)` ist die Schnellreise mit Blende (Bahn, Post, Dampfer). Der Spieler ist währenddessen eingefroren; `IsTraveling` sperrt andere Aktionen und die Erkundung.
- Server: `RM.EntitySpeed(ent)` berechnet die Geschwindigkeit aus `GetEntityVelocity` (serverseitig verlässlich).
- rm_stables: Export `GetWagonByNet(netId)` liefert Besitzer und Modell eines ausgeparkten Wagens (Trecks).

### Job-Creator-Erweiterungen
- Genutzt werden die vorhandenen Rechte `rail.conduct`, `rail.freight_manage`, `rail.dispatch`, `post.deliver`, `post.stagecoach_drive`, `telegraph.operate`, `telegraph.intercept`, `steamboat.captain`, `port.manage` und `convoy.lead`.
- Neue Presets (auf bestehenden Servern über `PresetLateSeed` nachgetragen):
  - `railroad` (Eisenbahngesellschaft): Schaffner (`rail.conduct`), Lokführer (+ `rail.freight_manage`), Fahrdienstleiter (`rail.dispatch` 6×/Tag), Bahnhofsvorsteher.
  - `postal` (Post & Postkutschen): Postbote (`post.deliver`), Postkutscher (`post.stagecoach_drive`), Postmeister.
  - `steamboat_line` (Flussdampfer-Linie): Deckhand, Kapitän (`steamboat.captain`), Reeder.
  - `trail_company` (Treck-Gesellschaft): Kundschafter, Treckführer (`convoy.lead` 4×/Tag), Treckmeister.
- Telegraf (`telegraph`) und Zollamt (`customs`, `port.manage`) gibt es seit Teil 1. Die Abschrift (`telegraph.intercept`) braucht die Gegenzeichnung eines Marshals ab Rang 1, höchstens 2×/Tag.
- Rivalitätsquote `convoy_raid` (Gesetz im Dienst), über `PresetLateRules` nachgetragen. `train_robbery` gab es schon.
- Korrektur: `CheckActivityRule` bekommt die **Zahl** der Beteiligten (Spieler im Umkreis). rm_housing (Einbruch) übergab bisher eine Tabelle, damit fiel der Verhältnis-Teil der Quote weg.

### Neue Items (ox_inventory)
- `document_waybill`, `document_coach_ticket`, `document_survey_map`, `cargo_settler_goods`, `import_coffee_sack`, `import_tea_chest`, `import_spices`, `import_silk`, `import_porcelain`.
- Fahrkarten (`document_train_ticket`, `document_steamboat_ticket`), Briefe, Telegramme, Papier, Tinte, Feder, Kompass und Wagenrad gab es schon.

### Abhängigkeiten
- Alle fünf Module hängen an Bridge und Job-Creator. `rm_convoys` braucht zusätzlich `rm_stables` (eigene Wagen).
- Weich: `rm_government` (Stadt- und Staatskassen), `rm_aliases` (Ruchlosigkeit). Alarm an das Gesetz über die Bridge-Dispatch.
- Reihenfolge in der `server.cfg`: `rm_railroad`, `rm_postal_stagecoach`, `rm_steamboats`, `rm_cartography` in Schicht C; `rm_convoys` in Schicht D (nach `rm_stables`).

### rm_railroad
- Bahnhöfe mit Schalter, Bahnsteig und Frachtschalter; Linien mit Fahrminuten je Abschnitt. Fahrkarten über `RM.Routes` (mit Umstieg), drei Klassen, gesiegelt, 1 Tag gültig, übertragbar. Einsteigen löst eine Schnellreise aus.
- Spielerzüge: Lokführer im Dienst fordert am Depot einen Zug an (Spawn-Token, Besitzer, Modell, Position), Fahrstufen per Taste, Abbau nach 10 Min. ohne Führer. `GlobalState.rm_trains` nur bei Änderung.
- Fracht: Ware per `RM.Cargo` in Treuhand mit Frachtbrief. Ohne Spielerzug fährt sie nach Wartezeit mit dem Linienzug. Lokführer verladen und entladen nur im Stand am Bahnsteig, 15 % der Gebühr aus der Bahnkasse. Abholen per bedingtem `UPDATE`.
- Raub: stehender Zug, Werkzeug, Rivalitätsquote `train_robbery`, höchstens 2 Sendungen; Gebühren an die Absender zurück, Alarm, Ruchlosigkeit.
- Schaffner: Karten prüfen und lochen, Nachlösen mit Zustimmung. Stellwerk: Strecken sperren (`GlobalState.rm_rail_closures`), Ansagen.
- Einnahmen: 10 % an die Stadtkasse des Bahnhofs, Rest an die Bahnkasse.
- Exports: `IsReady`, `GetStations`, `GetRoute`, `IsLineClosed`, `GetTrains`, `GetConsignment`.

### rm_postal_stagecoach
- Jeder Charakter hat ein Postfach (`VAL-104`). Briefe (Papier, Porto, optional Eilbote als NPC), Telegramme (je Wort) und Pakete (`RM.Cargo`) laufen nach der Kutschroute zwischen den Ämtern.
- Briefe tragen einen Schlüssel in den Metadaten. Den Poststempel zeigt das Lesen nur, wenn Schlüssel und Eintrag passen.
- Jeder Statuswechsel einer Sendung ist ein bedingtes `UPDATE` vor der Ausgabe, mit Rückbuchung bei Fehlern.
- Telegrafist morst Telegramme (Prämie aus der Telegrafenkasse), sonst sendet das Amt nach 3 Min. Abschrift fremder Telegramme nur mit Gegenzeichnung (Handler per `AddEventHandler`), 30 Min. lesbar, Audit.
- Postbote: Tasche füllen, nur an den Empfänger übergeben. Kutscher: Postsack vom Kutschbock laden und frühestens nach der Fahrzeit abgeben. Alle Prämien liegen unter dem Porto.
- Kutschfahrscheine wie bei der Bahn.
- Exports: `IsReady`, `GetBoxOf`, `SendSystemLetter`, `SendSystemTelegram`.

### rm_steamboats
- Anleger mit Schalter, Steg, Liegeplatz und (in Häfen) Hafenkontor. Dampferkarten wie bei der Bahn (Deck, Kajüte).
- Kapitäne fordern Dampfer an (Spawn-Token wie bei Zügen), lochen Karten (40 % Anteil aus der Reedereikasse) und kassieren Fahrgeld mit Zustimmung.
- Hafenhandel: Handelsschiffe besuchen die Häfen im Wechsel. Einfuhr = Warenpreis + Zoll (Zoll an die Stadtkasse), Ausfuhr = Erlös − Abgabe. Grenze je Charakter und Schiff, Tagesgrenze für Ausfuhrerlöse. Keine Ware lässt sich zwischen zwei Schiffen mit Gewinn hin- und herhandeln.
- Hafenamt (`port.manage`): Zollsatz 0–25 %, danach 6 Std. gesperrt; Hafenbuch.
- Exports: `IsReady`, `GetPiers`, `GetRoute`, `GetBoats`, `GetShipAt`, `GetDutyRate`.

### rm_convoys
- Treckführer schreibt am Büro einen Treck aus. Teilnehmer treten am Sammelplatz bei: mit dem eigenen Stall-Wagen (Ladung nach Modell) oder als Begleitreiter.
- Unterwegs prüft der Server alle 5 s die Positionen: Wegpunkte, Zusammenhalt (250 m, 90 s Gnadenfrist), Mindestfahrzeit. Treckwagen tragen die State-Bag `rm_convoy`, der Treck steht in `GlobalState.rm_convoys` (nur bei Änderung).
- Ereignisse: Achsbruch (Rad wechseln), Unwetter (engerer Zusammenhalt), Furt (Begleitreiter nötig), Hinterhalt (NPC-Banditen beim Treckführer).
- Lohn am Ziel aus der Kasse der Zielstadt (sonst Job-Kasse): je Kiste, 25 % für Begleiter mit genug Anwesenheit, Führerbonus, Firmenanteil, Tagesgrenze.
- Überfall: stehender fremder Treckwagen, Rivalitätsquote `convoy_raid`, einmal je Wagen; Beute ist gekennzeichnet. Hehler kauft nur gestohlene Kisten, unter dem Kistenlohn.
- Trecks leben im Speicher; beim Start werden alte als abgebrochen markiert.
- Exports: `IsReady`, `GetConvoy`, `GetActiveConvoys`, `GetConvoyOf`.

### rm_cartography
- Raster aus 200-m-Feldern als Bitfeld je Charakter. Der Server liest alle 10 s die Position (kein Client-Melden); Reisen und Sprünge über 2 km zählen nicht. Mit Kompass zählen die Nachbarfelder mit.
- Landmarken: Erreichen trägt sie ins Buch ein, einmalige Prämie aus der Staatskasse, Erstentdecker zusätzlich. Blips nur für entdeckte oder gelernte Orte.
- Regionen (aus der Bridge): Abdeckung in Prozent, Meilensteine mit einmaliger Prämie.
- Zeichentisch: ab 20 % Abdeckung eine gesiegelte Karte mit den bekannten Landmarken der Region. Wer sie studiert, lernt die Orte, ohne Prämie.
- Exports: `IsReady`, `HasDiscovered`, `GetCoverage`, `GetDiscoveredCells`.

### Neues Geld in der Wirtschaft
Geld schöpfen: Ausfuhr am Hafen (Tagesgrenze je Charakter), Trecklohn (aus Stadtkassen, Tagesgrenze) und Kartografie-Prämien (aus der Staatskasse, einmalig). Fahrgeld, Porto, Fracht und Zoll laufen zwischen Spielern, Job-Kassen und Stadtkassen.

## Teil 8: Unterhaltung, Wettkampf und Presse

### Bridge-Erweiterungen (rm_core_bridge 1.6)
- Shared: `RM.Pari.Payouts(bets, winners, cutBp)` teilt einen Totalisator-Topf: Gewinner anteilig nach Einsatz, Rundungsreste an das Haus, Summe aus Auszahlungen und Hausanteil exakt gleich dem Topf. Ohne richtigen Tipp gibt es alles zurück und keinen Hausanteil.
- Server: `RM.Wagers.*` ist die Wett-Treuhand (Tabelle `rm_wagers`, Migration `003_wagers.sql`).
  - `Place` zieht das Bargeld ein und prüft Mindest- und Höchstbetrag sowie die Grenze je Charakter.
  - `Settle` und `Refund` markieren die Zeilen zuerst per bedingtem `UPDATE` mit einem Token. So kann ein Topf nie doppelt ausgezahlt werden.
  - Die Auszahlung geht über `AddMoneyOffline` und klappt online wie offline.
  - `RefundStale` erstattet beim Start, was ein Neustart hängen ließ.
  - Dazu `Totals` und `Mine` für die Anzeige.
- rm_government: neue Steuerart `amusement` (Vergnügungssteuer, 5 %, 0–20 %) für Eintritt, Spiel und Wetten. Ausschank, Portraits und Zeitungen tragen die Umsatzsteuer, das Probieramt die Handelsabgabe.

### Job-Creator-Erweiterungen
- Neue Rechte:
  - `boxing.referee` (Ringrichter)
  - `press.photograph` (Fotograf)
  - `press.issue_pass` (Presseausweise)
- Genutzt werden außerdem:
  - `saloon.serve`, `saloon.manage`, `saloon.dealer`
  - `theater.manage` (Intendanz und Promoter)
  - `fair.perform`, `fair.manage`
  - `tournament.referee`
  - `press.photograph_restricted`, `press.publish`
- Neue Presets (auf bestehenden Servern über `PresetLateSeed` nachgetragen):
  - `saloon_valentine` („Saloon zum Goldenen Hufeisen“): Schankhilfe, Croupier, Wirt.
  - `theater_saint_denis`: Bühnenhelfer, Darsteller, Intendant.
  - `boxing_club`: Sekundant, Ringrichter, Promoter. Boxer brauchen keinen Beruf.
  - `traveling_fair`: Schausteller, Artist, Direktor.
  - `tournament_league`: Helfer, Kampfrichter, Verbandspräsident.
  - `newspaper` („New Hanover Courier“): Volontär, Fotograf, Reporter (Sperrbereiche), Chefredakteur (`press.publish` 4×/Tag, `press.issue_pass`).
- Die übrigen Saloons (Saint Denis, Blackwater, Rhodes) laufen ohne Beruf als städtischer Betrieb mit NPC-Wirt.

### Neue Items (ox_inventory)
- Dokumente: `document_theater_ticket`, `document_tombola_lot`, `document_press_pass`.
- Fotografie: `kit_camera`, `provision_photo_plate`, `photo_plate_exposed`, `provision_photo_chemicals`.
- Rausch und Jahrmarkt: `kit_claim_stakes`, `collectible_fair_ribbon`, `collectible_fair_doll`, `collectible_tin_star`.
- Getränke, Speisen, Erze, Edelsteine, Goldstaub und -nuggets, Spitzhacke, Goldpfanne, Schürfschein, `document_photograph` und `document_newspaper` gab es schon.

### Abhängigkeiten
- Alle sechs Module hängen an Bridge (ab 1.6) und oxmysql. Außer `rm_events_rush` brauchen alle auch den Job-Creator.
- Weich:
  - `rm_government`: Stadtkassen und Steuern.
  - `rm_civil_licenses`: Schürfschein.
  - `rm_seasons`: Preisfaktor im Probieramt.
  - `rm_immersion`: Namen auf Fotos nur für Bekannte.
- Reihenfolge in der `server.cfg`: alle sechs in Schicht C.

### rm_saloon
- Tresen mit Karte. Ist eine Bedienung im Dienst, bestellt der Gast bei ihr:
  - Die Bedienung bietet an, der Gast stimmt zu und zahlt.
  - Ohne Bedienung schenkt der NPC-Wirt mit 25 % Aufschlag aus.
  - Lager je Ware per bedingtem `UPDATE` (`qty >= ?`).
  - Die Einnahmen gehen abzüglich Umsatzsteuer in die Saloonkasse.
- Wirt (`saloon.manage`): Preise im Rahmen 60–250 % des Richtpreises, Großhandel aus der Kasse, eigene Ware einlagern, Spieltische öffnen und einstellen, Kassenbuch. Trinkgeld an die Bedienung.
- Siebzehn und Vier:
  - Server-Schlitten mit 6 Decks.
  - Blackjack zahlt 3:2, Verdoppeln mit zwei Karten.
  - Das Haus muss das Doppelte des Einsatzes aus der Kasse decken können.
  - Runde per bedingtem Statuswechsel abgerechnet, automatisches Stehen nach Zeitablauf.
- Five Card Draw:
  - Feste Limits, Ante, Mindest-Stack (keine Nebentöpfe), höchstens 3 Erhöhungen, bis zu 3 Karten tauschen.
  - Rake gedeckelt, bei Croupier anteilig an ihn.
  - Die Stacks liegen in Treuhand (`rm_saloon_seats`). Aufstehen zahlt nur bei passendem Stack aus.
- Exports: `IsReady`, `GetSaloonAt`, `GetStock`.

### rm_theater_boxing
- Theater:
  - Intendanz plant Vorstellungen (Titel, Beginn, Dauer, Preis, Plätze) und stellt die Besetzung aus dem Haus.
  - Gesiegelte Eintrittskarten. Verkauf ohne Überbuchung (`sold + ? <= capacity`), Einlass per `RedeemDocument`.
  - Phasen Vorverkauf → Einlass → Vorstellung → Ende nach Uhrzeit.
  - Gage einmalig ab Mindestpublikum (`gage_paid = 0`). Absage erstattet alle Karten aus der Kasse und sperrt sie.
  - Trinkgeld an die Darsteller, Bewertung nur durch eingelassene Gäste.
- Boxclub:
  - Promoter setzt Kämpfe mit Zustimmung beider Boxer an, die Börsen kommen aus der Clubkasse.
  - Wetten über `RM.Wagers` (Topf `boxing:bout:<id>`). Boxer und Clubmitglieder wetten nicht.
  - Ringrichter gibt den Ring frei (Wettschluss) und wertet jede Runde im 10-Punkte-System.
  - Der Server prüft im Takt Seile, Waffe und Gesundheit (Disqualifikation, K.o.).
  - Entscheidung per Punkte, K.o., techn. K.o., Disqualifikation oder ohne Wertung (Erstattung).
  - Rangliste mit Elo.
- Exports: `IsReady`, `GetShow`, `GetBoxerRecord`, `GetCurrentBout`.

### rm_fair_circus
- Wanderjahrmarkt mit Plätzen im Wechsel (72 Std. je Ort, früher nach 12 Std. per Direktion). Buden und Requisiten werden relativ zur Platz-Ausrichtung gestellt.
- Tagespass am Tor. Schießbude und Hau den Lukas:
  - Der Server schickt einen Seed, die Oberfläche (`fairlogic.js`) zeigt nur an.
  - Abgegeben werden Zeitstempel und Klickpunkte.
  - Der Server simuliert mit derselben Logik in Lua nach (Treffer, Zeitfenster, Schussabstand, Spielzeit).
  - Punkte höchstens 300 je Tag, eintauschbar gegen Sammelstücke ohne Händlerwert.
- Tombola:
  - Gesiegelte Lose, gezogen beim Weiterzug genau einmal (`drawn = 0`). Offene Ziehungen werden beim Start nachgeholt.
  - 20 % an den Jahrmarkt, der Rest an den Gewinner.
- Manege: Artisten treten auf, Prämie je fremdem Zuschauer aus der Jahrmarktskasse, Trinkgeld in den Hut. Wahrsagerin zur Unterhaltung.
- Exports: `IsReady`, `GetFairSite`.

### rm_tournaments
- Verband (`tournament.referee`) schreibt Rennen (Kontrollpunkte) und Zielschießen (Stand) aus: Startgeld, Starterzahl, Preisaufteilung, Sponsor aus der Verbandskasse.
- Startgeld in Treuhand (`rm_tourn_entries`), Wetten auf Sieg über `RM.Wagers`. Starter, Ersteller und Verbandsmitglieder wetten nicht. Abmelden nur ohne Wetten auf den Starter.
- Rennen:
  - Der Server misst im 500-ms-Takt: Frühstart, Kontrollpunkte nur in Reihenfolge, unmögliche Geschwindigkeit (Teleport), Zeitlimit, Verbindungsabbruch.
  - Auf dem Client nur Marker und Blip, `Wait(0)` nur während des eigenen Rennens.
- Zielschießen:
  - Ausgeloste Reihenfolge, Zielplan vom Server.
  - Der Client meldet den Einschlag. Der Server prüft Schützen, Fenster, Doppeltreffer, Schussabstand, Stand, Mindestentfernung und erlaubte Waffe und wertet nach Abstand zur Mitte.
  - Das Ergebnis bestätigt der Kampfrichter, sonst automatisch nach 15 Min.
- Abschluss:
  - Topf minus Verbandsanteil wird ohne Rundungsverlust nach Plätzen verteilt.
  - Wetten auf den Sieger, Ranglisten mit Mehrspieler-Elo, Bestzeit und Bestwert.
  - Absage und Neustart erstatten alles.
- Exports: `IsReady`, `GetTournament`, `GetRating`.

### rm_events_rush
- Rausch-Arten: Gold (Waschen), Silber und Kupfer (Abbau), Edelsteine (Sieben). Orte mit Gebiet und Fundstellen.
  - Der Planer startet ab einer Mindestzahl Spieler selbst, sonst ein Admin mit `/rausch`.
  - Meldung an alle und im Amtsblatt (`PostGazette` von rm_government).
- Gemeinsamer Vorrat je Rausch: Abbau per bedingtem `UPDATE` (`pool_left >= ?`), erst danach die Ware. Bei Fehler kommt der Vorrat zurück. Ist er leer, endet der Rausch.
- Claims:
  - Schürfschein, Pflöcke und Gebühr an die Stadtkasse.
  - Kreis um den Standort im Gebiet mit Mindestabstand, ein Claim je Rausch und Charakter (Unique Key).
  - Im eigenen Claim mehr Fundchance. Fremde werden abgewiesen, der Besitzer bekommt Bescheid.
- Arbeit: Werkzeug, Zeitaufwand mit Abbruch, Pause je Fundstelle, Adern laden nach, Tagesgrenze, seltener Werkzeugverschleiß.
- `GlobalState.rm_rush` gebündelt nur bei Änderung.
- Probieramt:
  - Ankauf mit Sättigung (Preis sinkt mit verkaufter Menge, Halbwertszeit, Preisboden) und Saisonfaktor.
  - Handelsabgabe an die Stadt, Tagesgrenze je Charakter.
  - Ware vor dem Geld, Rückgabe bei Fehler.
- Exports: `IsReady`, `GetActiveRushes`, `IsInRush`.

### rm_photography
- Kamera (`/kamera [Unterschrift]`):
  - Platte belichten im Stillstand.
  - Motive (Blickkegel, Entfernung, Höchstzahl), Ort und Wetter bestimmt der Server. Namen nur, wenn `rm_immersion` sie kennt.
  - Sperrbereiche (Sisika, Fort Wallace, Bank Saint Denis) nur mit `press.photograph_restricted` und eigenem gültigem Presseausweis.
- Dunkelkammer (`press.photograph`):
  - Entwickeln genau einmal (`status = 'exposed'`), Ergebnis ist eine gesiegelte Fotografie.
  - Abzüge nur vom Original im Inventar.
- Portrait: Zustimmung, Zahlung vorab, Rückzahlung bei Fehler. Das Foto lautet auf die Kundschaft.
- Presseausweise (`press.issue_pass`): gesiegelt, 30 Tage, Widerruf sofort wirksam.
- Zeitung:
  - Die Chefredaktion veröffentlicht Ausgaben (Schlagzeile, Artikel, bis zu 3 gültige Fotografien) mit Tagesquote.
  - Zeitungsstände verkaufen gesiegelte Exemplare (aktuelle Ausgabe und Archiv).
  - Lesen nur mit gültiger Zeitung der Ausgabe (`/zeitung`). Album mit `/fotos`.
- Exports: `IsReady`, `HasPressPass`, `GetEdition`, `GetLatestEdition`.

### Neues Geld in der Wirtschaft
- Geld schöpfen: nur die Rausch-Funde über das Probieramt (Sättigung, Tagesgrenze, begrenzter Vorrat je Rausch).
- Der NPC-Wirt der städtischen Saloons nimmt nur Geld ein (Abfluss an die Stadt).
- Alles andere läuft zwischen Spielern, Job-Kassen und Stadtkassen: Ausschank, Spiel, Eintritt, Gagen, Börsen, Startgelder, Wetten, Portraits, Zeitungen.
- Wett- und Spielanteile tragen die Vergnügungssteuer.

## Teil 9: Handel, Bürgerleben und Gedächtnis der Stadt

### Erweiterungen bestehender Module
- `rm_banking`: Export `GetPersonalOwner(kontonummer)` löst ein persönliches Girokonto zum Charakter auf (Erben per Kontonummer, ohne Anwesenheit).
- `rm_housing`: Export `TransferOwner(id, fromCid, toCid, toName, grund)` überträgt Eigentum (Erbfolge). Dabei steigt die Schlüsselgeneration, alte Schlüssel gelten nicht mehr, und die Hausgrenze des Empfängers wird geprüft (`owned_limit`).
- Steuern: Auktionsprovision trägt die Abgabe `auction`, Marktverkäufe die Abgabe `market`, der Kirchenladen die Umsatzsteuer.

### Job-Creator-Erweiterungen
- Neues Recht `archive.certify` (beglaubigte Abschriften).
- Genutzt werden außerdem:
  - `auction.hammer`
  - `market.inspect`, `market.remove_stall`
  - `election.supervise`, `election.count`, `election.run`
  - `church.marry`, `church.funeral`, `church.testament_witness`
  - `justice.testament_certify`, `justice.notary_seal`, `medical.death_certificate`
  - `archive.write_official`, `archive.read_sealed`
- Neue Presets (auf bestehenden Servern über `PresetLateSeed` nachgetragen):
  - `parish` (Kirchengemeinde): Küster, Pfarrer (traut, beerdigt, bezeugt Testamente bis 10×/Tag), Dekan (Leitung, Gemeindekasse).
  - `election_board` (Wahlausschuss): Wahlhelfer (`election.supervise`, darf Gegenzeichnungen freigeben), Wahlleiter (`election.count` nur mit Gegenzeichnung). Die Doppeljob-Matrix verbietet Wahlausschuss und Bürgermeisteramt gleichzeitig.
  - `state_archive` (Staatsarchiv): Archivgehilfe, Archivar (`archive.write_official`, `archive.certify` bis 30×/Tag), Archivdirektor (`archive.read_sealed` nur mit Gegenzeichnung eines Richters, `court` ab Rang 3).
- Bestehende Presets in neuen Installationen: Sheriff Rang 0 bekommt `market.inspect`, die Amtsstube des Bürgermeisters Rang 0 `archive.write_official`. **Bestehende Server tragen beide Rechte im Editor nach**, der Late-Seed legt nur neue Berufe an.

### Neue Items (ox_inventory)
- `market_stall_kit` (Export `rm_player_markets.useStallKit`).
- Dokumente: `document_testament`, `document_death_certificate`, `document_certified_copy`, `document_office_certificate`, `document_memoir` (Export `rm_archives.useBook`).
- `document_journal` wird beim Benutzen nicht mehr verbraucht und öffnet das Tagebuch (Export `rm_archives.useJournal`).
- Kirche: `provision_coffin`, `provision_flower_bouquet`. `document_marriage_certificate` gab es schon.

### Abhängigkeiten
- Alle fünf Module hängen an Bridge, oxmysql und Job-Creator.
- Weich:
  - `rm_banking`: Treuhand-Gebote vom Konto, Erbe per Kontonummer, Kontosperre und Auszahlung im Erbfall.
  - `rm_government`: Abgaben, Stadtkassen, Amtsblatt, Gewerbeschein (optional für Stände).
  - `rm_civil_licenses`: Handels- & Marktschein, Ausweis für Wähler und Kandidaten.
  - `rm_doctor`: Todesfall (`GetLastDeath`) als Bedingung der Todeserklärung.
  - `rm_housing`: Häuser im Erbfall.
  - `rm_law`: Haft (Wahlrecht).
  - `rm_archives`: Wahlergebnisse und Kirchenbuch als Registereinträge, Hinterlegungen im Erbfall.
  - `rm_economy_jobs`: Marktverkäufe von Rohwaren als Angebotsdruck.
- Reihenfolge in der `server.cfg`: `rm_archives` in Schicht B, `rm_church_legacy` in Schicht C, die übrigen drei in Schicht E. Weil alle Querverbindungen über `RM.SafeExport` laufen, schadet eine andere Reihenfolge nicht, es fehlen dann nur bis zum Start der Gegenseite die Einträge.

### rm_auctions
- Auktionshäuser mit Theke (Einliefern, Gebote, Abholung) und Saal.
- Einliefern:
  - Bis zu 5 Stapel aus dem Inventar, Ausruf, optionaler Mindestpreis und Laufzeit (6–72 Std.).
  - Geld, Waffen und Dokumente sind gesperrt. Ausnahmen sind Bücher und Karten.
  - Die Einliefergebühr (2 %, 0,50–25,00 $) wird nicht erstattet.
  - Die Ware geht vor dem Eintrag ins Haus und kommt bei Fehler zurück.
- Gebote (schriftlich):
  - Mindestens Ausruf, danach +5 % (mindestens 1 $).
  - Das Geld wird sofort einbehalten (Konto, sonst bar, `status = 'held'`).
  - Der Wechsel des Höchstgebots ist bedingt auf das bisherige (`high_bid_id`). Der Überbotene bekommt sein Geld sofort zurück.
  - Sniping-Schutz: Ein Gebot in den letzten 5 Min. verlängert um 5 Min., höchstens 12-mal.
  - Niemand bietet auf das eigene Los, Mitarbeitende des Hauses bieten im Saal nicht mit. Wer schon führt, kann sich nicht selbst überbieten.
- Saal-Auktion:
  - Der Auktionator (`auction.hammer`) eröffnet den Saal und ruft Lose aus der Warteschlange auf.
  - „Zum Ersten“, „Zum Zweiten“ und Zuschlag gibt es erst nach Ruhe (5 s seit dem letzten Gebot oder Aufruf).
  - Ohne Zuschlag geht ein Los nach 20 Min. mit Erstattung zurück. Nicht aufgerufene Saal-Lose werden nach 3 Tagen schriftlich versteigert.
- Abschluss genau einmal per bedingtem Statuswechsel:
  - Unter dem Mindestpreis: unverkauft, das Gebot wird erstattet.
  - Verkauft: 10 % Provision (davon die Abgabe an die Stadt), der Rest an den Verkäufer (Konto, sonst offline).
  - Gewinne und Rückgaben liegen 21 Tage zur Abholung, danach versteigert das Haus sie neu.
  - `RefundAllHeld` erstattet beim Start Gebote, die ein Neustart hängen ließ.
- Fahrende Händler:
  - Reiseplan und Angebot sind deterministisch je Aufenthalt (Epoche + Aufenthaltsindex), also neustartfest.
  - Verkauf reserviert die Menge bedingt (`sold + ? <= qty`) vor der Ausgabe.
  - Ankauf mit Tagesgrenze je Charakter und Kassengrenze je Aufenthalt.
  - Raritäten kommen genau einmal je Aufenthalt als Auktionslos (`INSERT IGNORE` auf `source_ref`).
- `/auktionen` zeigt den Katalog überall (nur lesen, Gebote und Abholung).
- Exports: `IsReady`, `GetOpenLots`, `GetLot`, `GetMerchants`, `ConsignItem`.

### rm_player_markets
- Aufstellen mit `market_stall_kit`:
  - Name 3–32 Zeichen, Dauer 2–24 Std. (verlängerbar, insgesamt höchstens 72 Std.).
  - Betrieb als Selbstbedienung (Kasse bis 5.000 $) oder mit NPC-Verkäufer (Lohn je Stunde, Einnahmen aufs Konto).
- Zonen-Regeln, alle serverseitig unter globaler Sperre:
  - Marktplätze (je Stadt, begrenzte Plätze, Standgeld) stehen allen offen.
  - Außerhalb gilt: nur mit eigenem, gültigem Handels- & Marktschein, optional Gewerbeschein, Pacht an die Stadt oder den Staat.
  - Sperrzonen: Bankeingänge, Sheriffbüros, Gefängnis Sisika, Bahnhöfe (Punkte mit Radius) und Bahngleise (Strecken mit Breite).
  - Gegen Blip-Spam gilt: Mindestabstand 7 m zu anderen Ständen, ein offener Stand je Charakter, höchstens 40 Stände auf dem Server und 15 Min. zwischen zwei Aufbauten.
  - Das Kit kommt beim Abbau, nach Ablauf und nach einer Räumung zurück.
  - Die Vorschau setzt der Client, Platz, Abstand und Sperrzonen prüft der Server erneut.
- Ware:
  - Bis 12 Fächer. Gleiche Ware zum gleichen Preis wird zusammengelegt.
  - Gesperrt sind das Kit selbst, Waffen, Geld, Urkunden und Leihgaben. Erlaubt sind Bücher.
- Kauf (Anti-Dupe):
  - Ausgegeben wird nur, wenn Menge **und** Preis noch stimmen (`count >= ? AND price = ?`).
  - Erst Bargeld, dann Ware, bei Fehler Rückbuchung.
  - Die Marktabgabe geht an die Stadtkasse.
- Live-Blips über `GlobalState.rm_markets`, nur bei Änderung. Beim Schließen, Abbau, Ablauf oder einer Räumung verschwinden Blip und Prop sofort.
- Abbau, Ablauf und Räumung schließen bedingt. Ware und Kasse gehen per Transaktion als Rückgabe zum Marktmeister (30 Tage), Bargeld danach an die Stadt.
- Kontrolle:
  - Mit `market.inspect` oder `market.remove_stall` (Sheriff, Bürgermeister).
  - Räumung nur bei fehlendem Schein, in einer Sperrzone oder nach Ablauf, mit Begründung und Audit.
- Exports: `IsReady`, `GetOpenStalls`, `GetStallsOf`, `useStallKit`.

### rm_elections
- Ämter in der Konfiguration (z. B. Bürgermeister je Stadt → `mayor_office` Rang 1, 28 Tage Amtszeit). Wahllokale und Anschlagtafeln je Amt.
- Ablauf: Aufstellung 48 Std. → Wahlkampf 48 Std. → Abstimmung 24 Std. → Auszählung.
  - Automatische Ausschreibung kurz vor Ende der Amtszeit oder durch den Ausschuss (`election.supervise`), bekanntgemacht im Amtsblatt.
- Kandidatur:
  - 50 $ Kaution, Wahlspruch und Programm.
  - Zugelassen nach 3 Unterstützern. Jeder Bürger unterschreibt genau einmal.
  - Bedingungen: Spielzeit, Ausweis, nicht in Haft, nicht im Ausschuss, Liste höchstens 8.
  - Die Kaution kommt ab 10 % der Stimmen zurück.
- Wahlkampf:
  - Öffentliche Spenden mit Grenze je Spender und Kasse.
  - Plakate aus der Wahlkampfkasse.
  - Restmittel gehen an die Stadt.
- Geheime Wahl:
  - Getrennte Tabellen: Wählerverzeichnis (`election_id, cid` eindeutig, dazu gehashte Spielerkennung gegen Zweitcharaktere) und Stimmzettel (nur Token, Wahl, Kandidat).
  - Kein Charakter-Bezug und kein Zeitstempel. Beides wird in **einer** Transaktion geschrieben.
- Auszählung:
  - `election.count` nur mit Gegenzeichnung eines zweiten Ausschussmitglieds.
  - Quorum 3 Stimmen. Einziger Kandidat gilt als gewählt (einstellbar).
  - Gleichstand → genau eine Stichwahl (`parent_id` eindeutig). Gleichstand in der Stichwahl → reproduzierbares Los.
- Amtsantritt:
  - Über den Job-Creator: `AdminSetJob` für den Sieger, `RemoveMember` für den bisherigen Inhaber.
  - Scheitert der Amtsantritt, versucht der Ausschuss es erneut.
  - Ernennungsurkunde (gesiegelt), Ergebnis im Archiv (`ref` gegen Doppel-Einträge) und im Amtsblatt.
- `/wahlen`: Übersicht aller Ämter und laufenden Wahlen.
- Exports: `IsReady`, `GetElection`, `GetOfficeHolder`.

### rm_church_legacy
- Testament am Pult (Kirche oder Notariat):
  - Erben als anwesende Personen oder per Kontonummer (bis 6, Anteile genau 100 %), Depot-Erbe, Haus-Erbe, letzter Wille, Beisetzungswunsch.
  - Gültig wird es erst durch einen Notar (`justice.testament_certify`) oder zwei Zeugen, davon ein Geistlicher (`church.testament_witness`). Alle Beteiligten werden gefragt, Erben dürfen weder bezeugen noch beglaubigen.
  - Ein neues Testament ersetzt das alte, die alte Abschrift wird widerrufen. Die Abschrift ist ein gesiegeltes Dokument.
- Testamentsdepot: Gegenstände und Bargeld mit Versionszähler (`version = ?`). Bei Tod wird es gesperrt.
- Todeserklärung:
  - Durch den Doktor (`medical.death_certificate`) am anwesenden Charakter.
  - Nur nach einem erfassten Todesfall (`GetLastDeath`, 4 Std.) und mit Zustimmung des Spielers.
  - Admins nutzen `legacy_declare` oder `legacy_revoke` (ACE `rm.legacy.admin` oder `rm.admin`, oder die Konsole). Widerruf ist nur möglich, solange der Nachlass nicht eröffnet ist.
  - Folgen: Konto eingefroren, Depot gesperrt, Ehe verwitwet, alle Berufe beendet, Totenschein an den Doktor, Eintrag im Amtsblatt und Kirchenbuch.
  - Beim Login wird der Spieler benachrichtigt (oder getrennt, einstellbar).
- Nachlass:
  - Eröffnung durch den Notar frühestens nach 48 Std., sonst automatisch nach 96 Std. Ohne Testament und Ehepartner nach 14 Tagen an die Stadt.
  - Ablauf `declared → executing → executed` per bedingtem Wechsel.
  - Jeder Schritt speichert seinen Fortschritt (Konto je Erbe einzeln, Depot, Häuser, Archiv). Ein Neustart setzt fort, ohne doppelt auszuzahlen.
  - Verstorbene Erben fallen weg. Ihre Anteile werden auf die übrigen verteilt, der Rundungsrest geht an den größten Anteil.
  - Erbstücke liegen 60 Tage zur Abholung (eindeutig je Nachlass und Erbe).
- Ehe:
  - Trauung (`church.marry`) mit Zustimmung beider. Ausgeschlossen sind derselbe Spieler, Verstorbene und bereits Verheiratete.
  - Urkunde für beide.
  - Scheidung einvernehmlich oder einseitig zur doppelten Gebühr. Die Urkunden werden widerrufen.
- Friedhof:
  - Beisetzung (`church.funeral`) an einer freien Grabstelle. Der Sarg wird vor dem Eintrag verbraucht und bei Fehler zurückgegeben. Ein Grab je Charakter.
  - Grabsteine und Blumen als Props im Umkreis, über `GlobalState.rm_legacy_graves` nur bei Änderung.
  - Blumen mit Abklingzeit je Grab.
- Kirchenladen (Sarg, Blumen) mit Umsatzsteuer. Spenden gehen in die Gemeindekasse.
- Exports: `IsReady`, `IsDeceased`, `GetSpouse`, `GetGrave`, `DeclareDeath`.

### rm_archives
- Register (Stadtchronik, Protokoll, Personenstand, versiegelt):
  - Suche mit entschärftem `LIKE` (`%`, `_` und `\` maskiert).
  - Seitenweise, SQL-Filter ohne `nil`-Löcher.
  - Einträge durch `archive.write_official` oder andere Module (`AddRecord` mit `ref`, `INSERT IGNORE`).
- Versiegelte Akten: `archive.read_sealed` nur mit Gegenzeichnung, danach Einsicht für 30 Min.
- Tagebuch (`document_journal`):
  - Beim ersten Öffnen an den Verfasser gebunden. Nur er schreibt.
  - Seiten nur der Reihe nach, Schreib-Abklingzeit, Versiegeln endgültig.
- Memoiren:
  - Aus einem eigenen Tagebuch ab 3 Seiten, 1–10 Exemplare.
  - Der Inhalt wird als Schnappschuss gespeichert, späteres Schreiben ändert das Buch nicht.
  - Das Buch steht danach auch im Lesesaal.
- Hinterlegung:
  - Gesiegelte Dokumente, Tagebücher und Bücher gegen Gebühr, höchstens 12 je Charakter.
  - Erst entnehmen, dann eintragen. Abholung wechselt den Status bedingt vor der Ausgabe.
  - Im Erbfall gehen Hinterlegungen an den Depot-Erben (`TransferDeposits`).
- Echtheitsprüfung über `VerifyDocument` und das Dokumentenregister. Fälschungen werden protokolliert.
- Beglaubigte Abschrift (`archive.certify`, Tagesquote):
  - Von offenen Registereinträgen (versiegelte nur mit Einsicht) oder von gültigen Dokumenten des Empfängers.
  - Mit Zustimmung, der Empfänger zahlt.
- Exports: `IsReady`, `AddRecord`, `GetRecords`, `TransferDeposits`, `DepositsOf`, `useJournal`, `useBook`.

### Neues Geld in der Wirtschaft
- Geld schöpfen: nur der Ankauf der fahrenden Händler (Tages- und Aufenthaltsgrenze).
- Abflüsse:
  - Einliefergebühr und Provision ans Auktionshaus und an die Stadt.
  - Standgeld, Pacht und NPC-Lohn.
  - Kaution und Restmittel aus dem Wahlkampf.
  - Gebühren für Testament, Trauung, Scheidung, Hinterlegung, Druck und Abschrift.
  - Verfallene Rückgaben und erblose Nachlässe gehen an die Stadt.
- Alles andere läuft zwischen Spielern: Gebote, Marktkäufe, Spenden, Erbe.

## Teil 10: Installation, Selbsttest und Gesamtabnahme

### Bridge-Erweiterungen (rm_core_bridge 1.7)
- **Selbsttest** `rmcheck` (`server/selfcheck.lua`), in der Konsole und im Spiel mit `rm.admin`. Er liest nur und schreibt außer einem Audit-Eintrag nichts.
  - Bereiche: `plattform`, `ressourcen`, `datenbank`, `geheimnisse`, `items`, `rechte`, `abgaben`, `ace`.
  - Läuft einmal 90 s nach dem Start (`Config.SelfCheck`) und zeigt dann nur Warnungen und Fehler.
  - Export `RunSelfCheck(sections)` für eigene Werkzeuge.
- **Paketdaten** (`server/selfcheck_data.lua`): Reihenfolge, harte und weiche Abhängigkeiten, Migrationen, Abgabearten und Items je Modul. `tools/gen_selfcheck_data.lua` erzeugt sie aus dem Code, ein Test schlägt bei veralteten Daten fehl.
- **Siegel-Geheimnisse**: `RM.Crypto.CheckSecret` lehnt den Platzhalter der Vorlage, kopierte Beispiele mit spitzen Klammern, Wörter wie `secret`/`geheim`/`openssl`, zu kurze und eintönige Werte ab. Ein Test prüft, dass kein Siegel-Beispiel aus README und Doku gültig wäre. Bisher hätte ein Server mit unverändertem Platzhalter Siegel benutzt, die jeder mit der Vorlage nachrechnen kann. Abgelehnte Convars fallen auf den zufälligen Datenbankwert zurück und melden einen Fehler. Das gilt für Dokumente und Ballistik.

### Härtung bestehender Module
- Zehn Module (Teile 8 und 9: archives, fair_circus, elections, photography, events_rush, theater_boxing, auctions, tournaments, church_legacy, player_markets) prüfen jetzt das Ergebnis ihrer Migration. Scheitert sie, bleibt das Modul gesperrt (`not_ready`), statt ohne Tabellen bereit zu melden.
- Alle Lua-Dateien sind reines ASCII. Vorher enthielten fünf Dateien Gedankenstriche oder Umlaute, eine davon im Namensfilter von rm_government (jetzt als Bytes geschrieben).

### Dokumente
- [INSTALLATION.md](INSTALLATION.md): Voraussetzungen, Datenbank, Geheimnisse, Startreihenfolge, drei fxmanifest-Beispiele mit Beispiel-Erweiterung, Erster Start, Admin, bestehende Server, Update, Sicherung, Fehlerbehebung.
- [TESTPLAN_GESAMT.md](TESTPLAN_GESAMT.md): Selbsttest-Prüfungen, Rauchtest, Abläufe über mehrere Module, Exploit-Plan zu allen elf geforderten Themen mit Schutzstelle im Code, Last, Abnahme vor dem Live-Start.
- `server.cfg.example`: Reihenfolge nach Schichten, ACE-Vorlage, Hinweise zu Datenbank-Benutzer und Geheimnissen.

## Konventionen

| Thema | Regel |
|---|---|
| Autorität | Server entscheidet alles. Client sendet nur Absichten. Distanz, Job/Capability, Cooldown, Rate-Limit und Transaktion prüft der Server. |
| Geld | Ganzzahlige **Cent**. Keine Floats in Datenbank oder Logik. |
| Charakter | `cid` = VARCHAR(64)-String aus dem Framework. |
| SQL | `CREATE TABLE IF NOT EXISTS`, Migrationen versioniert (`rm_migrations`), Mehrschritt-Schreibvorgänge in `MySQL.transaction`. Keine `nil`-Löcher in Parametern (`''` + `NULLIF(?, '')`). |
| Callbacks | `RM.RegisterCallback('<ressource>:<name>', fn)` liefert `true, data` oder `false, grund`. Gründe sind Schlüssel, die NUI übersetzt sie. |
| State | GlobalState/State-Bags nur serverseitig setzen, nur bei Änderung. `rm_*`-Schlüssel sind gegen Manipulation geschützt (Zurücksetzen + Audit). |
| Loops | Kein Dauer-`Wait(0)` im Leerlauf. Abfragen im Intervall, `Wait(0)` nur solange etwas jeden Frame gezeichnet oder gesperrt werden muss. |
| NUI | Pergament/Messing/Leder, Rye + IM Fell English, Tastatur und Maus, ESC/Rücktaste schließen, Fokus wird immer zurückgegeben, Text nur per `textContent`. |
| Lager | Präfix `rm_`. Öffnen nur über `OpenStash` (Server prüft Abstand + Rechte). Client-Anfragen blockiert ein ox-Hook. |
| Audit | Alle sicherheitsrelevanten Aktionen über `RM.Audit(src, kategorie, aktion, daten, schwere)`. |

## Datenfluss (Beispiel: Lager der Sheriff-Waffenkammer)

1. `rm_law` registriert beim Start: `RM.Inventory.RegisterStash('sheriff_val_armory', { job = 'sheriff', cap = 'law.armory', coords = …, radius = 2.0 })`.
2. Eine ox_target-Zone zeigt die Option „Waffenkammer“. Die Gruppenanzeige ist nur Komfort auf dem Client.
3. Klick: `serverEvent = 'rm_core_bridge:openStash'` mit `stash = 'rm_sheriff_val_armory'`.
4. Server: Rate-Limit → Abstand → `HasJobCapability(src, 'law.armory', { job = 'sheriff', coords })` (Dienst, Zone, Rang, Suspendierung …) → einmalige Freigabe → `forceOpenInventory`.
5. Eine direkte Client-Anfrage `ox_inventory:openInventory('stash', 'rm_…')` scheitert am Hook. Der Versuch wird protokolliert.
