# MatrisV Tablet

Tablet für FiveM (ESX Legacy) mit Oberfläche in HTML, CSS und JavaScript und Anbindung über Lua und oxmysql. Kein Build-Schritt, keine externen Server: Schrift, Icons und Hintergründe liegen in der Resource.

## Im Browser ausprobieren

`web/index.html` doppelklicken. Links unten öffnet „Spiel simulieren" ein Bedienfeld für alles, was sonst aus dem Spiel kommt: Meldungen, Akku, Jobwechsel, Beschlagnahmung.

- PIN: `1234`
- Code im App Store für die Untergrund-App: `DEMO`
- Alt halten: Walk-Mode. Esc: zurück oder schließen.

Bedienfeld und Beispieldaten gibt es nur im Browser. Im Spiel kommt alles vom Server.

## Installation

Voraussetzungen: `es_extended` (Legacy), `oxmysql`, OneSync. Optional: `esx_billing`, `esx_addonaccount`, `esx_license`, `ox_inventory`. Fehlt eines davon, bleibt der passende Teil leer, der Rest läuft.

1. Ordner `[matrisv]` nach `resources` kopieren.
2. In der `server.cfg` nach ESX eintragen:
   ```
   ensure matrisv_tablet
   ```
3. Die Tabellen legt die Resource beim ersten Start selbst an.
4. `config/config.lua` (Item, Taste, Akku) und `config/server.lua` (Jobs, Preise, Kameras, Blitzer) durchgehen. Den Code unter `Config.Underground` ändern.

Mit `ox_inventory` zusätzlich in `data/items.lua`:

```lua
['tablet'] = { label = 'Tablet', weight = 500, stack = false, close = true },
['tablet_hack'] = { label = 'Hacker-Tool', weight = 200, stack = true, close = true },
```

Dort merkt sich jedes Item die Seriennummer des ersten Besitzers. Nimmt die Polizei es ab und benutzt es, öffnet sich das fremde Gerät im Sperrbildschirm. Ohne `ox_inventory` haben Items keine Seriennummer; dann öffnet ein eigenes Skript das Gerät mit `openDevice`.

### Update von 0.x

Ordner `matrisv_tablet` ersetzen und den Server neu starten. Notizen, PINs, Events und QR-Codes bleiben erhalten, neue Tabellen entstehen von selbst. Eine alte `config/config.lua` funktioniert weiter, `Config.DemoData` hat keine Wirkung mehr.

## Ordnerstruktur

```
matrisv_tablet/
├─ fxmanifest.lua
├─ config/
│  ├─ config.lua             Item, Taste, Akku, Reichweiten (sehen auch Spieler)
│  └─ server.lua             Jobs, Preise, Grenzen, Kameras, Blitzer, geheimer Code
├─ client/
│  ├─ main.lua               öffnen, schließen, Walk-Mode, Tablet in der Hand
│  ├─ bridge.lua             Oberfläche <-> Spiel, Exports
│  ├─ camera.lua             Skriptkameras, Drohne, Bild aus dem Spiel
│  ├─ street.lua             Blitzer, Maut, Rennen
│  └─ world.lua              Akku, Wetter, Uhrzeit, Personen in der Nähe
├─ server/
│  ├─ router.lua             nimmt alle Anfragen an, prüft Sperre und Besitzer
│  ├─ device.lua             Geräte, PIN, Sitzungen, Einstellungen
│  ├─ schema.lua             legt die Tabellen an
│  ├─ lib.lua, persons.lua   Geld, Jobs, Namen, Meldungen
│  ├─ main.lua               Item, Befehl, Exports
│  └─ modules/               ein Modul je Bereich
├─ sql/                      Tabellen, laufen beim Start automatisch
└─ web/
   ├─ index.html
   ├─ css/                   tokens (Farben, Maße), shell, components, apps, demo
   ├─ js/core/               Vorlagen, Zustand, Ton, Server-Anfragen, App-Gerüst
   ├─ js/components/         Bausteine, Diagramme, Karte, Spielbild
   ├─ js/shell/              Sperrbildschirm, Dynamic Island, Kontrollzentrum, Homescreen, Fenster
   ├─ js/apps/               eine Datei je App
   ├─ js/demo/               Beispieldaten und Browser-Bedienfeld
   └─ examples/              Muster für eine App aus einer anderen Resource
```

## Was woher kommt

| App | Quelle |
| --- | --- |
| Ausweis, Bank, Finanzen | `users`, `jobs`, `user_licenses`, jede Kontobewegung über die ESX-Ereignisse |
| Rechnungen | `billing` (esx_billing), Firmen- und Privatrechnungen, Kostenvoranschläge |
| Business | Firmenkasse (`esx_addonaccount`), Mitarbeiter und Ränge aus `users` und `job_grades` |
| MDT, Dispatch, Pannenhilfe | eigene Akten, Fahndungen und Einsätze, Personen und Fahrzeuge aus ESX, Beweise und Fälle aus `ms_police` (nur wenn das Script läuft) |
| Verkehr | Blitzer und Maut aus `config/server.lua`, Meldungen der Spieler |
| MyCar | `owned_vehicles` und Fahrzeuge auf der Karte |
| Kameras, Fotos | echtes Bild aus dem Spiel, Fotos liegen in der Datenbank |
| Lager | Firmenkasse und Inventar, Items aus `config/server.lua` |
| Börse | eigener Kursverlauf, reagiert auf Umsätze, News und den Export `MarketMove` |
| Chat, Anzeigen, Mail, Dateien, Notizen, Kalender, Tickets, News, 2048-Bestenliste | eigene Tabellen |
| Uhr, Rechner | nur im Tablet |
| Umlauf (versteckt) | Rennen mit Startgeld, Ranglisten, verschlüsselte Verträge |

