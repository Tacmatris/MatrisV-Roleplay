Config = {}

-- Diese Datei sehen auch die Spieler (sie läuft auf Server und Client). Preise, Grenzen, Jobs und
-- alles Geheime stehen in config/server.lua.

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

-- QR-Codes: Webseiten der Fraktionen, jeder Spieler sieht und scannt sie
Config.Links = {
    maxPerJob = 5,
    grades = { 'boss' },     -- Ränge (name aus job_grades), die Webseiten eintragen dürfen
    exclude = { 'unemployed' },
    blocked = {},            -- Domains, die nicht als QR-Code erlaubt sind, z. B. { 'beispiel.com' }
    adminGroups = { 'admin', 'superadmin' }, -- dürfen jede Webseite ändern und löschen
}

-- Matrose, die Suchmaschine auf matrisv.org. Der Schlüssel gehört in die server.cfg, nie hierher:
--     set matrisv_search_key "..."      Schlüssel von serper.dev, dann kommen die Treffer von Google
-- Ohne Schlüssel durchsucht Matrose nur Wikipedia.
Config.Search = {
    perMinute = 8,           -- Suchen je Spieler und Minute
    cacheHours = 24,         -- gleiche Suchen kommen so lange aus dem Speicher und kosten nichts
}

-- Orte in der Karten-App. false = die üblichen Orte aus GTA (web/js/core/places.js).
-- Eigene Liste: { Art, Name, x, y }, Arten sind shop, garage, job, bank und fuel. Sie ersetzt die üblichen Orte.
Config.Places = false
-- Config.Places = {
--     { 'garage', 'Meine Garage', 215.0, -810.0 },
-- }

-- Hier eigene Sperren eintragen, zum Beispiel Handschellen.
-- Läuft auf dem Client, false verhindert das Öffnen.
Config.CanOpen = function()
    return not IsEntityDead(PlayerPedId()) and not IsPauseMenuActive()
end
