# MatrisV Roleplay – RedM-Skriptpaket

Modulares, serverautoritatives Skriptpaket für einen RedM-RP-Server: Lua 5.4, oxmysql, Western-NUI im Stil von 1889 (Pergament, Messing, Leder).

- Architektur, Schichten, Abhängigkeits- und Start-Reihenfolge: [`docs/ARCHITEKTUR.md`](docs/ARCHITEKTUR.md)
- **Installation** Schritt für Schritt, fxmanifest-Beispiele, Fehlerbehebung: [`docs/INSTALLATION.md`](docs/INSTALLATION.md)
- server.cfg-Vorlage: [`docs/server.cfg.example`](docs/server.cfg.example)
- **VORP**: was von VORP bleibt, was raus muss, Umstieg eines bestehenden VORP-Servers: [`docs/VORP.md`](docs/VORP.md)
- **Gesamt-Testplan** mit Selbsttest, Rauchtest, Abläufen über mehrere Module und dem Exploit-Plan zu allen elf Themen: [`docs/TESTPLAN_GESAMT.md`](docs/TESTPLAN_GESAMT.md)
- Testpläne je Teil mit Exploit-Tests: [Teil 0/1](docs/TESTPLAN_TEIL1.md), [Teil 2](docs/TESTPLAN_TEIL2.md), [Teil 3](docs/TESTPLAN_TEIL3.md), [Teil 4](docs/TESTPLAN_TEIL4.md), [Teil 5](docs/TESTPLAN_TEIL5.md), [Teil 6](docs/TESTPLAN_TEIL6.md), [Teil 7](docs/TESTPLAN_TEIL7.md), [Teil 8](docs/TESTPLAN_TEIL8.md), [Teil 9](docs/TESTPLAN_TEIL9.md)
- Interaktive Vorschau aller Spiel-Oberflächen im Browser: [`docs/ui-preview/index.html`](docs/ui-preview/index.html) (siehe unten)

## Stand: Teil 10 – Paket vollständig

