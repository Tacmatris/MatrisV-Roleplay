--[[
    rm_cartography :: config.lua
    Kartografie: Entdeckungsraster je Charakter (Server prueft die Position), Landmarken mit Erstentdecker, Entdeckerbuch,
    Karten zeichnen (document_survey_map) und studieren, Regionen-Meilensteine. Alle Geldbetraege in Cent.
    Koordinaten und Rastergrenzen sind Richtwerte und muessen im Spiel geprueft werden.
]]

Config = {}

Config.UseTarget = 'auto'
Config.Radius = 2.0
Config.Debug = false
Config.ConsentTimeoutMs = 20000

Config.Items = {
    Map = 'document_survey_map',
    Paper = 'provision_paper',
    Ink = 'provision_ink',
    Quill = 'kit_quill',             -- Werkzeug, wird nicht verbraucht
    Compass = 'kit_compass',         -- optional: mit Kompass zaehlt die Umgebung (Nachbarzellen) mit
}

-- Raster ueber die Karte (ohne Guarma). Zellgroesse in Metern.
Config.Grid = { MinX = -6400, MaxX = 3600, MinY = -4200, MaxY = 2800, Cell = 200 }

Config.Scan = {
    IntervalSeconds = 10,
    MaxJumpMeters = 2000,            -- weiter in einem Takt = Teleport/Reise, dann wird nichts eingetragen
    SaveSeconds = 60,
    CompassNeighbours = true,        -- mit Kompass auch die 4 Nachbarzellen eintragen
}

-- Praemien kommen aus der Staatskasse (Geographische Gesellschaft); ist sie leer, gibt es nur den Eintrag im Buch
Config.Rewards = {
    Treasury = 'state',
    Landmark = 150,                  -- je selbst entdeckter Landmarke (einmal je Charakter)
    FirstDiscoverer = 1000,          -- zusaetzlich fuer den Erstentdecker auf dem Server
    Milestones = { { pct = 10, reward = 500 }, { pct = 25, reward = 1500 }, { pct = 40, reward = 3000 } },
}

-- Zeichentische (Karten zeichnen und studieren)
Config.Tables = {
    { id = 'saint_denis', label = 'Geographische Gesellschaft Saint Denis', coords = vector3(2692.4, -1279.5, 49.6), blip = true },
    { id = 'valentine',   label = 'Landvermessung Valentine',             coords = vector3(-243.1, 769.7, 118.1),  blip = true },
    { id = 'blackwater',  label = 'Landamt Blackwater',                    coords = vector3(-797.6, -1199.9, 44.0), blip = true },
    { id = 'armadillo',   label = 'Vermessungsbuero Armadillo',            coords = vector3(-3622.0, -2604.3, -13.3), blip = true },
}

Config.Draw = { MinCoverage = 20, Seconds = 30, Paper = 1, Ink = 1, StudySeconds = 15, MaxLandmarksOnMap = 24 }

