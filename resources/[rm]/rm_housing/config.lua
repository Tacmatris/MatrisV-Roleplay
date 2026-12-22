--[[
    rm_housing :: config.lua
    Immobilien kaufen, pachten und untervermieten, Schluessel, Tuerschloesser, Lager, Ausbau, Grundsteuer, Raeumung,
    Zwangsversteigerung, Einbruch und Durchsuchung.

    Geld in Cent. Koordinaten, Tuer-Hashes und -Modelle sind Richtwerte und muessen auf der eigenen Karte geprueft werden.
    Tueren: 'hash' = Eintrag des Tuersystems (Door-Hash aus der Tuerliste deines Servers) oder 'model' = Modellname
    der Tuer (Fallback: das naechste Tuer-Objekt dieses Modells wird festgestellt). Ohne beides gibt es kein
    sichtbares Schloss - Lager, Schluessel, Miete und Rechte funktionieren trotzdem.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'          -- 'auto' = ox_target, wenn gestartet | true | false (Prompt-Punkte)
Config.ConsentTimeoutMs = 20000

Config.Commands = {
    Menu = 'haus',                 -- Meine Immobilien (Schluessel, Miete, Ausbau, Verkauf)
}

Config.Job = 'land_office'
Config.Caps = {
    Registry = 'housing.registry', Broker = 'housing.broker', Evict = 'housing.evict', Foreclose = 'housing.foreclose',
    LawSearch = 'law.search', LawWarrantless = 'law.search_warrantless',
}

Config.Radius = { Entrance = 2.0, Storage = 1.8, Office = 3.0, Feature = 2.5 }

Config.Items = {
    Key = 'house_key',
    Deed = 'document_property_deed',
    Lease = 'document_lease',
    Lockpick = 'kit_lockpick',
}

Config.Keys = { MaxIssued = 4, Fee = 500, LockFee = 2500 }   -- Schluessel nachmachen / Schloss tauschen (Cent, an die Stadtkasse)

-- Grundbuchaemter: Kauf, Pacht, Rueckgabe, Raeumungsgut, Grundbuch (Makler)
Config.Offices = {
    { id = 'valentine', label = 'Grundbuchamt Valentine', city = 'valentine', coords = vector3(-286.40, 789.80, 118.60), blip = true },
    { id = 'saint_denis', label = 'Grundbuchamt Saint Denis', city = 'saint_denis', coords = vector3(2650.80, -1176.40, 53.20), blip = true },
    { id = 'rhodes', label = 'Grundbuchamt Rhodes', city = 'rhodes', coords = vector3(1293.40, -1301.90, 76.30), blip = true },
    { id = 'blackwater', label = 'Grundbuchamt Blackwater', city = 'blackwater', coords = vector3(-802.70, -1302.40, 43.70), blip = true },
    { id = 'strawberry', label = 'Grundbuchamt Strawberry', city = 'strawberry', coords = vector3(-1794.60, -374.80, 160.40), blip = false },
}
Config.SelfService = true           -- Kauf/Pacht staedtischer Immobilien auch ohne Makler am Schalter

Config.Broker = { CommissionPercent = 5 }   -- vom Preis bzw. der ersten Miete -> Kasse des Maklerjobs (kein Aufschlag)

Config.Rent = {
    PeriodDays = 7,
    MaxPrepayPeriods = 4,
    GraceDays = 3,                  -- danach automatische Raeumung
    AutoEvict = true,
    MinOwnerRent = 500, MaxOwnerRent = 200000,  -- Untermiete durch Eigentuemer (je Woche)
}

Config.Sale = {
    SellBackPercent = 70,           -- Rueckgabe an die Stadt (aus der Stadtkasse)
    TransferTaxBp = 300,            -- 3 % Uebertragungsabgabe bei Verkauf an Spieler (an die Stadtkasse)
    MinPrice = 1000, MaxPrice = 50000000,
}

Config.Tax = {
    Enabled = true,                 -- woechentliche Grundsteuer ueber rm_government (Steuerart 'property', vom Kaufwert)
    Kind = 'property',
    DueDays = 7,
    ForecloseOverdue = 50000,       -- ueberfaellige Steuerschuld (Cent), ab der zwangsversteigert werden darf
    ForecloseRefundPercent = 50,    -- Erstattung an den bisherigen Eigentuemer (aus der Stadtkasse)
}

Config.Claims = { Days = 14 }      -- Raeumungsgut: so lange am Grundbuchamt abholbar, danach geleert

Config.MaxPerCharacter = { Owned = 3, Leased = 2 }

-- Lagergroesse nach Stufe der Immobilie; Ausbau 'storage*' ersetzt sie
Config.Tiers = {
    [1] = { slots = 15, weight = 150000 },
    [2] = { slots = 25, weight = 250000 },
    [3] = { slots = 35, weight = 400000 },
}

Config.Upgrades = {
    storage2 = { label = 'Vorratskammer', price = 25000, slots = 40, weight = 450000,
        materials = { { item = 'provision_wood_plank', count = 20, label = 'Holzbrett' }, { item = 'provision_nails', count = 40, label = 'Naegel' } } },
    storage3 = { label = 'Kellerlager', price = 60000, slots = 60, weight = 750000, requires = 'storage2',
        materials = { { item = 'provision_wood_plank', count = 30, label = 'Holzbrett' }, { item = 'provision_stone', count = 20, label = 'Stein' } } },
    stove = { label = 'Kochherd', price = 18000, feature = 'stove',
        materials = { { item = 'provision_iron_bar', count = 4, label = 'Eisenbarren' }, { item = 'provision_stone', count = 6, label = 'Stein' } } },
    tub = { label = 'Badezuber', price = 12000, feature = 'tub',
        materials = { { item = 'provision_wood_plank', count = 10, label = 'Holzbrett' }, { item = 'provision_nails', count = 20, label = 'Naegel' } } },
}

-- Einbruch (Aktivitaetsregel 'burglary' im Job-Creator: genug Gesetzeshueter im Dienst)
Config.Burglary = {
    Enabled = true,
    RequireOccupantOnline = true,   -- nur wenn jemand, der dort wohnt, gerade im Spiel ist
    Seconds = 25, Chance = 0.45, PickBreakChance = 0.5,
    OpenMinutes = 5,                -- so lange bleibt die Tuer offen
    StashSeconds = 45, StashChance = 0.35,
    AlarmChance = 0.6,
    CooldownMinutes = 20,           -- je Einbrecher
    PropertyCooldownMinutes = 60,   -- je Immobilie
    Notoriety = 8,                  -- rm_aliases (falls vorhanden)
}

-- Durchsuchung: law.search (Stufe >= 3) + Durchsuchungsbeschluss gegen Eigentuemer/Bewohner, oder law.search_warrantless
Config.Search = { MinLevel = 3, OpenMinutes = 5 }

---------------------------------------------------------------------------
-- Immobilien (Richtwerte)
--   kind: house | cabin | townhouse | room | shop
--   price = Kaufpreis (Stadt), rent = Wochenpacht (Stadt), tier = Lagerstufe
--   entrance = Tuerpunkt (Klingeln, Aufschliessen, Einbrechen), storage = Truhe, stove/tub = Stellen fuer Ausbauten
--   upgrades = erlaubte Ausbauten
---------------------------------------------------------------------------
Config.Properties = {
    val_hill_1 = { label = 'Holzhaus am Hang', city = 'valentine', kind = 'house', price = 420000, rent = 4200, tier = 2,
        entrance = vector3(-350.20, 776.40, 116.30), storage = vector3(-353.10, 779.20, 116.30), stove = vector3(-351.80, 781.00, 116.30), tub = vector3(-354.60, 776.90, 116.30),
        doors = { { coords = vector3(-350.60, 777.10, 116.30) } }, upgrades = { 'storage2', 'storage3', 'stove', 'tub' } },
    val_main_room = { label = 'Zimmer ueber dem Kramladen', city = 'valentine', kind = 'room', price = 180000, rent = 1800, tier = 1,
        entrance = vector3(-322.50, 806.80, 121.10), storage = vector3(-324.20, 808.10, 121.10),
        doors = { { coords = vector3(-322.90, 807.40, 121.10) } }, upgrades = { 'storage2' } },
    val_shop = { label = 'Ladenlokal an der Hauptstrasse', city = 'valentine', kind = 'shop', price = 650000, rent = 6500, tier = 3,
        entrance = vector3(-301.70, 790.20, 118.10), storage = vector3(-304.40, 792.60, 118.10),
        doors = { { coords = vector3(-302.10, 790.90, 118.10) } }, upgrades = { 'storage2', 'storage3' } },
    sd_townhouse = { label = 'Stadthaus am Lafayette Square', city = 'saint_denis', kind = 'townhouse', price = 980000, rent = 9800, tier = 3,
        entrance = vector3(2716.40, -1239.70, 49.90), storage = vector3(2719.10, -1242.30, 49.90), stove = vector3(2720.40, -1239.80, 49.90), tub = vector3(2717.30, -1244.10, 49.90),
        doors = { { coords = vector3(2716.90, -1240.40, 49.90) } }, upgrades = { 'storage2', 'storage3', 'stove', 'tub' } },
    sd_room = { label = 'Mietzimmer im Hafenviertel', city = 'saint_denis', kind = 'room', price = 240000, rent = 2400, tier = 1,
        entrance = vector3(2630.80, -1281.50, 52.30), storage = vector3(2632.60, -1283.10, 52.30),
        doors = { { coords = vector3(2631.20, -1282.10, 52.30) } }, upgrades = { 'storage2', 'tub' } },
    rh_house = { label = 'Backsteinhaus in Rhodes', city = 'rhodes', kind = 'house', price = 520000, rent = 5200, tier = 2,
        entrance = vector3(1322.50, -1273.80, 77.20), storage = vector3(1325.20, -1276.30, 77.20), stove = vector3(1326.40, -1273.90, 77.20),
        doors = { { coords = vector3(1322.90, -1274.50, 77.20) } }, upgrades = { 'storage2', 'storage3', 'stove', 'tub' } },
    bw_house = { label = 'Haus am Pier von Blackwater', city = 'blackwater', kind = 'house', price = 560000, rent = 5600, tier = 2,
        entrance = vector3(-847.30, -1282.60, 43.60), storage = vector3(-849.80, -1285.10, 43.60), stove = vector3(-851.00, -1282.40, 43.60),
        doors = { { coords = vector3(-847.70, -1283.30, 43.60) } }, upgrades = { 'storage2', 'storage3', 'stove', 'tub' } },
    sb_cabin = { label = 'Blockhuette am Waldrand', city = 'strawberry', kind = 'cabin', price = 300000, rent = 3000, tier = 2,
        entrance = vector3(-1761.40, -404.20, 155.60), storage = vector3(-1763.80, -406.30, 155.60), stove = vector3(-1764.90, -403.70, 155.60),
        doors = { { coords = vector3(-1761.80, -404.90, 155.60) } }, upgrades = { 'storage2', 'stove', 'tub' } },
    wild_cabin = { label = 'Jagdhuette am Elysian Pool', city = 'valentine', kind = 'cabin', price = 260000, rent = 2600, tier = 2,
        entrance = vector3(-1121.40, 488.60, 82.80), storage = vector3(-1123.60, 490.20, 82.80), stove = vector3(-1124.50, 487.80, 82.80),
        doors = { { coords = vector3(-1121.80, 489.20, 82.80) } }, upgrades = { 'storage2', 'stove' } },
}

Config.Blips = { Office = 'blip_shop_store', Owned = 'blip_mp_base', ForSale = 'blip_shop_store', ShowForSale = false }

Config.Scenarios = { lockpick = 'WORLD_HUMAN_CROUCH_INSPECT' }
Config.DoorRange = 40.0            -- Tuerzustand nur in diesem Umkreis anwenden (Client)
