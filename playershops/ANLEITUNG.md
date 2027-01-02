# playershops: Spieler besitzen Läden

Der Admin richtet einen Laden fertig ein. Ein Spieler kauft ihn, bestellt Ware am PC, räumt sie ein, legt die Preise fest und öffnet oder schließt den Laden.

Regale, Korb, Kasse und Diebstahl kommen aus dem angepassten `ox_inventory` aus diesem Repository. Mit dem normalen `ox_inventory` läuft das Script nicht.

## Einbauen

1. Beide Ordner austauschen oder hinzufügen: `ox_inventory` und `playershops`. Bei `ox_inventory/web/images` die Bilder dazukopieren, den Ordner nicht ersetzen.
2. In der `server.cfg` in dieser Reihenfolge starten:

```
ensure oxmysql
ensure ox_lib
ensure es_extended
ensure ox_target
ensure ox_inventory
ensure playershops
```

3. Server neu starten. Die Tabelle `playershops` legt das Script selbst an.

Wer `/playershops` benutzen darf, steht in `config.lua` bei `adminGroups`.

## Laden einrichten (Admin)

`/playershops` eingeben und wählen:

- **Neuer Laden:** Stell dich vorher dorthin, wo die Kasse sein soll.
- **Vorhandenen Laden nehmen:** Aus einem normalen Laden wird ein Spielerladen. Wird der Spielerladen gelöscht, ist der normale wieder da.

Danach das Menü des Ladens durchgehen:

| Punkt | Nötig? | Was passiert |
| --- | --- | --- |
| Vorhandenen PC auswählen / PC hinstellen | ja | Hier kauft man den Laden und bestellt Ware |
| Lieferplatz | ja | Hier erscheinen die Kartons. Die Vorschau zeigt, wie sie stehen, Mausrad dreht |
| Regale, Kasse und Props einrichten | wenn noch keine da sind | Öffnet den Ladeneditor |
| Lager | nein | Hier gibt man die Kartons ab. Ohne Lager geht das am PC |
| Türen | nein | Sind abgeschlossen, wenn der Laden zu ist. Bei Doppeltüren beide Flügel auswählen |
| Startware | nein | Damit sind Lager und Regale beim Kauf schon gefüllt |
| Bestellbare Abteilungen | nein | Ohne Auswahl alles außer Waffen, Munition, Magazinen und Zubehör |
| Name, Preis und Größe | ist gesetzt | Kaufpreis und Umkreis um die Kasse |

Zum Schluss **Zum Verkauf freigeben**. Der Laden bekommt ein Zeichen auf der Karte, und am PC steht „Laden kaufen“. Mit **Einem Spieler geben** bekommt ihn jemand direkt und ohne Bezahlung.

## Laden führen (Spieler)

1. **Kaufen:** PC anschauen, „Laden kaufen“. Das Geld geht vom Bankkonto ab.
2. **Bestellen:** PC benutzen, „Bestellen“. Bezahlt wird aus der Ladenkasse oder vom eigenen Konto.
3. **Einlagern:** Nach 4 bis 7 Minuten stehen die Kartons am Lieferplatz. Karton nehmen, zum Lager tragen, „Karton ins Lager stellen“. Mit G stellt man ihn ab.
4. **Einräumen:** „Laden einräumen“ am Lager oder PC. Ware ins Regal stellen, Regale und Deko hinstellen, umräumen. Was der Admin hingestellt hat, lässt sich nicht wegnehmen, nur die Ware darin.
5. **Preise:** Am PC unter „Ware und Preise“. Dort lässt sich Ware auch aus dem Verkauf nehmen.
6. **Öffnen und schließen:** Am PC oder an einer Tür. Ist der Laden zu, kann niemand etwas nehmen. Wer noch etwas im Korb hat, darf bezahlen, und von innen kommt man immer heraus.

Im Regal steht nur so viel, wie im Lager ist. Verkaufte Plätze füllen sich nach 10 Minuten von selbst oder sofort mit „Regale auffüllen“. Die Regale selbst verschwinden nicht.

Außerdem:

- **Personal:** darf bestellen, einräumen, Preise ändern, öffnen und schließen. Geld auszahlen, Ware mitnehmen und den Laden verkaufen darf nur der Besitzer.
- **Eigene Ware:** Am Lager Items aus dem Inventar einlagern und zum eigenen Preis verkaufen. Waffen, Magazine und Gegenstände mit eigenen Daten gehen nicht.
- **Ladenkasse:** Einnahmen landen dort, auch wenn der Besitzer nicht online ist.
- **Diebstahl:** Geklaute Ware fehlt im Bestand, Besitzer und Personal bekommen eine Nachricht.
- **Verkaufen:** an eine Person daneben zum freien Preis oder an den Staat für die Hälfte des Kaufpreises.

## Was steht wo in `config.lua`?

| Eintrag | Bedeutung | Jetzt |
| --- | --- | --- |
| `maxShops` | Läden pro Spieler | 1 |
| `maxStaff` | Angestellte pro Laden | 8 |
| `sellBack` | Anteil beim Verkauf an den Staat | 0.5 |
| `order.minutes` | Lieferzeit in Minuten | 4 bis 7 |
| `order.priceFactor` | Einkaufspreis im Verhältnis zum normalen Preis | 0.6 |
| `order.maxCartons`, `order.maxOpen` | Kartons pro Bestellung, Bestellungen gleichzeitig | 12, 2 |
| `order.cartonSizes`, `order.cartonSize` | Teile pro Karton | 12, bei teurer Ware weniger |
| `order.restricted` | Abteilungen, die der Admin erst freischalten muss | Waffen, Munition, Magazine, Zubehör |
| `delivery.model` | Karton-Prop | `prop_cs_cardbox_01` |
| `carry.pos`, `carry.rot` | Lage des Kartons in den Händen | |
| `stock.max`, `stock.refillMinutes` | Platz im Lager, Nachfüllen in Minuten | 3000, 10 |
| `price.maxFactor` | höchstens so viel mal der normale Preis | 5 |
| `price.tax` | Abgabe an den Staat bei jedem Verkauf | 0 |
| `furniture` | Besitzer darf Regale und Deko hinstellen | ja |
| `pcModels` | PCs zur Auswahl beim Hinstellen | |

Welche Ware es gibt, was sie normal kostet und in welcher Abteilung sie steht, kommt aus `ox_inventory/data/stores.lua`. Neue Items dort eintragen, dann lassen sie sich auch bestellen.