---------------------------------------------------------------------------
-- Landmarken: Region wird aus den Koordinaten bestimmt (Config.Regions der Bridge)
---------------------------------------------------------------------------
Config.Landmarks = {
    { id = 'mount_shann',        label = 'Mount Shann',              coords = vector3(-1400.0, 1300.0, 380.0), radius = 120.0 },
    { id = 'grizzlies_summit',   label = 'Gipfel der Grizzlies',      coords = vector3(-200.0, 1900.0, 640.0),  radius = 150.0 },
    { id = 'lake_isabella',      label = 'Lake Isabella',             coords = vector3(-1700.0, 1700.0, 300.0), radius = 200.0 },
    { id = 'colter',             label = 'Colter',                    coords = vector3(-1350.0, 2400.0, 310.0), radius = 120.0 },
    { id = 'cotorra_springs',    label = 'Cotorra Springs',           coords = vector3(640.0, 1700.0, 240.0),   radius = 100.0 },
    { id = 'mount_hagen',        label = 'Mount Hagen',               coords = vector3(-1800.0, 2200.0, 600.0), radius = 150.0 },
    { id = 'owanjila',           label = 'Owanjila-See',              coords = vector3(-2250.0, 800.0, 115.0),  radius = 160.0 },
    { id = 'little_creek',       label = 'Little Creek River',        coords = vector3(-1950.0, 600.0, 115.0),  radius = 120.0 },
    { id = 'strawberry_falls',   label = 'Wasserfall bei Strawberry', coords = vector3(-1650.0, -250.0, 175.0), radius = 80.0 },
    { id = 'tall_trees',         label = 'Tall Trees',                coords = vector3(-2100.0, -600.0, 140.0), radius = 200.0 },
    { id = 'manzanita_post',     label = 'Manzanita Post',            coords = vector3(-1950.0, -1600.0, 115.0), radius = 90.0 },
    { id = 'flat_iron_lake',     label = 'Flat Iron Lake',            coords = vector3(-500.0, -1100.0, 41.0),  radius = 250.0 },
    { id = 'great_plains',       label = 'Great Plains',              coords = vector3(-1100.0, -1800.0, 60.0), radius = 250.0 },
    { id = 'heartland_overflow', label = 'Heartland Overflow',        coords = vector3(400.0, -400.0, 75.0),    radius = 200.0 },
    { id = 'emerald_ranch',      label = 'Emerald Ranch',             coords = vector3(1400.0, 300.0, 88.0),    radius = 120.0 },
    { id = 'cumberland_falls',   label = 'Cumberland-Wasserfall',     coords = vector3(400.0, 700.0, 140.0),    radius = 90.0 },
    { id = 'roanoke_valley',     label = 'Roanoke Valley',            coords = vector3(2200.0, 900.0, 120.0),   radius = 250.0 },
    { id = 'brandywine_drop',    label = 'Brandywine-Schlucht',       coords = vector3(2600.0, 1600.0, 120.0),  radius = 120.0 },
    { id = 'bluewater_marsh',    label = 'Bluewater Marsh',           coords = vector3(1900.0, -400.0, 41.0),   radius = 250.0 },
    { id = 'bayou_nwa',          label = 'Bayou Nwa',                 coords = vector3(2100.0, -800.0, 41.0),   radius = 250.0 },
    { id = 'braithwaite',        label = 'Braithwaite Manor',         coords = vector3(1000.0, -1700.0, 46.0),  radius = 100.0 },
    { id = 'caliga_hall',        label = 'Caliga Hall',               coords = vector3(1800.0, -1300.0, 43.0),  radius = 100.0 },
    { id = 'hennigans_stead',    label = 'Hennigan\'s Stead',         coords = vector3(-3300.0, -3300.0, -5.0), radius = 250.0 },
    { id = 'cholla_springs',     label = 'Cholla Springs',            coords = vector3(-4000.0, -2200.0, 0.0),  radius = 250.0 },
    { id = 'gaptooth_ridge',     label = 'Gaptooth Ridge',            coords = vector3(-5600.0, -2200.0, 50.0), radius = 250.0 },
    { id = 'rio_bravo',          label = 'Rio Bravo',                 coords = vector3(-5100.0, -3500.0, -20.0), radius = 250.0 },
    { id = 'fort_mercer',        label = 'Fort Mercer',               coords = vector3(-4200.0, -3400.0, 40.0), radius = 100.0 },
    { id = 'benedict_point',     label = 'Benedict Point',            coords = vector3(-5200.0, -3300.0, -20.0), radius = 120.0 },
}

Config.Commands = { Book = 'entdeckerbuch' }
Config.Blip = { Landmark = 'blip_ambient_compass', Table = 'blip_shop_store' }
Config.Scenarios = { draw = 'WORLD_HUMAN_WRITE_NOTEBOOK', study = 'WORLD_HUMAN_READ_NEWSPAPER' }
