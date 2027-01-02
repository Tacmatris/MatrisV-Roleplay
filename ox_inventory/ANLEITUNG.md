# ox_inventory: Läden, Magazine, Werfen, Geldtaschen

## Einbauen

1. Mach ein Backup von deinem alten `ox_inventory` und der Datenbank.
2. Kopiere den Ordner über den alten. **`web/images` nicht ersetzen, sondern zusammenführen**: Darin liegen nur die neuen Bilder.
3. In der `server.cfg` müssen `ox_lib`, `oxmysql`, `es_extended` und `ox_target` vor `ox_inventory` starten.
4. Starte den Server neu (nicht nur die Resource). Die Tabelle `ox_inventory_shelves` legt das Script selbst an.

Probier es erst auf einem Testserver aus.

## Wo stelle ich was ein?

| Datei | Inhalt |
| --- | --- |
| `data/shops_vorlage.lua` | Deine alten Shops mit allen Items, Preisen und Koordinaten. Wird nicht geladen |
| `data/shops.lua` | Alte Shops einzeln wieder einschalten, z.B. `local aktiv = { 'PoliceArmoury' }` |
| `data/stores.lua` | Neue Läden: Preise, Regal-Props, Koordinaten, Alarm, Korb, Kartenleser |
| `data/magazines.lua` | Welches Magazin passt in welche Waffe, Größe, Preis |
| `data/shopprops.lua` | Props, die der Ladeneditor zur Auswahl anbietet |
| `data/throwing.lua` | Wurfweiten nach Gewicht, was zerbricht, was zu schwer ist |
| `data/moneybags.lua` | Beträge, Platz und Props der Geldtaschen |
| `data/items_extra.lua` | Die neuen Items (Lebensmittel, Haushalt, Taschen) |

## Läden

- **ox_target** öffnen (Standard: ALT), ein Produkt anschauen und „nehmen“ anklicken. Der Charakter holt genau dieses Teil vom Regal.
- Ohne Korb geht ein Teil, Rubbellose bis 10. Den Korb (20 Teile) gibt es an der Kasse.
- Wer einen Korb nimmt, benutzt automatisch das Emote `basket` (`/e basket` aus rpemotes-reborn). Die Ware liegt sichtbar in diesem Korb. Was nicht hineinpasst, steht nur auf dem Einkaufszettel. Zum Bezahlen steht der Korb auf dem Boden.
- In Waffenläden gibt es keinen Korb. Dort gehen bis zu 6 Teile auf einmal (`handsWithoutBasket`).
- Einkaufszettel: **Pfeil hoch/runter** wählt aus, **Rücktaste** legt zurück ins Regal.
- Kasse mit ox_target anschauen, dann bar oder Karte. Für die Karte braucht man das Item `debitcard`. Die Karte mit der Maus an das Lesegerät halten, bis es piept.
- Wer mit unbezahlter Ware geht, löst bei `police`, `lssd` und `usms` einen Alarm aus.

Viele Regal-Props in GTA sind eine ganze Reihe aus einem Stück. So geht das Script damit um (`goods` in `data/stores.lua`):

- **Einzelnes Produkt:** verschwindet, wenn man es nimmt.
- **Reihe gleicher Produkte:** wird durch einzelne Props ersetzt, es fehlt nur das genommene Teil. Sieht das in einem Laden nicht gut aus, stell `splitRows = false`.
- **Alles Größere** (Regal, Ständer, Kühlschrank): bleibt immer stehen. Das Produkt kommt trotzdem in die Hand. Bei gemischten Regalen wählt man aus einer Liste.

### Kühlschrank mit Getränken

In den Fächern von `v_ret_ml_fridge` stehen echte Flaschen und Dosen, jede lässt sich einzeln nehmen. Was drinsteht, legt die Liste `getraenke` in `data/stores.lua` fest. Weitere Models trägst du unter `racks` ein.

Die Höhe der Fächer sucht das Script selbst. Schwebt etwas oder steht es zu tief, stell dich davor und nimm `/ladeneditor`, „Fächer einstellen“. Das gilt dann für alle gleichen Kühlschränke.

### Jeder Laden hat andere Ware

Jedes Regal bekommt eine eigene Abteilung (Backwaren, Konserven, Obst ...), und jeder Laden hat eine andere Auswahl davon. Die Auswahl bleibt nach einem Neustart gleich. In `data/stores.lua`:

- `lists`: die Abteilungen und ihre Items
- `types.markt.sortiment`: aus diesen Abteilungen wird gewählt, `different` sagt, wie viele ein Laden bekommt
- Festlegen kannst du es pro Laden mit `sortiment = { 'obst', 'snacks' }` beim jeweiligen Laden.

Das Obst aus dem Laden heißt `apple2`, `banana2`, `orange2` und so weiter und steht in `data/items_extra.lua`.

### Waffenladen: Vitrine und 3D-Ansicht

Die Waffen und die Taschenlampe liegen in der Vitrine. Mit ox_target „ansehen“ öffnet die 3D-Ansicht:

