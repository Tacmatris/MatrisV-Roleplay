# ms_firejob_assets

Die Modelle aus euren alten Resourcen, ohne deren Code. Sie liegen nicht in diesem öffentlichen Repository, weil sie von anderen
Autoren stammen. Kopiert sie selbst hierher, wenn ihr sie nutzen dürft. **Ohne diese Resource läuft `ms_firejob` genauso**, dann mit
Modellen aus GTA (Krankenbett statt Trage, Generator statt Lüfter und so weiter).

| Aus | Datei | Nach |
| --- | --- | --- |
| `ms_stretcher` | `vehicles.meta`, `carvariations.meta` | `ms_firejob_assets/` |
| `ms_stretcher/stream` | `trump-stretcher.yft`, `trump-stretcher_hi.yft`, `trump-stretcher.ytd` | `ms_firejob_assets/stream/` |
| `ms_firehosemodels` | `weaponarchetypes.meta` | `ms_firejob_assets/` |
| `ms_firehosemodels/stream` | `w_mg_firehose.ydr`, `w_mg_firehose_hi.ydr`, `w_mg_firehose.ytd` | `ms_firejob_assets/stream/` |
| `ms_firetools/stream` | alle sechs Dateien | `ms_firejob_assets/stream/` |
| `ms_crutches/stream` | `prop_mads_crutch01.ydr`, `mads.ytyp` | `ms_firejob_assets/stream/` |

Nicht mitnehmen: `weapons.meta`, `handling.meta`, `weaponanimations.meta` und das Fahrzeug `hosefiretruk`. Die gehören zum alten Schlauch-Script.

Danach in der `server.cfg` **vor** `ms_firejob` starten: `ensure ms_firejob_assets`
