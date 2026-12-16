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

1. Ordner `ms_license` in deinen `resources`-Ordner legen.
2. Inhalt von `install/ox_inventory_items.lua` in `ox_inventory/data/items.lua` einfügen.
3. Bilder aus `install/images/` nach `ox_inventory/web/images/` kopieren.
4. In der `server.cfg` **nach** `ox_lib`, `ox_inventory` und deinem Framework:
   ```
   ensure ms_license
   ```

Unterstützt **ESX** (esx_identity), **QBCore** und **Qbox**; ohne Framework wird
der FiveM-Name verwendet.

## Passfoto

Jede Karte bekommt beim Ausstellen ein Foto vom Inhaber:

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
