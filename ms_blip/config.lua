Config = {}

-- Blip-Creator im Spiel ---------------------------------------------------

Config.EditorCommand = 'blipcreator'      -- öffnet den Blip-Creator (nur Admins)
Config.ToggleCommand = 'blips'            -- Spieler blendet die Blips für sich aus/ein
Config.CheckCommand = 'blipcheck'         -- zeigt in der F8-Konsole, ob Blips ankommen und sichtbar sind

-- Zugriff auf den Creator: ACE-Recht ODER eine dieser ESX-Gruppen.
-- ACE in der server.cfg:  add_ace group.admin ms_blip.admin allow
Config.AcePermission = 'ms_blip.admin'
Config.AdminGroups = { 'admin', 'superadmin' }

-- Eigene Bilder als Symbol ----------------------------------------------------

Config.CustomIcons = {
    enabled = true,
    mapSize = 28,                         -- Größe auf der großen Karte (bei scale = 1.0)
    minimapSize = 28,                     -- Größe auf der Minimap (bei scale = 1.0)

    -- true blendet das GTA-Symbol unter dem eigenen Bild aus. Erst einschalten, wenn
    -- eigene Bilder auf der Karte zu sehen sind.
    hideSprite = false
}

-- Karten-Fix ----------------------------------------------------------------

Config.MapFix = {
    enabled = true,                       -- Blips beim Öffnen der Karte neu zeichnen
    firstOpenPasses = { 0, 300, 900 },    -- Millisekunden nach dem ersten Öffnen
    passes = { 0 },                       -- bei jedem weiteren Öffnen

    -- Nur einschalten, falls beim allerersten Öffnen trotzdem noch Blips fehlen.
    -- Lädt die Minimap nach dem Spawn einmal neu (kann kurz aufblitzen).
    warmup = false
}

-- Blips -----------------------------------------------------------------------
--
-- description = Text der Infokarte oben links auf der Karte (wie bei GTA-Online-
--               Missionen), sobald man auf den Blip zeigt. Leer = keine Karte.
--               Zeilenumbruch mit \n, Farben mit ~r~ ~g~ ~b~ ~y~ ~s~.
--
-- Optional:
--   image      = 'https://...' oder 'images/datei.png' (liegt in html/images)
--   symbol     = 'images/datei.png'  eigenes Bild als Blip-Symbol (liegt in html/images)
--                Größe und Auflösung sind egal, das Bild wird automatisch angepasst.
--                Bilder per Link fügst du im Creator hinzu.
--   display    = 4 (Standard), 2 = Karte + Minimap, 3 = nur Karte, 5 = nur Minimap
--   visibility = 'all' (Standard) oder 'jobs'
--   jobs       = { 'police', 'ambulance' }
--   zone       = { shape = 'circle', radius = 150.0, color = 1, alpha = 100 }
--   zone       = { shape = 'rect', width = 200.0, height = 100.0, rotation = 45, color = 1, alpha = 100 }
--
-- Beispiel:
--   description = "Frische Burger und kalte Getränke.\nTäglich ab 18 Uhr geöffnet.",

