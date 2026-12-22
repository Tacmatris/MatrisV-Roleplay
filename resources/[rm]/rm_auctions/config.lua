--[[
    rm_auctions :: config.lua
    Auktionshaeuser (schriftliche Auktionen mit Sniping-Schutz, Saal-Auktionen mit Auktionator und Zuschlag),
    Einlieferung mit Treuhand, Gebote mit Geld-Treuhand, Abholung, sowie fahrende NPC-Haendler mit wechselndem Angebot.
    Alle Geldbetraege in Cent. Koordinaten, Modelle und Szenarien sind Richtwerte und muessen im Spiel geprueft werden.
]]

Config = {}

Config.UseTarget = 'auto'
Config.Radius = 2.0
Config.Debug = false
Config.Job = 'auctioneer'
Config.Commands = { Catalogue = 'auktionen' }

-- Auktionshaeuser: counter = Theke (Einlieferung, Gebote, Abholung), hall = Saalmitte (Saal-Auktion)
Config.Houses = {
    { id = 'saint_denis', label = 'Auktionshaus Saint Denis', city = 'saint_denis', counter = vector3(2711.40, -1295.20, 49.63),
      hall = vector3(2716.80, -1289.90, 49.63), hallRadius = 14.0, blip = true },
    { id = 'valentine', label = 'Versteigerungshalle Valentine', city = 'valentine', counter = vector3(-246.10, 771.90, 118.10),
      hall = vector3(-241.80, 776.40, 118.10), hallRadius = 11.0, blip = true },
    { id = 'blackwater', label = 'Auktionssaal Blackwater', city = 'blackwater', counter = vector3(-783.40, -1313.70, 43.88),
      hall = vector3(-779.10, -1309.20, 43.88), hallRadius = 11.0, blip = true },
}

-- Einlieferung
Config.Consign = {
    MaxStacks = 5,                 -- Stapel je Los
    MaxWeight = 80000,             -- Gramm je Los
    StartMin = 100, StartMax = 5000000,
    ReserveMax = 10000000,         -- Mindestpreis (0 = ohne)
    FeeBp = 200, FeeMin = 50, FeeMax = 2500,   -- Einliefergebuehr (nicht erstattbar)
    Hours = { 6, 12, 24, 48, 72 },
    DefaultHours = 24,
    MaxOpenPerCid = 6,             -- offene/wartende Lose je Charakter
    CooldownMs = 15000,
    -- Gegenstaende, die nicht versteigert werden duerfen (persoenliche Papiere, Waffen wegen Registrierung)
    DenyItems = { money = true, gold = true, money_dirty = true },
    DenyPrefix = { 'weapon_', 'document_', 'container_' },
    AllowItems = { document_book = true, document_photograph = true, document_map = true, document_treasure_map = true,
        document_sheet_music = true, document_catalogue = true, document_almanac = true, document_recipe = true,
        document_memoir = true, document_newspaper = true },
    -- Uebergabe aus anderen Modulen (exports.rm_auctions:ConsignItem)
    External = { Resources = { rm_civil_licenses = true }, House = 'saint_denis', Hours = 48 },
}

-- Gebote (Geld wird beim Bieten in Treuhand genommen und beim Ueberbieten sofort erstattet)
Config.Bid = {
    StepBp = 500, StepMin = 100,   -- Mindeststeigerung: 5 %, mindestens 1 $
    Max = 10000000,
    SnipeWindow = 300,             -- Sekunden vor Ende: ein Gebot verlaengert ...
    SnipeExtend = 300,             -- ... auf mindestens so viele Sekunden Restzeit
    MaxExtensions = 12,
    CooldownMs = 3000,
    UseBank = true,                -- zuerst Girokonto (rm_banking), sonst Bargeld
}

-- Abrechnung: Provision ans Auktionshaus (Job-Kasse, sonst Stadtkasse), Auktionsabgabe an die Stadt (rm_government)
Config.Fees = { CommissionBp = 1000, TaxKind = 'auction', PayoutToBank = true }

-- Abholung: nach so vielen Tagen verfallen Gewinne und Rueckgaben und werden vom Haus neu versteigert
Config.Pickup = { Days = 21, RelistHours = 48, RelistStartBp = 5000 }

-- Saal-Auktion
Config.Live = {
    Enabled = true,
    CallSeconds = 5,               -- Mindestabstand zwischen Gebot/Aufruf und naechstem Aufruf
    MaxLotMinutes = 20,            -- ohne Zuschlag: Los zurueck in die Warteschlange, Gebote erstattet
    QueueDays = 3,                 -- nicht aufgerufene Saal-Lose werden danach schriftlich versteigert
    MaxSessionMinutes = 180,
}

