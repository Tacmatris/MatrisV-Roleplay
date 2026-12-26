Config = {}

-- Apps ohne angebundenes Server-Modul zeigen Beispieldaten (mit Hinweis im Tablet).
-- Für den Live-Betrieb auf false stellen: Diese Apps melden dann "Noch nicht verbunden".
Config.DemoData = true

-- Öffnen
Config.Item = 'tablet'       -- Item im Inventar, false = jeder hat ein Tablet
Config.Command = 'tablet'    -- Chatbefehl und Tastenbelegung
Config.Key = 'F7'            -- Vorgabe, Spieler ändern sie in den FiveM-Einstellungen

-- PIN
Config.PinTries = 5          -- Fehlversuche bis zur Wartezeit
Config.PinWait = 30          -- Wartezeit in Sekunden

-- Akku, Prozent pro Minute
Config.Battery = {
    drainOpen = 0.6,
    drainClosed = 0.05,
    charge = 6.0,
    stationRange = 3.0,
    stations = {             -- Ladestationen, im Fahrzeug mit laufendem Motor lädt es immer
        vector3(149.9, -1040.5, 29.4),    -- Fleeca Legion Square
        vector3(441.2, -981.9, 30.7),     -- Mission Row
        vector3(307.7, -595.1, 43.3),     -- Pillbox
        vector3(-206.4, -1331.5, 30.9),   -- Benny's
    },
}

Config.GameTime = true       -- true = Uhrzeit aus dem Spiel, false = echte Uhrzeit
Config.IdDistance = 5.0      -- Reichweite für "Ausweis zeigen" in Metern
Config.VehicleDistance = 40.0 -- Reichweite der Fahrzeug-Fernbedienung in Metern
Config.MaxNotes = 200        -- Notizen je Charakter
Config.Nationality = 'San Andreas'

-- Events-App: Ankündigungen gehen an alle Spieler
Config.Events = {
    cooldown = 15,           -- Minuten zwischen zwei Ankündigungen eines Spielers
    maxActive = 3,           -- offene Events je Charakter
    maxDays = 14,            -- wie weit im Voraus
    keepHours = 3,           -- so lange bleibt ein Event nach Beginn sichtbar
    jobs = false,            -- z. B. { 'police', 'reporter' }, false = alle dürfen
    adminGroups = { 'admin', 'superadmin' }, -- keine Wartezeit, dürfen alles absagen
}

-- Hier eigene Sperren eintragen, zum Beispiel Handschellen.
-- Läuft auf dem Client, false verhindert das Öffnen.
Config.CanOpen = function()
    return not IsEntityDead(PlayerPedId()) and not IsPauseMenuActive()
end
