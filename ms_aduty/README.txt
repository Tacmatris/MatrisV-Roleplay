ms_aduty für MatrisV Roleplay

/aduty öffnet das Admin-Menü mit zwei Kacheln: Adminfahrzeuge und Outfits. Eine Taste dafür gibt es nicht.

Bedienung
- Pfeiltasten wählen, Enter bestätigt, Esc oder Rücktaste geht zurück. Noch einmal /aduty schließt das Menü.
- Adminfahrzeuge: links/rechts wählt die Lackierung, Enter holt das Fahrzeug voll getunt und setzt dich hinein.
  Jeder Admin hat höchstens ein Adminfahrzeug. Ein neues ersetzt das alte, beim Verlassen des Servers wird es gelöscht.
- Outfits: Enter zieht an. "Eigene Kleidung" zieht wieder an, was du vorher getragen hast.
  Gespeichert wird nichts, nach einem neuen Login hast du immer deine eigene Kleidung.
  Im Kleiderladen vorher das Admin-Outfit ausziehen, sonst speichert der Laden es als dein Aussehen.

Einrichten
1. Ordner ms_aduty in den resources-Ordner legen.
2. In der server.cfg nach es_extended eintragen: ensure ms_aduty
3. Wenn deine anderen Scripts oben in der fxmanifest.lua Zeilen für das Anticheat haben, dieselben Zeilen hier einsetzen.

Anpassen
- config.lua: Namen (label), Outfits, Fahrzeuge, Lackierungen, Kennzeichen und alle Texte.
- server/config.lua: erlaubte ESX-Gruppen, Discord-IDs für die gesperrten Outfits und Fahrzeugschlüssel.
  Diese Datei wird nicht an Spieler geschickt.
- html/style.css: Farben und Größe, ganz oben unter :root.

Eigenes Outfit eintragen
1. Kleidung im Spiel anziehen und /aduty kopieren eingeben.
2. Der Text liegt in der Zwischenablage und steht in der F8-Konsole.
3. In config.lua beim Outfit den Block male oder female damit ersetzen. Mit der anderen Figur wiederholen.

Gesperrte Outfits
- restricted = true macht ein Outfit nur für die Discord-IDs aus server/config.lua frei.
- FiveM kennt die Discord-ID nur, wenn Discord beim Verbinden auf dem PC läuft. Sonst bleibt das Outfit gesperrt.
