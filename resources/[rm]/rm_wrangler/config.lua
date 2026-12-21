--[[
    rm_wrangler :: config.lua
    Wildpferde-Faenger. Wildherden erscheinen nur, solange Spieler in der Naehe sind; der Server vergibt jeden Spawn.

    Rechte NUR ueber Capabilities aus rm_job_creator (Preset 'wranglers'):
      wrangler.capture   Wildpferd einfangen (Tagesquote ueber max_uses), zur Koppel fuehren
      wrangler.break     Zureiten, Verkaufen, Uebernehmen, Freilassen
    Pferde-Modelle muessen in rm_stables bekannt sein (Katalog oder Config.ExtraModels).
    Geld in Cent. Koordinaten sind Richtwerte und sollten im Spiel nachgemessen werden.
]]

Config = {}

Config.UseTarget = 'auto'
Config.InteractRadius = 2.0
Config.ConsentTimeoutMs = 20000
Config.Debug = false

Config.Job = 'wranglers'
Config.Commands = { Halter = 'halfter', Deliver = 'abliefern', LetGo = 'loslassen' }
Config.Blips = { corral = 'blip_shop_horse_fencing', herds = false, led = -1230993421 }  -- led = Blip am gefuehrten Pferd

---------------------------------------------------------------------------
-- Wildherden. tier: common | uncommon | rare (Schwierigkeit, Wert, Seltenheit)
---------------------------------------------------------------------------
Config.Herds = {
    heartlands = {
        label = 'Heartlands', center = vector3(480.0, 620.0, 112.0), radius = 140.0, max = 4,
        horses = {
            { model = 'a_c_horse_mustang_wildbay', weight = 35, tier = 'common' },
            { model = 'a_c_horse_kentuckysaddle_grey', weight = 25, tier = 'common' },
            { model = 'a_c_horse_morgan_bay', weight = 20, tier = 'common' },
            { model = 'a_c_horse_nokota_whiteroan', weight = 12, tier = 'uncommon' },
            { model = 'a_c_horse_appaloosa_brownleopard', weight = 6, tier = 'uncommon' },
            { model = 'a_c_horse_arabian_white', weight = 2, tier = 'rare' },
        },
    },
    big_valley = {
        label = 'Big Valley', center = vector3(-1900.0, 450.0, 130.0), radius = 150.0, max = 4,
        horses = {
            { model = 'a_c_horse_mustang_grullodun', weight = 30, tier = 'common' },
            { model = 'a_c_horse_tennesseewalker_chestnut', weight = 25, tier = 'common' },
            { model = 'a_c_horse_kentuckysaddle_chestnutpinto', weight = 22, tier = 'common' },
            { model = 'a_c_horse_americanpaint_tobiano', weight = 15, tier = 'uncommon' },
            { model = 'a_c_horse_turkoman_gold', weight = 3, tier = 'rare' },
        },
    },
    hennigans = {
        label = "Hennigan's Stead", center = vector3(-2600.0, -1400.0, 140.0), radius = 160.0, max = 4,
        horses = {
            { model = 'a_c_horse_mustang_tigerstripedbay', weight = 30, tier = 'common' },
            { model = 'a_c_horse_mustang_wildbay', weight = 25, tier = 'common' },
            { model = 'a_c_horse_americanstandardbred_buckskin', weight = 20, tier = 'uncommon' },
            { model = 'a_c_horse_appaloosa_leopard', weight = 18, tier = 'uncommon' },
            { model = 'a_c_horse_nokota_reversedappleroan', weight = 5, tier = 'rare' },
        },
    },
    cholla = {
        label = 'Cholla Springs', center = vector3(-4300.0, -2600.0, 10.0), radius = 170.0, max = 3,
        horses = {
            { model = 'a_c_horse_mustang_grullodun', weight = 35, tier = 'common' },
            { model = 'a_c_horse_mustang_tigerstripedbay', weight = 30, tier = 'common' },
            { model = 'a_c_horse_appaloosa_brownleopard', weight = 20, tier = 'uncommon' },
            { model = 'a_c_horse_americanpaint_tobiano', weight = 10, tier = 'uncommon' },
            { model = 'a_c_horse_nokota_reversedappleroan', weight = 5, tier = 'rare' },
        },
    },
}

Config.Tiers = {
    common   = { label = 'gewoehnlich', capture = 'easy',   breaking = 'easy',   stats = { -12, 6 } },
    uncommon = { label = 'selten',      capture = 'medium', breaking = 'medium', stats = { -8, 8 } },
    rare     = { label = 'sehr selten', capture = 'hard',   breaking = 'hard',   stats = { -4, 10 } },
}
Config.StatMaxAboveBase = 10        -- Wildpferde ueberschreiten die Rassen-Grundwerte hoechstens um so viel

