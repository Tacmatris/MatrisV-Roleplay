--[[
    rm_justice_crime :: config.lua
    Geldbetraege in CENT; Beute aus Ueberfaellen ist Schwarzgeld (Gegenstand, 1 Stueck = $1).
    Koordinaten sind Richtwerte und muessen im Spiel geprueft werden.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'
Config.InteractRadius = 2.0
Config.ConsentTimeoutMs = 20000
Config.ApprovalSeconds = 120

Config.Commands = {
    Court = 'gericht',        -- eigene Verfahren (ueberall lesbar); Amtsgeschaefte nur im Gericht
    Rob = 'ueberfall',        -- am Ladentresen / Banktresor
}

-- Gerichte: Kanzlei (Akten, Kaution) und Richtertisch (Verhandlung); Angeklagter muss im Saal stehen (radius um bench)
Config.Courts = {
    saint_denis = {
        label = 'Bezirksgericht Saint Denis', city = 'saint_denis',
        clerk = vector3(2729.60, -1229.60, 50.37), bench = vector3(2733.10, -1226.00, 50.37), radius = 14.0,
    },
    blackwater = {
        label = 'Amtsgericht Blackwater', city = 'blackwater',
        clerk = vector3(-798.40, -1203.80, 44.20), bench = vector3(-801.10, -1200.60, 44.20), radius = 14.0,
    },
}

-- Strafkatalog: Bussgeld (Cent) und Haft (Minuten) je Anklagepunkt; der Richter waehlt innerhalb der Spanne
Config.Penal = {
    theft        = { label = 'Diebstahl', fine = { 1000, 10000 }, jail = { 0, 15 } },
    robbery      = { label = 'Raub', fine = { 5000, 30000 }, jail = { 10, 45 } },
    store_robbery= { label = 'Ladenueberfall', fine = { 10000, 50000 }, jail = { 20, 60 } },
    bank_robbery = { label = 'Bankueberfall', fine = { 25000, 200000 }, jail = { 60, 180 } },
    assault      = { label = 'Koerperverletzung', fine = { 2000, 15000 }, jail = { 0, 20 } },
    homicide     = { label = 'Totschlag', fine = { 20000, 150000 }, jail = { 60, 240 } },
    smuggling    = { label = 'Schmuggel', fine = { 5000, 50000 }, jail = { 0, 45 } },
    laundering   = { label = 'Geldwaesche', fine = { 10000, 200000 }, jail = { 15, 90 } },
    extortion    = { label = 'Erpressung / Schutzgeld', fine = { 5000, 60000 }, jail = { 10, 60 } },
    weapon       = { label = 'Unerlaubte Waffe / gefeilte Nummer', fine = { 2000, 20000 }, jail = { 0, 30 } },
    resisting    = { label = 'Widerstand gegen die Staatsgewalt', fine = { 1000, 10000 }, jail = { 0, 20 } },
    fraud        = { label = 'Betrug / Urkundenfaelschung', fine = { 5000, 60000 }, jail = { 0, 45 } },
    contempt     = { label = 'Missachtung des Gerichts', fine = { 500, 5000 }, jail = { 0, 10 } },
}
Config.PenalOrder = { 'theft', 'robbery', 'store_robbery', 'bank_robbery', 'assault', 'homicide', 'smuggling', 'laundering', 'extortion',
    'weapon', 'resisting', 'fraud', 'contempt' }

Config.Case = {
    MaxCharges = 8,
    MaxOpenPerDefendant = 3,
    MinHearingMinutes = 10,     -- Termin fruehestens in 10 Minuten
    MaxHearingDays = 14,
    EarlyStartMinutes = 5,      -- Verhandlung bis 5 Min. vor Termin, wenn der Angeklagte anwesend ist
    AbsentiaGraceMinutes = 15,  -- danach Urteil in Abwesenheit moeglich (Kaution verfaellt)
    MaxJailTotal = 240,         -- Haft gesamt (rm_law Config.Jail.MaxMinutes)
    SummonsItem = 'document_court_summons',
    VerdictItem = 'document_verdict',
    ListLimit = 60,
}

Config.Bail = {
    Min = 1000, Max = 2000000,
    City = 'state',             -- verfallene Kautionen gehen in diese Kasse
    ReceiptItem = 'document_bail_receipt',
}

Config.Pardon = { Item = 'document_pardon', RequestCooldownHours = 24 }

---------------------------------------------------------------------------
-- Ueberfaelle
---------------------------------------------------------------------------
Config.Robbery = {
    DirtyItem = 'money_dirty',
    CrewRadius = 25.0,          -- Mitglieder desselben kriminellen Berufs in diesem Umkreis zaehlen als Beteiligte
    GangDailyCap = 3000,        -- hoechstens $3.000 Ladenbeute je Bande und Tag (Geldschoepfung gedeckelt)
    CharDailyCap = 1500,        -- und $1.500 je Charakter und Tag
    RequireWeapon = true,       -- Feuerwaffe in der Hand (ox_inventory, Server-Pruefung)
    AlarmSprite = 'blip_ambient_sheriff',
}

Config.Stores = {
    valentine_general = { label = 'Gemischtwarenladen Valentine', city = 'valentine', coords = vector3(-324.28, 803.60, 117.88),
        payout = { 60, 160 }, seconds = 40, cooldownMinutes = 45 },
    rhodes_general = { label = 'Gemischtwarenladen Rhodes', city = 'rhodes', coords = vector3(1330.10, -1293.40, 77.02),
        payout = { 60, 160 }, seconds = 40, cooldownMinutes = 45 },
    strawberry_general = { label = 'Gemischtwarenladen Strawberry', city = 'strawberry', coords = vector3(-1789.50, -388.30, 160.33),
        payout = { 40, 120 }, seconds = 35, cooldownMinutes = 45 },
    blackwater_general = { label = 'Gemischtwarenladen Blackwater', city = 'blackwater', coords = vector3(-785.50, -1323.80, 43.88),
        payout = { 60, 160 }, seconds = 40, cooldownMinutes = 45 },
}
Config.StoreTools = { Lockpick = 'kit_lockpick', Skill = 'medium', BreakChance = 0.35 }

-- Banktresore (Bestand kommt aus der Bankreserve von rm_banking; ohne rm_banking keine Bankueberfaelle)
Config.Banks = {
    valentine = { label = 'Bank von Valentine', city = 'valentine', vault = vector3(-307.80, 766.30, 118.70) },
    rhodes = { label = 'Rhodes Parish Bank', city = 'rhodes', vault = vector3(1282.50, -1309.60, 77.04) },
    saint_denis = { label = 'Bank von Saint Denis', city = 'saint_denis', vault = vector3(2643.00, -1300.40, 52.25) },
    blackwater = { label = 'Union Bank Blackwater', city = 'blackwater', vault = vector3(-817.80, -1274.40, 43.64) },
}
Config.BankRobbery = {
    Charge = 'crime_dynamite_charge', Detonator = 'kit_dynamite_detonator',
    PlantSeconds = 20, FuseSeconds = 30, OpenMinutes = 6,
    LootSeconds = 45, LootRounds = 3,             -- je Ueberfall hoechstens 3 Beutezuege
    LootPercent = 4,                              -- je Beutezug 4 % der Bankreserve ...
    LootCap = 400000,                             -- ... hoechstens $4.000 je Beutezug
    CooldownHours = 3,                            -- je Bank
    GlobalCooldownMinutes = 45,                   -- zwischen zwei Bankueberfaellen auf dem ganzen Server
    BlastRadius = 6.0,                            -- wer beim Knall so nah steht, wird verletzt (Client-Effekt)
    ExplosionType = 25,                           -- Richtwert (Dynamit); im Spiel pruefen
}

Config.Blips = { court = 'blip_ambient_sheriff' }   -- Sprite-Name ist ein Richtwert; false = kein Blip

Config.Scenarios = {
    plant = 'WORLD_HUMAN_CROUCH_INSPECT',
    loot = 'WORLD_HUMAN_CROUCH_INSPECT',
    lockpick = 'WORLD_HUMAN_CROUCH_INSPECT',
}