| Ressource | Ordner | Inhalt |
|---|---|---|
| `rm_core_bridge` | `resources/[rm]/` | Framework-Bridge (VORP/RSG/Standalone), Sicherheits-Lib, Migrationen, Geld, Stadtkassen, Wetter/Saison, Audit, Wett-Treuhand, **ox_inventory-Adapter**, Installations-Selbsttest `rmcheck` |
| `rm_job_creator` | `resources/[rm]/` | Single Source of Truth für alle Berufe: Capabilities, Ränge, Dienst, Gehalt, Gegenzeichnung, Delegation, Quoten, Admin-Editor (NUI) |
| `rm_shops` | `resources/[rm]/` | Läden (NPC und Betrieb): serverseitige Preise, Bestand, Steuer an die Stadtkasse, Rezeptpflicht über signierte Rezepte, Ankauf, Großhandel, Kassenbuch |
| `rm_law` | `resources/[rm]/` | Sheriff & Marshal: Fesseln, Abführen, Durchsuchen (Zustimmung/Beschluss/Gegenzeichnung), Papiere prüfen, Bußgelder, Fahndung, Haftbefehle, Kopfgelder, Haft, Aufgebot, Dienstausrüstung |
| `rm_doctor` | `resources/[rm]/` | Doktor & Medizin: Verletzungen, Behandlung/Operation, Wiederbelebung, Schalter-Arzt, Rezepte, Atteste, Rechnungen, Totenschein, Obduktion, Quarantäne |
| `rm_banking` | `resources/[rm]/` | Bank: Girokonten, Gemeinschaftskonten, Überweisungen, Schecks, Kredite aus der Bankreserve, Schliessfächer, Tresore mit Gegenzeichnung, Kontosperre, Zinsen |
| `rm_government` | `resources/[rm]/` | Behörde: Steuern (Umsatz, Lohn, Handel) mit Änderungsregeln, Preisdeckel, Gewerbescheine, Steuerschulden, Haushalt, Amtsblatt |
| `rm_civil_licenses` | `resources/[rm]/` | Scheine & Ausweise (fälschungssicher), Prüfungen, Geräteverleih, Imkerei, Kräuterbeete, Wäscherei, Sammler, Stadtführungen, Einstiegsjobs, Sanitätsdienst |
| `rm_economy_jobs` | `resources/[rm]/` | Wirtschaft & Berufe: Holz, Erz, Felder, Sägewerk/Schmelze/Mühle, Warenbörse mit Kursen, Aufträge mit Treuhand, Lieferverträge, Betriebs- und Frachtlager |
| `rm_stables` | `resources/[rm]/` | Pferde & Wagen: Kauf, Pflege und Bindung, Satteltaschen/Ladeflächen nur für Besitzer, Brandzeichen, Papiere, Umstellen, Handel (Spieler, NPC, Stall-Bestand), Dienst-Fuhrpark |
| `rm_vet_breeding` | `resources/[rm]/` | Tierarzt: Untersuchen, Behandeln (Pferd und Hund), Rechnungen, Praxis-Tierarzt, Hengst legen, Deckschein mit zwei Zustimmungen, Trächtigkeit, Fohlen mit Vererbung |
| `rm_wrangler` | `resources/[rm]/` | Wildpferde-Fänger: Wildherden (Server vergibt jeden Spawn), Einfangen mit Lasso und Halfter, Koppeln, Zureiten, Verkauf an Händler/Stall, Übernahme |
| `rm_companions` | `resources/[rm]/` | Begleithunde: Kauf, Pflege, Ausbildung mit freigeschalteten Befehlen, Handel, Bewusstlosigkeit, Spürhund (K9) mit Fährte für das Gesetz |
| `rm_ballistics` | `resources/[rm]/` | Waffenregister, Spuren (Hülsen, Projektile) mit serverseitigem Riefenbild, Beweisbeutel, Labor (Auswertung, Vergleich, Testschuss), weggefeilte Nummern |
| `rm_aliases` | `resources/[rm]/` | Rufzeichen und Maske, Ruchlosigkeit nach Regionen, Kopfgeld mit Treuhand aus der Staatskasse, Auslieferung, Demaskieren, Steckbriefe |
| `rm_justice_crime` | `resources/[rm]/` | Gericht: Anklage, Ladung, Verteidigung, Kaution, Urteil im Strafrahmen, in Abwesenheit, Begnadigung mit Gegenzeichnung; Laden- und Banküberfall |
| `rm_gangs_turf` | `resources/[rm]/` | Banden-Reviere: Einfluss aus Anwesenheit, Beanspruchen, Revierkrieg, Schutzverträge Kasse zu Kasse, Erpressung von Läden |
| `rm_laundering` | `resources/[rm]/` | Briefkastenfirmen, Geldwäsche mit Gebühr, Steuer und Reifezeit, Verdacht, Betriebsprüfung mit Beschlagnahme |
| `rm_smuggler_tunnels` | `resources/[rm]/` | Geheimgänge (Lage nur serverseitig), Freilegen, Schlüssel, Verschleiß, Tunnelsuche und Versiegeln durch das Gesetz, Schmuggelfahrten |
| `rm_seasons` | `resources/[rm]/` | Kalender und Jahreszeiten, Preis- und Ertragsfaktoren, Ereignisse (Dürre, Frost …), Stadtbedarf mit Lieferung an die Stadtlager, Almanach |
| `rm_housing` | `resources/[rm]/` | Immobilien: Grundbuchamt, Kauf, Pacht, Untermiete, Miete mit Räumung, Grundsteuer und Zwangsversteigerung, Schlüssel, Türen, Hauslager mit Ausbau, Einbruch, Durchsuchung |
| `rm_blacksmith` | `resources/[rm]/` | Schmiede: Esse mit Brennstoff, Rezepte mit Qualität, Reparatur, Hufbeschlag mit Verschleiß, Bestellungen mit Treuhand, Rechnungen, Großhändler-Ankauf |
| `rm_hunting_tanning` | `resources/[rm]/` | Jagd: serverseitig geprüftes Häuten, Schonzeit und Quoten, Wilderei, private Fallen, Gerberei, Metzger, Pelzhändler mit Marktsättigung, Hehler, Wildhut |
| `rm_immersion` | `resources/[rm]/` | Alltag: /me, /do, Würfel, Bekanntschaften und Namen, Emotes allein und zu zweit, Beschreibung, Hygiene und Badehaus, Lagerfeuer, Kochen, Kälte |
| `rm_railroad` | `resources/[rm]/` | Eisenbahn: Fahrkarten mit Umstieg und Klassen, Schnellreise, Spielerzüge, Fracht in Treuhand mit Frachtbrief, Schaffner, Stellwerk, Zugüberfall |
| `rm_postal_stagecoach` | `resources/[rm]/` | Post: Postfächer, Briefe mit Poststempel, Eilbote, Telegramme, Pakete, Postbote, Postkutsche mit Postsack und Fahrscheinen, Abschrift mit Gegenzeichnung |
| `rm_steamboats` | `resources/[rm]/` | Flussdampfer: Dampferkarten, Kapitäne mit eigenem Boot, Fahrgeld, Hafenhandel mit Ein- und Ausfuhr, Zollsatz, Hafenbuch |
| `rm_convoys` | `resources/[rm]/` | Trecks: Wagenzüge mit eigenen Wagen und Begleitreitern, Wegpunkte, Achsbruch, Furt, Unwetter, Hinterhalt, Lohn am Ziel, Überfall, Hehler |
| `rm_cartography` | `resources/[rm]/` | Kartografie: Erkundungsraster je Charakter, Landmarken mit Erstentdecker, Meilensteine, Entdeckerbuch mit Skizzenkarte, Karten zeichnen und studieren |
| `rm_saloon` | `resources/[rm]/` | Saloon: Ausschank mit Bedienung oder NPC-Wirt, Lager und Preise, Trinkgeld, Kassenbuch, Siebzehn und Vier, Five Card Draw mit Rake |
| `rm_theater_boxing` | `resources/[rm]/` | Theater: Spielplan, gesiegelte Eintrittskarten, Einlass, Gage, Bewertung; Boxclub: Ansetzung mit Zustimmung, Ringrichter, Totalisator, Elo-Rangliste |
| `rm_fair_circus` | `resources/[rm]/` | Wanderjahrmarkt: Tagespass, serverseitig nachgerechnete Schießbude und Hau den Lukas, Preisbude, Tombola, Manege mit Prämie, Weiterzug |
| `rm_tournaments` | `resources/[rm]/` | Turniere: Rennen mit Kontrollpunkten und Zielschießen, Startgeld-Treuhand, Siegwetten, Preisaufteilung, Kampfrichter, Ranglisten |
| `rm_events_rush` | `resources/[rm]/` | Rausch-Ereignisse: Gold, Silber, Kupfer, Edelsteine mit gemeinsamem Vorrat, Claims, Fundstellen, Probieramt mit Marktsättigung |
| `rm_photography` | `resources/[rm]/` | Fotografie & Zeitung: Kamera mit serverseitigen Motiven, Dunkelkammer, Portraits, Presseausweise, Zeitungsausgaben mit Fotos, Zeitungsstände |
| `rm_auctions` | `resources/[rm]/` | Auktionshäuser: Einlieferung, Gebote in Treuhand mit Sniping-Schutz, Saal-Auktion mit Auktionator, Provision und Abgabe, fahrende Händler mit festem Reiseplan |
| `rm_player_markets` | `resources/[rm]/` | Aufstellbare Marktstände: Marktplätze und Marktschein, Sperrzonen (Gleise, Banken, Gefängnis), Ware und Preise, Kasse oder NPC-Verkäufer, Live-Blips, Räumung |
| `rm_elections` | `resources/[rm]/` | Wahlen: Kandidatur mit Kaution und Unterstützern, öffentliche Spenden, Plakate, geheime Abstimmung, Auszählung mit Gegenzeichnung, Stichwahl, Amtsantritt |
| `rm_church_legacy` | `resources/[rm]/` | Kirche & Nachlass: Testament mit Beglaubigung, Depot, Todeserklärung, Erbfolge (Konto, Depot, Häuser, Archiv), Trauung und Scheidung, Friedhof |
| `rm_archives` | `resources/[rm]/` | Staatsarchiv: Register mit Suche, versiegelte Akten, Tagebücher, Memoiren-Druck, Hinterlegung, Echtheitsprüfung, beglaubigte Abschriften |
| `ox_target` | `resources/[ox]/` | Ziel-/Interaktionssystem für RedM mit der ox_target-API, 1889-Oberfläche |
| `ox_inventory` | `resources/[ox]/` | RedM/VORP-Port (bereitgestellt; nur `data/items.lua` um die RM-Items ergänzt) |
| `ox_lib`, `require` | `resources/[ox]/` | Bereitgestellt, unverändert übernommen |

