# MatrisV Roleplay – RedM-Skriptpaket

Modulares, serverautoritatives Skriptpaket für einen RedM-RP-Server: Lua 5.4, oxmysql, Western-NUI im Stil von 1889 (Pergament, Messing, Leder).

- Architektur, Schichten, Abhängigkeits- und Start-Reihenfolge: [`docs/ARCHITEKTUR.md`](docs/ARCHITEKTUR.md)
- server.cfg-Vorlage: [`docs/server.cfg.example`](docs/server.cfg.example)
- Testplan mit Exploit-Tests: [Teil 0/1](docs/TESTPLAN_TEIL1.md), [Teil 2](docs/TESTPLAN_TEIL2.md), [Teil 3](docs/TESTPLAN_TEIL3.md), [Teil 4](docs/TESTPLAN_TEIL4.md)
- Interaktive Vorschau aller Spiel-Oberflächen im Browser: [`docs/ui-preview/index.html`](docs/ui-preview/index.html) (siehe unten)

## Stand: Teil 4

| Ressource | Ordner | Inhalt |
|---|---|---|
| `rm_core_bridge` | `resources/[rm]/` | Framework-Bridge (VORP/RSG/Standalone), Sicherheits-Lib, Migrationen, Geld, Stadtkassen, Wetter/Saison, Audit, **ox_inventory-Adapter** |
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
| `ox_target` | `resources/[ox]/` | Ziel-/Interaktionssystem für RedM mit der ox_target-API, 1889-Oberfläche |
| `ox_inventory` | `resources/[ox]/` | RedM/VORP-Port (bereitgestellt; nur `data/items.lua` um die RM-Items ergänzt) |
| `ox_lib`, `require` | `resources/[ox]/` | Bereitgestellt, unverändert übernommen |

Es gibt **kein eigenes RM-Inventar**. Alle Module sprechen ox_inventory ausschließlich über den Adapter der Bridge an (`RM.Inventory.*`). Der Adapter validiert jede Eingabe, sperrt Währungs-Items und erzwingt Lager-Zugriffe serverseitig.

Die nächste Etappe ist **Teil 5: rm_justice_crime, rm_gangs_turf, rm_smuggler_tunnels, rm_laundering, rm_aliases, rm_ballistics**.

## Schnellstart

1. Voraussetzungen: RedM-Server mit OneSync, MySQL ≥ 8.0.16 oder MariaDB ≥ 10.2 (wegen `CHECK`-Bedingungen), `oxmysql`, `vorp_core` samt VORP-Basis (ohne `vorp_inventory`).
2. `resources/[ox]` und `resources/[rm]` in den Server-`resources`-Ordner kopieren.
3. `server.cfg` nach [`docs/server.cfg.example`](docs/server.cfg.example) ergänzen. Die Reihenfolge ist wichtig.
4. Starten. Tabellen und Presets legen sich beim ersten Start selbst an (`CREATE TABLE IF NOT EXISTS`, versionierte Migrationen).
5. Im Spiel als Admin `/jobadmin` öffnen, Berufe prüfen und anpassen.

Befehle: `/beruf`, `/dienst`, `/leitung [job]`, `/gegenzeichnen`, `/jobadmin`. Zielen mit **Alt**.
Teil 2: `/akte`, `/bussgeld`, `/fesseln`, `/abfuehren`, `/durchsuchen [1|2] [ohne]`, `/papiere`, `/sheriff [Text]` · `/patient`, `/verletzungen`, `/arztrechnung`, `/arzt [Text]`.
Teil 3: `/bank` (in einer Filiale), `/amtsblatt`, `/scheine`, `/amt`, `/auftrag_abbrechen`, `/fuehrung_verlassen`, `/boerse`.
Teil 4: `/pferd`, `/pferdweg`, `/brandzeichen` · `/untersuchen` · `/halfter`, `/abliefern`, `/loslassen` · `/hund`, `/hundweg`, `/fuss`, `/sitz`, `/bleib`, `/wache`, `/k9`, `/k9weg`, `/faehrte`.
Die meisten Handlungen laufen über Prompts bzw. ox_target an den Schaltern, Ställen, Koppeln, Zwingern und am Tier.

Alle Koordinaten, Szenario-Namen und Blip-Sprites in den `config.lua` sind Richtwerte und müssen auf der eigenen Karte geprüft werden.

Wichtig: In der `server.cfg` `set rm_document_secret "<mind. 32 zufällige Zeichen>"` setzen. Damit werden Rezepte, Quittungen, Bescheide, Scheine und Tierpapiere gesiegelt.

## Tests

```bash
lua5.4 tests/run_all.lua
```

Die Tests laufen mit Standard-Lua und einem CFX-Stub, ohne Spiel. Sie decken Lib, YAML, Job-Creator, Inventar-Adapter, ox_target-Logik, signierte Dokumente sowie die Logik und Konfiguration von Shops, Law, Doctor, Banking, Government, Civil Licenses, Economy Jobs, Stables, Vet & Breeding, Wrangler und Companions ab (Stand: 1107 Prüfungen).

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