-- Fahrende Haendler: Standort und Angebot ergeben sich aus der Zeit (gleich nach Neustart), Verkaeufe werden gezaehlt.
Config.MerchantEpoch = 1735689600          -- Bezugspunkt der Reiseplaene (UTC)
Config.Merchants = {
    {
        id = 'kettleworth', label = 'Ezra Kettleworth, fahrender Haendler', model = 'A_M_M_VALTOWNFOLK_01', stayHours = 6,
        route = {
            { id = 'valentine', label = 'Valentine, beim Mietstall', city = 'valentine', coords = vector3(-361.20, 788.30, 116.20), heading = 90.0, house = 'valentine' },
            { id = 'emerald', label = 'Emerald Ranch, am Brunnen', city = 'valentine', coords = vector3(1418.60, 270.40, 89.60), heading = 180.0 },
            { id = 'rhodes', label = 'Rhodes, vor dem Gemischtwarenladen', city = 'rhodes', coords = vector3(1322.90, -1290.40, 77.00), heading = 0.0 },
            { id = 'saint_denis', label = 'Saint Denis, am Markt', city = 'saint_denis', coords = vector3(2635.70, -1215.30, 53.40), heading = 270.0, house = 'saint_denis' },
        },
        slots = 5,
        pool = {
            { item = 'collectible_coin_morgan_dollar', price = 1500, min = 1, max = 2, w = 10 },
            { item = 'collectible_coin_gold_eagle', price = 4500, min = 1, max = 1, w = 4 },
            { item = 'collectible_stamp_pony_express', price = 2200, min = 1, max = 2, w = 6 },
            { item = 'collectible_war_medal', price = 3800, min = 1, max = 1, w = 4 },
            { item = 'collectible_antique_bottle', price = 900, min = 1, max = 3, w = 10 },
            { item = 'collectible_tarot_major', price = 2600, min = 1, max = 1, w = 5 },
            { item = 'kit_pocket_watch', price = 3500, min = 1, max = 1, w = 6 },
            { item = 'kit_compass', price = 1800, min = 1, max = 2, w = 8 },
            { item = 'kit_telescope', price = 4200, min = 1, max = 1, w = 4 },
            { item = 'document_almanac', price = 600, min = 1, max = 3, w = 10 },
        },
        buys = { collectible_arrowhead_agate = 350, collectible_arrowhead_obsidian = 400, collectible_fossil_tooth = 600,
            collectible_fossil_ammonite = 700, collectible_meteorite = 1500, collectible_seashell = 120, collectible_rock_specimen = 150 },
        -- Raritaet fuer das Auktionshaus am Standort (nur wo route[].house gesetzt ist)
        rare = { { item = 'collectible_coin_double_eagle', start = 6000, w = 3 }, { item = 'collectible_coin_spanish_doubloon', start = 5000, w = 4 },
            { item = 'collectible_old_pistol', start = 4000, w = 5 }, { item = 'collectible_meteorite', start = 2500, w = 6 } },
    },
    {
        id = 'madame_vasquez', label = 'Madame Lucinda Vasquez, Kuriositaeten', model = 'A_F_M_SDTOWNFOLK_01', stayHours = 8,
        route = {
            { id = 'blackwater', label = 'Blackwater, an der Anlegestelle', city = 'blackwater', coords = vector3(-731.60, -1238.10, 44.70), heading = 0.0, house = 'blackwater' },
            { id = 'strawberry', label = 'Strawberry, vor dem Hotel', city = 'strawberry', coords = vector3(-1813.20, -373.50, 161.40), heading = 90.0 },
            { id = 'armadillo', label = 'Armadillo, am Bahnhof', city = 'armadillo', coords = vector3(-3730.40, -2600.60, -12.90), heading = 180.0 },
        },
        slots = 4,
        pool = {
            { item = 'collectible_dreamcatcher', price = 1400, min = 1, max = 2, w = 8 },
            { item = 'collectible_hand_mirror', price = 1100, min = 1, max = 2, w = 8 },
            { item = 'collectible_souvenir_spoon', price = 500, min = 1, max = 4, w = 10 },
            { item = 'collectible_tarot_cups', price = 900, min = 1, max = 2, w = 6 },
            { item = 'collectible_tarot_swords', price = 900, min = 1, max = 2, w = 6 },
            { item = 'collectible_cigarette_card', price = 300, min = 2, max = 6, w = 10 },
            { item = 'kit_harmonica', price = 1600, min = 1, max = 1, w = 5 },
        },
        buys = { collectible_bird_egg = 250, collectible_wildflower = 90, collectible_comb = 200, collectible_hairbrush = 220, collectible_photograph = 400 },
        rare = { { item = 'collectible_tarot_major', start = 3000, w = 5 }, { item = 'collectible_war_medal', start = 3500, w = 4 } },
    },
}
Config.MerchantBuy = { DailyCapPerCid = 20000, StayCap = 150000 }   -- Ankauf: hoechstens so viel je Tag und Charakter / je Aufenthalt
Config.MerchantRadius = 3.0
Config.MerchantSpawnRadius = 90.0

Config.Scenarios = { merchant = 'WORLD_HUMAN_STAND_IMPATIENT', host = 'WORLD_HUMAN_WRITE_NOTEBOOK' }
Config.Blip = { House = 'blip_shop_store', Merchant = 'blip_shop_market_stall' }
