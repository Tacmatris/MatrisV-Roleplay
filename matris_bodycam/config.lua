Config = {}

-- ACHTUNG: Diese Datei wird an jeden Spieler geschickt.
-- Discord-Webhooks gehoeren NICHT hier rein, sondern in die config_webhooks.lua.

-- 'auto' erkennt es selbst. Sonst: 'esx', 'qb' oder 'qbx'
Config.Framework = 'auto'

-- true = nur Spieler im Dienst duerfen Bodycam, Panik, Standort und Terminal nutzen
Config.RequireDuty = true

-- Standard-Tasten. Jeder Spieler kann sie unter
-- Einstellungen > Tastenbelegung > FiveM selbst aendern.
Config.Keys = {
    panic    = 'PAGEUP',   -- Bild hoch
    location = 'PAGEDOWN', -- Bild runter
}

-- Bodycam-Item fuers Inventar. Einrichten: siehe Ordner _items
-- Panik und Standort brauchen kein Item, sie laufen nur ueber die Tasten.
Config.BodycamItem = 'bodycam'

-- Ersatz, falls sich das Item im Inventar nicht benutzen laesst: /bodycam schaltet an und aus.
Config.BodycamCommand = {
    name = 'bodycam',  -- '' = kein Befehl
    needsItem = true,  -- true = man muss das Item trotzdem dabei haben, false = geht ganz ohne Item
}

-- Der Schluessel (z.B. police) muss exakt der Job-Name aus eurer Datenbank sein.
-- Jede Fraktion hat ihren eigenen Kanal: Ein Terminal zeigt nur Bodycams
-- von Spielern mit genau diesem Job.
-- color = Farbe im UI, blipColor = Farbe auf der Karte
Config.Factions = {
    police = {
        label = 'Los Santos Police Department', short = 'LSPD',
        color = '#4c8dff', blipColor = 3,
        terminals = { vector3(440.1, -974.9, 30.7) },
    },
    lssd = {
        label = "Los Santos Sheriff's Department", short = 'LSSD',
        color = '#d2a24c', blipColor = 5,
        terminals = { vector3(1853.2, 3689.5, 34.3) },
    },
    usms = {
        label = 'U.S. Marshals Service', short = 'USMS',
        color = '#9aa7ff', blipColor = 38,
        terminals = { vector3(105.5, -745.5, 45.8) },
    },
    bp = {
        label = 'Border Patrol', short = 'BP',
        color = '#6fbf73', blipColor = 2,
        terminals = { vector3(-448.2, 6012.9, 31.7) },
    },
    doj = {
        label = 'Department of Justice', short = 'DOJ',
        color = '#c9c2b2', blipColor = 4,
        terminals = { vector3(-544.8, -204.0, 38.2) },
    },
    hls = {
        label = 'Homeland Security', short = 'HLS',
        color = '#4fc3d9', blipColor = 26,
        terminals = { vector3(2504.0, -384.1, 94.1) },
    },
}

Config.Terminal = {
    distance = 2.5,      -- so nah muss man stehen
    -- Laeuft ox_target, oeffnet man das Terminal ueber das Auge (Alt).
    -- Ohne ox_target oder mit oxTarget = false gibt es stattdessen Marker und E.
    oxTarget = true,
    targetRadius = 1.2,  -- Groesse der anvisierbaren Zone um die Koordinate
    drawDistance = 12.0, -- nur ohne ox_target: ab hier wird der Marker gezeichnet
}

-- scope: 'all' = alle Fraktionen aus Config.Factions bekommen es
--        'own' = nur die eigene Fraktion bekommt es
Config.Panic = {
    scope = 'own',
    cooldown = 15,  -- Sekunden
    duration = 30,  -- so lange pulsiert der Blip
    confirmTime = 30, -- so lange kann man mit E bestaetigen und den Wegpunkt setzen
    blipSprite = 161, blipColor = 1, blipScale = 2.5, -- 161 = pulsierender Kreis, 1 = rot
    volume = 0.35,  -- Lautstaerke des kurzen Pieptons
}

Config.Location = {
    scope = 'own',
    cooldown = 4,
    duration = 60,   -- so lange bleibt der Blip auf der Karte
    confirmTime = 5, -- so lange kann man mit E den Wegpunkt setzen
    blipSprite = 1, blipScale = 1.0, -- Farbe = blipColor der Fraktion
}

-- Aufnahme auf Brusthoehe. FiveM nimmt nur auf, was der Spieler selbst sieht, deshalb
-- sieht der Traeger waehrend der Aufnahme selbst durch die Kamera an seiner Brust.
Config.ChestCamera = {
    enabled = true,    -- false = normale Sicht aufnehmen
    forward = 0.22,    -- Abstand vor der Brust in Metern (groesser, falls Kleidung im Bild ist)
    up = 0.0,          -- hoeher (z.B. 0.1) oder tiefer (z.B. -0.1)
    fov = 75.0,        -- Blickwinkel
    inVehicle = false, -- true = auch im Fahrzeug, dort sieht man aber kaum die Strasse
}

Config.Recording = {
    height = 480,          -- Aufloesung (Breite richtet sich nach dem Bildschirm)
    fps = 20,
    bitrate = 800000,      -- Bit pro Sekunde, 800000 = ca. 6 MB pro Minute
    maxMinutes = 60,       -- danach stoppt die Bodycam automatisch
    -- Ist das Video groesser, wird es in mehrere Teile gesplittet.
    -- 9 passt auf jeden Discord-Server. Mit Server-Boosts kann der Wert hoeher sein.
    maxPartMB = 9,
}

Config.Live = {
    height = 360,
    fps = 4,       -- hoeher als 4 nur mit angepasstem Rate-Limit (siehe README)
    quality = 0.5,
}

-- Nur ausfuellen, wenn der HTTP-Port des Servers fuer Spieler nicht unter der
-- normalen Server-IP erreichbar ist, z.B. 'https://fivem.example.de'
Config.PublicUrl = ''
