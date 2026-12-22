--[[
    rm_steamboats :: config.lua
    Dampferanleger, Fahrkarten (Deck/Kabine), Kapitaene mit eigenem Dampfer, Hafenhandel (Einfuhr mit Zoll, Ausfuhr mit Obergrenzen).
    Alle Geldbetraege in Cent. Koordinaten, Boots-Modelle und Fahrzeiten sind Richtwerte und muessen im Spiel geprueft werden.
]]

Config = {}

Config.UseTarget = 'auto'
Config.Radius = 2.0
Config.Debug = false
Config.Job = 'steamboat_line'       -- Fahrgeld an die Kasse der Reederei
Config.ConsentTimeoutMs = 20000
Config.BlipSprite = 'blip_ambient_ferry'

Config.Caps = {
    Captain = 'steamboat.captain',      -- Dampfer anfordern, Fahrgeld kassieren, Fahrkarten lochen
    Port = 'port.manage',               -- Zollsatz festlegen, Hafenbuch (Preset 'customs')
}

Config.Items = { Ticket = 'document_steamboat_ticket' }

---------------------------------------------------------------------------
-- Anleger: counter = Schalter, dock = Ein-/Ausstieg (Ankunftspunkt), boat = Liegeplatz fuer Spielerdampfer,
-- port = Hafen mit Handel (Kontor), city = Stadtkasse fuer Anteil und Zoll
---------------------------------------------------------------------------
Config.Piers = {
    { id = 'saint_denis', label = 'Anleger Saint Denis', city = 'saint_denis', port = true,
      counter = vector3(2659.3, -1496.6, 45.9), dock = vector4(2648.0, -1508.0, 42.6, 120.0), boat = vector4(2632.0, -1525.0, 40.5, 150.0),
      desk = vector3(2669.5, -1513.2, 45.9), blip = true },
    { id = 'van_horn', label = 'Anleger Van Horn', city = 'van_horn', port = true,
      counter = vector3(2981.5, 555.3, 44.6), dock = vector4(2989.9, 548.1, 42.1, 280.0), boat = vector4(3005.0, 540.0, 40.5, 260.0),
      desk = vector3(2975.4, 570.6, 44.6), blip = true },
    { id = 'annesburg', label = 'Anleger Annesburg', city = 'annesburg', port = false,
      counter = vector3(2918.3, 1365.2, 44.3), dock = vector4(2929.8, 1362.7, 42.0, 260.0), boat = vector4(2948.0, 1356.0, 40.5, 250.0), blip = true },
    { id = 'lagras', label = 'Anleger Lagras', city = 'state', port = false,
      counter = vector3(2093.6, -616.8, 42.4), dock = vector4(2085.4, -626.2, 41.2, 200.0), boat = vector4(2078.0, -640.0, 40.3, 190.0), blip = true },
    { id = 'thieves_landing', label = 'Anleger Thieves Landing', city = 'state', port = false,
      counter = vector3(-1400.6, -2287.4, 43.5), dock = vector4(-1391.4, -2296.0, 41.8, 110.0), boat = vector4(-1378.0, -2310.0, 40.3, 120.0), blip = true },
    { id = 'blackwater', label = 'Anleger Blackwater', city = 'blackwater', port = false,
      counter = vector3(-731.4, -1240.6, 44.7), dock = vector4(-718.5, -1251.3, 41.7, 160.0), boat = vector4(-707.0, -1268.0, 40.3, 170.0), blip = true },
}

-- Dampferlinien (Fahrminuten zwischen Nachbarn). Gleicher Routen-Baustein wie Bahn und Post (RM.Routes).
Config.Lines = {
    { id = 'coast',    label = 'Kuestendampfer',   piers = { 'saint_denis', 'van_horn', 'annesburg' }, minutes = { 12, 7 } },
    { id = 'bayou',    label = 'Bayou-Dampfer',    piers = { 'saint_denis', 'lagras' },               minutes = { 9 } },
    { id = 'lake',     label = 'Flat-Iron-Faehre', piers = { 'blackwater', 'thieves_landing' },       minutes = { 8 } },
    { id = 'river',    label = 'Flussdampfer',     piers = { 'thieves_landing', 'saint_denis' },      minutes = { 16 } },
}

