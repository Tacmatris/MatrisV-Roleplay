ms_aduty für MatrisV Roleplay

/aduty startet den Admin-Dienst und öffnet das Menü. Eine Taste dafür gibt es nicht. Noch einmal /aduty schließt das
Menü, der Dienst läuft weiter. Beendet wird er im Menü mit "Dienst beenden" oder beim Verlassen des Servers.
Alles in diesem Script geht nur im Dienst. Ohne Dienst ist ein Admin hier wie jeder andere Spieler und kann auch
selbst angehalten und eingefroren werden.

Im Dienst
- Godmode: kein Schaden, kein Fallschaden, kein Umkippen. Aus jeder Höhe landet man auf den Beinen.
- Adminfahrzeuge: links/rechts wählt die Lackierung, Enter holt das Fahrzeug voll getunt und setzt dich hinein.
  Jeder Admin hat höchstens eins. Ein neues ersetzt das alte, am Ende vom Dienst wird es gelöscht.
- Outfits: Enter zieht an, "Eigene Kleidung" zieht wieder an, was du vorher getragen hast. Gespeichert wird nichts.
  Im Kleiderladen vorher das Admin-Outfit ausziehen, sonst speichert der Laden es als dein Aussehen.
- Blips: alle Spieler auf der Karte. Names: Name und ID über Spielern bis 100 Meter.

Anhalten per Sirene
- Mit einem Fahrzeug mit pursuit = true (config.lua) und eingeschalteter Sirene 1,5 Sekunden hinter einem fahrenden
  Spieler bleiben. Der Fahrer bekommt die Nachricht von Homeland Security und einen Timer mit 10 Sekunden.
- Es zählt das Blaulicht. Auch ein stummes Blaulicht löst aus.
- Hält der Spieler an, endet der Timer. Sonst bleibt sein Auto stehen, er steigt aus, nimmt die Hände hoch und kann
  sich nicht mehr bewegen.
- Sirene aus oder aussteigen bricht den Timer ab.
- Boote und Flugzeuge werden nicht angehalten.

Einfrieren und freilassen
- Mit ox_target auf einen Spieler direkt neben dir: Freeze und Unfreeze.
- /defreeze [ID] geht aus jeder Entfernung, auch in der Server-Konsole (dort ohne Schrägstrich).
- Beendet der letzte Admin den Dienst, kommen alle Eingefrorenen frei.

Einrichten
1. Ordner ms_aduty in den resources-Ordner legen.
2. In der server.cfg nach es_extended und ox_target eintragen: ensure ms_aduty
3. Wenn deine anderen Scripts oben in der fxmanifest.lua Zeilen für das Anticheat haben, dieselben Zeilen hier einsetzen.
4. ElectronAC: In server/config.lua steht bei ElectronModules das Modul, das Godmode erkennt. Vor dem ersten Test mit
   dem Namen im Electron-Panel vergleichen, sonst kann Electron den Admin bannen.

Anpassen
- config.lua: Namen (label), Outfits, Fahrzeuge, Lackierungen, Kennzeichen, Anhalten (Config.Pursuit) und alle Texte.
- server/config.lua: erlaubte ESX-Gruppen, Discord-IDs für die gesperrten Outfits, Electron und Fahrzeugschlüssel.
  Diese Datei wird nicht an Spieler geschickt.
- html/hls.png: Logo in der Nachricht. html/style.css: Farben und Größe, ganz oben unter :root.

Eigenes Outfit eintragen
1. Dienst mit /aduty starten, Kleidung im Spiel anziehen und /aduty kopieren eingeben.
2. Der Text liegt in der Zwischenablage und steht in der F8-Konsole.
3. In config.lua beim Outfit den Block male oder female damit ersetzen. Mit der anderen Figur wiederholen.

Gesperrte Outfits
- restricted = true macht ein Outfit nur für die Discord-IDs aus server/config.lua frei.
- FiveM kennt die Discord-ID nur, wenn Discord beim Verbinden auf dem PC läuft. Sonst bleibt das Outfit gesperrt.