Es gibt **kein eigenes RM-Inventar**. Alle Module sprechen ox_inventory ausschließlich über den Adapter der Bridge an (`RM.Inventory.*`). Der Adapter validiert jede Eingabe, sperrt Währungs-Items und erzwingt Lager-Zugriffe serverseitig.

Alle Etappen (Teil 0 bis 10) sind geliefert. Teil 10 bringt die [Installationsanleitung](docs/INSTALLATION.md), den [Gesamt-Testplan](docs/TESTPLAN_GESAMT.md), die server.cfg-Vorlage nach Schichten und den Selbsttest `rmcheck`. Im Spiel ist das Paket noch nicht getestet, die Abnahme beschreibt der Gesamt-Testplan.

## Schnellstart

Ausführlich: [`docs/INSTALLATION.md`](docs/INSTALLATION.md).

1. Voraussetzungen: RedM-Server (Build 6116 oder neuer) mit OneSync, MySQL ≥ 8.0.16 oder MariaDB ≥ 10.2 (wegen `CHECK`-Bedingungen), `oxmysql`, `vorp_core` 3.4 samt VORP-Basis (ohne `vorp_inventory`). Welche VORP-Skripte bleiben und welche raus müssen, steht in [`docs/VORP.md`](docs/VORP.md).
2. Datenbank mit `utf8mb4` und eigenem Benutzer (nicht `root`) anlegen.
3. `resources/[ox]` und `resources/[rm]` in den Server-`resources`-Ordner kopieren.
4. `server.cfg` nach [`docs/server.cfg.example`](docs/server.cfg.example) ergänzen. Die Reihenfolge ist wichtig. Zwei Siegel-Geheimnisse mit `openssl rand -hex 32` erzeugen und setzen (siehe unten).
5. Starten. Tabellen und Presets legen sich beim ersten Start selbst an (`CREATE TABLE IF NOT EXISTS`, versionierte Migrationen). Nach 90 Sekunden meldet der Selbsttest in der Konsole, was noch fehlt.
6. In der Konsole `rmcheck voll` lesen: Ziel sind 0 Fehler und 0 Warnungen.
7. Im Spiel als Admin `/jobadmin` öffnen, Berufe prüfen und anpassen.

