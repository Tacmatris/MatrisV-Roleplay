# AVARON GT: Bauplan

![Blockout](img/blockout.jpg)

**Stand:** Skripte, Metas, Lua, Tacho, Liveries und ein maßstäbliches Blockout sind fertig. Es fehlen das
ausmodellierte Fahrzeug und der Export. Ohne die 13 Dateien in `stream/` erscheint im Spiel kein Auto.

| Ordner | Inhalt |
|---|---|
| `resources/[vehicles]/avarongt/` | FiveM-Ressource: Metas, Lua, NUI, SQL, leerer `stream/`-Ordner |
| `tools/blender/` | `avarongt_blockout.py` (Rohform), `avarongt_rig.py` (Dummies und Prüfung), `make_textures.py` |
| `tools/qa/audit.py` | prüft Metas, Dateien, Modkit-IDs und VRAM |
| `assets/avarongt/` | Blockout-`.blend`, Livery-Vorlage, Designs, Carbon, `.ytyp`-Quelle |

## Was in GTA anders funktioniert als in der Anfrage angenommen

| Anfrage | Tatsächlich | Umsetzung |
|---|---|---|
| Bones für Tachonadeln | GTA hat keine Nadel-Bones, und Lua kann Fahrzeug-Bones nicht drehen | NUI-Tacho, optional auf dem Display im Cockpit |
| `caliper_*` als Fahrzeug-Bone | Die Engine kennt ihn nicht. Mitlenken ohne Mitdrehen macht `hub_*` | `caliper_*` hängt unter `hub_*` |
| Ursprung auf der Straße | GTA-Ursprung liegt über dem Boden | Modellieren auf Z = 0, das Skelett setzt den Ursprung auf 0,55 m |
| Flügel als bewegter Bone | Nur der native Spoiler bewegt sich, ohne eigene Schwelle und ohne Override | Flügelblatt als eigenes Objekt am Bone `wing_aero` |
| DRS fährt ab 120 km/h aus | Echtes DRS stellt den Flügel flach | Automatik stellt an, DRS ist eine eigene Stellung |
| Eigene Kollision als `.ybn` | Bei Fahrzeugen steckt die Kollision in der `.yft` | Bound Composite im Fragment |
| `sign_1–4` in den Metas | Die Metas schalten nur 8 Plätze frei, Texturen heißen `<txd>_sign_N` | `avarongt_sign_1` bis `_4` in der `.ytd` |
| `CameraOffset` | Das Feld heißt `PovCameraOffset` | gesetzt in `vehicles.meta` |
| Eigener Farbslot für Sättel | gibt es nicht | Sättel nutzen die Armaturenbrett-Farbe |

## Reihenfolge

1. `avarongt_blockout.blend` öffnen. Die Datei stammt aus Blender 5.3. In älteren Versionen (ab 4.2) neu erzeugen:
   `blender --background --python tools/blender/avarongt_blockout.py -- --save avaron.blend`
2. Darüber modellieren. Objektnamen aus dem Blockout beibehalten.
3. `blender avaron.blend --background --python tools/blender/avarongt_rig.py -- --fix --armature --save avaron_rig.blend`
4. Mit Sollumz Materialien, LODs und Kollision anlegen, exportieren, Dateien nach `stream/` legen.
5. `python3 tools/qa/audit.py resources`, danach die Ingame-Tests aus Abschnitt 10.

---

## 1. Blender, Bodenkontakt, Dummies, 4 Endrohre

Maße aus der Seitenansicht des Konzeptbilds, Maßstab ist der Reifen 265/35 R20 (0,694 m):

| Maß | Wert |
|---|---|
| Länge / Breite / Höhe | 4,78 / 1,96 / 1,21 m (Blockout 4,88 m mit Splitter und Endrohren) |
| Radstand | 2,995 m |
| Radmitte vorne / hinten (x, y, z) | ±0,830, +1,4975, 0,347 / ±0,810, −1,4975, 0,347 |
| Splitter-Freigang | 10 cm, voll eingefedert 4 cm |

`avarongt_rig.py` legt 69 Dummies an und prüft bzw. korrigiert:

