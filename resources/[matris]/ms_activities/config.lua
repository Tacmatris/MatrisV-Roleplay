--[[
    ms_activities – zentrale Konfiguration
    ------------------------------------------------------------
    Alle Koordinaten sind Vorschläge (vector3/vector4). Bitte ingame mit
    /fz_coords prüfen und anpassen – Map-Mods / MLOs verschieben Dinge.
]]

Config = {}

---------------------------------------------------------------------
-- Allgemein
---------------------------------------------------------------------
Config.Debug        = false          -- Zonen/Polys anzeigen, mehr Konsolen-Ausgaben
Config.Framework    = 'auto'         -- 'auto' | 'esx' | 'qb' | 'qbx' | 'ox'
Config.Inventory    = 'auto'         -- 'auto' | 'ox_inventory' | 'framework'
Config.Target       = 'ox_target'    -- 'ox_target' | 'qb-target' | '3dtext'
Config.DefaultPayment = 'cash'       -- 'cash' | 'bank' (Vorauswahl in Menüs)
Config.DevCommands  = true           -- /fz_coords (nur für group.admin)

---------------------------------------------------------------------
-- Modul-Schalter
---------------------------------------------------------------------
Config.EnableDarts         = true
Config.EnableShootingRange = true
Config.EnableJetski        = true
Config.EnableDiving        = true
Config.EnableGolf          = true
Config.EnableArmWrestling  = true
Config.EnableKarting       = true
Config.EnableFishing       = true
Config.EnableSkydiving     = true   -- Bungee + Fallschirm
Config.EnableBoxing        = true
Config.EnableCarnival      = true
Config.EnableDriveIn       = true
Config.EnablePaintball     = true
Config.EnableArcade        = true
Config.EnableClimbing      = true
Config.EnableCamping       = true
Config.EnableTableGames    = true
Config.EnableDice          = true

---------------------------------------------------------------------
-- Sicherheit / Anti-Cheat
---------------------------------------------------------------------
Config.Security = {
    KickOnExploit    = false,  -- true = Spieler bei eindeutigem Exploit kicken
    DiscordWebhook   = '',     -- optionaler Webhook für Exploit-Logs
    DefaultRate      = 500,    -- ms Mindestabstand zwischen gleichen Events pro Spieler
    InteractDistance = 4.0,    -- max. Distanz (Server-Ped-Position) für Interaktionen
}

---------------------------------------------------------------------
-- Platzierungssystem (Camping, Tische, Minigolf, Würfelbecher)
---------------------------------------------------------------------
Config.Placement = {
    MaxDistance    = 6.0,  -- Abstand Spieler <-> Platzierungspunkt
    MinSpacing     = 1.2,  -- Mindestabstand zu anderen platzierten Objekten
    MaxPerPlayer   = 12,   -- Gesamtlimit platzierter Objekte pro Charakter
    RenderDistance = 80.0, -- ab dieser Distanz werden Props lokal gespawnt
    Persist        = true, -- in der Datenbank speichern (Items gehen bei Restart nicht verloren)
    AdminAce       = 'freizeit.admin', -- darf fremde Objekte abbauen
    AlignToSlope   = true,  -- Objekte an Hangneigung anpassen
    MaxTilt        = 20.0,  -- max. Neigung in Grad
    GroundOffset   = 0.0,   -- globale Höhenkorrektur (m)
}

---------------------------------------------------------------------
-- Item-Namen (müssen im Inventar existieren – siehe install/)
---------------------------------------------------------------------
Config.Items = {
    chips           = 'casino_chips',
    darts           = 'dart_set',
    divingSuit      = 'diving_suit',
    divingMask      = 'diving_mask',
    oxygenTank      = 'oxygen_tank',
    golfDriver      = 'golf_driver',
    golfIron        = 'golf_iron',
    golfPutter      = 'golf_putter',
    minigolf        = 'minigolf_course',
    fishingRod      = 'fishingrod',
    parachute       = 'parachute',   -- bei manchen Servern 'gadget_parachute'
    boxingGloves    = 'boxing_gloves',
    ticket          = 'kirmes_ticket',
    harness         = 'climbing_harness',
    carabiner       = 'carabiner',
    tent            = 'tent',
    chair           = 'camping_chair',
    firewood        = 'firewood',
    marshmallow     = 'marshmallow',
    guitar          = 'guitar',
    pokerTable      = 'poker_table',
    blackjackTable  = 'blackjack_table',
    rouletteTable   = 'roulette_table',
    diceCup         = 'dice_cup',
}

---------------------------------------------------------------------
-- Hooks (Framework-spezifische Erweiterungen, bei Bedarf anpassen)
---------------------------------------------------------------------
Config.Hooks = {}

-- Fahrzeugschlüssel vergeben (Server)
Config.Hooks.GiveVehicleKeys = function(src, vehicle, plate)
    if GetResourceState('qbx_vehiclekeys') == 'started' then
        exports.qbx_vehiclekeys:GiveKeys(src, vehicle)
    elseif GetResourceState('qb-vehiclekeys') == 'started' then
        TriggerClientEvent('vehiclekeys:client:SetOwner', src, plate)
    elseif GetResourceState('wasabi_carlock') == 'started' then
        exports.wasabi_carlock:GiveKey(src, plate)
    elseif GetResourceState('MrNewbVehicleKeys') == 'started' then
        exports.MrNewbVehicleKeys:GiveKeys(src, vehicle)
    end
end

Config.Hooks.RemoveVehicleKeys = function(src, vehicle, plate)
    if GetResourceState('qbx_vehiclekeys') == 'started' then
        pcall(function() exports.qbx_vehiclekeys:RemoveKeys(src, vehicle) end)
    elseif GetResourceState('qb-vehiclekeys') == 'started' then
        TriggerEvent('qb-vehiclekeys:server:RemoveKey', src, plate)
    end
end

-- Kraftstoff (Client) – Leihfahrzeuge volltanken
Config.Hooks.SetFuel = function(vehicle, amount)
    if GetResourceState('ox_fuel') == 'started' then
        Entity(vehicle).state.fuel = amount
    elseif GetResourceState('LegacyFuel') == 'started' then
        exports.LegacyFuel:SetFuel(vehicle, amount)
    elseif GetResourceState('cdn-fuel') == 'started' then
        exports['cdn-fuel']:SetFuel(vehicle, amount)
    else
        SetVehicleFuelLevel(vehicle, amount + 0.0)
    end
end

---------------------------------------------------------------------
-- 1. DARTS
---------------------------------------------------------------------
Config.Darts = {
    RequireItem   = false,           -- true = Spieler braucht Config.Items.darts
    BoardModel    = `prop_dart_bd_cab_01`,
    DartModel     = `prop_dart_1`,
    SpawnBoard    = true,            -- Dartscheibe als Prop erzeugen
    BoardModelOffset = 0.0,          -- 180.0, falls die Scheibe mit der Rückseite zum Spieler zeigt
    MaxPlayers    = 4,
    Modes         = { 501, 301 },
    DoubleOut     = true,
    ThrowDistance = 2.37,            -- Abwurflinie (m)
    SwayAmount    = 0.045,           -- max. Zitter-Amplitude in m
    ServerScatter = 0.010,           -- zusätzliche Server-Streuung (Anti-Cheat), m
    PowerSpeed    = 1.6,             -- Geschwindigkeit der Kraft-Anzeige
    TurnTimeout   = 45,              -- s bis automatischer Zug-Abbruch
    -- heading = Blickrichtung der Scheibe; die freie Seite wird zusätzlich automatisch geprüft
    Boards = {
        { label = 'Yellow Jack Inn', coords = vector3(1993.12, 3049.02, 47.75), heading = 147.0 },
        { label = 'Bahama Mamas',    coords = vector3(-1390.53, -612.32, 31.20), heading = 33.0 },
    },
}