| Taste | Wirkung |
| --- | --- |
| Maus | Waffe drehen |
| Mausrad | näher und weiter weg |
| Pfeil links/rechts | andere Waffe |
| F | Taschenlampe an- und abbauen (nur wenn sie an die Waffe passt) |
| E | Waffe nehmen, mit Taschenlampe, wenn sie dran ist |
| Rücktaste | zurück |

Bezahlt wird an der Kasse. Liegen die Waffen nicht richtig, nimm `/ladeneditor`, „Waffenvitrine einrichten“: auf die Vitrine schauen, Mausrad dreht, Pfeil hoch/runter ändert die Höhe, links/rechts den Abstand, E speichert. Pro Waffenladen gibt es einen Platz.

### Waffen einzeln platzieren (Admin)

Im Waffenladen `/shopscreator` öffnen, den Laden wählen, dann „Waffen einzeln platzieren“ (auch in `/ladeneditor`):

- **Anschauen und verschieben:** Waffe anschauen, **E** nimmt sie auf, **E** legt sie ab. Danach geht es gleich mit der nächsten weiter.
- **Waffe aus der Liste, „Hinstellen“:** auf Theke, Wand oder Regal zielen und ablegen. Auch lange Waffen, auch mehrmals dieselbe.

| Taste | Wirkung |
| --- | --- |
| F | Waffe folgt dem Blick oder bleibt stehen |
| Mausrad | drehen |
| Shift + Mausrad | kippen |
| Strg + Mausrad | rollen |
| Pfeile | schieben |
| Bild hoch/runter | höher, tiefer |
| Alt dazu halten | alles feiner |
| G | liegend, stehend, hochkant |
| E | ablegen |
| Entf | nicht mehr ausstellen |
| Rücktaste | abbrechen, alles bleibt wie vorher |

Nur diese eine Waffe ändert sich. Alle, die du nicht anfasst, bleiben automatisch in der Vitrine. „Automatisch in die Vitrine“ macht es rückgängig.

### /shopscreator (Admin)

Hier legst du Läden an und bearbeitest sie, auch die aus `data/stores.lua`.

1. Stell dich dorthin, wo die Kasse sein soll, und wähle „Neuer Laden“.
2. Name, Art und Größe eingeben. „Eigener Laden“ verkauft nur, was du einträgst. Die anderen Arten bringen ihr fertiges Sortiment mit. Wer mit unbezahlter Ware weiter weg geht als die Größe, löst den Alarm aus.
3. Lizenz für den ganzen Laden auswählen oder „Keine Lizenz nötig“.
4. Ware hinzufügen: Preis, Lizenz, Stück pro Kauf und Abteilung. Jedes Regal im Laden zeigt eine Abteilung, der Rest liegt an der Kasse.

**Lizenzen:** Zur Auswahl steht alles aus der ESX-Tabelle `licenses`. Mit „Neue Lizenz anlegen“ trägst du dort eine weitere ein. Geprüft wird auf dem Server, sobald jemand die Ware nimmt (Tabelle `user_licenses`). Vergeben wird eine Lizenz wie der Waffenschein über `esx_license`:

```lua
TriggerEvent('esx_license:addLicense', source, 'jagdschein')
```

**Preis oder Lizenz von vorhandener Ware ändern:** dieselbe Ware im Laden noch einmal hinzufügen. Das gilt nur in diesem Laden. Beispiel: Pistole im Waffenladen ohne Waffenschein.

Läden aus `data/stores.lua` lassen sich nicht löschen, aber mit „Änderungen zurücksetzen“ auf die Datei zurückstellen. Die Rechte kommen wie bei `/ladeneditor` aus `data/creator.lua`.

### /ladeneditor (Admin)

Damit stellst du eigene Ware in Regale, setzt Kassen und Körbe, ordnest Props einem Item zu, und richtest Waffenvitrinen und Kühlschrank-Fächer ein. Nötig für eigene MLOs, in denen das Script keine bekannten Props findet.

**Props tauschen, verschieben, entfernen:** Regal, Kühlschrank, Kasse, Deko oder einzelne Ware anschauen.

| Taste | Wirkung |
| --- | --- |
| E | anfassen, danach mit E wieder ablegen |
| Q / R | beim Anfassen: vorheriges / nächstes Prop |
| H | beim Anfassen: nach Namen suchen, zum Beispiel „Cola“ oder „Regal“. Ein Model-Name geht auch |
| Entf | entfernen |
| G | beim Anschauen: nur ein Teil oder das ganze Regal. Beim Anfassen: aufrecht oder liegend |
| Rücktaste | abbrechen, fertig |

Drehen und schieben geht wie bei den Waffen. Das Prop steht danach genau so, wie du es gedreht hast.

**Suche:** Ein Teil des Namens reicht, Groß- und Kleinschreibung und Umlaute sind egal. Die Treffer haben Bilder, Ware mit Preis steht oben. Nimmst du bei Ware mit H eine andere Ware, wird sie auch als diese verkauft. „Nur das Aussehen“ ändert nur das Prop. Eigene Suchwörter trägst du in `data/stores.lua` bei `searchWords` ein.

