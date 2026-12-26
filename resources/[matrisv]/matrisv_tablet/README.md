# MatrisV Tablet

Tablet für FiveM (ESX Legacy) mit Oberfläche in HTML, CSS und JavaScript und Anbindung über Lua und oxmysql. Kein Build-Schritt, keine externen Server: Schrift, Icons und Hintergründe liegen in der Resource.

## Im Browser ausprobieren

`web/index.html` doppelklicken. Links unten öffnet „Spiel simulieren" ein Bedienfeld für alles, was sonst aus dem Spiel kommt: Meldungen, Akku, Jobwechsel, Beschlagnahmung.

- PIN: `1234`
- Code im App Store für die Untergrund-App: `NACHTSCHICHT`
- Alt halten: Walk-Mode. Esc: zurück oder schließen.

Das Bedienfeld erscheint nur im Browser, nie im Spiel.

## Installation

Voraussetzungen: `es_extended`, `oxmysql`, OneSync. Optional: `esx_billing`, `esx_addonaccount`, `esx_license`, `ox_inventory`.

1. Ordner `[matrisv]` nach `resources` kopieren.
2. `sql/install.sql` in die ESX-Datenbank einspielen. Mit `ox_inventory` die letzte Zeile (Tabelle `items`) weglassen.
3. In der `server.cfg` nach ESX eintragen:
   ```
   ensure matrisv_tablet
   ```
4. `config/config.lua` durchgehen: Item, Taste, Akku, Ladestationen.

Mit `ox_inventory` zusätzlich in `data/items.lua`:

```lua
['tablet'] = { label = 'Tablet', weight = 500, stack = false, close = true },
```

Dort merkt sich jedes Item die Seriennummer des ersten Besitzers. Nimmt die Polizei es ab und benutzt es, öffnet sich das fremde Gerät im Sperrbildschirm. Ohne `ox_inventory` haben Items keine Seriennummer; dann öffnet ein eigenes Skript das Gerät mit `openDevice`.

## Ordnerstruktur

```
matrisv_tablet/
├─ fxmanifest.lua
├─ config/config.lua         alle Einstellungen
├─ client/
│  ├─ main.lua               öffnen, schließen, Walk-Mode, Tablet in der Hand
│  ├─ bridge.lua             Oberfläche <-> Spiel, Exports
│  └─ world.lua              Akku, Wetter, Uhrzeit, Personen in der Nähe
├─ server/
│  ├─ router.lua             nimmt alle Anfragen an, prüft Sperre und Besitzer
│  ├─ device.lua             Geräte, PIN, Sitzungen, Einstellungen
│  ├─ main.lua               Item, Befehl, Exports
│  └─ modules/               ein Modul je Bereich: profile, bills, notes, vehicles, events, links, search
├─ sql/                      install.sql einmal einspielen, die anderen laufen automatisch
└─ web/
   ├─ index.html
   ├─ css/                   tokens (Farben, Maße), shell, components, apps, demo
   ├─ js/core/               Vorlagen, Zustand, Ton, Server-Anfragen, App-Gerüst
   ├─ js/components/         Bausteine, Diagramme, Karte, Kamerabilder
   ├─ js/shell/              Sperrbildschirm, Dynamic Island, Kontrollzentrum, Homescreen, Fenster
   ├─ js/apps/               eine Datei je App
   ├─ js/demo/               Beispieldaten und Browser-Bedienfeld
   └─ examples/              Muster für eine App aus einer anderen Resource
```

## Stand der Anbindung

| Bereich | Quelle |
| --- | --- |
| Ausweis, Geld, Job, Lizenzen | `users`, `jobs`, `user_licenses` |
| Rechnungen ansehen und vom Konto bezahlen | `billing` (esx_billing), eigener Verlauf |
| Notizen, PIN, Einstellungen, Akku | eigene Tabellen |
| Events: ankündigen, absagen, Meldung an alle Spieler | eigene Tabelle, legt sich beim Start selbst an |
| QR-Codes: Webseiten der Fraktionen | eigene Tabelle, legt sich beim Start selbst an |
| matrisv.org: Suchmaschine Matrose | Tavily oder Brave Search, ohne Schlüssel Wikipedia |
| MyCar: Zustand, Standort, Schloss, Kofferraum, Motor, Hupe | `owned_vehicles` und Fahrzeuge auf der Karte |
| Wetterlage, Uhrzeit, Position, Wegpunkte, Personen in der Nähe, Taschenlampe | Client |
| „Wo ist?", Verkehr, Pannenhilfe, Finanzen, Tickets, Kalender, Mail, Dateien, Kameras, Fotos, Business, Lager, MDT, Börse, News, Untergrund | Oberfläche fertig, Beispieldaten |

`Config.DemoData = true` zeigt die unteren Apps mit Beispieldaten und einem Hinweis. **Für den Live-Betrieb auf `false` stellen**, dann melden sie „Noch nicht verbunden" und die passenden Widgets verschwinden.

Kamera-Feeds und Fotos sind gezeichnete Szenen. Echte Bilder aus dem Spiel brauchen eine Skriptkamera und `screenshot-basic`; das ist ein eigener Ausbauschritt.

## Events