---------------------------------------------------------------------
-- 2. SCHIESSSTAND
---------------------------------------------------------------------
Config.ShootingRange = {
    RoundTime     = 60,       -- Sekunden
    Price         = 150,
    TargetModel   = `gr_prop_gr_target_05a`,
    TargetLifetime = { 1.6, 3.2 },  -- Sekunden min/max sichtbar
    MaxTargets    = 40,
    ComboWindow   = 2.5,      -- Sekunden für Combo-Folgetreffer
    ComboMax      = 5,        -- max. Multiplikator
    Zones = {                 -- Radius (m) vom Zielmittelpunkt -> Punkte
        { radius = 0.07, points = 10, label = 'Bullseye' },
        { radius = 0.17, points = 5,  label = 'Innen' },
        { radius = 0.35, points = 2,  label = 'Außen' },
    },
    Weapons = {               -- Leihwaffen (Item-/Waffenname)
        { name = 'WEAPON_PISTOL',        label = 'Pistole' },
        { name = 'WEAPON_COMBATPISTOL',  label = 'Kampfpistole' },
        { name = 'WEAPON_SMG',           label = 'SMG' },
        { name = 'WEAPON_CARBINERIFLE',  label = 'Karabiner' },
    },
    AllowOwnWeapon = true,
    Ranges = {
        {
            id = 'pillbox',
            label = 'Ammu-Nation Pillbox Hill',
            lanes = {
                { coords = vector4(13.38, -1097.24, 29.83, 340.0) },
                { coords = vector4(14.32, -1097.58, 29.83, 340.0) },
                { coords = vector4(15.26, -1097.92, 29.83, 340.0) },
                { coords = vector4(16.20, -1098.26, 29.83, 340.0) },
            },
            targetDistance = { 7.0, 16.0 },  -- Abstand der Ziele zur Bahn
            targetSpread   = 1.2,            -- seitliche Bewegung
        },
    },
}

---------------------------------------------------------------------
-- 3. JETSKI-VERLEIH
---------------------------------------------------------------------
Config.Jetski = {
    Model        = `seashark`,
    Price        = 250,
    Deposit      = 1000,
    MaxMinutes   = 30,            -- danach wird der Jetski entfernt, Kaution verfällt
    MinHealth    = 900.0,         -- Body+Engine je ≥ Wert = unbeschädigt
    PlatePrefix  = 'JETS',
    PedModel     = `a_m_y_beach_01`,
    Rentals = {
        {
            label  = 'La Puerta Marina',
            ped    = vector4(-806.17, -1496.84, 1.60, 110.0),
            spawn  = vector4(-822.06, -1487.97, 0.30, 110.0),
            ret    = { coords = vector3(-812.0, -1500.0, 0.0), radius = 14.0 },
        },
    },
}

---------------------------------------------------------------------
-- 4. TAUCHEN
---------------------------------------------------------------------
Config.Diving = {
    PedModel  = `s_m_y_baywatch_01`,
    Shops = {
        { label = 'Tauchschule Paleto Cove', ped = vector4(-1607.35, 5260.92, 3.97, 25.0), radius = 25.0 },
        { label = 'Tauchbasis Del Perro',    ped = vector4(-1799.12, -1223.73, 1.59, 315.0), radius = 25.0 },
    },
    Prices = { divingSuit = 500, divingMask = 150, oxygenTank = 400, refill = 75 },
    RentPrice   = 200,       -- Komplettset leihen (Rückgabe am Shop)
    RentDeposit = 600,
    TankSeconds = 600,       -- Sekunden Sauerstoff einer vollen Flasche
    LowOxygen   = 60,        -- Warnung ab x Sekunden
    DressTime   = 4000,      -- ms Anziehen beim Benutzen des Taucheranzugs
    -- Outfit pro Geschlecht: Komponenten { id, drawable, texture }
    Outfit = {
        male   = { { 11, 243, 0 }, { 8, 151, 0 }, { 4, 94, 0 }, { 6, 67, 0 }, { 3, 17, 0 } },
        female = { { 11, 251, 0 }, { 8, 187, 0 }, { 4, 97, 0 }, { 6, 70, 0 }, { 3, 18, 0 } },
    },
    TankProp = { model = `p_s_scuba_tank_s`, bone = 24818, pos = vec3(-0.25, -0.25, 0.0), rot = vec3(180.0, 90.0, 0.0) },
    MaskProp = { model = `p_s_scuba_mask_s`, bone = 12844, pos = vec3(0.0, 0.0, 0.0), rot = vec3(180.0, 90.0, 0.0) },
    Treasures = {
        enabled  = true,
        model    = `prop_box_wood04a`,
        cooldown = 1800, -- s pro Spieler & Schatz
        spots = {
            vector3(-1720.4, 5385.2, -22.4),
            vector3(-1805.7, 5320.8, -28.1),
            vector3(-1950.1, -1310.4, -18.3),
            vector3(-2010.5, -1180.9, -24.6),
        },
        loot = { -- Gewichtung -> Belohnung
            { weight = 50, money = { 100, 400 } },
            { weight = 30, item = 'old_coin', amount = { 1, 3 } },
            { weight = 15, item = 'pearl', amount = { 1, 2 } },
            { weight = 5,  item = 'gold_bar', amount = { 1, 1 } },
        },
    },
}

---------------------------------------------------------------------
-- 5. GOLF & MINIGOLF
---------------------------------------------------------------------
Config.Golf = {
    MaxPlayers  = 4,
    BallModel   = `prop_golf_ball`,
    FlagModel   = `prop_golfflag`,
    HoleRadius  = 0.35,      -- "eingelocht"-Radius bei langsamem Ball
    Markers = {             -- Markierungen während einer Runde
        drawDistance = 300.0,
        holeBlip = 38, holeBlipColor = 5,   -- Zielflagge, gelb
        teeBlip = 1, teeBlipColor = 3,      -- Abschlag, blau
        ballBlip = 1, ownBallColor = 2,     -- eigener Ball grün, andere weiß
    },
    MaxStrokes  = 10,        -- danach Loch abgebrochen (+2 Strafschläge)
    AnimDict    = 'mini@golfai',
    Clubs = {
        driver = { item = 'golfDriver', label = 'Driver',  maxDist = 240.0, loft = 14.0, roll = 0.18, anim = 'wood_swing_action', prop = `prop_golf_wood_01` },
        iron   = { item = 'golfIron',   label = 'Eisen 7', maxDist = 150.0, loft = 34.0, roll = 0.10, anim = 'iron_swing_action', prop = `prop_golf_iron_01` },
        putter = { item = 'golfPutter', label = 'Putter',  maxDist = 30.0,  loft = 0.0,  roll = 1.00, anim = 'putt_action',       prop = `prop_golf_putter_01` },
    },
    StartPoint = vector4(-1370.93, 173.98, 57.01, 270.0), -- Clubhaus-Anmeldung
    GreenFee   = 300,
    Holes = {
        { par = 5, tee = vector3(-1370.93, 173.98, 57.01),  hole = vector3(-1114.12, 220.79, 63.78) },
        { par = 4, tee = vector3(-1107.18, 156.58, 62.04),  hole = vector3(-1322.07, 158.77, 56.69) },
        { par = 3, tee = vector3(-1312.97, 125.64, 56.39),  hole = vector3(-1237.41, 112.98, 56.20) },
        { par = 4, tee = vector3(-1216.91, 106.98, 57.04),  hole = vector3(-1096.62, 7.78,   49.73) },
        { par = 4, tee = vector3(-1097.86, 66.41, 52.92),   hole = vector3(-957.40, -90.37,  39.16) },
        { par = 3, tee = vector3(-987.70, -105.42, 39.59),  hole = vector3(-1103.51, -115.23, 40.44) },
        { par = 4, tee = vector3(-1117.03, -103.86, 40.84), hole = vector3(-1290.63, 2.77,   49.22) },
        { par = 5, tee = vector3(-1272.22, 38.40, 48.73),   hole = vector3(-1034.80, -83.17, 43.02) },
        { par = 4, tee = vector3(-1138.32, -0.13, 47.98),   hole = vector3(-1294.70, 83.58,  53.80) },
    },
    Minigolf = {
        Model      = `prop_mp_conc_barrier_01`, -- Abschlag-Markierung
        Length     = { 6.0, 14.0 },             -- Bahnlänge (Platzierung bestimmt Richtung)
        Par        = 3,
        Lanes      = 3,                         -- Anzahl Bahnen je Set (hintereinander)
    },
}