- Maßstab (cm, mm, Zoll), Front auf +Y, Reifenunterkante auf Z = 0, Rad-Pivot in der Nabe
- Freigang bei `fSuspensionUpperLimit` = 0,06, Rampenwinkel, Spiegelsymmetrie
- Endrohre: Heißen die Rohre `exhaust_tip_1` bis `_4`, werden die Dummies am Mesh gemessen und exakt gespiegelt

| Dummy | Position (x, y, z) |
|---|---|
| `exhaust` / `exhaust_2` (außen) | ∓0,663, −2,460, 0,300 |
| `exhaust_3` / `exhaust_4` (innen) | ∓0,488, −2,460, 0,300 |

Alle übrigen Positionen stehen in `SPEC` am Anfang des Skripts. Ein zu tiefer Splitter bleibt absichtlich ein
Fehler: Das ist eine Formentscheidung und wird nicht automatisch verschoben.

**In Sollumz:** Bones mit Kollision (`chassis`, `door_*`, `bonnet`, `boot`, `bumper_*`, `window*`, `windscreen*`,
`wheel_*`, `hub_*`) brauchen die Option *Use Physics*. Räder einmal bauen und mit *Generate Wheel Instances* verteilen.

## 2. Aktiver Heckflügel

Das Blatt wird als eigenes Modell `avarongt_wing.ydr` exportiert, sein Ursprung ist die Drehachse. Die Stützen
bleiben am Auto (`misc_a`). `assets/avarongt/source/avarongt_props.ytyp.xml` in CodeWalker importieren und als
`stream/avarongt_props.ytyp` speichern, sonst kennt GTA das Modell nicht.

| Stellung | Winkel | Auslöser |
|---|---|---|
| Ruhe | 6° | Standard |
| Anstellen | 15° | Automatik: Street 120, Sport 110, Track 90 km/h. Einfahren 15 km/h darunter |
| High Downforce | 24° | Override |
| DRS flach | 0° | Override |
| Airbrake | 55° | Bremspedal ab 65 %: Street 120, Sport 100, Track 80 km/h. Bleibt bis 50 km/h und hat Vorrang vor dem Override |

- Drehachse ist lokal X, Limit 0–55°. Der Rig-Report prüft in 5°-Schritten, dass das Blatt nichts schneidet.
- Taste **K** oder `/avaron_aero auto|high|flat`. Beim Aussteigen fährt der Flügel zurück.
- Bewegt sich nichts, läuft kein Code pro Frame. Andere Spieler sehen die Stellung über State Bags.
- Der Bone darf **nicht** `spoiler` heißen, sonst steuert GTA ihn zusätzlich.
- Alternativen über `Config.Aero.backend`: `extra` (feste Stufen) oder `native` (GTA steuert allein).

## 3. Lenkrad und Digitaltacho

![Tacho](img/hud.png)

- **Lenkrad:** GTA dreht `steeringwheel` selbst um die lokale Y-Achse des Bones. Sie muss der Lenksäule folgen
  (Startwert 22° Neigung). Den Dummy bei Bedarf in Blender um X drehen, das Skelett übernimmt den Wert.
- **Tacho:** `client/hud.lua` liest alle 50 ms Tempo, Gang, Drehzahl, Blinker, Licht, Tank, Temperatur, Modus und
  Flügelwinkel und schickt nur Änderungen. Im Stand geht keine Nachricht raus.
- **Display im Auto:** Fläche mit `vehicle_dash_emissive` und Textur `avarongt_screen` (512×256) belegen, dann
  `Config.Hud.cockpit.enabled = true`. Alle gestreamten Avarons zeigen lokal dasselbe Bild, weil sie sich die Textur teilen.
- **RenderTarget-Weg:** Bone `dials` plus `dashboardType` (`VDT_RACE`) rendert GTAs eigene Instrumente auf
  `script_rt_dials_*`. Das ist der einzige Weg zu analogen Nadeln, aber mit festem Aussehen.
- **Vorhandenes Server-HUD ausblenden:** `LocalPlayer.state.avarongtHud` oder Event `avarongt:client:hud` (true/false).
- **Eigenes Spritsystem:** nur `Config.Hud.getFuel` anpassen.

## 4. Welcome Lights

Startet beim Aufschließen oder Motorstart: 1,7 s, Licht läuft von innen nach außen und klingt auf Normal ab.
Jeder Client erkennt das selbst, es gibt keinen Netzwerkverkehr.

