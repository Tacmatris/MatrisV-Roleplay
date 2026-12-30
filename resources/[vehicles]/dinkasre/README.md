# Dinka SRE (`dinkasre`)

Sportcoupé für FiveM mit 222 Tuningteilen in 33 Kategorien. Alle echten Marken sind durch **DINKA** und andere GTA-Marken ersetzt. Die Farbe der Rückleuchten ist ein Tuningteil.

## Installation

1. Ordner `dinkasre` nach `resources/[vehicles]/` kopieren (inklusive `stream/`).
2. In der `server.cfg` eintragen: `ensure dinkasre`
3. Server neu starten. Der Spawnname ist `dinkasre`.

## Rückleuchten (Slot 44)

| Index | Farbe |
|---|---|
| -1 | Rot (Serie) |
| 0 | Weiß |
| 1 | Cyan |
| 2 | Gelb |
| 3 | Pink |
| 4 | Lila |
| 5 | Blau |

Per Skript: `SetVehicleModKit(veh, 0)` und danach `SetVehicleMod(veh, 44, index, false)`.

`client/taillights.lua` zeichnet den farbigen Lichtschein auf die Straße. Blinker bleiben orange, der Rückfahrscheinwerfer bleibt weiß.

## Tuningmenü

Das Menü muss die Slots 0–10, 25, 27–37 und 39–48 anzeigen. Die deutschen Namen erscheinen, wenn das Menü sie aus dem Spiel liest (`GetModSlotName`, `GetModTextLabel`). Menüs mit fest eingetragenen Namen zeigen bei Slot 44 ihren eigenen Begriff.

Leistungsteile (Motor, Bremsen, Getriebe, Fahrwerk, Panzerung, Hupen) sind im Kit enthalten.

`client/wheels.lua` schiebt die Räder passend zu den Kotflügelverbreiterungen nach außen. Nutzt ihr ein eigenes Spurbreiten-Skript, dort `ENABLED = false` setzen.

## Alle Teile

