--[[
    rm_events_rush :: config.lua
    Rausch-Ereignisse: Goldrausch (Waschen), Silberfund und Kupferader (Abbau), Edelsteinfeld (Sieben).
    Ein Ereignis entsteht an einem Kandidatenort, laeuft eine begrenzte Zeit und hat einen ENDLICHEN Vorrat (Einheiten), der fuer
    alle gemeinsam abgebaut wird. Claims (Schuerfschein + Claim-Pfloecke) sichern einen Kreis: dort arbeitet nur der Besitzer
    (mit Ertragsbonus). Das Probieramt kauft Gold, Silber, Kupfer und Edelsteine; der Preis faellt mit der verkauften Menge
    (Saettigung) und erholt sich mit einer Halbwertszeit.

    Koordinaten, Szenarien und Modelle sind Richtwerte und muessen auf dem Server geprueft werden.
]]

Config = {}

Config.Debug = false
Config.UseTarget = true
Config.Radius = 2.0

Config.License = 'mining'                  -- Schluessel in rm_civil_licenses (Schuerfschein, mitgefuehrt)
Config.City = 'valentine'                  -- Ersatz-Stadtkasse, falls ein Ort keine eigene nennt

---------------------------------------------------------------------------
-- Arten
-- method: pan (Waschen an Wasserstellen), mine (Abbau an Adern mit Ladungen), sieve (Sieben an Stellen)
-- yields: gewichtete Funde; units = verbrauchte Vorratseinheiten je Fund
---------------------------------------------------------------------------
Config.Kinds = {
    gold_rush = {
        label = 'Goldrausch', method = 'pan', tool = 'kit_gold_pan', seconds = 14, anim = 'pan', pool = { 900, 1400 },
        yields = { { item = 'valuable_gold_dust', weight = 70, units = 1 }, { item = 'valuable_gold_nugget', weight = 12, units = 4 }, { item = nil, weight = 18, units = 0 } },
        blip = 'blip_ambient_gold_panning',
    },
    silver_strike = {
        label = 'Silberfund', method = 'mine', tool = 'kit_pickaxe', seconds = 16, anim = 'mine', pool = { 700, 1100 },
        yields = { { item = 'provision_silver_ore', weight = 80, units = 1 }, { item = nil, weight = 20, units = 0 } },
        blip = 'blip_mp_mine',
    },
    copper_vein = {
        label = 'Kupferader', method = 'mine', tool = 'kit_pickaxe', seconds = 14, anim = 'mine', pool = { 1000, 1600 },
        yields = { { item = 'provision_copper_ore', weight = 85, units = 1 }, { item = nil, weight = 15, units = 0 } },
        blip = 'blip_mp_mine',
    },
    gem_field = {
        label = 'Edelsteinfeld', method = 'sieve', tool = 'kit_gold_pan', seconds = 18, anim = 'pan', pool = { 300, 500 },
        yields = {
            { item = 'valuable_amethyst', weight = 30, units = 2 }, { item = 'valuable_opal', weight = 20, units = 3 },
            { item = 'valuable_emerald', weight = 10, units = 5 }, { item = 'valuable_ruby', weight = 8, units = 6 },
            { item = 'valuable_diamond', weight = 2, units = 12 }, { item = nil, weight = 30, units = 0 },
        },
        blip = 'blip_shop_store',
    },
}

---------------------------------------------------------------------------
-- Kandidatenorte. spots = Arbeitsstellen (Waschstellen am Wasser, Adern, Siebstellen); der Server prueft den Abstand dazu.
---------------------------------------------------------------------------
Config.Sites = {
    { id = 'dakota_bend', kinds = { gold_rush = true, gem_field = true }, label = 'Dakota-Biegung', city = 'valentine', region = 'heartlands',
      center = vector3(-1009.50, 696.30, 99.80), radius = 140.0, spots = {
        vector3(-1021.20, 684.40, 98.20), vector3(-1004.70, 671.90, 98.00), vector3(-989.30, 662.10, 97.90), vector3(-1036.80, 699.50, 98.30),
        vector3(-1050.20, 713.80, 98.60), vector3(-975.40, 650.20, 97.70), vector3(-962.10, 640.60, 97.50), vector3(-1064.70, 727.30, 98.90) } },
    { id = 'little_creek', kinds = { gold_rush = true }, label = 'Little Creek', city = 'strawberry', region = 'big_valley',
      center = vector3(-2016.40, 520.70, 116.20), radius = 120.0, spots = {
        vector3(-2025.10, 512.30, 114.80), vector3(-2009.60, 501.40, 114.50), vector3(-1996.20, 489.90, 114.30), vector3(-2038.70, 527.20, 115.10),
        vector3(-2051.30, 540.80, 115.40), vector3(-1984.40, 478.60, 114.10) } },
    { id = 'grizzly_ridge', kinds = { silver_strike = true, copper_vein = true }, label = 'Grizzly-Grat', city = 'valentine', region = 'grizzlies_east',
      center = vector3(-1460.20, 1260.80, 290.40), radius = 110.0, spots = {
        vector3(-1468.70, 1251.30, 291.20), vector3(-1452.10, 1244.70, 290.80), vector3(-1441.30, 1262.90, 289.70), vector3(-1475.80, 1270.40, 292.10),
        vector3(-1460.60, 1283.20, 291.50), vector3(-1433.90, 1279.10, 288.90) } },
    { id = 'gaptooth_flats', kinds = { silver_strike = true, copper_vein = true, gem_field = true }, label = 'Gaptooth-Ebene', city = 'tumbleweed', region = 'gaptooth',
      center = vector3(-5884.30, -3121.60, -18.40), radius = 150.0, spots = {
        vector3(-5891.70, -3130.20, -18.90), vector3(-5876.40, -3138.80, -19.30), vector3(-5862.90, -3125.10, -18.60), vector3(-5899.20, -3109.70, -17.80),
        vector3(-5885.50, -3095.40, -17.20), vector3(-5870.10, -3104.60, -17.70), vector3(-5910.60, -3124.30, -18.40) } },
    { id = 'kamassa_banks', kinds = { gold_rush = true, gem_field = true }, label = 'Ufer des Kamassa', city = 'saint_denis', region = 'bluewater',
      center = vector3(1780.20, -1090.40, 41.90), radius = 130.0, spots = {
        vector3(1771.40, -1098.60, 41.30), vector3(1786.90, -1104.20, 41.10), vector3(1800.30, -1096.80, 41.20), vector3(1758.70, -1083.10, 41.50),
        vector3(1745.20, -1071.80, 41.70), vector3(1812.60, -1088.40, 41.30) } },
}