Spieler kündigen in der Events-App etwas an: Name, Erklärung, Art, Beginn und Treffpunkt auf der Karte. Alle Spieler auf dem Server bekommen sofort eine native GTA-Meldung mit Tablet-Bild und dem Titel „Neues Event", auch ohne eigenes Tablet. In der App erscheint das Event mit Route.

Wartezeit, Höchstzahl, erlaubte Jobs und Admin-Gruppen stehen in `Config.Events`. Das Bild der Meldung ist `web/assets/tablet.png` (128 × 128).

## QR-Codes der Fraktionen

Der Chef einer Fraktion (Rang `boss`) öffnet die App QR-Codes, tippt auf + und trägt Name und Adresse ein. Alle Spieler sehen den Code sofort in dieser App und die Webseite auf matrisv.org. Der Code enthält nur die Adresse selbst, deshalb öffnet ihn jede echte Handykamera vom Bildschirm.

Erlaubt sind Adressen mit `https://` und einer Domain. Andere Ränge, gesperrte Domains und die Höchstzahl stehen in `Config.Links`. Admins können jeden Eintrag löschen.

## matrisv.org und Matrose

Der Browser startet auf matrisv.org. Das ist eine Adresse im Spiel, sie muss nicht registriert sein. Dort liegt die Suchmaschine Matrose. Für die Suche im ganzen Internet braucht sie einen Schlüssel:

1. Auf `app.tavily.com` anmelden und den Schlüssel kopieren, er beginnt mit `tvly-`.
2. In die `server.cfg`, vor `ensure matrisv_tablet`:
   ```
   set matrisv_search_key "tvly-..."
   ```
   Immer `set`, nie `setr`: Sonst könnten Spieler den Schlüssel auslesen.
3. Server neu starten.

Ein Schlüssel von Brave Search funktioniert an derselben Stelle. Brave filtert Inhalte für Erwachsene, bei Tavily gibt es hier keinen Filter. Ohne Schlüssel und bei aufgebrauchtem Kontingent sucht Matrose in Wikipedia, die Knöpfe „Am PC weitersuchen" und „Am PC öffnen" benutzen den echten Browser des Spielers.

Viele große Seiten verbieten die Anzeige in fremden Fenstern, darunter Google, YouTube und Instagram. Das Tablet zeigt dann den QR-Code und den Knopf für den PC. Einzelne YouTube-Videos laufen im Tablet. Wer eine eigene Seite einbinden will, darf dort weder `X-Frame-Options` noch `frame-ancestors` setzen.

Beim Öffnen einer Webseite sieht deren Betreiber wie bei jedem Browser die IP-Adresse des Spielers.

## Eine App anbinden

Welche Aktionen eine App schickt, steht in ihrer Datei (`T.run('mail:send', …)`), die erwartete Datenform in `web/js/demo/data.js`. Dazu gehört ein Modul in `server/modules/`:

```lua
-- server/modules/mail.lua
Router.provide('mails', function(owner)          -- füllt T.data.mails beim Entsperren
    return MySQL.query.await('SELECT …', { owner })
end)

Router.register('mail:send', {}, function(ctx, p)
    local subject = Util.text(p.subject, 120)    -- Eingaben immer kürzen und prüfen
    if subject == '' then return Util.fail('Der Betreff fehlt.') end
    -- speichern …
end)
```

Heißt der Datenbereich anders als die App, trägt die App ihn mit `needs: ['mails']` ein. Zeiten sind Millisekunden (`os.time() * 1000`). Die Oberfläche maskiert Texte selbst, Rechte und Beträge prüft immer der Server.

## Schnittstellen für andere Resources

Server:

```lua
exports.matrisv_tablet:Notify(source, {
    app = 'cars', title = 'Fahrzeug abgeschleppt', text = 'LSB 482 steht am LSPD Hof',
    icon = 'truck', color = '#c62832',
    critical = false,                            -- true durchbricht "Nicht stören"
    actions = { { label = 'Ansehen', app = 'cars', pri = true } },
})
exports.matrisv_tablet:NotifyJob('police', { app = 'mdt', title = 'Stiller Alarm', text = 'Pacific Standard', critical = true })
exports.matrisv_tablet:openDevice(source, serial) -- fremdes Tablet öffnen, ohne serial das eigene
exports.matrisv_tablet:Refresh(source, 'cars')    -- Bereich neu laden
```

Client:

```lua
exports.matrisv_tablet:RegisterApp({
    id = 'housing', name = 'Immobilien', icon = 'house', tint = '#7a4b8f',
    text = 'Wohnungen mieten und kaufen',
    url = ('https://cfx-nui-%s/web/tablet.html'):format(GetCurrentResourceName()),
})
exports.matrisv_tablet:Open()
exports.matrisv_tablet:Close()
exports.matrisv_tablet:IsOpen()
```

Eine eingebundene Seite meldet sich mit `parent.postMessage({ type: 'tablet:notify', title, text }, '*')`. Muster: `web/examples/external-app.html`.

## Lizenzen fremder Bestandteile

Schrift Onest (SIL OFL, `web/assets/fonts/OFL.txt`), Phosphor Icons (MIT), qrcode-generator (MIT).