Befehle: `/beruf`, `/dienst`, `/leitung [job]`, `/gegenzeichnen`, `/jobadmin`. Zielen mit **Alt**.
Teil 2: `/akte`, `/bussgeld`, `/fesseln`, `/abfuehren`, `/durchsuchen [1|2] [ohne]`, `/papiere`, `/sheriff [Text]` · `/patient`, `/verletzungen`, `/arztrechnung`, `/arzt [Text]`.
Teil 3: `/bank` (in einer Filiale), `/amtsblatt`, `/scheine`, `/amt`, `/auftrag_abbrechen`, `/fuehrung_verlassen`, `/boerse`.
Teil 4: `/pferd`, `/pferdweg`, `/brandzeichen` · `/untersuchen` · `/halfter`, `/abliefern`, `/loslassen` · `/hund`, `/hundweg`, `/fuss`, `/sitz`, `/bleib`, `/wache`, `/k9`, `/k9weg`, `/faehrte`.
Teil 5: `/spuren`, `/verwischen`, `/projektil`, `/feilen` · `/rufzeichen`, `/maske`, `/fahndungsbuch`, `/demaskieren`, `/kopfgeld` · `/gericht`, `/ueberfall` · `/revier`, `/schutzgeld` · `/firma` · `/tunnel`, `/tunnelsuche`.
Teil 6: `/almanach`, `/saisonereignis` (Admin) · `/haus` · `/haeuten`, `/fallen`, `/wildkontrolle` · `/rp`, `/me`, `/do`, `/wuerfeln`, `/muenze`, `/vorstellen`, `/namen`, `/beschreibung`, `/ansehen`, `/lagerfeuer`, `/stopp`.
Teil 7: `/fahrplan`, `/zug` · `/briefe` · `/dampfer` · `/treck` · `/entdeckerbuch`. Im Führerstand: **R** schneller, **B** langsamer, **X** halten, **U** Fahrtrichtung.
Teil 8: `/turnier` · `/claim`, `/rausch` (Admin) · `/kamera [Bildunterschrift]`, `/fotos`, `/zeitung`. Saloon, Theater, Boxclub und Jahrmarkt laufen über die Punkte vor Ort.
Teil 9: `/auktionen` · `/wahlen` · `/todesfeststellung [id]` (Doktor) · `legacy_declare`, `legacy_revoke` (Admin bzw. Konsole). Marktstände über das Item `market_stall_kit`, Tagebücher und Memoiren über das Item.
Teil 10: `rmcheck [voll] [bereich …]` in der Konsole bzw. `/rmcheck` mit `rm.admin` (Ausgabe in F8). Bereiche: `plattform`, `ressourcen`, `datenbank`, `geheimnisse`, `items`, `rechte`, `abgaben`, `ace`.
VORP-Umstieg (nur Konsole): `rmvorpjobs [import]` übernimmt alte VORP-Jobs in den Job-Creator, `rmvorpbank [import]` zahlt Guthaben aus `vorp_banking` als Bargeld aus, `convertinventory vorp` übernimmt die Inventare. Ohne `import` zeigen beide RM-Befehle nur die Vorschau.
Die meisten Handlungen laufen über Prompts bzw. ox_target an den Schaltern, Ställen, Koppeln, Zwingern, Schmieden, Gerbereien, Haustüren, Bahnsteigen, Postämtern, Anlegern, Treckbüros, Zeichentischen, Tresen, Spieltischen, Theaterkassen, Ringen, Jahrmarktsbuden, Verbandsbrettern, Fundstellen, Probierämtern, Fotostudios, Zeitungsständen, Auktionstheken, Marktständen, Wahllokalen, Kirchenpulten, Gräbern, Archiven und am Tier.