---------------------------------------------------------------------
-- 6. ARMDRÜCKEN
---------------------------------------------------------------------
Config.ArmWrestling = {
    TableModel   = `prop_arm_wrestle_01`,
    SpawnTables  = true,
    MaxTapsPerSecond = 14,     -- Server-Limit gegen Makros
    WinThreshold = 100,
    TapPower     = 1.0,
    SkillBonus   = 12,
    MinBet = 50, MaxBet = 5000,
    HouseFee = 0.0,            -- Anteil vom Pot (0.05 = 5 %)
    Anim = {
        dict = 'mini@arm_wrestling',
        idle = 'nuetral_idle_a',
        sweepA = 'sweep_a', sweepB = 'sweep_b',
        winA = 'win_a_ped_a', loseA = 'win_b_ped_a',
        winB = 'win_b_ped_b', loseB = 'win_a_ped_b',
    },
    Tables = {
        { label = 'Yellow Jack',  coords = vector4(1990.47, 3045.12, 46.22, 58.0) },
        { label = 'Bolingbroke',  coords = vector4(1693.21, 2534.09, 44.56, 90.0) },
        { label = 'Muscle Beach', coords = vector4(-1203.41, -1567.42, 3.61, 35.0) },
    },
}

---------------------------------------------------------------------
-- 7. GO-KART
---------------------------------------------------------------------
Config.Karting = {
    Model        = `veto2`,
    RentPrice    = 200,
    Laps         = 3,
    MaxPlayers   = 8,
    TrackWidth   = 16.0,     -- max. Abstand zur Ideallinie vor Reset
    MinCheckpointTime = 1.0, -- s Mindestzeit zwischen Checkpoints (Anti-Teleport)
    MaxSpeed     = 45.0,     -- m/s Plausibilitätsgrenze
    LobbyTime    = 30,       -- s Wartezeit Multiplayer-Lobby
    PedModel     = `s_m_y_xmech_01`,
    Track = {
        label = 'LSIA Kartbahn',
        ped   = vector4(-1268.1, -2838.4, 13.94, 90.0),
        grid  = {
            vector4(-1280.0, -2862.0, 13.94, 0.0), vector4(-1284.0, -2866.0, 13.94, 0.0),
            vector4(-1276.0, -2866.0, 13.94, 0.0), vector4(-1280.0, -2870.0, 13.94, 0.0),
            vector4(-1284.0, -2874.0, 13.94, 0.0), vector4(-1276.0, -2874.0, 13.94, 0.0),
            vector4(-1280.0, -2878.0, 13.94, 0.0), vector4(-1284.0, -2882.0, 13.94, 0.0),
        },
        checkpoints = {
            vector3(-1280.0, -2850.0, 13.94), vector3(-1293.4, -2826.5, 13.94),
            vector3(-1328.4, -2812.0, 13.94), vector3(-1371.6, -2812.0, 13.94),
            vector3(-1406.6, -2826.5, 13.94), vector3(-1420.0, -2850.0, 13.94),
            vector3(-1406.6, -2873.5, 13.94), vector3(-1371.6, -2888.0, 13.94),
            vector3(-1328.4, -2888.0, 13.94), vector3(-1293.4, -2873.5, 13.94),
        },
        cones = true, -- Pylonen an den Checkpoints
    },
}

---------------------------------------------------------------------
-- 8. ANGELN
---------------------------------------------------------------------
Config.Fishing = {
    RodProp   = `prop_fishing_rod_01`,
    BiteTime  = { 6, 18 },  -- Sekunden
    Baits = {
        fishbait_worm   = { label = 'Wurm',     bonus = { common = 1.0, uncommon = 1.0, rare = 0.6, epic = 0.3, legendary = 0.1 } },
        fishbait_shrimp = { label = 'Garnele',  bonus = { common = 0.8, uncommon = 1.3, rare = 1.0, epic = 0.6, legendary = 0.3 } },
        fishbait_lure   = { label = 'Kunstköder', bonus = { common = 0.5, uncommon = 1.0, rare = 1.5, epic = 1.2, legendary = 0.8 } },
    },
    Rarity = { -- Basis-Gewichtung & Minigame-Schwierigkeit (0-1)
        common    = { weight = 60, difficulty = 0.25, color = '#9ca3af', label = 'Gewöhnlich' },
        uncommon  = { weight = 25, difficulty = 0.40, color = '#22c55e', label = 'Ungewöhnlich' },
        rare      = { weight = 10, difficulty = 0.55, color = '#3b82f6', label = 'Selten' },
        epic      = { weight = 4,  difficulty = 0.70, color = '#a855f7', label = 'Episch' },
        legendary = { weight = 1,  difficulty = 0.85, color = '#f59e0b', label = 'Legendär' },
    },
    Zones = {
        { id = 'pier',  label = 'Steg',    type = 'sphere', coords = vector3(-1850.0, -1250.0, 8.6), radius = 45.0 },
        { id = 'pier',  label = 'Steg',    type = 'sphere', coords = vector3(-1605.0, 5255.0, 3.9), radius = 35.0 },
        { id = 'river', label = 'Fluss/See', type = 'sphere', coords = vector3(1300.0, 4220.0, 33.0), radius = 120.0 },
        { id = 'river', label = 'Fluss/See', type = 'sphere', coords = vector3(-1520.0, 4420.0, 10.0), radius = 120.0 },
        { id = 'sea',   label = 'Hochsee', type = 'boat', minDistance = 600.0 }, -- im Boot, weit vom Land
    },
    Fish = { -- item, Zone(n), Seltenheit, Gewicht kg, Basispreis/kg
        { item = 'fish_mackerel',  zones = { pier = true, sea = true }, rarity = 'common',    weight = { 0.3, 1.5 },  price = 18 },
        { item = 'fish_bass',      zones = { pier = true, river = true }, rarity = 'common', weight = { 0.5, 3.0 },  price = 20 },
        { item = 'fish_trout',     zones = { river = true },            rarity = 'uncommon', weight = { 0.4, 4.0 },  price = 28 },
        { item = 'fish_carp',      zones = { river = true },            rarity = 'common',   weight = { 1.0, 12.0 }, price = 12 },
        { item = 'fish_catfish',   zones = { river = true },            rarity = 'rare',     weight = { 2.0, 25.0 }, price = 22 },
        { item = 'fish_salmon',    zones = { river = true, sea = true }, rarity = 'rare',    weight = { 2.0, 12.0 }, price = 35 },
        { item = 'fish_seabass',   zones = { pier = true },             rarity = 'uncommon', weight = { 1.0, 6.0 },  price = 30 },
        { item = 'fish_tuna',      zones = { sea = true },              rarity = 'epic',     weight = { 20.0, 120.0 }, price = 25 },
        { item = 'fish_swordfish', zones = { sea = true },              rarity = 'epic',     weight = { 30.0, 150.0 }, price = 28 },
        { item = 'fish_shark',     zones = { sea = true },              rarity = 'legendary', weight = { 80.0, 400.0 }, price = 20 },
        { item = 'fish_goldkoi',   zones = { river = true, pier = true }, rarity = 'legendary', weight = { 1.0, 5.0 }, price = 600 },
        { item = 'old_boot',       zones = { pier = true, river = true }, rarity = 'common', weight = { 0.8, 1.2 }, price = 2 },
    },
    SellPeds = {
        { label = 'Fischhändler Del Perro', coords = vector4(-1816.92, -1193.71, 14.30, 330.0) },
        { label = 'Fischhändler Alamo',     coords = vector4(1309.03, 4362.04, 41.55, 255.0) },
    },
    PedModel = `s_m_m_migrant_01`,
}

