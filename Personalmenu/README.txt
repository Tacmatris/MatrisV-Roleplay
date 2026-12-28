Personalmenu für MatrisV Roleplay

Bedienung
- F5 öffnet und schließt das Menü (Taste in config.lua unter Config.Menu).
- Hoch/runter wählt die Zeile, links/rechts die Auswahl zwischen ‹ ›, Enter bestätigt, Esc oder Rücktaste geht zurück.
- Laufen, Fahren und Umsehen gehen weiter, während das Menü offen ist.

Einrichten
- config.lua: Config.servername ist der Name im Menükopf.
- config.lua: Config.EnableAccessories = false blendet auch Ohrringe, Brille, Helm und Maske aus.
- config.lua: Config.SettingsCommands legt fest, welche Befehle die Knöpfe unter "Einstellungen" ausführen.
- server/main.lua: Discord-Webhook bei DISCORD_WEBHOOK_HERE eintragen. Echte Webhooks nicht in ein öffentliches Repo hochladen.
- Farben und Größe des Menüs: html/style.css, ganz oben unter :root.
- Texte: locales/de.lua

Jobs mit Geschäftsführung
- Administration > Jobs mit Geschäftsführung: Job hinzufügen, Rang ändern oder Job entfernen.
- Zur Auswahl stehen alle Jobs aus den Tabellen jobs und job_grades, außer unemployed.
- Der Rang boss hat immer Zugriff, auch ohne Eintrag.
- Wer nicht boss ist, kann nur Leute unter dem eigenen Rang befördern, degradieren oder feuern.
- Gespeichert wird in der Tabelle personalmenu_boss_jobs. Das Script legt sie beim Start selbst an.

Rechnungen, Spielerinfo und Anzeige
- Rechnungen (in der Brieftasche) brauchen esx_billing. Das Bezahlen läuft komplett über esx_billing.
- Die Telefonnummer kommt von roadphone oder lb-phone, sonst aus der Spalte phone_number in der Tabelle users.
- Die Spielzeit zählt ab dem ersten Start dieser Version. Tabelle: personalmenu_playtime, wird selbst angelegt.
- Einstellungen > Anzeige ist mit ms_hud verbunden (Version mit getDisplayState). Das Menü und die Befehle
  /hudtoggle, /minimap und /cinematic schalten dasselbe um.
- "Handy und Props entfernen" löscht alle Gegenstände, die am Körper hängen.
- "Karte neu laden" führt /reloadmap aus. Der Befehl steht in config.lua bei Config.SettingsCommands.reloadMap.

Skin (illenium-appearance)
- Das Menü selbst speichert nie ein Aussehen. Das macht nur illenium-appearance.
- "Skin neu laden" führt /reloadskin aus, "Skin-Menü öffnen" (Administration) führt /pedmenu aus.
- Zubehör setzt nur ab und auf, was die Figur trägt. esx_accessories, esx_skin und skinchanger sind nicht nötig.
- Nicht das Event esx_skin:openSaveableMenu benutzen. illenium-appearance startet damit die Charaktererstellung
  und überschreibt den vorhandenen Charakter.

Durchsage
- Wer die Geschäftsführung öffnen darf, kann alle Mitarbeiter im eigenen Job anschreiben, die online sind.
- Höchstens 150 Zeichen und eine Durchsage alle 30 Sekunden (server/main.lua, bei MAX_ANNOUNCEMENT).

Rechte (server/main.lua, Abschnitt "Absicherung")
- Admin-Funktionen nur für die Gruppe admin.
- Unerlaubte Aufrufe stehen in der Server-Konsole unter [Personalmenu] Abgelehnt.

stream/commonmenu.ytd wird von diesem Menü nicht mehr gebraucht. Die Datei ändert aber das Banner aller
Menüs auf dem Server, die auf NativeUI oder RageUI aufbauen, und liegt deshalb noch hier.
