Config = {}

-- Karte / Blips ------------------------------------------------------------
Config.Blips = true

-- Reise zwischen Los Santos und Easthaven (Marker, Taste E). enabled = false schaltet sie ab.
Config.Travel = {
    enabled = true,
    mainland = { x = -1037.7, y = -2737.8, z = 20.17, h = 330.0 }, -- LSIA, Vorfahrt
    fee = 0, -- nur Anzeige; Bezahlung bitte im eigenen Framework in server/main.lua (Event easthaven:travel) ergänzen
}

-- Türen ----------------------------------------------------------------------
-- Gruppe der Tür (police / ambulance / doj) -> Jobs, die sie bedienen dürfen.
-- Erkannt werden ESX (es_extended), QBCore (qb-core) und Qbox (qbx_core).
-- Läuft keines davon, darf jeder die Türen bedienen.
Config.DoorJobs = {
    police = { 'police', 'sheriff', 'fbi' },
    ambulance = { 'ambulance', 'ems', 'doctor' },
    doj = { 'doj', 'judge', 'justice', 'lawyer', 'police' },
}
Config.DoorAutoClose = 8        -- Sekunden bis normale Türen wieder schließen (Zellen bleiben, wie sie sind)
Config.DoorDistance = 1.9       -- Reichweite der Taste E

-- Metro ----------------------------------------------------------------------
Config.Metro = {
    enabled = true,
    trainsPerDirection = 2,
    cars = 4,
    maxSpeed = 19.0,            -- m/s (~68 km/h)
    accel = 1.15,               -- m/s²
    dwell = 20.0,               -- Haltezeit in Sekunden
    hitDamage = true,           -- vom fahrenden Zug erfasst werden verletzt
}

-- Ampeln (Originalmodelle aus GTA V, geschaltet per Skript) ---------------------
Config.TrafficLights = {
    enabled = true,
    green = 14.0, yellow = 3.0, allRed = 1.5,   -- Sekunden
    distance = 160.0,
    states = { green = 0, red = 1, yellow = 2 }, -- falls Rot und Gruen im Spiel vertauscht sind: green = 2, red = 0, yellow = 1
}
