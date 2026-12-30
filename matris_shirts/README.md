# matris_shirts – Hawaii- & Miami-Hemden (FiveM-Addon)

Eigenständige Kleidungs-Kollektion für `mp_m_freemode_01`. **Kein Replace:** Alle Dateien liegen unter dem eigenen
Namen `mp_m_freemode_01_matris_shirts`, die Vanilla-Hemden bleiben unverändert.

![Miami](preview/miami.jpg)
![Hawaii](preview/hawaii.jpg)

## Installation

1. Ordner `matris_shirts` nach `resources/` kopieren. Die `fxmanifest.lua` muss direkt in `resources/.../matris_shirts/` liegen, nicht einen Ordner tiefer.
2. In der `server.cfg` **vor** `ensure illenium-appearance` eintragen: `ensure matris_shirts`
3. **Server komplett neu starten und mit FiveM neu verbinden.** `ensure` oder `restart` im laufenden Betrieb reicht nicht: GTA liest neue Kleidung nur beim Laden des Spielermodells ein.
4. Im Spiel testen: `/hemd 0 0` (Modell 0-3, Design 0-25). Der Befehl zeigt auch die globale Oberteil-ID an.
5. Für den Live-Betrieb `Config.TestCommand = false` in der `config.lua` setzen.

## illenium-appearance

Die Hemden erscheinen ohne weitere Einstellung am Ende der Jackenliste (männlicher Charakter).

Ab illenium-appearance 6.0 gibt es zusätzlich eigene Menübereiche („Miami & Hawaii Hemden“, „Cayo Perico Hemden“), und der
Körper wird passend zum Hemd umgestellt. Dafür in `illenium-appearance/fxmanifest.lua` als letzte Zeile in `client_scripts` ergänzen:

```lua
client_scripts {
  -- ... vorhandene Zeilen ...
  "@matris_shirts/integration/illenium.lua",
}
```

- Der Körper je Modell steht in `integration/illenium.lua` (`ARMS`). Eigene Einträge in `Config.AutoArmsOverrides.male` haben Vorrang.
- Ab 6.0 speichert illenium Kollektion und Nummer, das Hemd bleibt also richtig, wenn weitere Kleidungspakete dazukommen.
- Version 5.x kennt weder Menübereiche noch Körper-Automatik: Hemd am Ende der Jackenliste wählen, Körper von Hand auf 15 (offen) oder 0 (geschlossen) stellen.

## Voraussetzung: Serverschlüssel mit Kleidungs-Freigabe

FiveM lädt Addon-Kleidung nur, wenn der Serverschlüssel die Freigabe `subdir_file_mapping` hat (Cfx.re Element Club, ab Argentum)
oder der Server höchstens 10 Slots hat (`sv_maxclients 10`). Das gilt für jede Addon-Kleidung, nicht nur für diese Hemden.
Beim Verbinden steht in der F8-Konsole `Server feature policy is ...`; dort muss `[subdir_file_mapping]` vorkommen.

## Fehlersuche

| Anzeichen | Ursache | Lösung |
|---|---|---|
| T-Shirt mit Schachbrettmuster | Modell und Textur werden nicht gefunden | Freigabe oben prüfen, danach die Serverkonsole |
| Serverkonsole: „... Kleidungsdateien fehlen“ | Ordner unvollständig hochgeladen | kompletten Ordner neu hochladen |
| `/hemdinfo`: „Hemden in der Kollektion: 0“ | Kollektion nicht geladen | Server neu starten, neu verbinden |

`/hemdinfo` schreibt die Diagnose in die F8-Konsole, der Server prüft beim Start alle 109 Dateien.

## Modelle (Komponente 11)

| Modell | Schnitt | Texturen |
|---|---|---|
| 0 | offen | 26 neue Designs |
| 1 | geschlossen | 26 neue Designs |
| 2 | offen | 26 Cayo-Perico-Originale in 2048x2048 |
| 3 | geschlossen | 26 Cayo-Perico-Originale in 2048x2048 |

## Neue Designs (Modell 0 und 1)

| Textur | Name | Thema |
|---|---|---|
| 0 | Vice Sunset | Vice City / Miami |
| 1 | Vice Classic Teal | Vice City / Miami |
| 2 | Ocean Drive Deco | Vice City / Miami |
| 3 | Neon Grid 86 | Vice City / Miami |
| 4 | Flamingo Club | Vice City / Miami |
| 5 | Memphis 84 | Vice City / Miami |
| 6 | Biscayne Nights | Vice City / Miami |
| 7 | Cheetah Cruise | Vice City / Miami |
| 8 | Leopard Lounge | Vice City / Miami |
| 9 | Pastel Boardwalk | Vice City / Miami |
| 10 | Neon Palms | Vice City / Miami |
| 11 | Speedboat Bay | Vice City / Miami |
| 12 | Malibu Cocktails | Vice City / Miami |
| 13 | Aloha Red | Hawaii |
| 14 | Plumeria Navy | Hawaii |
| 15 | Monstera Jungle | Hawaii |
| 16 | Pineapple Express | Hawaii |
| 17 | Honu Lagoon | Hawaii |
| 18 | Pipeline | Hawaii |
| 19 | Tapa Kapa | Hawaii |
| 20 | Volcano Sunset | Hawaii |
| 21 | Surf Shack | Hawaii |
| 22 | Tiki Night | Hawaii |
| 23 | Paradise Parrots | Hawaii |
| 24 | Ukulele Lounge | Hawaii |
| 25 | Black Gold Hibiscus | Hawaii |

## Physik

![Bewegung](preview/physik.gif)

Die Originalmodelle hatten keine Bewegung (Wind-Farbkanal komplett 0). Neu ist die Micro-Movement-Bewegung des GTA-Ped-Shaders:
Kragen, Schultern und Brust sind fest, Saum, Ärmelenden und beim offenen Hemd die Vorderkanten schwingen als laufende Welle.

- offen: bis 12 mm, geschlossen: bis ca. 4 mm (`umGlobalParams` im Shader der `.ydd`)
- läuft im Vertex-Shader, ohne Skript und ohne CPU-Last; nur in der höchsten Detailstufe (nah an der Kamera)
- **keine** Cloth-Simulation (`.yld`): der Stoff kollidiert nicht mit dem Körper und fällt nicht frei

## Credits

- Rockstar Games – Originalmodell und Originaltexturen
- HeySlickThatsMe – [Cayo Perico Hawaiian Shirt Texture Patch](https://www.gta5-mods.com/player/mp-male-cayo-perico-hawaiian-shirt-texture-patch) (Portierung der 2K-Texturen), rollschuh2282 – Hinweis
- Neue Designs, Bewegung und Addon-Umbau: MatrisV Roleplay

Modell und Originaltexturen fallen nicht unter die Apache-Lizenz dieses Repositories.