Alle Koordinaten, Wegpunkte, Tür-Hashes, Zug-Konfigurationen, Modelle, Szenario- und Animationsnamen und Blip-Sprites in den `config.lua` sind Richtwerte und müssen auf der eigenen Karte geprüft werden. Für die Jagd muss das native Häuten des Spiels abgeschaltet sein.

Wichtig: In der `server.cfg` `set rm_document_secret "<Ausgabe von openssl rand -hex 32>"` setzen. Der Platzhalter aus der Vorlage und schwache Werte werden abgelehnt. Damit werden Rezepte, Quittungen, Bescheide, Scheine, Tierpapiere, Urteile, Firmenurkunden, Fahrkarten, Frachtbriefe, Landkarten, Eintrittskarten, Lose, Fotografien, Presseausweise, Zeitungen, Testamente, Toten- und Heiratsurkunden, Ernennungsurkunden und beglaubigte Abschriften gesiegelt. Für die Ballistik zusätzlich `set rm_ballistics_secret "<zweiter, anderer Wert>"` (Riefenbild-Kennungen). Beide gehören nie ins Repository. Ein späterer Wechsel macht alle bisherigen Siegel ungültig.

Bestehende Server: Neue Berufe (Teil 5: `court`; Teil 6: `land_office`, `tannery`; Teil 7: `railroad`, `postal`, `steamboat_line`, `trail_company`; Teil 8: `saloon_valentine`, `theater_saint_denis`, `boxing_club`, `traveling_fair`, `tournament_league`, `newspaper`; Teil 9: `parish`, `election_board`, `state_archive`) und neue Rivalitätsquoten (Teil 6: `burglary`; Teil 7: `convoy_raid`) legt der Job-Creator selbst an. Neue Rechte für schon vorhandene Berufe trägt der Admin im Editor nach, siehe [ARCHITEKTUR.md](docs/ARCHITEKTUR.md#teil-5-recht-und-unterwelt) und für Teil 6 `hunt.warden` bei Sheriff und Marshal ([Teil 6](docs/ARCHITEKTUR.md#teil-6-jahreszeiten-immobilien-handwerk-und-alltag)), für Teil 9 `market.inspect` beim Sheriff und `archive.write_official` bei der Amtsstube des Bürgermeisters ([Teil 9](docs/ARCHITEKTUR.md#teil-9-handel-bürgerleben-und-gedächtnis-der-stadt)). Die vollständige Liste steht in [INSTALLATION.md](docs/INSTALLATION.md#bestehende-server), `rmcheck rechte` zeigt jedes fehlende Recht.

## Tests

```bash
lua5.4 tests/run_all.lua
```

Die Tests laufen mit Standard-Lua und einem CFX-Stub, ohne Spiel. Sie decken Lib, YAML, Job-Creator, Inventar-Adapter, ox_target-Logik, signierte Dokumente sowie die Logik und Konfiguration von Shops, Law, Doctor, Banking, Government, Civil Licenses, Economy Jobs, Stables, Vet & Breeding, Wrangler und Companions sowie die sechs Module aus Teil 5, je fünf aus Teil 6 und 7, die sechs aus Teil 8 und die fünf aus Teil 9 ab. Teil 10 prüft das Paket als Ganzes: Selbsttest auf einem simulierten Server, Manifeste, Startreihenfolge, Migrationen, Siegel-Geheimnisse, Doku-Links und die Schutzstellen des Gesamt-Testplans. `tests/test_vorp.lua` stellt `vorp_core` 3.4 nach (Gutschriften an abwesende Charaktere, Job-Wächter, Bankübernahme). Stand: 1771 Prüfungen.

Nach Änderungen an Modulen die Daten des Selbsttests neu erzeugen, sonst schlägt ein Test fehl:

```bash
lua5.4 tools/gen_selfcheck_data.lua
```

## Oberflächen-Vorschau (NUI)

`docs/ui-preview/` enthält für jede Spiel-Oberfläche eine eigenständige HTML-Datei, die ohne Spiel im Browser läuft (Doppelklick genügt). Sie enthält den echten HTML-, CSS- und JS-Code der Ressource. Nachgestellt werden nur das Spiel (Nachrichten an die NUI) und die Server-Antworten (`rm:call`):

- Die Leiste unten links öffnet Ansichten mit Beispieldaten, löst Spielereignisse aus (Fortschritt, Angebote, Skill-Check) und erzwingt Server-Fehler.
- Sie zeigt außerdem jeden Aufruf der Oberfläche und ob ESC den Fokus freigibt.
- Die Daten des Job-Creators (Capability-Katalog, Vorlagen, Zonen, Abteilungen) werden aus den echten Lua-Dateien erzeugt.

```bash
node tools/nui-preview/build.js            # alle Vorschauen neu bauen
node tools/nui-preview/check.js            # jede Ansicht, jeden Reiter und jedes Ereignis im Headless-Chromium durchklicken
```

Beispieldaten liegen in `tools/nui-preview/mocks/<ressource>.js`. Die Vorschau ersetzt keinen Test im Spiel: Natives, Prompts, Kamera und echte Datenbankantworten sind nicht enthalten.

## Lizenzen

- Eigener Code (`resources/[rm]`, `resources/[ox]/ox_target`, `tests`, `docs`): siehe [`LICENSE`](LICENSE).
- `ox_inventory` (GPL-3.0), `ox_lib` (LGPL-3.0) und `require` (MPL-2.0) behalten ihre eigenen Lizenzen. Diese liegen jeweils im Ressourcenordner.
- Schriften Rye und IM Fell English (SIL OFL 1.1), Font Awesome Free (OFL/MIT/CC BY 4.0).
