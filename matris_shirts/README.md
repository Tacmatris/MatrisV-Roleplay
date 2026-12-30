# matris_shirts – Hawaii- & Miami-Hemden (FiveM-Addon)

Eigenständige Kleidungs-Kollektion für `mp_m_freemode_01`. **Kein Replace:** Alle Dateien liegen unter dem eigenen
Namen `mp_m_freemode_01_matris_shirts`, die Vanilla-Hemden bleiben unverändert.

![Miami](preview/miami.jpg)
![Hawaii](preview/hawaii.jpg)

## Installation

1. Ordner `matris_shirts` nach `resources/` kopieren.
2. `ensure matris_shirts` in die `server.cfg` eintragen und den Server neu starten.
3. Im Spiel testen: `/hemd 0 0` (Modell 0-3, Design 0-25). Der Befehl zeigt auch die globale Oberteil-ID für Kleidungsläden an.
4. Für den Live-Betrieb `Config.TestCommand = false` in der `config.lua` setzen.

Kleidungsmenüs, die alle Oberteile (Komponente 11) durchzählen, zeigen die Hemden automatisch hinter den vorhandenen an.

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