---------------------------------------------------------------------
-- 9. BUNGEE & FALLSCHIRM
---------------------------------------------------------------------
Config.Skydiving = {
    ParachutePrice = 750,
    PedModel = `s_m_y_pilot_01`,
    Shops = {
        { label = 'Fallschirmschule Chiliad', ped = vector4(501.31, 5603.63, 797.91, 175.0), jumpPoint = vector3(495.0, 5590.0, 795.0) },
        { label = 'Sandy Shores Flugfeld',    ped = vector4(1729.62, 3290.58, 41.14, 195.0) },
    },
    Flight = {
        enabled  = true,
        price    = 400,
        model    = `frogger`,
        pilot    = `s_m_m_pilot_02`,
        spawn    = vector4(1770.21, 3239.86, 42.13, 105.0),
        target   = vector3(1300.0, 3800.0, 900.0), -- Absprunggebiet
        altitude = 900.0,
    },
    Bungee = {
        price   = 500,
        ropeType = 4,              -- Seil-Optik (Rope-Typ)
        anchorOffset = vec3(0.0, 1.2, 2.2), -- Seil-Aufhängung relativ zur Plattform (y = nach vorn, z = hoch)
        edgeDistance = 1.6,        -- Absprungkante vor der Plattform-Mitte
        jumpSpeed = 3.0,           -- m/s Absprung nach vorn
        stiffness = 1.6,           -- Federkonstante des Gummiseils (pro kg)
        ropeDamping = 0.35,        -- innere Dämpfung des Seils
        airDrag = 0.004,           -- Luftwiderstand
        safetyMargin = 6.0,        -- Mindestabstand zu Boden/Wasser am tiefsten Punkt (m)
        hangTime = 4.0,            -- s Auspendeln, bevor die Winde zieht
        winchSpeed = 3.0,          -- m/s Hochziehen
        fallAnim = { dict = 'move_fall', clip = 'fall_high' },              -- Freier Fall
        hangAnim = { dict = 'missminuteman_1ig_2', clip = 'handsup_base' }, -- kopfüber: Arme hängen Richtung Boden
        Platforms = {
            { label = 'Land-Act-Staudamm', coords = vector4(1663.72, 0.45, 173.77, 108.0), ropeLength = 40.0 },
            { label = 'Raton-Canyon-Brücke', coords = vector4(-439.20, 4430.85, 87.45, 252.0), ropeLength = 35.0 },
        },
    },
}

---------------------------------------------------------------------
-- 10. BOXRING & MMA-KÄFIG
---------------------------------------------------------------------
Config.Boxing = {
    GloveRentPrice = 50,
    KnockoutPercent = 10,   -- unter x % HP = K.O.
    RoundTime = 180,        -- s; danach Unentschieden nach HP
    BetTime   = 25,         -- s Wettphase vor Kampfbeginn
    MinBet = 50, MaxBet = 10000,
    BetFee = 0.05,
    MeleeDamage = 0.6,      -- Schadensmodifikator während des Kampfs
    GloveOutfit = {         -- optionale Komponenten (Handschuhe/Shorts)
        male   = { { 3, 0, 0 } },
        female = { { 3, 0, 0 } },
    },
    Rings = {
        { id = 'beach', label = 'Boxring Muscle Beach', type = 'box', center = vector3(-1201.12, -1566.03, 4.61), radius = 4.5,
          corners = { vector4(-1203.5, -1568.4, 4.61, 315.0), vector4(-1198.7, -1563.6, 4.61, 135.0) },
          exit = vector4(-1206.8, -1571.5, 4.61, 135.0) },
        { id = 'cage', label = 'MMA-Käfig Bolingbroke', type = 'mma', center = vector3(1723.5, 2530.8, 45.56), radius = 5.0,
          corners = { vector4(1720.2, 2530.8, 45.56, 270.0), vector4(1726.8, 2530.8, 45.56, 90.0) },
          exit = vector4(1729.9, 2526.0, 45.56, 180.0) },
    },
}

---------------------------------------------------------------------
-- 11. KIRMES (Del Perro Pier)
---------------------------------------------------------------------
Config.Carnival = {
    PayMethod = 'cash',
    FerrisWheel = {
        enabled = true,
        price = 50,
        -- Das vorhandene Riesenrad am Pier wird verwendet (nicht ersetzt).
        useMapWheel = true,
        center = vector3(-1663.97, -1126.70, 30.70), -- Nabe; wird beim Kartenrad automatisch übernommen
        heading = 0.0,          -- nur für das Ersatzrad, falls kein Kartenrad gefunden wird
        wheelModel = `prop_ld_ferris_wheel`,
        cabinModel = `prop_ferris_car_01`,
        cabins = 16, radius = 15.3,
        cabinAngleOffset = 0.0, -- Feinjustierung, falls Gondeln nicht an den Speichen hängen (Grad)
        rotationSign = 1,       -- -1, falls sich das Rad entgegen den Gondeln dreht
        -- Takt: Rad fährt moveTime Sekunden um stepsPerMove Gondeln weiter und hält dann stopTime Sekunden.
        -- Ein- und Aussteigen ist NUR im Stillstand möglich (unten an der Plattform).
        moveTime = 8,
        stopTime = 12,
        stepsPerMove = 2,
        revolutions = 1,        -- max. Umdrehungen pro Fahrt (vorher aussteigen geht bei jedem Halt unten)
        seatsPerCabin = 2,
        boarding = vector3(-1661.95, -1127.01, 12.69),
        exit = vector4(-1659.5, -1130.8, 13.02, 140.0),
    },
    Coaster = {
        enabled = true,
        price = 75,
        cartModel = `ind_prop_dlc_roller_car`,
        boarding = vector3(-1643.71, -1124.40, 18.40),
        exit = vector4(-1646.5, -1121.2, 13.02, 50.0),
        speed = { min = 6.0, max = 22.0 },
        -- Streckenpunkte (Catmull-Rom-geglättet). Standard: Schleife auf dem Pier entlang der Pier-Achse.
        -- Für exakt die echte Schiene: als Admin im Noclip abfliegen mit /fz_achterbahn start -> /fz_achterbahn stopp
        -- (wird in data/coaster_track.json gespeichert und hat Vorrang vor dieser Liste).
        recordSpacing = 2.5,   -- m Abstand der aufgenommenen Punkte
        recordOffsetZ = -0.95, -- aufgenommene Spielerposition -> Wagen-Unterkante
        track = {
            vector3(-1643.7, -1124.4, 18.4), vector3(-1651.1, -1131.1, 19.5), vector3(-1658.5, -1137.9, 24.0), vector3(-1665.9, -1144.6, 30.0),
            vector3(-1671.0, -1149.3, 32.0), vector3(-1674.9, -1155.5, 22.0), vector3(-1677.3, -1163.2, 16.5), vector3(-1677.6, -1168.9, 18.0),
            vector3(-1671.9, -1169.1, 22.0), vector3(-1663.8, -1161.7, 26.0), vector3(-1654.9, -1153.6, 20.0), vector3(-1646.1, -1145.5, 17.0),
            vector3(-1637.9, -1136.7, 21.0), vector3(-1631.1, -1126.4, 19.0), vector3(-1631.5, -1120.0, 18.5), vector3(-1638.6, -1121.1, 18.4),
        },
    },
    Booths = {
        { id = 'hammer', label = 'Hau den Lukas', coords = vector4(-1702.44, -1141.33, 13.15, 50.0), price = 20, model = `prop_bollard_02a` },
        { id = 'cans',   label = 'Dosenwerfen',   coords = vector4(-1697.80, -1136.20, 13.15, 50.0), price = 15, model = `prop_ld_can_01` },
        { id = 'ducks',  label = 'Entenangeln',   coords = vector4(-1692.90, -1131.00, 13.15, 50.0), price = 10, model = `prop_bucket_01a` },
    },
    Tickets = {
        hammer = { { score = 30, tickets = 1 }, { score = 60, tickets = 3 }, { score = 90, tickets = 6 }, { score = 100, tickets = 10 } },
        cans   = { 0, 1, 3, 6 },   -- Tickets für 0/1/2/3 Treffer
        ducks  = { { weight = 55, tickets = 1 }, { weight = 30, tickets = 2 }, { weight = 12, tickets = 5 }, { weight = 3, tickets = 15 } },
    },
    Cooldown = 5, -- s zwischen Spielen pro Spieler
    PrizeBooth = vector4(-1688.20, -1126.10, 13.15, 50.0),
    Prizes = {
        { item = 'cotton_candy', label = 'Zuckerwatte',  tickets = 3 },
        { item = 'candy_apple',  label = 'Liebesapfel',  tickets = 4 },
        { item = 'balloon',      label = 'Luftballon',   tickets = 6 },
        { item = 'teddy_bear',   label = 'Teddybär',     tickets = 20 },
        { item = 'kirmes_trophy', label = 'Kirmes-Pokal', tickets = 50 },
    },
    PedModel = `s_m_y_clown_01`,
}

