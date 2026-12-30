# matris_shirts_replace – Hawaii- & Miami-Hemden (Replace)

Ersetzt die beiden Cayo-Perico-Hawaiihemden (`mp_m_heist4`, `jbib_004` offen und `jbib_003` geschlossen, männlicher
MP-Charakter) durch dieselben Hemden mit 26 neuen Designs und Bewegungsphysik. Die Oberteil-IDs ändern sich nicht.
**Die originalen Muster dieser beiden Hemden sind damit nicht mehr verfügbar.**

![Hemden](preview/hemden.jpg)

## Installation

1. Die Resource `matris_shirts` (Addon-Version) entfernen, beide zusammen sind nicht nötig und nutzen denselben Befehl.
2. Ordner `matris_shirts_replace` nach `resources/` kopieren, `ensure matris_shirts_replace` in die `server.cfg`.
3. Server neu starten, FiveM schließen und neu verbinden.
4. `/hemd 0 0` (offen) oder `/hemd 1 0` (geschlossen), Design 0-25. Der Befehl zeigt die Oberteil-ID für das Kleidungsmenü.
5. Für den Live-Betrieb `Config.TestCommand = false` setzen.

illenium-appearance braucht keine Anpassung: Die Hemden sind normale GTA-Kleidung und stehen unter der angezeigten ID bei den Jacken.
Körper beim offenen Hemd auf 15 stellen, sonst fehlt vorne der Oberkörper.

`/hemdinfo` zeigt, aus welchem Paket und welcher Datei das gerade getragene Oberteil stammt.

## Designs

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

Wind-/Bewegungsanimation des GTA-Ped-Shaders (Micro-Movement): Kragen, Schultern und Brust sind fest, Saum, Ärmelenden und
Vorderkanten schwingen. Offen bis ca. 37 mm, geschlossen bis ca. 16 mm. Der Saum steht 16-20 mm weiter vom Körper ab, damit
der Stoff nicht in Hose und Bauch schwingt. Keine Cloth-Simulation (`.yld`).

## Credits

- Rockstar Games – Originalmodell und Originaltexturen
- HeySlickThatsMe – [Cayo Perico Hawaiian Shirt Texture Patch](https://www.gta5-mods.com/player/mp-male-cayo-perico-hawaiian-shirt-texture-patch) (Portierung der 2K-Texturen), rollschuh2282 – Hinweis
- Neue Designs, Bewegung und Umbau: MatrisV Roleplay

Modell und Originaltexturen fallen nicht unter die Apache-Lizenz dieses Repositories.
