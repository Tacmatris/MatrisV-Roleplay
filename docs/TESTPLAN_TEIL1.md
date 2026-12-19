# Testplan Teil 0/1 – Bridge, Job-Creator, Inventar-Anbindung, ox_target

Ziel: Jede Aktion, die Geld, Items, Jobs oder Rechte verändert, muss serverseitig geprüft sein. Ein manipulierter Client darf nichts erreichen, was das normale UI nicht erlaubt.

## 1. Automatische Tests (ohne Spiel)

```bash
lua5.4 tests/run_all.lua
```

| Suite | Inhalt |
|---|---|
| `test_lib` | SHA-256/HMAC, Validatoren, Geldformat, SQL-Splitter, kanonisches JSON, Geometrie/Regionen, Rate-Limit |
| `test_yaml` | YAML-Roundtrip der Presets, Randfälle |
| `test_jobs` | Normalisierung/Sanitisierung, Presets ohne Konflikte, Konflikt-Erkennung, Capability-Engine (Zonen, Limits, Quoten, Gegenzeichnung, Eskalation, Immunität, Dienst/Undercover/Suspendierung, Delegation), Doppeljob-Matrix |
| `test_inventory` | ox-Adapter gegen gefälschtes ox_inventory: Validierung, Geld-Sperre, Lager-Zugriff, Hooks gegen Client-Anfragen, Freigabe-Ablauf, Rate-Limit, Durchsuchen/Raub, Transfer-Audit |
| `test_target` | Zonen (Kugel, gedrehte Box, konkaves Polygon), Optionen, Gruppen, Items, Menüs |

Zusätzlich: `luac5.4 -p` auf alle Lua-Dateien und `node --check` auf alle NUI-Skripte. Die NUIs wurden im Headless-Browser mit gestubbten Callbacks durchgeklickt.

## 2. Vorbereitung im Spiel

- Testserver mit `server.cfg.example`, leere Datenbank, zwei Testkonten **A** (Admin, `rm.admin`) und **B** (normaler Spieler).
- Ein Executor/Konsole für Client-Lua (oder `TriggerServerEvent` per Testressource), um manipulierte Anfragen zu senden.
- Serverkonsole offen: Audit-Einträge ab Schwere 2 erscheinen dort, alles andere in `rm_audit_log`.

## 3. Funktionstests

| ID | Schritt | Erwartung |
|---|---|---|
| F1 | Server starten | Migrationen laufen einmal, Presets/Departments/Zonen werden angelegt, keine Fehler. `GlobalState.rm_bridge_ready` und `rm_jobs_ready` sind gesetzt. |
| F2 | A: `/jobadmin` → Sheriff-Preset öffnen, Capability ändern, Strg+S | Konfliktanzeige aktualisiert sich live, Speichern legt eine Version an, Rollback funktioniert. |
| F3 | A stellt B als Sheriff (Rang 0) ein | B sieht das Angebot (J/ESC), nach Annahme `/beruf` zeigt den Beruf. VORP-Job von B ist `sheriff` (Spiegelung). |
| F4 | B: `/dienst` mehrfach | Umschalten mit Cooldown, State-Bag `rm_job.onDuty` folgt. |
| F5 | ox_target: Alt halten, auf Pferd zielen, Linksklick | Auge leuchtet, Liste erscheint, Linksklick gibt Maus frei, Satteltaschen öffnen sich. ESC, Rechtsklick und Rücktaste schließen. Danach liegt kein NUI-Fokus mehr. |
| F6 | ox_target-Untermenü (Option mit `openMenu`) | Rücktaste geht eine Ebene zurück, ESC schließt ganz. |
| F7 | Lager `rm_…` per ox_target-Option öffnen (im Radius, mit Recht) | Lager öffnet sich, Audit `stash_open`. |
| F8 | Sheriff im Dienst durchsucht B (`OpenPlayerInventory`) | Inventar öffnet sich, Audit `player_search`. |

## 4. Exploit-Tests (manipulierter Client)

### Bridge und Callbacks

| ID | Angriff | Erwartung |
|---|---|---|
| X1 | `TriggerServerEvent('rm:cb:rm_job_creator:bossSetGrade', 1, 'sheriff', '<eigene cid>', 9)` als B ohne Leitungsrecht | Antwort `false, no_permission` bzw. Capability-Grund. Rang unverändert. |
| X2 | Dieselbe Anfrage 50× pro Sekunde | Ab Grenze `rate_limited`. Nach 5 Verstößen Audit `rate_limit_abuse`. |
| X3 | `rm:cb:rm_job_creator:adminSaveJob` als B | `no_permission`, Audit `admin_callback_denied` (Schwere 2). |
| X4 | NUI-Proxy `rm:call` mit fremdem Präfix (z. B. `rm_core_bridge:…` aus der Job-Creator-NUI) | Abgelehnt, nur eigenes Präfix erlaubt. |
| X5 | Client setzt `LocalPlayer.state:set('rm_job', {name='marshal', grade=9}, true)` | Server setzt den Wert zurück, Audit `statebag_tamper` (Schwere 3). |
| X6 | Callback-Argumente mit `NaN`, `1e309`, negativen Zahlen, Brüchen, 10 kB langen Strings, Tabellen statt Strings | Validatoren lehnen ab (`invalid_input`), kein Lua-Fehler. |

### Job-Creator

