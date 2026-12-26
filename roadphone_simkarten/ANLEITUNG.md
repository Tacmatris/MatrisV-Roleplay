# RoadPhone 2.9.4: jedes Handy individuell, mit SIM-Karten

Individuelle Handys und SIM-Karten kann RoadPhone selbst, es war nur
ausgeschaltet. Wunschnummer und Unendlich-Guthaben kommen aus dem eigenen Script
`ms_simkarten`. Die verschlüsselten RoadPhone-Dateien bleiben unverändert.

## So funktioniert es danach

- Nachrichten, Kontakte, Fotos, Notizen, Hintergrund, PIN und App-Logins liegen
  auf dem Handy-Item. Wer das Handy hat und die PIN kennt, sieht und nutzt alles.
- Die Nummer kommt von der SIM. Ohne SIM kein Anruf und keine SMS.
- Schreiben mit einem fremden Handy läuft über dessen Nummer und Guthaben.
- Die Bank-App zeigt immer das Konto dessen, der das Handy gerade benutzt.

## Einbau

Vorher Datenbank und die Ordner `roadphone` und `ox_inventory` sichern.

1. **RoadPhone, `config.lua`:** `Config.UseMetadata = true` und unter
   `Config.Addons` `['simcard'] = true`.
2. **ox_inventory, `data/items.lua`:** `["phone"]` ersetzen und `['simcard']`
   hinzufügen (siehe `ox_inventory_items.lua`). Das vorhandene Item `sim_card`
   nicht dafür nehmen: Es ist stapelbar und wird beim Benutzen verbraucht.
3. **ox_inventory, `modules/items/client.lua`:** Der Block `Item('phone', ...)`
   muss entfernt oder auskommentiert sein.
4. **`ms_simkarten`** in den resources-Ordner legen und in der `server.cfg` nach
   `ensure roadphone` eintragen: `ensure ms_simkarten`. Danach den Server
   komplett neu starten.
5. **Alte Daten übernehmen (optional):** in der Serverkonsole `phonemigrate`
   ausführen. Jeder Spieler holt sie sich im Handy unter
   Einstellungen > Backup > "Migration Backup" zurück. Ohne diesen Schritt
   starten alle Handys leer. Alte Nummern kommen dabei nicht automatisch mit,
   dafür gibt es `/givesim`.

## Für Spieler

1. SIM beim SIM-Händler kaufen (500 $ bar, 100 Guthaben).
2. Handy > Einstellungen > SIM & Mobilfunk > SIM einsetzen.
3. Guthaben beim selben Händler aufladen. Anruf 1,0 pro Minute, SMS 0,2.

4. Am selben Händler per Target (`ms_simkarten`):
   - **Beliebiges Guthaben kaufen:** Menge frei eingeben, 2 $ pro Guthaben.
   - **Unendlich Guthaben:** einmalig 25.000 $, bleibt auf dieser SIM. Im Handy
     steht dann ein Guthaben von rund 1 Milliarde.
   - **Nummer ändern:** 5.000 $, Wunschnummer mit 4 bis 10 Ziffern. Das Guthaben
     bleibt, die alte Nummer ist weg. Kontakte haben dann noch die alte Nummer,
     Gruppenchats hängen ebenfalls an der Nummer. Eine eSIM wird dabei wieder
     zur normalen SIM.

Preise dafür: `ms_simkarten/config.lua`. Preise für SIM und Pakete sowie weitere
Händler: `roadphone/addons/simcard/config.lua`. Neue Händler in beiden eintragen.
Die SIM nicht in einen ox_inventory-Shop legen, dort bekäme sie keine Nummer.

## Admin

    /givesim <SpielerID> <Nummer> [Guthaben]

Dafür in die `server.cfg`: `add_ace group.admin command.givesim allow`

Aus anderen Scripts (Server), zum Beispiel für neue Spieler:

    exports['roadphone']:giveSimCard(source, { insert = true })

Scripts, die `users.phone_number` lesen, bekommen dort keine aktuelle Nummer
mehr. Ersatz: `exports['roadphone']:getActivePhoneNumber(source)`

## Test

1. `/rpselftest` im Spiel: Die Konsole zeigt, ob Inventar und Handy erkannt sind.
2. Spieler A: SIM kaufen, einsetzen, PIN setzen, Hintergrund ändern, SMS schreiben.
3. A gibt B das Handy. B öffnet es mit der PIN: gleicher Hintergrund, gleiche
   Nachrichten, gleiche Nummer.
4. B schreibt eine SMS: Beim Empfänger steht die Nummer von A.
5. Beim Händler Nummer ändern, dann anrufen lassen: Die neue Nummer klingelt.
6. Unendlich Guthaben kaufen, SMS schreiben und Guthaben im Handy ansehen.

Quellen: https://docs.roadshop.org/roadphonepro/metadata.md und
https://docs.roadshop.org/roadphonepro/simcards.md