---------------------------------------------------------------------
-- 12. AUTOKINO
---------------------------------------------------------------------
Config.DriveIn = {
    ScreenModel  = `v_ilev_cin_screen`,
    RenderTarget = 'cinscreen',
    Screen       = vector4(-236.4, -1999.8, 36.0, 140.0),
    AreaCenter   = vector3(-222.0, -1985.0, 24.7),
    AreaRadius   = 70.0,
    Frequency    = 87.5,   -- MHz – im Fahrzeug einstellen für Filmton
    DuiSize      = { 1280, 720 },
    PauseBetween = 120,    -- s Pause zwischen Filmen
    Movies = { -- url = direkte MP4/WebM-Datei (HTTPS), duration in Sekunden
        { title = 'Big Buck Bunny', url = 'https://download.blender.org/peach/bigbuckbunny_movies/BigBuckBunny_320x180.mp4', duration = 596 },
        { title = 'Sintel',         url = 'https://download.blender.org/durian/trailer/sintel_trailer-720p.mp4', duration = 52 },
    },
    SnackPed  = vector4(-207.2, -1975.6, 27.62, 230.0),
    PedModel  = `s_f_y_shop_mid`,
    Snacks = {
        { item = 'popcorn',    label = 'Popcorn',  price = 8,  hunger = 20, thirst = 0,  prop = `prop_food_bs_chips` },
        { item = 'nachos',     label = 'Nachos',   price = 10, hunger = 30, thirst = -5, prop = `prop_food_bs_chips` },
        { item = 'drink_soda', label = 'Softdrink', price = 5, hunger = 0,  thirst = 35, prop = `prop_ecola_can` },
    },
}

---------------------------------------------------------------------
-- 13. PAINTBALL / LASER-TAG
---------------------------------------------------------------------
Config.Paintball = {
    Mode        = 'paintball',     -- 'paintball' | 'lasertag'
    EntryPrice  = 100,
    Weapon      = 'WEAPON_SNSPISTOL', -- temporäres Markierer-Item
    UseBucket   = true,            -- eigene Routing-Bucket-Instanz
    BucketBase  = 7700,
    RoundTime   = 300,
    MinPlayers  = 2,
    MaxPlayers  = 16,
    DamageModifier = 0.01,
    Lobby  = vector4(838.68, -3240.10, 5.90, 180.0),
    Center = vector3(990.0, -3110.0, 5.90),
    Radius = 85.0,
    Spawns = {
        red  = { vector4(930.0, -3080.0, 5.90, 120.0), vector4(932.0, -3086.0, 5.90, 120.0), vector4(928.0, -3092.0, 5.90, 120.0) },
        blue = { vector4(1050.0, -3140.0, 5.90, 300.0), vector4(1048.0, -3134.0, 5.90, 300.0), vector4(1052.0, -3128.0, 5.90, 300.0) },
    },
    Spectate = vector4(842.0, -3232.0, 5.90, 0.0),
    Outfit = { -- Schutzkleidung je Team (Torso 11 + Maske 1)
        red  = { male = { { 11, 178, 0 }, { 1, 35, 0 } }, female = { { 11, 180, 0 }, { 1, 35, 0 } } },
        blue = { male = { { 11, 178, 1 }, { 1, 35, 0 } }, female = { { 11, 180, 1 }, { 1, 35, 0 } } },
    },
    HitFx = { dict = 'scr_rcbarry2', name = 'scr_exp_clown', scale = 0.35 },
    PedModel = `s_m_y_armymech_01`,
}

---------------------------------------------------------------------
-- 14. ARCADE
---------------------------------------------------------------------
Config.Arcade = {
    Price = 5,
    MaxScorePerSecond = { tetris = 120, snake = 25, invaders = 90 },
    Machines = {
        { id = 'yj_tetris',   game = 'tetris',   label = 'Block Drop',      coords = vector4(1985.11, 3053.28, 46.22, 238.0), model = `ch_prop_arcade_street_01a` },
        { id = 'yj_snake',    game = 'snake',    label = 'Snake 3000',      coords = vector4(1984.33, 3051.98, 46.22, 238.0), model = `ch_prop_arcade_degenatron_01a` },
        { id = 'bm_invaders', game = 'invaders', label = 'Galaxy Invaders', coords = vector4(-1385.82, -606.18, 29.32, 120.0), model = `ch_prop_arcade_invade_01a` },
        { id = 'bm_tetris',   game = 'tetris',   label = 'Block Drop',      coords = vector4(-1386.54, -607.22, 29.32, 120.0), model = `ch_prop_arcade_street_01a` },
    },
}

---------------------------------------------------------------------
-- 15. KLETTERN & ZIPLINE
---------------------------------------------------------------------
Config.Climbing = {
    MaxStamina   = 100,
    StaminaDrain = 9.0,    -- pro Meter
    StaminaRegen = 14.0,   -- pro Sekunde an Rastpunkten / beim Festhalten
    StepHeight   = 0.55,   -- m pro Kletterzug (W gedrückt halten = Zug um Zug)
    HoldDrain    = 1.2,    -- Ausdauerverlust pro Sekunde beim Festhalten (außerhalb von Rastpunkten)
    WallDistance = 0.42,   -- Abstand Körpermitte <-> Fels (wird per Raycast gemessen)
    MinSecondsPerMeter = 0.6, -- Server-Plausibilität
    ClimbAnim = {
        dict = 'laddersbase', idle = 'base', left = 'base_left_hand_up', right = 'base_right_hand_up',
        topClip = 'get_off_top_front_stand_left_hand', moveTime = 750,
        fallDict = 'move_fall', fallClip = 'fall_high',
        -- Fallback, falls die Leiter-Animationen nicht verfügbar sind
        fallbackDict = 'amb@prop_human_muscle_chin_ups@male@idle_a', fallbackClip = 'idle_a',
    },
    ZipAnim    = { dict = 'amb@prop_human_muscle_chin_ups@male@base', clip = 'base' },
    Routes = {
        {
            id = 'vinewood', label = 'Vinewood Hills Wand', difficulty = 'medium',
            points = { -- unten -> oben, 'rest = true' = Rastpunkt
                { pos = vector3(716.21, 1197.34, 326.60) },
                { pos = vector3(716.80, 1198.60, 330.10) },
                { pos = vector3(717.30, 1199.70, 334.20), rest = true },
                { pos = vector3(717.90, 1200.90, 338.60) },
                { pos = vector3(718.50, 1202.10, 343.10) },
                { pos = vector3(718.90, 1203.20, 346.40) },
            },
            heading = 340.0,
            zipline = { from = vector3(719.2, 1204.5, 347.2), to = vector3(690.0, 1120.0, 318.5) },
        },
        {
            id = 'josiah', label = 'Mount Josiah Route', difficulty = 'hard',
            points = {
                { pos = vector3(-1033.10, 4917.90, 205.60) },
                { pos = vector3(-1032.40, 4918.80, 210.20) },
                { pos = vector3(-1031.60, 4919.80, 215.10), rest = true },
                { pos = vector3(-1030.90, 4920.70, 220.40) },
                { pos = vector3(-1030.20, 4921.60, 225.90), rest = true },
                { pos = vector3(-1029.60, 4922.40, 230.10) },
            },
            heading = 35.0,
            zipline = { from = vector3(-1029.0, 4923.5, 231.0), to = vector3(-1100.0, 4860.0, 196.0) },
        },
    },
    ZipSpeed = 14.0,
}