| ID | Angriff | Erwartung |
|---|---|---|
| J1 | Eigene Beförderung oder Rang über dem eigenen Rang vergeben | `self_promotion` bzw. `grade_too_high`. Leitung ändert nur unterhalb des eigenen Rangs (Ausnahme: Department-Leitung). |
| J2 | Gegenzeichnung mit wiederverwendetem/abgelaufenem Token, eigener Antrag oder zweiter Charakter desselben Kontos | Abgelehnt (`self_approval`, `same_account`, Audit Schwere 2). Tokens sind einmalig, zeitlich begrenzt und an Antragsteller und Capability gebunden. |
| J3 | Capability-Abfrage mit gefälschtem `job`-Kontext für einen fremden Beruf | Keine Berechtigung, Grants kommen nur aus eigenen Mitgliedschaften/Delegationen. |
| J4 | Delegation einer Capability, die der Delegierende nicht hat oder die nicht delegierbar ist; Weiter-Delegation; Delegation an sich selbst | Abgelehnt (`not_delegable`, `cannot_redelegate`, `self_delegation`). Parameter werden immer aus dem eigenen Recht kopiert, der Client kann keine angeben. |
| J5 | Undercover: anderer Spieler liest `Player(id).state.rm_job` | Zeigt nur die Tarnung, nicht den echten Beruf. |
| J6 | Viertes Jobangebot bei `MaxJobsPerCharacter = 3` bzw. verbotene Kombination laut Matrix | `max_jobs_reached` / Matrix-Grund, kein Eintrag in der DB. |
| J7 | YAML-Import mit Skript-Tags, überlangen Labels, unbekannten Capabilities, tiefen Tabellen | Bereinigt bzw. abgelehnt, Konfliktbericht, keine Ausführung. |
| J8 | Dienst-Spam zur Gehaltserschleichung | Cooldown, Gehalt nur für echte Dienstminuten. |

### Inventar (ox_inventory + Bridge-Adapter)

| ID | Angriff | Erwartung |
|---|---|---|
| I1 | `lib.callback.await('ox_inventory:openInventory', false, 'stash', 'rm_sheriff_val_armory')` ohne Freigabe (auch daneben stehend) | Hook lehnt ab, Audit `stash_client_open_blocked`. |
| I2 | `TriggerServerEvent('rm_core_bridge:openStash', { stash = 'rm_sheriff_val_armory' })` aus 50 m Entfernung | `too_far`, nichts öffnet sich. |
| I3 | Dasselbe im Radius, aber ohne `law.armory` bzw. außer Dienst | Abgelehnt mit Capability-Grund, Audit `stash_denied`. |
| I4 | Fremdes Hauslager (`owner = '<cid>'`) öffnen | `no_permission`. |
| I5 | `ox_inventory:openInventory('player', <id>)` als B (kein Sheriff), Ziel hebt nicht die Hände | Hook lehnt ab, Audit `player_search_blocked`. |
| I6 | Wie I5, aber B hat VORP-Job `sheriff` per Konsole gesetzt, ohne Job-Creator-Mitgliedschaft | Abgelehnt: Bridge verlangt `law.search` aus dem Job-Creator. |
| I7 | Durchsuchen über 2,5 m Entfernung | `too_far`. |
| I8 | Ein Modul ruft `RM.Inventory.AddItem(src, 'money', 100000)` | `use_money_api`. Geld nur über `AddMoney` (Audit, Transaktion). |
| I9 | Metadaten mit Funktionen, 4 Ebenen Tiefe, Sonderzeichen-Schlüsseln, 600-Zeichen-Strings | `invalid_metadata`. |
| I10 | Mengen `0`, `-5`, `1.5`, `NaN`, `1e9` | `invalid_count`. |
| I11 | Item-Weitergabe Spieler→Spieler, Einlagern in `rm_`-Lager | Audit `transfer` mit Item und Menge. |
| I12 | ox_inventory neu starten | Hooks und RM-Lager werden neu registriert (Konsole: „ox_inventory-Hooks registriert“). |

### ox_target

| ID | Angriff/Test | Erwartung |
|---|---|---|
| T1 | `serverEvent` einer Option direkt mit gefälschter `netId`/Koordinaten auslösen | Nur Kontextdaten. Der empfangende Server-Handler prüft selbst (z. B. `rm_core_bridge:openStash` → Abstand + Recht). |
| T2 | `canInteract`/`groups`/`items` per Executor umgehen | Nur die Anzeige ändert sich. Serveraktionen bleiben geschützt (siehe I1–I7). |
| T3 | Während der Zielauswahl sterben, Pausenmenü öffnen, gefesselt werden | Zielmodus endet, Fokus wird freigegeben. |
| T4 | Ressource, die Optionen registriert hat, stoppen | Ihre Optionen und Zonen verschwinden, keine Fehler beim nächsten Zielen. |
| T5 | Label mit HTML (`<img onerror=…>`) | Wird als Text angezeigt (geprüft im Browser-Test). |
| T6 | Leerlauf-Profil (`resmon`) | Erwartet: ox_target im Leerlauf nahe 0,00 ms (Abfrage alle 50 ms, kein Dauer-`Wait(0)`). Wert im Spiel messen. |

## 5. Abnahme

- Alle automatischen Tests grün.
- Alle F-Tests erfüllt, alle X/J/I/T-Angriffe scheitern und landen im Audit, wo angegeben.
- Keine Lua-Fehler in Server- und Client-Konsole, kein hängender NUI-Fokus nach Tests F5–F7 und T3.