Light-ID im Alphakanal von `Color 1`, am einfachsten mit *Set Light ID* in Sollumz:

| ID | Licht | ID | Licht |
|---|---|---|---|
| 1 / 2 | Scheinwerfer l / r | 9 / 10 / 11 | Bremslicht l / r / Mitte |
| 3 / 4 | Rücklicht l / r | 12 / 13 | Rückfahrlicht l / r |
| 5 / 6 / 7 / 8 | Blinker vl / vr / hl / hr | 14 / 15 / 16 / 17 | Tagfahrlicht l / r, Leuchtenbogen l / r |

Shader: `vehicle_lightsemissive`. Für einen echten Segmentlauf drei Meshes auf `extra_ten`, `extra_11`, `extra_12`
legen (innen nach außen). Fehlen sie, bleiben Aufdimmen und Lichtlauf.

## 5. Handling: Street, Sport, Track

`handling.meta` ist der Sport-Modus. Street und Track sind Faktoren in `config.lua`:

| Faktor | Street | Sport | Track |
|---|---|---|---|
| Antriebskraft | 0,92 | 1,00 | 1,03 |
| Schaltgeschwindigkeit | 0,75 | 1,00 | 1,25 |
| Lenkeinschlag (Basis 38°) | 1,00 | 1,00 | 0,92 |
| Grip max / min | 0,98 / 1,00 | 1,00 | 1,04 / 1,05 |
| Bremskraft | 0,95 | 1,00 | 1,08 |
| Flügel ab | 120 km/h | 110 km/h | 90 km/h |
| Auspuffknallen | aus | an | an |

- Taste **J**, `/avaron_mode street|sport|track` oder Menü `/avaronmenu` (ESX-Kontextmenü). Der Tacho wechselt Symbol und Farbe.
- Beim Aussteigen werden die Serienwerte wiederhergestellt. Der Modus bleibt am Fahrzeug, bis es verschwindet.
- Andere Skripte: `exports.avarongt:getMode()` und `exports.avarongt:setMode('sport')`.

## 6. Schaden und Bruchteile

| Teil | Bone | Verhalten |
|---|---|---|
| Splitter | `misc_b` unter `bumper_f` | fällt mit der Frontschürze ab |
| Diffusor | `misc_c` unter `bumper_r` | fällt mit der Heckschürze ab |
| Türen, Haube, Heckklappe | `door_*`, `bonnet`, `boot` | GTA-Standard, Bruch erlaubt (`strDamageFlags` 0) |
| Flügelblatt | Skript | reißt ab bei mehr als 65 km/h Verlust in einem Schlag oder Karosserie unter 350, kommt nach Reparatur zurück |
| Rauch | `overheat`, `overheat_2` | sitzen in den zwei Haubenauslässen, dadurch raucht es dort |
| Motorfeuer | `engine` | 0,600 m hoch unter der Haube |

**Glas:** Jede Scheibe ist ein eigenes Mesh auf ihrem Bone mit Shader `vehicle_vehglass`, eigener Kollision und
*Use Physics*. Im Blaukanal von `Color 1` den Rand zum Rahmen weiß malen: Sollumz berechnet daraus die Splitterkarte.
Kontrolle mit *Preview Vehicle Windows*. **Leuchten:** Das Glas liegt auf `headlight_*` und `taillight_*`.

**Verformung:** Die `.yft` braucht saubere, gleichmäßige Flächen in der Außenhaut. Innenteile mindestens 1 cm dahinter
legen, sonst stechen sie nach einem Unfall durch.

## 7. Lack, Carbon, Schmutz, Farben

| Material | Shader | Farbslot | Hinweis |
|---|---|---|---|
| Lack | `vehicle_paint3` | Primary | zweites UV für die Livery |
| Sichtcarbon | `vehicle_mesh` | keiner | `avarongt_carbon_d` und `_n`, für lackierbares Carbon `vehicle_paint1` mit Secondary |
| Anbauteile | `vehicle_paint1` | Secondary | |
| Bremssattel | `vehicle_paint1` | Interior Dash (7) | siehe unten |
| Felge | `vehicle_paint1` | Wheel | |
| Reifen | `vehicle_tire` | keiner | |

