# MatrisV Roleplay – RedM-Skriptpaket

Modulares, serverautoritatives Skriptpaket für einen RedM-RP-Server: Lua 5.4, oxmysql, Western-NUI im Stil von 1889 (Pergament, Messing, Leder).

- Architektur, Schichten, Abhängigkeits- und Start-Reihenfolge: [`docs/ARCHITEKTUR.md`](docs/ARCHITEKTUR.md)
- server.cfg-Vorlage: [`docs/server.cfg.example`](docs/server.cfg.example)
- Testplan mit Exploit-Tests (Teil 0/1): [`docs/TESTPLAN_TEIL1.md`](docs/TESTPLAN_TEIL1.md)

## Stand: Teil 0/1

| Ressource | Ordner | Inhalt |
|---|---|---|
| `rm_core_bridge` | `resources/[rm]/` | Framework-Bridge (VORP/RSG/Standalone), Sicherheits-Lib, Migrationen, Geld, Stadtkassen, Wetter/Saison, Audit, **ox_inventory-Adapter** |
| `rm_job_creator` | `resources/[rm]/` | Single Source of Truth für alle Berufe: Capabilities, Ränge, Dienst, Gehalt, Gegenzeichnung, Delegation, Quoten, Admin-Editor (NUI) |
| `ox_target` | `resources/[ox]/` | Ziel-/Interaktionssystem für RedM mit der ox_target-API, 1889-Oberfläche |
| `ox_inventory` | `resources/[ox]/` | RedM/VORP-Port (bereitgestellt, unverändert übernommen) |
| `ox_lib`, `require` | `resources/[ox]/` | Bereitgestellt, unverändert übernommen |

Es gibt **kein eigenes RM-Inventar**. Alle Module sprechen ox_inventory ausschließlich über den Adapter der Bridge an (`RM.Inventory.*`). Der Adapter validiert jede Eingabe, sperrt Währungs-Items und erzwingt Lager-Zugriffe serverseitig.

Die nächste Etappe ist **Teil 2: rm_shops, rm_law, rm_doctor**.

## Schnellstart

1. Voraussetzungen: RedM-Server mit OneSync, MySQL/MariaDB, `oxmysql`, `vorp_core` samt VORP-Basis (ohne `vorp_inventory`).
2. `resources/[ox]` und `resources/[rm]` in den Server-`resources`-Ordner kopieren.
3. `server.cfg` nach [`docs/server.cfg.example`](docs/server.cfg.example) ergänzen. Die Reihenfolge ist wichtig.
4. Starten. Tabellen und Presets legen sich beim ersten Start selbst an (`CREATE TABLE IF NOT EXISTS`, versionierte Migrationen).
5. Im Spiel als Admin `/jobadmin` öffnen, Berufe prüfen und anpassen.

Befehle: `/beruf`, `/dienst`, `/leitung [job]`, `/gegenzeichnen`, `/jobadmin`. Zielen mit **Alt**.

## Tests

```bash
lua5.4 tests/run_all.lua
```

Die Tests laufen mit Standard-Lua und einem CFX-Stub, ohne Spiel. Sie decken Lib, YAML, Job-Creator, Inventar-Adapter und ox_target-Logik ab.

## Lizenzen

- Eigener Code (`resources/[rm]`, `resources/[ox]/ox_target`, `tests`, `docs`): siehe [`LICENSE`](LICENSE).
- `ox_inventory` (GPL-3.0), `ox_lib` (LGPL-3.0) und `require` (MPL-2.0) behalten ihre eigenen Lizenzen. Diese liegen jeweils im Ressourcenordner.
- Schriften Rye und IM Fell English (SIL OFL 1.1), Font Awesome Free (OFL/MIT/CC BY 4.0).