---------------------------------------------------------------------------
-- Planer
---------------------------------------------------------------------------
Config.Planner = {
    Enabled = true,
    CheckMinutes = 10,          -- Wuerfeln alle n Minuten
    ChancePerHour = 0.18,       -- Wahrscheinlichkeit je Stunde, dass ein neues Ereignis entsteht
    MinGapHours = 3,            -- Abstand zwischen zwei Ereignissen
    MaxActive = 2,
    Hours = { 3, 8 },           -- Dauer (zufaellig)
    MinPlayers = 6,             -- erst ab so vielen Spielern online
}

Config.Announce = { Gazette = true, Notify = true }

---------------------------------------------------------------------------
-- Claims
---------------------------------------------------------------------------
Config.Claims = {
    Item = 'kit_claim_stakes',  -- wird verbraucht
    Radius = 10.0,              -- Kreis des Claims
    MinDistance = 24.0,         -- Abstand zwischen Claim-Mittelpunkten
    Fee = 1500,                 -- Gebuehr an die Stadtkasse (Cent); ein Claim je Charakter und Ereignis
    BonusBp = 2500,             -- +25 % Ertragschance im eigenen Claim
    WarnCooldown = 120,         -- Sekunden zwischen Hinweisen an den Besitzer
}

---------------------------------------------------------------------------
-- Arbeit
---------------------------------------------------------------------------
Config.Work = {
    SpotRadius = 3.5,           -- Abstand zur Arbeitsstelle
    SpotCooldown = 45,          -- Sekunden je Charakter und Stelle
    NodeCharges = 12,           -- Ladungen je Ader (mine), laden nach
    NodeRechargeMinutes = 20,   -- eine Ladung je n Minuten
    DailyUnits = 120,           -- Vorratseinheiten je Charakter und Tag (alle Ereignisse)
    ToolWearChance = 0.04,      -- Werkzeug geht kaputt (wird entfernt)
}

---------------------------------------------------------------------------
-- Probieramt
---------------------------------------------------------------------------
Config.Assay = {
    Offices = {
        { id = 'valentine', label = 'Probieramt Valentine', city = 'valentine', coords = vector3(-283.40, 806.90, 119.40), blip = true },
        { id = 'tumbleweed', label = 'Probieramt Tumbleweed', city = 'tumbleweed', coords = vector3(-5527.80, -2928.60, -1.30), blip = true },
        { id = 'saint_denis', label = 'Probieramt Saint Denis', city = 'saint_denis', coords = vector3(2726.30, -1357.40, 46.30), blip = true },
    },
    -- Grundpreis in Cent je Stueck; half = Menge, bei der der Preis auf die Haelfte faellt
    Prices = {
        valuable_gold_dust = { base = 180, half = 400, label = 'Goldstaub' },
        valuable_gold_nugget = { base = 900, half = 120, label = 'Goldnugget' },
        provision_silver_ore = { base = 140, half = 500, label = 'Silbererz' },
        provision_copper_ore = { base = 60, half = 800, label = 'Kupfererz' },
        valuable_amethyst = { base = 700, half = 60, label = 'Amethyst' },
        valuable_opal = { base = 1100, half = 50, label = 'Opal' },
        valuable_emerald = { base = 2600, half = 25, label = 'Smaragd' },
        valuable_ruby = { base = 3200, half = 20, label = 'Rubin' },
        valuable_diamond = { base = 7500, half = 8, label = 'Diamant' },
    },
    FloorBp = 2500,             -- Preis faellt nie unter 25 % des Grundpreises
    HalfLifeHours = 18,         -- Saettigung baut sich ab
    MaxPerSale = 50,
    DailyCap = 60000,           -- Cent je Charakter und Tag
    TaxKind = 'trade',          -- Steuerart in rm_government (Abzug vom Erloes)
}

Config.Commands = { Admin = 'rausch' }
Config.Scenarios = { pan = 'WORLD_HUMAN_GOLD_PAN', mine = 'WORLD_HUMAN_PICKAXE_WALL' }
Config.Blip = { Center = 'blip_ambient_gold_panning', Assay = 'blip_shop_store', Claim = 'blip_mp_mine', Spot = 'blip_ambient_hitching_post' }