Config.Spawn = {
    TickSeconds = 10,
    ActivateRange = 220.0,          -- Herde aktiv, wenn ein Spieler naeher als radius + ActivateRange ist
    IdleDespawnSeconds = 180,       -- ohne Spieler in der Naehe verschwinden die Tiere
    SpawnGapSeconds = 15,           -- Abstand zwischen zwei Spawns einer Herde
    RespawnSeconds = 600,           -- nach Fang/Tod: so lange bis zum Ersatz
    TokenSeconds = 30,
    MaxSpawnDistance = 25.0,        -- 2D-Abstand der gemeldeten Entitaet zum vergebenen Punkt
    MinPlayerDistance = 60.0,       -- nicht direkt neben Spielern erscheinen
}

---------------------------------------------------------------------------
-- Einfangen und Fuehren
---------------------------------------------------------------------------
Config.Capture = {
    Cap = 'wrangler.capture',
    Lassos = { 'WEAPON_LASSO', 'WEAPON_LASSO_REINFORCED' },  -- eines davon muss im Inventar sein
    Halter = 'provision_halter',    -- wird beim Fang verbraucht
    Radius = 5.0,
    FailCooldownSec = 20,
    SpookSeconds = 45,              -- nach Fehlversuch laesst sich das Tier so lange nicht einfangen
}
Config.Lead = {
    Minutes = 15,                   -- so lange bis zur Koppel, sonst reisst das Tier aus
    DeliverRadius = 20.0,           -- Tier muss so nah an der Koppel stehen
}

---------------------------------------------------------------------------
-- Koppeln (stable = Stall aus rm_stables fuer verkaufte/uebernommene Pferde; city = Steuer)
---------------------------------------------------------------------------
Config.Corrals = {
    emerald = { label = 'Koppel Emerald Ranch', city = 'valentine', stable = 'valentine', coords = vector3(1420.0, 285.0, 89.0), radius = 25.0 },
    strawberry = { label = 'Koppel am Owanjila', city = 'strawberry', stable = 'strawberry', coords = vector3(-1960.0, -300.0, 150.0), radius = 25.0 },
    macfarlane = { label = "Koppel MacFarlane's Ranch", city = 'armadillo', stable = 'blackwater', coords = vector3(-2380.0, -2390.0, 61.5), radius = 25.0 },
}
Config.CorralMax = 8                -- Pferde je Koppel (Koppel + zugeritten)

---------------------------------------------------------------------------
-- Zureiten
---------------------------------------------------------------------------
Config.Break = {
    Cap = 'wrangler.break',
    Seconds = 25,
    CooldownSec = 300,              -- das Tier braucht Ruhe zwischen zwei Einheiten
    Gain = { 18, 30 },              -- Fortschritt bei gelungenem Geschicklichkeitstest
    FailGain = 4,
}

---------------------------------------------------------------------------
-- Verkauf (Anteile am Wert aus rm_stables: erwachsenes, gesundes Tier mit diesen Werten)
---------------------------------------------------------------------------
Config.Sale = {
    TaxKind = 'trade',
    NpcFactor = 0.4,                -- Pferdehaendler: Geld in die Betriebskasse (Geldschoepfung -> Kappen)
    NpcDailyCapJob = 80000,         -- je Betrieb in 24 h
    NpcDailyCapChar = 30000,        -- je Verkaeufer in 24 h
    StablesEnabled = true,          -- Stall-Betrieb kauft automatisch zum festen Satz an
    StablesJob = 'stables',
    StablesOwner = 'job:stables',
    StablesFactor = 0.6,            -- liegt unter dem hoechsten Ankauf des Stalls (rm_stables JobBuyMaxFactor)
    StablesReserve = 20000,         -- Stall-Kasse muss nach dem Kauf noch so viel haben
    KeepFactor = 0.7,               -- Mitglied uebernimmt das Pferd selbst (ueber dem NPC-Ankauf des Stalls -> keine Arbitrage)
    WildAgeDays = 30,               -- eingefangene Tiere gelten als ausgewachsen
    Issuer = 'Wildpferde-Faenger',
}

Config.Names = { 'Steppenwind', 'Praerie', 'Staubteufel', 'Graufell', 'Mesa', 'Sturmlauf', 'Wildfang', 'Salbei',
    'Feuerstein', 'Coyote', 'Canyon', 'Distel', 'Rauchquarz', 'Donner', 'Wuestenrose', 'Kiesel' }

Config.Scenarios = {
    breaking = 'WORLD_HUMAN_STAND_WAITING',
}