- Ein getauschtes Regal verkauft weiter, eine getauschte Kasse bleibt Kasse, getauschte Ware bleibt dieselbe Ware.
- „Neues Prop hinstellen“: bekannte Regale, Kühlschränke und Kassen funktionieren sofort, alles andere ist Deko.
- „Ware ins Regal stellen“: Ware nach Namen suchen, anklicken, hinstellen. Auch hier wählst du mit Q, R und H ein anderes Prop.
- „Entfernte Props zurückholen“ stellt Props aus der Map wieder hin, einzeln oder alle. Selbst hingestellte Props sind nach dem Entfernen gelöscht.
- Eigene Props für die Auswahl trägst du in `data/shopprops.lua` ein.
- Was fest zur Map gehört (Wände, manche eingebauten Regale), kann das Script nicht ändern. Der Editor sagt das beim Anschauen.

### Läden, die Spielern gehören

Dafür gibt es das eigene Script `playershops` mit eigener Anleitung (`playershops/ANLEITUNG.md`). Es benutzt die Regale, den Korb und die Kasse von hier. Ein Spielerladen erscheint nicht im `/shopscreator`, sondern nur in `/playershops`. Wie viel ein Besitzer hinstellen darf, steht in `data/stores.lua` bei `playerStores`.

## Magazine

- Magazin **oder** Munition benutzen, Anzahl wählen: So viele Schuss hast du danach.
- **R** nimmt das vollste passende Magazin. Das alte fällt auf den Boden und lässt sich aufheben.
- Gleich volle Magazine stapeln sich.
- Waffen, die ein Spieler schon hat, behalten ihre geladene Munition.

**Wichtig:** Im Waffenladen gibt es nur Magazine, die in `data/magazines.lua` einen `price` haben (Pistolen, Schrot). Magazine für Gewehre, Maschinenpistolen usw. musst du selbst ausgeben: über Dealer, Crafting, eine Waffenkammer, `/giveitem`, oder indem du einen `price` einträgst.

Werfer, Muskete, Feuerlöscher und Ähnliches laden weiter ohne Magazin (Liste `direct`).

## Werfen

Rechtsklick auf ein Item, **Werfen**. Links zeigen zwei kleine Balken die Weite (oben) und die Kraft (unten). **Mausrad** = Weite, **Q/E** = Kraft, **Linksklick** wirft, **Rechtsklick** bricht ab.

Volle Wasserflasche bis 100 m, Waffen bis 50 m. Motoren und alles ab 25 kg fallen direkt hin. Glas zersplittert, Geräte gehen kaputt; beides kann man nicht mehr aufheben.

## Geldtaschen

| Item | Bargeld |
| --- | --- |
| `moneybag` | 10.000 bis 99.999 $ |
| `dufflebag_small` | 100.000 bis 999.999 $ |
| `dufflebag_big` | ab 1.000.000 $ |
| `cashcase` | bis 999.999 $ |

- Tasche benutzen: Geld einpacken, herausnehmen, öffnen oder auf den Boden legen.
- Ab dem Mindestbetrag hat man sie sichtbar in der linken Hand.
- Spieler mit ox_target anschauen, **Geldtasche anbieten**. Der andere hat 10 Sekunden: **Y** nimmt an, **X** lehnt ab. Beim Geldkoffer sieht man dabei den offenen Koffer.
- Am Boden kann jeder die Tasche durchsuchen. In Duffletaschen passt auch anderes, z.B. Drogen.

## Lage der Props anpassen

Sitzt Korb oder Tasche nicht gut in der Hand, trag in `data/stores.lua` (`grip` beim Korb-Model) oder `data/moneybags.lua` ein:

```lua
grip = { pos = vec3(0.3, 0.0, 0.0), rot = vec3(0.0, -90.0, 0.0) }
```

**Einkaufskorb:** Das Script nimmt `bzzz_prop_shop_basket_a`, den Korb aus dem Emote. Den streamt rpemotes-reborn, er liegt nicht in diesem Script. Fehlt er, kommt ein Ersatz aus GTA. Heißt dein Befehl anders, ändere `basket.commands` in `data/stores.lua`. Für einen anderen Korb trag dort bei `models` seine Innenmaße (`space`) ein, sonst schätzt das Script sie vorsichtig.

**Kartenterminal:** GTA hat keins, das Script nimmt ein Tastenfeld. Streamst du ein eigenes, trag es bei `terminal` ganz vorn ein. Liegt ein eigenes Kartenterminal verkehrt herum auf der Theke, dreh es mit `turn` (Grad). `terminalLean` bestimmt, wie stark das Gerät zum Spieler geneigt ist.

## Für andere Scripts (Server)

```lua
-- Diebstahl, z.B. fürs Dispatch
AddEventHandler('ox_inventory:shopTheft', function(source, data) end)
-- Bezahlt: data.store, data.total, data.method ('cash' oder 'card')
AddEventHandler('ox_inventory:storePaid', function(source, data) end)
```
