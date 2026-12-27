Personalmenu für MatrisV Roleplay

Bedienung
- F5 öffnet und schließt das Menü (Taste in config.lua unter Config.Menu).
- Pfeiltasten, Enter und Esc/Rücktaste oder die Maus. Laufen und Fahren geht weiter, während das Menü offen ist.

Einrichten
- config.lua: Config.servername ist der Name im Menükopf.
- config.lua: Config.EnableAccessories = false blendet auch Ohrringe, Brille, Helm und Maske aus.
- config.lua: Config.SettingsCommands legt fest, welche Befehle die Knöpfe unter "Einstellungen" ausführen.
- server/main.lua: Discord-Webhooks bei DISCORD_WEBHOOK_HERE eintragen. Echte Webhooks nicht in ein öffentliches Repo hochladen.
- Farben: html/style.css, ganz oben unter :root.
- Größe des Menüs: html/style.css, font-size unter :root.
- Texte: locales/de.lua

Rechte (server/main.lua, Abschnitt "Absicherung")
- Admin-Funktionen nur für die Gruppe admin, Boss-Funktionen nur für den Rang boss im eigenen Job.
- Unerlaubte Aufrufe stehen in der Server-Konsole unter [Personalmenu] Abgelehnt.

stream/commonmenu.ytd wird von diesem Menü nicht mehr gebraucht. Die Datei ändert aber das Banner aller
Menüs auf dem Server, die auf NativeUI oder RageUI aufbauen, und liegt deshalb noch hier.
