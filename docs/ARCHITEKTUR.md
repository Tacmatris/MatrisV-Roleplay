# Architektur – MatrisV Roleplay (RedM)

Kompakter Überblick über das Skriptpaket. Er gilt für alle 41 Module und wird mit jeder Etappe fortgeschrieben.

## Schichten

```
┌──────────────────────────────────────────────────────────────────────────┐
│ E  Gesellschaft & Events   housing, immersion, auctions, player_markets,   │
│                            elections, events_rush, fair_circus,            │
│                            theater_boxing, tournaments                     │
├──────────────────────────────────────────────────────────────────────────┤
│ D  Recht & Unterwelt       justice_crime, ballistics, aliases, gangs_turf, │
│                            smuggler_tunnels, laundering, convoys           │
├──────────────────────────────────────────────────────────────────────────┤
│ C  Berufe & Betriebe       shops, law, doctor, economy_jobs, blacksmith,   │
│                            hunting_tanning, stables, vet_breeding,         │
│                            wrangler, companions, railroad,                 │
│                            postal_stagecoach, steamboats, cartography,     │
│                            photography, saloon, church_legacy              │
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
3. `rm_core_bridge` → `rm_job_creator`
4. Schicht B → C → D → E (Reihenfolge innerhalb einer Schicht beliebig)

Vollständige Vorlage: [`server.cfg.example`](./server.cfg.example).

## Lieferetappen

| Teil | Inhalt | Status |
|---|---|---|
| 0/1 | Job-Creator, Core-Bridge, Datenbank, Inventar-Anbindung (ox_inventory), ox_target (RedM) | **fertig** |
| 2 | rm_shops, rm_law, rm_doctor (+ Bridge: signierte Dokumente, Dienste, NUI-Kit) | **fertig** |
| 3 | rm_economy_jobs, rm_banking, rm_government, rm_civil_licenses (+ Bridge: verwaltete Lager) | **fertig** |
| 4 | rm_stables, rm_vet_breeding, rm_wrangler, rm_companions (+ Bridge: Satteltaschen und Ladeflächen) | **fertig** |
| 5 | rm_justice_crime, rm_gangs_turf, rm_smuggler_tunnels, rm_laundering, rm_aliases, rm_ballistics | geplant |
| 6 | rm_housing, rm_blacksmith, rm_hunting_tanning, rm_immersion, rm_seasons | geplant |
| 7 | rm_railroad, rm_postal_stagecoach, rm_steamboats, rm_convoys, rm_cartography | geplant |
| 8 | rm_saloon, rm_theater_boxing, rm_fair_circus, rm_tournaments, rm_events_rush, rm_photography | geplant |
| 9 | rm_auctions, rm_player_markets, rm_elections, rm_church_legacy, rm_archives | geplant |
| 10 | Installations- und Testplan gesamt (fxmanifest-Beispiele, server.cfg, Exploit-Tests) | geplant |

Module einer späteren Etappe, die eine Schicht-B-Funktion früher brauchen (z. B. Shops mit Bankzahlung), binden sie weich über `RM.SafeExport` an.

## Basis-Bausteine

### rm_core_bridge
- **Framework-Adapter** `standalone`, `vorp`, `rsg` (`Config.Framework = 'auto'`). Mit dem ox_inventory-Port ist **VORP Pflicht**, weil der Port `vorp_core` voraussetzt.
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