Jede App erscheint nur, wenn der Spieler sie benutzen darf: MDT für Polizei, Rettungsdienst und Werkstatt, Business ab dem Rang `boss`, der Rest für alle. Welcher Job wozu zählt, steht in `Config.Base.kinds`.

## Vor dem Start entscheiden

Diese Teile verändern die Wirtschaft deines Servers und sind ab Werk **aus**. Alles in `config/server.lua`:

| Einstellung | Wirkung |
| --- | --- |
| `Config.Tax.rate` | zieht vom Gehalt Prozente ab und bucht sie in die Firmenkasse |
| `Config.Loans.enabled` | die Bank vergibt Kredite mit Zinsen und Raten |
| `Config.Tolls.enabled` | Maut an den Stellen aus `gates` |

Blitzer sind **an**. Wer schon ein Blitzer-Script hat, setzt `Config.Traffic = false` oder leert `cameras`. Jede Zeile `Config.<Name> = false` schaltet das Modul samt App ab.

**Kameras:** Die Positionen von Banken, Juwelier und Läden passen zur Standardkarte. Mit eigenen Maps im Spiel an die Stelle stellen, hinschauen, `/tabletkamera` eingeben und die Zeile aus der F8-Konsole in `Config.Cameras.list` einfügen.

**Untergrund:** Den Code gibst du im RP weiter. Spieler lösen ihn im App Store ein.

**„Wo ist?":** Ein Tablet lässt sich orten, anpingen, sperren und löschen. Mit `ox_inventory` schaltet das Item `tablet_hack` die Ortung eines fremden Geräts ab.

## Events

Spieler kündigen in der Events-App etwas an: Name, Erklärung, Art, Beginn und Treffpunkt auf der Karte. Alle Spieler auf dem Server bekommen sofort eine native GTA-Meldung mit Tablet-Bild und dem Titel „Neues Event", auch ohne eigenes Tablet. In der App erscheint das Event mit Route.

Wartezeit, Höchstzahl, erlaubte Jobs und Admin-Gruppen stehen in `Config.Events`. Das Bild der Meldung ist `web/assets/tablet.png` (128 × 128).

## QR-Codes der Fraktionen

Der Chef einer Fraktion (Rang `boss`) öffnet die App QR-Codes, tippt auf + und trägt Name und Adresse ein. Alle Spieler sehen den Code sofort in dieser App und die Webseite auf matrisv.org. Der Code enthält nur die Adresse selbst, deshalb öffnet ihn jede echte Handykamera vom Bildschirm.

Erlaubt sind Adressen mit `https://` und einer Domain. Andere Ränge, gesperrte Domains und die Höchstzahl stehen in `Config.Links`. Admins können jeden Eintrag löschen.

## matrisv.org und Matrose

Der Browser startet auf matrisv.org. Das ist eine Adresse im Spiel, sie muss nicht registriert sein. Dort liegt die Suchmaschine Matrose. Die Treffer kommen von Google, im Tablet steht nur Matrose. Dafür braucht der Server einen Schlüssel von Serper, weil Google selbst keinen Zugang zur ganzen Websuche mehr anbietet:

1. Auf `serper.dev` anmelden und den API-Schlüssel kopieren, er hat 40 Zeichen. Neue Konten bekommen ein Freikontingent, danach kostet es Geld. Den aktuellen Stand zeigt die Seite.
2. In die `server.cfg`, vor `ensure matrisv_tablet`:
   ```
   set matrisv_search_key "DEIN_SCHLUESSEL"
   ```
   Immer `set`, nie `setr`: Sonst könnten Spieler den Schlüssel auslesen.
3. Server neu starten.

Gleiche Suchen beantwortet der Server 24 Stunden lang aus dem Speicher, das spart Kontingent. Jeder Klick auf „Mehr Treffer" zählt als neue Suche. Grenzen stehen in `Config.Search`.

Ohne Schlüssel und bei aufgebrauchtem Kontingent sucht Matrose in Wikipedia. „Am PC weitersuchen" öffnet die Google-Suche im echten Browser des Spielers. Schlüssel von Tavily (`tvly-...`) und Brave Search funktionieren weiter, liefern aber keine Google-Treffer.

Viele große Seiten verbieten die Anzeige in fremden Fenstern, darunter Google, YouTube und Instagram. Das Tablet zeigt dann den QR-Code und den Knopf für den PC. Einzelne YouTube-Videos laufen im Tablet. Wer eine eigene Seite einbinden will, darf dort weder `X-Frame-Options` noch `frame-ancestors` setzen.

Beim Öffnen einer Webseite sieht deren Betreiber wie bei jedem Browser die IP-Adresse des Spielers.

## Eine App anbinden

Welche Aktionen eine App schickt, steht in ihrer Datei (`T.run('mail:send', …)`), die erwartete Datenform in `web/js/demo/data.js`. Dazu gehört ein Modul in `server/modules/`. Gekürztes Muster:

```lua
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
exports.matrisv_tablet:Dispatch({ job = 'police', code = '10-31', title = 'Überfall', place = 'Strawberry', x = 25.0, y = -1347.0, prio = 1 })
exports.matrisv_tablet:SendMail(source, { from = 'Maze Bank', addr = 'service@mazebank.sa', subject = 'Willkommen', body = 'Dein Konto ist offen.' })
exports.matrisv_tablet:MarketMove('RON', -15)     -- Kurs um 15 % senken
exports.matrisv_tablet:WeatherWarning({ title = 'Sturm', text = 'Meide die Küste.', level = 2, minutes = 30 })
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