Config.Blips = {
    {
        label = "San Andreas Christmas Market",
        description = "",
        coords = vector3(117.6227, -1068.1514, 29.1924),
        sprite = 781,
        color = 1,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "O`Connor Performance",
        description = "",
        coords = vector3(-348.3755, -126.5286, 42.0379),
        sprite = 446,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "San Andreas Highway Patrol",
        description = "",
        coords = vector3(-816.9988, 5396.2446, 41.1962),
        sprite = 60,
        color = 26,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "LSPD Mission Row Division",
        description = "",
        coords = vector3(448.3239, -988.1029, 43.6914),
        sprite = 60,
        color = 26,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Department of Justice",
        description = "",
        coords = vector3(-551.7635, -192.9103, 38.4688),
        sprite = 419,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "San Andreas Marshal Service",
        description = "",
        coords = vector3(-578.4066, -214.3425, 50.8567),
        sprite = 58,
        color = 10,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Rockford Records",
        description = "",
        coords = vector3(-1007.3713, -272.2649, 39.0339),
        sprite = 819,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Office of the LS President",
        description = "",
        coords = vector3(-1287.5099, -568.1104, 46.8498),
        sprite = 419,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "San Andreas Border Patrol",
        description = "",
        coords = vector3(628.1944, -7.5815, 99.4204),
        sprite = 60,
        color = 52,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "San Andreas Fire Department Station - 1",
        description = "",
        coords = vector3(-1704.0250, 59.5990, 75.8182),
        sprite = 436,
        color = 1,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Blaine County Sheriff Office",
        description = "",
        coords = vector3(487.1713, 2648.0361, 49.4720),
        sprite = 58,
        color = 21,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Department of Homeland Security",
        description = "",
        coords = vector3(2519.6045, -382.7102, 93.6871),
        sprite = 788,
        color = 26,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Bahama Mamas",
        description = "",
        coords = vector3(-1390.3979, -592.2387, 42.9491),
        sprite = 350,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "San Andreas Katzen Cafe",
        description = "",
        coords = vector3(-579.6492, -1063.4294, 23.1111),
        sprite = 350,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Burger Shot",
        description = "",
        coords = vector3(-1192.6104, -891.0193, 20.8616),
        sprite = 350,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Luxury Club",
        description = "",
        coords = vector3(-2996.4128, 66.6165, 21.6524),
        sprite = 836,
        color = 2,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Night Club",
        description = "",
        coords = vector3(-14.3034, 237.8102, 114.0529),
        sprite = 836,
        color = 1,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Los Santos Supreme Court",
        description = "",
        coords = vector3(232.7069, -419.5550, 124.9804),
        sprite = 525,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Los Santos Logistic Group",
        description = "",
        coords = vector3(1211.9492, -3284.0071, 13.4027),
        sprite = 479,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "East Highway Border",
        description = "",
        coords = vector3(2072.5691, 2632.1348, 59.9611),
        sprite = 285,
        color = 1,
        scale = 0.5,
        shortRange = true
    },
    {
        label = "West Highway Border",
        description = "",
        coords = vector3(-2693.5981, 2393.8691, 22.9420),
        sprite = 285,
        color = 1,
        scale = 0.5,
        shortRange = true
    },
    {
        label = "The Bar",
        description = "",
        coords = vector3(893.8434, -1040.7538, 39.9813),
        sprite = 827,
        color = 27,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "RevHub",
        description = "",
        coords = vector3(-720.5464, -2018.4298, 25.8958),
        sprite = 739,
        color = 27,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Sandy Shores Airfield",
        description = "",
        coords = vector3(1284.5433, 3104.5515, 43.6068),
        sprite = 423,
        color = 3,
        scale = 0.8,
        shortRange = true
    },
    {
        label = "Los Santos International Airport",
        description = "",
        coords = vector3(-1335.2059, -3044.7480, 13.9495),
        sprite = 423,
        color = 3,
        scale = 0.8,
        shortRange = true
    },
    {
        label = "Ray`s Electronic Store",
        description = "",
        coords = vector3(-27.7574, 6482.4961, 36.0688),
        sprite = 874,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Willy`s Supermarket",
        description = "",
        coords = vector3(-58.2268, 6522.5562, 31.4908),
        sprite = 59,
        color = 5,
        scale = 0.8,
        shortRange = true
    },
    {
        label = "East Alamo Viewpoint",
        description = "",
        coords = vector3(-522.4167, 4193.8755, 194.7237),
        sprite = 744,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Schlachter",
        description = "",
        coords = vector3(-182.9812, 6167.2095, 31.4698),
        sprite = 154,
        color = 0,
        scale = 0.7,
        shortRange = true
    },
    {
        label = "Schlüsseldienst",
        description = "",
        coords = vector3(343.2992, -1298.4462, 38.7071),
        sprite = 134,
        color = 5,
        scale = 0.8,
        shortRange = true
    },
}