---------------------------------------------------------------------
-- 16. CAMPING
---------------------------------------------------------------------
Config.Camping = {
    Models = {
        tent     = `prop_skid_tent_01`,
        chair    = `prop_skid_chair_02`,
        campfire = `prop_beach_fire`,
        stick    = `prop_cs_walking_stick`,
    },
    FireDuration = 1800,    -- s Brenndauer
    FireRadius   = 6.0,     -- Stress-Abbau-Radius
    StressRelief = 4,       -- pro Tick
    StressTick   = 30,      -- s
    MarshmallowStress = 8,
    GuitarSound  = 'sounds/guitar.wav',
    GuitarRange  = 18.0,
}

---------------------------------------------------------------------
-- 17. TISCHSPIELE
---------------------------------------------------------------------
Config.TableGames = {
    AllowCurrencies = { 'chips', 'cash' },
    Models = {
        poker     = `vw_prop_casino_3cardpoker_01`,
        blackjack = `vw_prop_casino_blckjack_01`,
        roulette  = `vw_prop_casino_roulette_01`,
    },
    CardModelPattern = 'vw_prop_cas_card_%s_%s', -- suit (club/dia/hrt/spd), rank (02-10/jack/queen/king/ace)
    Poker = {
        MinPlayers = 2, MaxPlayers = 6,
        SmallBlind = 10, BigBlind = 20,
        MinBuyIn = 400, MaxBuyIn = 10000,
        ActionTime = 30,
    },
    Blackjack = {
        Seats = 4, MinBet = 10, MaxBet = 5000,
        BetTime = 20, ActionTime = 25,
        DealerHitsSoft17 = false, BlackjackPays = 1.5,
        Decks = 4,
    },
    Roulette = {
        BetTime = 30, MinBet = 5, MaxBet = 10000, MaxTotal = 25000,
    },
    SeatOffsets = { -- relativ zum Tisch (x, y) für Spieler-Positionen
        poker     = { vec2(-0.9, 0.6), vec2(-0.3, 0.95), vec2(0.3, 0.95), vec2(0.9, 0.6), vec2(0.9, -0.3), vec2(-0.9, -0.3) },
        blackjack = { vec2(-0.75, 0.55), vec2(-0.25, 0.8), vec2(0.25, 0.8), vec2(0.75, 0.55) },
        roulette  = { vec2(0.0, 1.0) },
    },
    CardOffsets = { -- Karten-Props pro Blackjack-Platz (x, y), Dealer zuletzt
        blackjack = { vec2(-0.52, 0.18), vec2(-0.18, 0.32), vec2(0.18, 0.32), vec2(0.52, 0.18), vec2(0.0, -0.2) },
    },
    WheelOffset = vec3(-0.75, 0.0, 0.95), -- Roulette-Kessel relativ zum Tisch
    WheelRadius = 0.32,
}

---------------------------------------------------------------------
-- 18. WÜRFEL-DUELL
---------------------------------------------------------------------
Config.Dice = {
    MinBet = 10,
    MaxBet = 5000,
    Account = 'cash',       -- 'cash' | 'bank' | 'chips'
    MaxDistance = 3.0,
    InviteTimeout = 20,
    CupModel = `prop_cs_dice_cup`,
    Anim = { dict = 'mp_common', clip = 'givetake1_a' },
}