Config.Fares = {
    PerMinute = 30, Minimum = 120,
    Classes = { { key = 'deck', label = 'Deck', factor = 1.0 }, { key = 'cabin', label = 'Kabine', factor = 2.2 } },
    ValidHours = 24, MaxUnused = 4,
}
Config.Travel = { SecondsPerMinute = 2.5, MinSeconds = 15, MaxSeconds = 120, BoardRadius = 10.0 }
Config.Revenue = { CityShare = 0.10, CaptainShare = 0.40 }   -- Fahrgeld beim Kapitaen: Stadt, Kapitaen, Rest Reederei

---------------------------------------------------------------------------
-- Spielerdampfer (steamboat.captain, im Dienst). Spawn ueber Einmal-Token, Modell- und Ortspruefung auf dem Server.
---------------------------------------------------------------------------
Config.Boats = {
    Enabled = true,
    Models = { 'boatsteam02x', 'keelboat', 'turbineboat' },
    MaxActive = 4, RequestCooldownMinutes = 5, SpawnTimeoutSeconds = 30, PierRadius = 40.0,
    AbandonMinutes = 10, PollSeconds = 10, CrewRadius = 30.0,
    FareRadius = 4.0, FareCooldownSeconds = 30, FareMax = 5000,
}

---------------------------------------------------------------------------
-- Hafenhandel: Schiffe legen nach Plan in den Haefen an. Einfuhr: Ware gegen Preis + Zoll (Zoll an die Stadtkasse).
-- Ausfuhr: Ware gegen Geld, begrenzt je Schiff, je Charakter und Schiff und je Charakter und Tag (Geldquelle mit Deckel).
---------------------------------------------------------------------------
Config.Harbor = {
    Enabled = true,
    DockMinutes = 45,               -- Liegezeit eines Schiffs
    GapMinutes = 30,                -- Pause zwischen zwei Schiffen im selben Hafen
    PriceSpread = 0.15,             -- Preise je Besuch +- 15 %
    Duty = { Default = 8, Min = 0, Max = 25, ChangeCooldownHours = 6 },   -- Prozent auf Einfuhrpreise
    ExportDutyFactor = 0.5,         -- Ausfuhrabgabe = Zollsatz * Faktor (vom Erloes, an die Stadtkasse)
    PerCharacterPerShip = 20,       -- Einheiten je Ware, Charakter und Schiff (Ein- und Ausfuhr getrennt)
    DailyExportCap = 60000,         -- hoechstens 600 $ Ausfuhrerloes je Charakter und Tag
    TickSeconds = 30,
    BookKeepDays = 30,
    Ships = {
        { id = 'esperanza', label = 'Schoner "Esperanza"', origin = 'Guarma',
          imports = { { item = 'import_coffee_sack', stock = 40, price = 900 }, { item = 'import_spices', stock = 25, price = 750 } },
          exports = { { item = 'provision_tobacco_leaf', demand = 60, price = 140 }, { item = 'provision_cotton', demand = 60, price = 110 } } },
        { id = 'empress', label = 'Dampfer "Empress of Lowell"', origin = 'Boston',
          imports = { { item = 'import_tea_chest', stock = 30, price = 1100 }, { item = 'import_porcelain', stock = 12, price = 2400 } },
          exports = { { item = 'provision_leather', demand = 40, price = 320 }, { item = 'provision_iron_bar', demand = 40, price = 260 },
                      { item = 'pelt_beaver_perfect', demand = 15, price = 900 } } },
        { id = 'canton', label = 'Klipper "Canton Star"', origin = 'Kanton',
          imports = { { item = 'import_silk', stock = 15, price = 2600 }, { item = 'import_tea_chest', stock = 20, price = 1000 } },
          exports = { { item = 'provision_wheat', demand = 80, price = 60 }, { item = 'provision_wood_plank', demand = 60, price = 90 },
                      { item = 'pelt_bear_black_perfect', demand = 10, price = 1100 } } },
    },
}

Config.Commands = { Schedule = 'dampfer' }