- **Sattelfarbe im Tuning-Shop:** heißt dort Armaturenbrett- oder Dashboard-Farbe. ESX speichert sie in den Fahrzeugdaten.
  Bietet der Shop sie nicht an, dort `SetVehicleDashboardColor(veh, farbe)` ergänzen (88 Gelb, 158 Gold, 27 Rot).
- **Carbon-Maßstab:** `carbon_uv(objs)` projiziert in Metern, eine Kachel ist überall 10 cm. Vor dem Aufruf Skalierung anwenden.
- **Kein Chrom-Look:** Reflexion über die Specular Map steuern, Carbon deutlich unter Lack. Diffuse nie rein schwarz (Start: RGB 18–25).
- **Schmutz:** kommt dynamisch aus dem Shader (`dirtLevelMax` 0,35). Schweller und Diffusor brauchen dafür überlappungsfreie UVs.
- **Ruß:** Verlauf in die Diffuse der Endrohr-Innenseite malen und die Specular Map dort abdunkeln. Nicht in den Diffusorlack backen.
- **Regen:** Nasslook und Tropfen rechnet GTA selbst. Weiche Normalen ohne harte Dreiecke sind die Voraussetzung.

Fünf Farbsätze liegen in `carvariations.meta`: Candy Red mit gelben Sätteln wie im Konzeptbild, dazu Lava Red, Ice White,
Graphite und Racing Blue.

## 8. Liveries

![Liveries](img/liveries.jpg)

| Textur | Design | Größe |
|---|---|---|
| `avarongt_sign_1` | Ohne Design (transparent) | 64² |
| `avarongt_sign_2` | GT-Streifen | 1024² |
| `avarongt_sign_3` | Startnummer 07 | 1024² |
| `avarongt_sign_4` | Carbon-Akzente | 1024² |

- GTA zeigt immer eine Livery, deshalb ist die erste leer.
- `livery_uv(objs)` legt `UVMap 1` an: links, rechts, oben, vorne, hinten auf einem Blatt. Die Schrift ist auf beiden Seiten lesbar.
- Vorlage für eigene Designs: `assets/avarongt/textures/avarongt_livery_template.png`. Als DXT5 mit Mipmaps in die `.ytd` importieren.

## 9. Sound, Kamera, Modkits

**Sound:** Aktiv ist `MASSACRO`, das ist in jedem Spielstand vorhanden. Für einen eigenen V8 Biturbo:

1. Aufnahmen mit Nutzungsrecht als Mono-WAV: Leerlauf, mehrere Drehzahlschleifen unter Last und im Schub, Knallen.
2. In CodeWalker ein bestehendes Fahrzeug-Audio als XML exportieren, Namen und Samples ersetzen, `.awc` und drei `.rel` erzeugen.
3. Nach `audio/config` und `audio/sfx/dlc_avarongt` legen, den vorbereiteten Block in `fxmanifest.lua` einkommentieren.
4. In `vehicles.meta` `audioNameHash` auf `avarongt` setzen.

**Ego-Kamera:** `PovCameraOffset` (0, −0,195, 0,600). Rechnerisch 13,5° Blick nach unten aufs Display, 18 cm Kopffreiheit.
Im Spiel in 0,02er-Schritten fein einstellen. Danach `EYE_OFFSET` im Rig-Skript angleichen.

**Modkit** `871_avarongt_modkit`:

| Teil | Street | Track | schaltet ab |
|---|---|---|---|
| Spoiler | Ducktail (ohne aktives Blatt) | Schwanenhals (Blatt aktiv) | `misc_a` |
| Front | Lippe | Splitter mit Canards | `misc_b` |
| Heck | glatter Diffusor | tiefer Diffusor | `misc_c` |
| Schweller | Wagenfarbe | mit Finne | `misc_d` |

Der Track-Splitter muss dieselben 10 cm Freigang halten. Die drei Tieferlegungen im Tuning-Shop verbrauchen
davon zusätzlich etwas: im Spiel mit der tiefsten Stufe testen.

## 10. Struktur, VRAM, Abnahme

**Einbau:** Ordner nach `resources/[vehicles]/`, in `server.cfg` nach ESX `ensure avarongt`, OneSync an,
`sql/avarongt.sql` einspielen (Kategorie `sports` muss existieren).