| Slot | Kategorie | Teile (Index ab 0) |
|---|---|---|
| 0 | Spoiler | Ohne Spoiler, Ducktail lackiert, Ducktail Carbon, Ducktail XL Carbon, Abrisskante Carbon, Abrisskante lackiert, GT-Flügel flach Carbon, GT-Flügel Carbon, GT-Flügel lackiert, GT-Flügel 3D-Profil, Schwanenhals-Flügel, Time-Attack Doppelflügel, Rennflügel rahmenmontiert, Ducktail + GT-Flügel, Straßenflügel lackiert, Serienflügel lackiert |
| 1 | Frontstoßstange / Frontlippe | Frontlippe lackiert, Frontlippe Carbon, Frontlippe Schwarz glänzend, Frontlippe dreiteilig Carbon, Splitter Carbon mit Stangen, Splitter + Canards Carbon, Canards Carbon, Street-Stoßstange, Sport-Stoßstange mit Lamellen, LED-Stoßstange mit Tagfahrlicht, Race-Stoßstange mit Splitter, Time-Attack-Front, Widebody-Front, Drift-Front mit offenem Ladeluftkühler |
| 2 | Heckstoßstange / Diffusor | Heckeinsatz Carbon, Heckeinsatz lackiert, Diffusor Carbon, Diffusor Schwarz glänzend, Renndiffusor XL Carbon, Heckansätze Carbon, Heckansätze + Diffusor Carbon, Street-Heck mit Luftauslässen, Race-Heck mit Renndiffusor, Widebody-Heck, Drift-Heck offen mit Rohrbügel |
| 3 | Seitenschweller | Schwellerleisten lackiert, Schwellerleisten Carbon, Schwellerleisten Schwarz glänzend, Schwellerschwerter mit Winglets, Box-Schweller lackiert, Widebody-Schweller mit Carbonschwert |
| 4 | Auspuff | Doppelrohr poliert, Titan angelassen, Vierrohr poliert, Vierrohr Carbon, Sport-Endtopf Titan rechts, Doppel-Endtopf Titan, Mittelauspuff doppelt, Sidepipes, Bosozoku-Rohre |
| 5 | Überrollkäfig | Überrollbügel (Sekundärfarbe), Halbkäfig mit Kreuz (Sekundärfarbe), Halbkäfig mit Kreuz (schwarz), Vollkäfig (Sekundärfarbe), Vollkäfig (schwarz), Rennkäfig verkreuzt (Sekundärfarbe), Rennkäfig verkreuzt (schwarz), Rennkäfig Titan |
| 6 | Kühlergrill | Wabengrill Schwarz, Renngitter mit Dinka-Schriftzug, Lamellengrill Chrom, Lamellengrill Schwarz glänzend, Senkrecht-Grill mit Dinka-Emblem, Wabengrill mit LED-Leiste, Offen mit Ladeluftkühler |
| 7 | Motorhaube | Haube Carbon, Haube Carbon mit Haubenhaltern, Belüftete Haube lackiert, Belüftete Haube Carbon, GT-Haube mit Kühlerauslass Carbon, GT-Haube mit Kühlerauslass lackiert, Powerdome-Haube lackiert, Cowl-Haube lackiert, Rallye-Haube mit Hutze, Carbon-Haube mit Hutze, Hot-Rod-Haube mit Kiemen, Haube mit NACA-Einlässen Carbon, Time-Attack-Haube Carbon |
| 8 | Kotflügel vorn | Radlaufleisten Carbon, Radlaufleisten lackiert, Verbreiterung OEM+ glatt, Verbreiterung verschraubt lackiert, Verbreiterung verschraubt Carbon, Rallye-Verbreiterung Kunststoff, Kaido-Verbreiterung, Widebody XL verschraubt, Verschraubt + Kotflügel-Lamellen, Kotflügel-Lamellen |
| 9 | Kotflügel hinten | Radlaufleisten Carbon, Radlaufleisten lackiert, Verbreiterung OEM+ glatt, Verbreiterung verschraubt lackiert, Verbreiterung verschraubt Carbon, Rallye-Verbreiterung Kunststoff, Kaido-Verbreiterung, Widebody XL verschraubt |
| 10 | Dach | Carbondach, Rallye-Dachhutze lackiert, Rallye-Dachhutze Carbon, Wirbelgeneratoren, Dachkantenspoiler lackiert, Dachkantenspoiler Carbon, Heckscheiben-Jalousie, Dachträger, Dachträger mit Alukiste & Ersatzrad, Dachbox, LED-Lichtbalken, Rennpaket Dach (Hutze, Spoiler, Finnen) |
| 25 | Kennzeichenhalter vorn | Ohne Kennzeichen vorn, Showplakette Dinka Racing, Showplakette schräg versetzt, Abschlepphaken rot, Abschleppschlaufe |
| 27 | Innenverkleidung | Armaturenbrett Alcantara, Armaturenbrett Carbon, Armaturenbrett Leder rot, Armaturenbrett in Wagenfarbe |
| 28 | Deko | Würfel am Spiegel, Glücksbringer am Spiegel, Dinka-Duftscheibe, Gummiente, Daruma-Figur, Handyhalter mit Navi, Rennpokal, Komplettes Deko-Paket |
| 29 | Zusatzinstrumente | Dreifach-Instrumente Mitte, A-Säulen-Instrumente, Drehzahlmesser mit Schaltblitz, Alle Zusatzinstrumente |
| 30 | Digitaldisplay | Digitales Renndisplay Fahrer, Großes Display Mittelkonsole |
| 31 | Türschlaufen | Türschlaufen rot, Türschlaufen blau |
| 32 | Sitze | Schalensitze Schwarz, Schalensitze Rot, Schalensitze Blau, Carbon-Schalensitze Alcantara, Carbon-Schalensitze Rot, Schalensitze lackiert, Sport-Schalensitze Leder, Sport-Schalensitze Leder rot |
| 33 | Lenkrad | Rennlenkrad Alcantara, Drift-Lenkrad tief geschüsselt, Sportlenkrad abgeflacht, Klassik-Holzlenkrad, Tuninglenkrad in Sekundärfarbe, GT3-Lenkrad mit Display |
| 34 | Schaltknauf | Schaltknauf Kugel weiß, Schaltknauf Titan, Schaltknauf Rot eloxiert, Schaltknauf Alu, Schaltknauf Holz, Schalthebelverlängerung violett, Sequenzieller Schalthebel |
| 35 | Plakette | Plakette Alu „Dinka SRE“, Plakette Gold „Limited“, Plakette „Dinka Racing“ |
| 36 | Hutablage / Audio | Lautsprecher Hutablage |
| 37 | Kofferraum | Nitro-Flasche, Doppel-Nitro, Subwoofer & Endstufe, Renntank, Ersatzrad & Werkzeugkiste |
| 39 | Motor | Motorabdeckung Carbon, Motorabdeckung Rot, Motorabdeckung Wagenfarbe, Motorabdeckung Alu gebürstet |
| 40 | Domstrebe | Domlager rot eloxiert, Domlager gold eloxiert, Domlager blau eloxiert, Domlager violett eloxiert |
| 41 | Kühlerabdeckung | Kühlerabdeckung Carbon, Kühlerabdeckung Alu, Kühlerabdeckung Wagenfarbe, Kühlerabdeckung Rot |
| 42 | Kotflügel-Details | Kotflügelkiemen Carbon, Kotflügelkiemen Chrom, Kotflügelkiemen Rot, Schriftzug Dinka Racing seitlich, Schriftzug Dinka Racing rot |
| 43 | Antenne | Ohne Antenne, Haifischflosse lackiert, Haifischflosse Carbon, Kurzstabantenne, Rallye-Antennen, Antenne mit Dinka-Wimpel |
| 44 | Rückleuchten | Weiß, Cyan, Gelb, Pink, Lila, Blau |
| 45 | Scheinwerferfolie | Scheinwerfer Smoke dunkel, Scheinwerfer leicht getönt, Scheinwerfer Gelb (Le-Mans-Stil), Scheinwerfer Blau getönt, Scheinwerfer Rot getönt |
| 46 | Windabweiser | Windabweiser getönt, Windabweiser schwarz |
| 47 | Außenspiegel | Spiegelkappen lackiert, Spiegelkappen Carbon, Spiegelkappen Chrom, GT-Rennspiegel Carbon, GT-Rennspiegel lackiert, Kotflügelspiegel Kaido, Spiegel entfernt |
| 48 | Folierung | Dinka Motorsport, Redwood Racing, Sprunk, eCola, Globe Oil, Atomic Reifen, Drift Neon, Panda Zweifarbig, Rallyestreifen Schwarz, Rallyestreifen Weiß |

## IDs

Modkit `874_dinkasre_modkit` (874), Lights `215`. Beide dürfen von keinem anderen Fahrzeug auf dem Server benutzt werden.

## Herkunft

Grundlage: „Subaru BRZ tS“ von GarageDesign3D auf gta5-mods.com, Fahrzeugmodell von BASIXHIGHQUALITY. Bitte bei Weitergabe nennen. Tuningteile, Folierungen und Texturen mit GTA-Marken sind neu gebaut.