---------------------------------------------------------------------
-- DEUTSCHE TEXTE
---------------------------------------------------------------------
Config.Strings = {
    -- Allgemein
    title = 'Freizeit', yes = 'Ja', no = 'Nein', accept = 'Annehmen', decline = 'Ablehnen', declined = 'Die Einladung wurde abgelehnt.',
    busy = 'Du bist bereits mit einer anderen Aktivität beschäftigt.', leave = 'Verlassen', stand_up = 'Aufstehen',
    not_enough_money = 'Nicht genug Geld (%s benötigt).', missing_item = 'Dir fehlt der benötigte Gegenstand.',
    cant_carry = 'Du kannst das nicht mehr tragen.', spawn_failed = 'Das Fahrzeug konnte nicht bereitgestellt werden.',
    kick_exploit = 'Freizeit: Manipulationsversuch erkannt.', bought = 'Gekauft!', wait_moment = 'Einen Moment bitte …',
    player = 'Spieler', points = 'Punkte', total = 'Gesamt', status = 'Status', team = 'Team', hits = 'Treffer', power = 'Kraft',
    time_left = 'Restzeit', combo = 'Combo', stamina = 'Ausdauer', oxygen = 'Sauerstoff', amount = 'Menge', payment = 'Zahlung',
    currency = 'Währung', lobby = 'Lobby', finished = 'Beendet', lobby_full = 'Kein Platz mehr frei.', seat_taken = 'Dieser Platz ist belegt.',
    round_active = 'Es läuft gerade eine Runde.', start_round = 'Runde starten', starts_in = 'Start in %ss', players_count = '%d / %d Spieler',
    highscores = 'Bestenliste', no_highscores = 'Noch keine Einträge', invite_sent = 'Einladung gesendet.', bet_placed = 'Wette platziert!',
    bet_amount = 'Einsatz (%d – %d)', bet_optional = 'Einsatz (0 = ohne, %d – %d)', player_not_found = 'Spieler nicht gefunden.',
    not_in_vehicle = 'Nicht im Fahrzeug möglich.', outfit_locked = 'Deine Ausrüstung kann jetzt nicht abgelegt werden!',
    coords_copied = 'Koordinaten kopiert: %s', target_more = '%d Optionen', strokes = '%d Schläge',
    acc_cash = 'Bargeld', acc_bank = 'Bank', acc_chips = 'Casino-Chips',
    payment_title = 'Bezahlung', payment_method = 'Zahlungsart (%s)',

    -- Platzierung
    place_help = '[E] Platzieren  [Mausrad/←→] Drehen  [Rücktaste] Abbrechen<br>%s',
    place_done = '%s aufgestellt.', place_too_close = 'Zu nah an einem anderen Objekt.', place_limit = 'Du hast bereits zu viele Objekte aufgestellt.',
    place_not_owner = 'Das gehört dir nicht.', place_pickup = '%s abbauen', place_picking = 'Baue ab …',

    -- 1 Darts
    darts_title = 'Darts', darts_join = 'Spiel beitreten', darts_start = 'Spiel starten (%d)', darts_throw = 'Werfen',
    darts_already = 'Du spielst bereits Darts.', darts_running = 'Hier läuft bereits ein Spiel.',
    darts_board = 'Darts %d – %s', darts_throws_left = '%d Pfeile übrig', darts_last = 'Letzte Würfe',
    darts_help = 'Maus: Zielen | LMB halten & loslassen: Werfen (ideal ~75 %%) | Rücktaste: Pause',
    darts_bust = 'Überworfen! (Bust)', darts_points = '%d Punkte', darts_winner = '%s hat das Spiel gewonnen!',
    darts_timeout = 'Zeit abgelaufen – nächster Spieler.',

    -- 2 Schießstand
    range_title = 'Schießstand', range_start = 'Bahn %d starten', range_rent = 'Leihwaffe mit Übungsmunition',
    range_own = 'Eigene Waffe', range_own_desc = 'Ausgerüstete Waffe, Munition wird danach zurückgesetzt',
    range_lane_busy = 'Diese Bahn ist belegt.', range_no_weapon = 'Du hast keine Waffe in der Hand.',
    range_aborted = 'Runde abgebrochen.', range_result = 'Runde beendet – %d Punkte!',

    -- 3 Jetski
    jetski_title = 'Jetski-Verleih', jetski_rent = 'Jetski mieten (%s)',
    jetski_confirm = 'Miete: %s + Kaution: %s\nMax. Mietdauer: %d Minuten.\nDie Kaution gibt es nur bei unbeschädigter Rückgabe in der Rückgabezone.',
    jetski_rented = 'Viel Spaß! Bring den Jetski innerhalb von %d Minuten zurück.', jetski_already = 'Du hast bereits einen Jetski gemietet.',
    jetski_return_help = '[E] Jetski zurückgeben', jetski_not_in_zone = 'Der Jetski ist nicht in der Rückgabezone.',
    jetski_damaged = 'Der Jetski ist beschädigt – die Kaution verfällt.', jetski_deposit_back = 'Kaution erstattet: %s',
    jetski_expired = 'Die Mietzeit ist abgelaufen – Jetski eingezogen, Kaution verfallen.', jetski_lost = 'Der Jetski ist verschwunden.',

    -- 4 Tauchen
    diving_title = 'Tauchen', diving_shop = 'Tauchshop', diving_start = 'Tauchgang beginnen', diving_stop = 'Tauchgang beenden',
    diving_buy_suit = 'Tauchanzug kaufen', diving_buy_mask = 'Tauchermaske kaufen', diving_buy_tank = 'Pressluftflasche kaufen',
    diving_refill = 'Flaschen füllen', diving_refilled = 'Pressluftflaschen gefüllt.', diving_rent = 'Ausrüstung leihen',
    diving_rent_desc = 'Miete %s + Kaution %s', diving_rented = 'Ausrüstung geliehen – Rückgabe hier am Shop.',
    diving_return = 'Leihausrüstung zurückgeben', diving_returned = 'Ausrüstung zurückgegeben, Kaution erstattet.',
    diving_already_rented = 'Du hast bereits Ausrüstung geliehen.', diving_no_rental = 'Du hast nichts geliehen.',
    diving_gear_missing = 'Du brauchst Tauchanzug, Tauchermaske und Pressluftflasche.', diving_tank_empty = 'Deine Pressluftflasche ist leer!',
    diving_end_first = 'Beende zuerst deinen Tauchgang.', diving_started = 'Ausrüstung angelegt. Sie bleibt an, bis du den Tauchgang an Land beendest (Anzug erneut benutzen oder /tauchenbeenden).',
    diving_dressing = 'Ziehe Taucherausrüstung an …', diving_undressing = 'Lege Taucherausrüstung ab …',
    diving_ended = 'Tauchgang beendet – Ausrüstung abgelegt.', diving_not_on_land = 'Du kannst den Tauchgang nur an Land beenden.',
    diving_low_oxygen = 'Sauerstoff wird knapp – tauche auf!', diving_treasure = 'Schatzkiste öffnen', diving_treasure_open = 'Öffne Kiste …',
    diving_treasure_found = 'Gefunden: %s', diving_treasure_empty = 'Diese Kiste ist leer. Komm später wieder.',

    -- 5 Golf
    golf_title = 'Golf – Los Santos Golf Club', minigolf_title = 'Minigolf', golf_create = 'Neue Runde erstellen',
    golf_fee = 'Greenfee: %s', golf_join = 'Runde von %s beitreten', golf_hole = 'Loch %d/%d', golf_club = 'Schläger wählen',
    golf_help = '[A/D] Richtung  [LEERTASTE] Kraft starten/schlagen  [Rücktaste] Abbrechen', golf_address = '[E] Zum Ball stellen',
    golf_go_to_ball = 'Geh zu deinem Ball.', golf_your_turn = 'Du bist am Zug!', golf_blip_hole = 'Golf: Loch %d', golf_blip_tee = 'Golf: Abschlag %d', golf_blip_ball = 'Golf: Dein Ball', golf_blip_ball_of = 'Golf: Ball von %s', golf_distance = 'Entfernung zum Loch',
    golf_holed = '%s hat mit %d Schlägen eingelocht!', golf_max_strokes = 'Maximale Schlagzahl erreicht (+2 Strafschläge).',
    golf_no_club = 'Dir fehlt der Schläger: %s', golf_finished = 'Runde beendet! Gesamt: %d Schläge.',

    -- 6 Armdrücken
    arm_title = 'Armdrücken', arm_sit = 'Hinsetzen', arm_challenge = 'Herausfordern', arm_seated = 'Warte auf einen Gegner …',
    arm_need_opponent = 'Es fehlt noch ein Gegner.', arm_invite = '%s fordert dich zum Armdrücken heraus!',
    arm_invite_bet = '%s fordert dich heraus!\nEinsatz: %s (%s)\nDer Gewinner erhält den gesamten Pot.',
    arm_help = 'LEERTASTE schnell drücken! Skillchecks bringen Bonus-Kraft.', arm_tilt = 'Neigung',
    arm_won = 'Du hast gewonnen!', arm_lost = 'Du hast verloren.', arm_won_bet = 'Gewinn: %s',

    -- 7 Go-Kart
    kart_title = 'Go-Kart', kart_solo = 'Zeitfahren (Solo)', kart_race = 'Rennen beitreten', kart_race_desc = '%d Runden · Startgeld %s',
    kart_joined = 'Du bist in der Lobby. Das Rennen startet automatisch.', kart_lobby = 'Kart-Lobby', kart_leave_lobby = 'Lobby verlassen',
    kart_stop = 'Fahrt beenden', kart_race_running = 'Ein Rennen läuft bereits.', kart_lap = 'Runde', kart_time = 'Zeit', kart_best = 'Beste Runde',
    kart_speed = 'Tempo', kart_lap_time = 'Runde %d: %s', kart_finished = 'Ziel! Platz %d – Gesamtzeit %s',
    kart_reset = 'Zurück auf die Strecke gesetzt.', kart_cheat = 'Ungültige Fahrt erkannt.', kart_hs_lap = 'Bestzeiten (Runde)', kart_hs_race = 'Bestzeiten (Rennen)',

    -- 8 Angeln
    fish_bait = 'Köder wählen', fish_no_rod = 'Du brauchst eine Angelrute.', fish_no_bait = 'Dir fehlt dieser Köder.',
    fish_no_zone = 'Hier beißt nichts. Such dir einen Steg, Fluss/See oder fahr auf Hochsee.', fish_no_water = 'Du musst aufs Wasser schauen.',
    fish_waiting = 'Warte auf einen Biss … [Rücktaste] Abbrechen', fish_bite = 'Es beißt einer an!', fish_caught = 'Fang!',
    fish_escaped = 'Der Fisch ist entkommen.', fish_meta = '%.2f kg · %s', fish_sell = 'Fische verkaufen',
    fish_sold = '%d Fische für %s verkauft.', fish_nothing = 'Du hast keine Fische dabei.',

    -- 9 Bungee & Fallschirm
    sky_buy = 'Fallschirm kaufen (%s)', sky_flight = 'Sprungflug buchen (%s)', sky_need_parachute = 'Du brauchst einen Fallschirm.',
    sky_parachute_on = 'Fallschirm angelegt – öffne ihn im freien Fall selbst!', sky_flight_started = 'Der Pilot bringt dich auf Absprunghöhe.',
    sky_jump_help = '[F] Abspringen', sky_jumppoint = 'Absprungpunkt – Fallschirm über das Inventar anlegen und springen!',
    bungee_title = 'Bungee-Jumping', bungee_jump = 'Bungee-Sprung (%s)', bungee_confirm = '%s\nSeillänge: %d m\nPreis: %s\n\nBereit?',
    bungee_unsafe = 'Die Fallhöhe ist hier nicht sicher.', bungee_done = 'Was für ein Sprung!', bungee_harness = 'Fußgurte werden angelegt …', bungee_unhook = 'Seil wird von den Füßen gelöst …', bungee_go = 'Bungee!',

    -- 10 Boxen
    box_title = 'Boxen', box_join = 'In Ecke %d einsteigen', box_need_gloves = 'Du brauchst Boxhandschuhe.',
    box_rent_gloves = 'Keine Boxhandschuhe dabei. Für %s ausleihen?', box_waiting = 'Warte auf den Gegner …',
    box_running = 'Hier läuft bereits ein Kampf.', box_bets_open = 'Wetten sind %d Sekunden lang geöffnet!',
    box_bet_title = 'Auf Kampf wetten', box_fighter = 'Kämpfer', box_bets_closed = 'Die Wetten sind geschlossen.', box_bet_once = 'Du hast bereits gewettet.',
    box_bet_won = 'Wette gewonnen: %s', box_bet_lost = 'Deine Wette ist verloren.', box_you = 'Du',
    box_win = 'Sieg! %s', box_lose = 'Niederlage. %s', box_draw = 'Unentschieden!', box_points = '(Punktentscheidung)',
    box_left_ring = '(Ring verlassen)', box_forfeit = '(Aufgabe)',

    -- 11 Kirmes
    carn_title = 'Kirmes', carn_wheel = 'Riesenrad fahren (%s)', carn_coaster = 'Achterbahn fahren (%s)',
    carn_ride_help = '[C] Kamera wechseln (Standard / Fahrgast / Totale)',
    carn_wheel_moving = 'Das Riesenrad fährt gerade – einsteigen kannst du, sobald es hält.', carn_wheel_full = 'Diese Gondel ist voll – warte auf die nächste.',
    carn_wheel_help = 'Riesenrad: [C] Kamera wechseln – Aussteigen erst, wenn deine Gondel unten hält.', carn_wheel_exit = 'Endstation – bitte aussteigen.',
    coaster_recording = 'Achterbahn-Aufnahme: %d Punkte – im Noclip die Schiene abfliegen, dann /fz_achterbahn stopp', coaster_track_saved = 'Achterbahn-Strecke mit %d Punkten gespeichert und aktiv.',
    coaster_track_short = 'Zu wenige Punkte – Aufnahme verworfen.', coaster_track_reset = 'Aufgenommene Strecke gelöscht – Standardstrecke aktiv.',
    carn_wheel_can_exit = 'Deine Gondel ist unten – [E] Aussteigen, sonst fährst du weiter.', carn_play = '%s spielen (%s)',
    carn_hammer_help = 'Triff die Skillchecks für maximale Kraft!', carn_hammer_score = 'Kraft: %d!', carn_cans_hits = '%d Treffer!',
    carn_ducks_fishing = 'Angle eine Ente …', carn_tickets_won = 'Du gewinnst %d Ticket(s)!', carn_no_tickets = 'Leider kein Gewinn.',
    carn_prizes = 'Preise eintauschen', carn_costs_tickets = '%d Tickets', carn_not_enough_tickets = 'Nicht genug Tickets.', carn_prize_got = 'Du erhältst: %s',

    -- 12 Autokino
    drivein_title = 'Autokino', drivein_snacks = 'Snacks kaufen', drivein_radio = 'Autoradio', drivein_frequency = 'Frequenz (MHz)',
    drivein_help = 'Autokino: /autokino – Radio auf %.1f MHz stellen', drivein_need_vehicle = 'Du musst im Fahrzeug auf dem Autokino-Gelände sitzen.',
    drivein_tuned = 'Filmton empfangen.', drivein_noise = 'Nur Rauschen …', drivein_now_playing = 'Jetzt auf der Leinwand: %s',
    drivein_eating = '%s genießen …',

    -- 13 Paintball
    pb_title = 'Paintball-Arena', pb_join = 'Anmelden (%s)', pb_joined = 'Angemeldet – Team %s', pb_start = 'Match starten',
    pb_need_players = 'Mindestens %d Spieler in beiden Teams nötig.', pb_running = 'Ein Match läuft bereits.',
    pb_started = 'Match gestartet! Du spielst für Team %s.', pb_eliminated = 'Getroffen von %s – du bist raus!', pb_hit = 'Treffer: %s',
    pb_team_won = 'Team %s gewinnt!', pb_draw = 'Unentschieden!', pb_alive = 'Im Spiel', pb_out = 'Raus',
    pb_team_red = 'Rot', pb_team_blue = 'Blau',

    -- 14 Arcade
    arcade_play = '%s spielen (%s)', arcade_score = 'Spiel beendet – %d Punkte!',

    -- 15 Klettern
    climb_title = 'Klettern', climb_start = '%s klettern', climb_need_gear = 'Du brauchst Klettergurt und Karabiner.',
    climb_help = '[W] halten: Zug um Zug hoch  [S] runter  [Rücktaste] Abbrechen – Festhalten kostet Kraft, an Rastpunkten erholst du dich',
    climb_height = 'Höhe', climb_slip = 'Abgerutscht!', climb_fall = 'Erschöpft! Dein Sicherungsseil fängt dich auf.',
    climb_top = 'Gipfel erreicht in %s!', zip_start = 'Zipline ins Tal',

    -- 16 Camping
    camp_tent = 'Zelt', camp_chair = 'Klappstuhl', camp_fire = 'Lagerfeuer', camp_rest = 'Ausruhen', camp_sit = 'Hinsetzen',
    camp_light = 'Feuer anzünden', camp_lighting = 'Zünde Feuer an …', camp_fire_burning = 'Das Feuer brennt noch.',
    camp_need_fire = 'Dafür brauchst du ein brennendes Lagerfeuer.', camp_roasting = 'Röste Marshmallow … achte auf die Skillchecks!',
    camp_marshmallow_perfect = 'Goldbraun – perfekt!', camp_marshmallow_ok = 'Etwas zu dunkel, aber lecker.', camp_marshmallow_burnt = 'Verbrannt …',
    camp_eating = 'Isst Marshmallow …', camp_guitar_help = 'Du spielst Gitarre. [Rücktaste] zum Aufhören.',

    -- 17 Tischspiele
    tbl_poker = 'Poker (Texas Hold\'em)', tbl_blackjack = 'Blackjack', tbl_roulette = 'Roulette',
    tbl_setup = 'Tisch einrichten', tbl_play = '%s spielen (%s)', tbl_leave = 'Tisch verlassen', tbl_invalid_currency = 'Ungültige Währung.',
    tbl_buyin = 'Buy-in (%d – %d)', tbl_buyin_range = 'Buy-in muss zwischen %d und %d liegen.', tbl_payout = 'Auszahlung: %s',
    tbl_max_total = 'Maximaler Gesamteinsatz: %s',

    -- 18 Würfel
    dice_title = 'Würfel-Duell', dice_cup = 'Würfelbecher', dice_your_number = 'Deine Zahl (2 – 12)', dice_host_number = 'Zahl des Herausforderers: %d',
    dice_invite_text = '%s fordert dich zum Würfel-Duell heraus!\n\nEinsatz: %s (%s)\nGewählte Zahl: %d\n\nWer näher an der Augensumme liegt, gewinnt den Pot.',
    dice_invalid = 'Ungültige Eingabe.', dice_too_far = 'Ihr steht zu weit auseinander.', dice_pending = 'Es läuft bereits eine Einladung.',
    dice_target_busy = 'Der Spieler ist gerade beschäftigt.', dice_timeout = 'Keine Antwort auf deine Einladung.',
    dice_host_broke = 'Der Herausforderer kann den Einsatz nicht mehr bezahlen.', dice_no_players = 'Niemand in der Nähe.',
    dice_choose_player = 'Gegner wählen', dice_tie = 'Augensumme %d – Gleichstand! Einsätze zurück.',
    dice_won = 'Augensumme %d – du gewinnst %s!', dice_lost = 'Augensumme %d – du hast verloren.',
}