**Dateien in `stream/`:** `avarongt.yft`, `avarongt_hi.yft`, `avarongt.ytd`, `avarongt_wing.ydr`, `avarongt_props.ytyp` und
acht Mods `avarongt_{spoiler,bumf,bumr,skirt}_{street,track}.yft`.

**LODs** (Richtwerte):

| Sollumz-Stufe | Datei | Dreiecke | Inhalt |
|---|---|---|---|
| Very High | `_hi.yft` | 120.000–180.000 | alles, Innenraum voll |
| High | `.yft` | 50.000–70.000 | ohne Schrauben und Nähte |
| Medium | `.yft` | 15.000–20.000 | Innenraum als Hülle |
| Low | `.yft` | 3.000–5.000 | geschlossene Form |
| Very Low | `.yft` | unter 1.000 | Silhouette |

Kollision: 15 bis 25 konvexe Teile, Unterkante über 10 cm. Nie das sichtbare Mesh verwenden.

**VRAM-Budget der `.ytd`** (mit Mipmaps gerechnet):

| Textur | Format | MB |
|---|---|---|
| 3 Liveries 1024² | DXT5 | 4,00 |
| Innenraum 1024² + Normal 512² | DXT1 + DXT5 | 1,00 |
| Carbon 512² + Normal 512² | DXT1 + DXT5 | 0,50 |
| Scheinwerfer, Rückleuchten 512² | DXT5 | 0,67 |
| Reifen/Felge 512² + Normal 512² | DXT1 + DXT5 | 0,50 |
| Embleme 256², Display, Kleinteile | gemischt | 0,35 |
| **Summe** | | **ca. 7,0** |

Liveries in 2048² kosten zusammen 16 MB und sprengen das Limit. Standardtexturen aus `vehshare` nur verlinken, nicht einbetten.

**Schon geprüft (ohne Spiel):**

| Prüfung | Ergebnis |
|---|---|
| Rig-Report am Blockout | 0 Fehler, 0 Warnungen |
| Absichtlich falsche Modelle (verdreht, Zentimeter, schiefer Pivot, zu tiefer Splitter, Flügelkollision) | alle erkannt |
| Lua-Syntax, alle Natives gegen die FiveM-Referenz | fehlerfrei |
| Simulation Fahrer, Zuschauer, Server mit nachgebauten Natives | 47 von 47 bestanden |
| Audit | 0 Fehler, 13 Streaming-Dateien fehlen noch |

**Im Spiel abnehmen:**

| Test | Bestanden, wenn |
|---|---|
| Spawn, Konsole F8 | keine Meldung zu `avarongt` |
| Bordstein und Vinewood Hills bei 150 km/h | Splitter und Diffusor schneiden den Asphalt nicht |
| Räder, voller Einschlag, eingefedert | kein Kontakt zum Radhaus, Sattel lenkt mit und dreht nicht |
| 0 bis 200 km/h, Vollbremsung | Flügel bei 120 km/h, Airbrake weich, Bremslicht gleichzeitig |
| Zweiter Spieler daneben | sieht Flügel, Welcome Lights, Livery und Farben gleich |
| Sport, Gas weg bei hoher Drehzahl | Flammen aus allen 4 Rohren |
| Frontalcrash mit 120 km/h | Flügel reißt ab, Scheiben splittern, Rauch aus den Haubenauslässen |
| Regen, Nacht, Schmutz | Lack spiegelt ohne Chrom-Look, keine schwarzen Flecken |
| Tuning-Shop | 8 Teile und 4 Liveries mit Namen, Speichern und Ausparken erhält alles |
| LOD-Wechsel bei 25, 60, 120 m | kein sichtbares Springen |
| `resmon` | Ziel: Ruhe bis 0,01 ms, Fahrt bis 0,05 ms, Welcome Lights kurz bis 0,10 ms |
| 10 Avarons nebeneinander | kein Texturverlust, stabile FPS |

## Quellen

[Sollumz](https://github.com/Sollumz/Sollumz) · [FiveM-Quellcode](https://github.com/citizenfx/fivem) ·
[FiveM-Doku](https://github.com/citizenfx/fivem-docs) · [ESX Core](https://github.com/esx-framework/esx_core) ·
[GTA-V-Datendumps](https://github.com/DurtyFree/gta-v-data-dumps)
