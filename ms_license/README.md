# ms_license – Ausweise & Lizenzen (MatrisV RP)

Zeigt die sechs MatrisV-Karten als **benutzbare ox_inventory-Items** an –
nur die Karte selbst, links am Bildschirmrand wie bei `jsfour-idcard`
(kein Mauszeiger, man kann sich weiter bewegen).

| Item                      | Karte                                   |
|---------------------------|-----------------------------------------|
| `ms_id_card`              | Personalausweis                         |
| `ms_driver_license`       | Führerschein (mit Klassen)              |
| `ms_vip_card`             | VIP-Ausweis                             |
| `ms_weapon_permit`        | Waffenschein (grün)                     |
| `ms_weapon_permit_ext`    | Erw. Waffenschein STG/SSG – Fahrzeug (gelb) |
| `ms_weapon_permit_public` | Erw. Waffenschein STG/SSG – öffentlich (rot) |

## Funktionen

- **Benutzen** (Doppelklick / Hotbar): Steht ein Spieler in **3 m** Umkreis
  (Spieler vor dir werden bevorzugt), sieht **er** deine Karte.
  Steht niemand in der Nähe, siehst **du** sie selbst.
- **Rechtsklick → „Selbst ansehen“** im Inventar: Du schaust die Karte immer selbst an.
- **Daten stecken im Item** (Metadata): Name, Geburtsdatum, Nummer usw. werden beim
  Ausstellen fest ins Item geschrieben. Klaut Spieler 2 den Ausweis von Spieler 1,
  zeigt Spieler 2 beim Vorzeigen die Daten von **Spieler 1**.
- Beim Hovern im Inventar steht Inhaber, Nummer und Ablaufdatum.
- Schließen mit **Backspace** oder **ESC**, sonst automatisch nach 15 s (`config.lua`).
- Der Server prüft Slot, Item und Abstand selbst – Clients können keine fremden
  Karten fälschen.

## Installation

Benötigt: **ox_lib** (≥ 3.0), **ox_inventory** (≥ 2.20), **ox_target** und **OneSync**.
Empfohlen: **screenshot-basic** für scharfe Passfotos.
Die Item-Bilder werden direkt aus `ms_license` geladen – nichts nach ox_inventory kopieren.

1. Ordner `ms_license` in deinen `resources`-Ordner legen.
2. Inhalt von `install/ox_inventory_items.lua` in `ox_inventory/data/items.lua` einfügen.
3. In der `server.cfg` **nach** `ox_lib`, `ox_inventory` und deinem Framework:
   ```
   ensure ms_license
   ```

Unterstützt **ESX** (esx_identity), **QBCore** und **Qbox**; ohne Framework wird
der FiveM-Name verwendet.

## Bürgeramt (ox_target)

Kein Blip und kein Marker: Am Rathaus (Rockford Hills) ist eine **ox_target-Zone**.
Mit dem Target-Auge anvisieren → **„Bürgeramt“**. Optional kann pro Standort ein
Sachbearbeiter-NPC gesetzt werden (`ped = { model = ..., heading = ... }`), dann
visiert man den NPC an.

- **Personalausweis / Führerschein beantragen** (Gebühr, `Config.Office.Licenses`).
  Beim Beantragen wird direkt das Passfoto gemacht.
  Den Führerschein gibt es nur mit bestandener Fahrprüfung.
- **Passfoto erneuern**: neues Foto für alle eigenen Karten im Inventar.
- Waffenscheine werden angezeigt, sind aber gesperrt („Nur über das DOJ“).
- VIP-Ausweis ist dort standardmäßig aus (`vip = false`), Preis eintragen zum Aktivieren.
- Standorte, NPC, Target-Reichweite, Preise und Konto (`cash`/`bank`): `Config.Office`.

## DOJ – Waffenscheine

Waffenscheine kann **nur der Job `doj`** ausstellen (`Config.DOJ.Jobs`, inkl. Mindest-Rang;
bei QBCore/Qbox nur im Dienst). Admins können weiterhin `/givelicense` nutzen.

- **`/doj`** öffnet das Menü mit allen Bürgern im Umkreis von 3 m.
- Bürger auswählen → Waffenschein **ausstellen** oder **entziehen** (mit Bestätigung).
- Beim Ausstellen wird **automatisch ein Foto des Bürgers** gemacht und auf die Karte gesetzt
  (Maske, Brille usw. werden dafür kurz abgenommen).
- Im Inventar steht „Ausgestellt von: DOJ · Name“.
- Der grüne Waffenschein wird zusätzlich in `esx_license` als `weapon` eingetragen
  bzw. entfernt (z.B. für esx_weaponshop) – einstellbar über `esxLicense`.
- Leere Waffenschein-Items (z.B. per `/giveitem`) werden **nicht** automatisch
  ausgefüllt und gelten als ungültig.

## Nationalität (um-multicharacter / ESX)

um-multicharacter (v4.7.3-esx) speichert **keine** Nationalität: Das Erstellungsformular
sendet nur Vorname, Nachname, Geburtsdatum, Geschlecht und Größe. Deshalb:

- Nach dem ersten Spawn eines **neuen Charakters** erscheint einmalig das Fenster
  **„Deine Nationalität“** (Liste mit Suche, `Config.NationalitySelect.Options`).
- Gespeichert wird in der Tabelle `users`, Spalte `nationality` (wird beim Start
  automatisch angelegt). Sie steht danach auf allen Ausweisen.
- Bestehende Charaktere ohne Nationalität werden beim nächsten Login einmal gefragt
  (`AskExisting`).
- Nur das Team kann sie danach ändern: `/setnationality [id] [Land]`.
- QBCore/Qbox: `charinfo.nationality` wird automatisch benutzt.

**Tipp – Personalausweis als Starter-Item:** In `um-multicharacter/config.lua` bei
`Config.StarterItems` den Eintrag `identitycard` durch `ms_id_card` ersetzen:

```lua
{ item = 'ms_id_card', amount = 1 },
```

Der Ausweis wird dann automatisch mit den Charakterdaten ausgefüllt. Foto und
Nationalität kommen dazu, sobald der Spieler seine Nationalität gewählt hat.

## Passfoto

Jede Karte bekommt beim Ausstellen ein Foto vom Inhaber:

- **Scharfes Kamerafoto** (wenn `screenshot-basic` läuft): Eine Kamera fährt kurz vor das
  Gesicht (Hintergrund unscharf), das Bild wird als 360×480-Passbild gespeichert.
  Der Spieler sieht dafür ca. eine halbe Sekunde die Kamera-Ansicht.
- Ohne screenshot-basic: GTA-Headshot (transparent, aber nur 128 px), wird hochskaliert
  und nachgeschärft. Einstellbar über `Config.Photo.Method`.

- Für das Foto werden **Maske, Brille, Hut/Helm und Ohr-Accessoires** kurz abgenommen
  und danach sofort wieder angezogen (`Config.Photo`).
- Das Foto wird **pro Karte** auf dem Server gespeichert (Resource-KVP). Ein geklauter
  Ausweis zeigt also weiter das Gesicht des echten Inhabers.
- Alte Karten ohne Foto: Benutzt der Inhaber selbst die Karte, wird das Foto nachgeholt.
- Neues Foto = neue Karte ausstellen.

## Führerschein + esx_dmvschool / esx_license

Bei ESX liest der Führerschein die Klassen direkt aus `esx_license` (Tabelle
`user_licenses`), die `esx_dmvschool` beim Bestehen einträgt:

| esx_license-Typ | Klasse auf der Karte |
|-----------------|----------------------|
| `drive_bike`    | M (Motorrad)         |
| `drive`         | B (PKW)              |
| `drive_truck`   | C (LKW)              |

- Nur bestandene Prüfungen stehen auf der Karte (`dmv` = nur Theorie, keine Klasse).
- Fahrprüfung bestanden → Führerschein kommt automatisch ins Inventar (`AutoGive`).
- Weitere Prüfung bestanden → der eigene Führerschein bekommt die neue Klasse.
- Klasse entzogen (`esx_license:removeLicense`, z.B. durch die Polizei) → Klasse
  verschwindet; sind alle weg, wird der eigene Führerschein eingezogen.
- Beim Benutzen wird der eigene Führerschein nochmal mit der DB abgeglichen.
- Ein **geklauter** Führerschein behält die Klassen des Inhabers von damals.
- `/givelicense ... driver` gibt nur aus, wenn mindestens eine Klasse bestanden ist;
  der Klassen-Parameter wird dann ignoriert.

Einstellungen: `Config.DriverSync` in `config.lua` (z.B. weitere Typen zuordnen).

## Karten ausgeben

**Admin-Befehl** (Gruppe `group.admin`, siehe `Config.AdminGroup`):

```
/givelicense [id] [typ] [klassen]
/givelicense 12 id
/givelicense 12 driver A,B,C
/givelicense 12 weapon_public
```

Typen: `id`, `driver`, `vip`, `weapon`, `weapon_ext`, `weapon_public`

**Aus anderen Scripts** (z.B. Rathaus, Fahrschule, Waffenladen):

```lua
-- server-side
exports.ms_license:GiveLicense(source, 'driver', { classes = { 'B', 'C' } })

-- Hat der Spieler einen EIGENEN Waffenschein? (geklaute Karten zählen nicht)
if exports.ms_license:HasOwnLicense(source, 'weapon') then ... end
```

Auch `/giveitem 12 ms_id_card 1` funktioniert: leere Karten werden beim Erstellen
automatisch mit den Daten des Empfängers versehen (`Config.AutoStamp`).

## Anpassen

- Position / Größe der Karte: `Config.Display` in `config.lua`
- Umkreis: `Config.ShowDistance`
- Gültigkeit, Nummern-Präfix, Standard-Führerscheinklassen: `Config.Licenses`
- Kartenaussehen: `html/cards/<typ>.html` (Platzhalter wie `{{lastname}}`)
