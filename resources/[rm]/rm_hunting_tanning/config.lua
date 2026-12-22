--[[
    rm_hunting_tanning :: config.lua
    Jagd, Fallensteller & Gerberei: Haeuten (Server prueft das tote Tier), Jagdschein, Schonzeiten, Tagesquoten, Wilderei,
    Fallen, Gerberei, Metzger, Pelzhaendler, Hehler, Wildhut.

    Geld in Cent. Tiermodelle, Prop-Modelle und Koordinaten sind Richtwerte und muessen auf dem Server geprueft werden.
    Die eingebaute Haeute-Mechanik von RDR2 gibt eigene Felle aus; auf RM-Servern sollte sie abgeschaltet sein
    (siehe Doku), sonst entstehen Felle an diesem Modul vorbei.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'

Config.Commands = { Skin = 'haeuten', Traps = 'fallen', Inspect = 'wildkontrolle' }

Config.Caps = { Tan = 'hunt.tan', Butcher = 'hunt.butcher', Warden = 'hunt.warden' }
Config.License = 'hunting'           -- rm_civil_licenses: mitgefuehrter Jagdschein

Config.Knives = { 'kit_skinning_knife', 'WEAPON_MELEE_KNIFE', 'WEAPON_MELEE_KNIFE_JAWBONE', 'WEAPON_MELEE_CLEAVER' }
Config.KnifeBonus = { poor = -0.08, good = 0.0, fine = 0.08, master = 0.15 }   -- aus rm_blacksmith-Qualitaet
Config.SkinRadius = 3.0
Config.SkinSeconds = { small = 6, medium = 10, large = 16 }

-- Erfahrung -> Stufe (bessere Felle)
Config.Levels = { 0, 100, 300, 700, 1500 }
Config.LevelNames = { 'Gruenschnabel', 'Jaeger', 'Faehrtenleser', 'Waidmann', 'Trapperlegende' }
Config.Quality = { LevelWeight = 0.07, Random = 0.75, Good = 0.35, Perfect = 0.80 }  -- score >= Good -> gut, >= Perfect -> perfekt

-- Tagesquote je Art und Charakter (darueber = Wilderei); Schonzeiten je Art (Jahreszeiten aus rm_core_bridge)
Config.DefaultQuota = 6

--[[ Tierarten
    models   = Ped-Modelle (Richtwerte)
    pelt     = Fell-Kuerzel (pelt_<pelt>_<poor|good|perfect>) | nil
    legendary= Fell-Item fuer legendaere Modelle
    carcass  = ganzes Tier als Item (Kleinwild/Voegel) statt Fell + Fleisch
    meat     = { item, min, max }   extras = { { item, chance, min, max } }
    size     = small | medium | large ; closed = Schonzeiten ; quota ; protected = immer Wilderei ; xp
]]
Config.Animals = {
    deer = { label = 'Hirschkuh', models = { 'A_C_Deer_01' }, pelt = 'deer', size = 'medium', xp = 8, closed = { 'spring' }, quota = 4,
        meat = { item = 'meat_venison_raw', min = 2, max = 3 }, extras = { { item = 'animal_sinew', chance = 0.5, min = 1, max = 1 }, { item = 'animal_bone', chance = 0.4, min = 1, max = 2 } } },
    buck = { label = 'Weisswedelhirsch', models = { 'A_C_Buck_01' }, pelt = 'buck', size = 'medium', xp = 10, closed = { 'spring' }, quota = 3,
        meat = { item = 'meat_mature_venison_raw', min = 2, max = 3 }, extras = { { item = 'animal_buck_antler', chance = 0.8, min = 1, max = 1 }, { item = 'animal_sinew', chance = 0.5, min = 1, max = 1 } } },
    elk = { label = 'Wapiti', models = { 'A_C_Elk_01' }, pelt = 'elk', size = 'large', xp = 14, closed = { 'spring' }, quota = 2,
        meat = { item = 'meat_big_game_raw', min = 3, max = 4 }, extras = { { item = 'animal_elk_antler', chance = 0.7, min = 1, max = 1 } } },
    moose = { label = 'Elch', models = { 'A_C_Moose_01' }, pelt = 'moose', size = 'large', xp = 16, closed = { 'spring', 'summer' }, quota = 1,
        meat = { item = 'meat_big_game_raw', min = 4, max = 5 }, extras = { { item = 'animal_moose_antler', chance = 0.7, min = 1, max = 1 } } },
    pronghorn = { label = 'Gabelbock', models = { 'A_C_Pronghorn_01' }, pelt = 'pronghorn', size = 'medium', xp = 9, quota = 4,
        meat = { item = 'meat_venison_raw', min = 1, max = 2 }, extras = { { item = 'animal_pronghorn_horn', chance = 0.7, min = 1, max = 1 } } },
    bighorn = { label = 'Dickhornschaf', models = { 'A_C_BigHornRam_01' }, pelt = 'bighorn', size = 'medium', xp = 11, closed = { 'winter' }, quota = 3,
        meat = { item = 'meat_gristly_mutton_raw', min = 2, max = 3 }, extras = { { item = 'animal_bighorn_horn', chance = 0.7, min = 1, max = 1 } } },
    bison = { label = 'Bison', models = { 'A_C_Buffalo_01' }, pelt = 'bison', size = 'large', xp = 16, protected = true,
        meat = { item = 'meat_prime_beef_raw', min = 4, max = 5 }, extras = { { item = 'animal_bison_horn', chance = 0.7, min = 1, max = 2 } } },
    bear_black = { label = 'Schwarzbaer', models = { 'A_C_BearBlack_01' }, pelt = 'bear_black', size = 'large', xp = 16, closed = { 'winter' }, quota = 1,
        meat = { item = 'meat_big_game_raw', min = 3, max = 4 }, extras = { { item = 'animal_bear_claw', chance = 0.8, min = 1, max = 3 }, { item = 'animal_fat', chance = 0.6, min = 1, max = 2 } } },
    bear_grizzly = { label = 'Grizzly', models = { 'A_C_Bear_01' }, pelt = 'bear_grizzly', size = 'large', xp = 22, closed = { 'winter' }, quota = 1,
        meat = { item = 'meat_big_game_raw', min = 4, max = 5 }, extras = { { item = 'animal_bear_claw', chance = 0.9, min = 2, max = 4 }, { item = 'animal_fat', chance = 0.7, min = 1, max = 2 } } },
    wolf = { label = 'Wolf', models = { 'A_C_Wolf', 'A_C_Wolf_Medium', 'A_C_Wolf_Small' }, pelt = 'wolf', size = 'medium', xp = 10, quota = 6,
        meat = { item = 'meat_game_raw', min = 1, max = 2 }, extras = { { item = 'animal_wolf_fang', chance = 0.6, min = 1, max = 2 } } },
    coyote = { label = 'Kojote', models = { 'A_C_Coyote_01' }, pelt = 'coyote', size = 'medium', xp = 6, quota = 8,
        meat = { item = 'meat_stringy_raw', min = 1, max = 2 }, extras = { { item = 'animal_coyote_fang', chance = 0.5, min = 1, max = 2 } } },
    cougar = { label = 'Puma', models = { 'A_C_Cougar_01' }, pelt = 'cougar', size = 'medium', xp = 16, quota = 2,
        meat = { item = 'meat_game_raw', min = 2, max = 3 }, extras = { { item = 'animal_cougar_fang', chance = 0.7, min = 1, max = 2 } } },
    panther = { label = 'Panther', models = { 'A_C_Panther_01' }, pelt = 'panther', size = 'medium', xp = 18, quota = 1,
        meat = { item = 'meat_game_raw', min = 2, max = 3 } },
    fox_red = { label = 'Rotfuchs', models = { 'A_C_Fox_01' }, pelt = 'fox_red', size = 'small', xp = 6, closed = { 'spring' }, quota = 6,
        meat = { item = 'meat_game_raw', min = 1, max = 1 } },
    boar = { label = 'Keiler', models = { 'A_C_Boar_01' }, pelt = 'boar', size = 'medium', xp = 9, quota = 5,
        meat = { item = 'meat_pork_raw', min = 2, max = 3 }, extras = { { item = 'animal_boar_tusk', chance = 0.7, min = 1, max = 2 } } },
    javelina = { label = 'Halsbandpekari', models = { 'A_C_Javelina_01' }, pelt = 'javelina', size = 'small', xp = 6, quota = 6,
        meat = { item = 'meat_pork_raw', min = 1, max = 2 } },
    alligator = { label = 'Alligator', models = { 'A_C_Alligator_01', 'A_C_Alligator_02' }, pelt = 'alligator', size = 'large', xp = 16, closed = { 'winter' }, quota = 2,
        meat = { item = 'meat_herptile_raw', min = 2, max = 3 }, extras = { { item = 'animal_alligator_tooth', chance = 0.8, min = 1, max = 3 } } },
    beaver = { label = 'Biber', models = { 'A_C_Beaver_01' }, pelt = 'beaver', size = 'small', xp = 6, closed = { 'summer' }, quota = 6,
        meat = { item = 'meat_game_raw', min = 1, max = 1 }, extras = { { item = 'animal_beaver_tail', chance = 0.6, min = 1, max = 1 } } },
    raccoon = { label = 'Waschbaer', models = { 'A_C_Raccoon_01' }, pelt = 'raccoon', size = 'small', xp = 4, quota = 10,
        meat = { item = 'meat_game_raw', min = 1, max = 1 } },
    badger = { label = 'Dachs', models = { 'A_C_Badger_01' }, pelt = 'badger', size = 'small', xp = 4, quota = 8,
        meat = { item = 'meat_game_raw', min = 1, max = 1 } },
    -- Kleinwild & Voegel: ganzes Tier (Metzger nimmt es aus)
    rabbit = { label = 'Kaninchen', models = { 'A_C_Rabbit_01' }, carcass = 'carcass_rabbit', size = 'small', xp = 2, quota = 15 },
    squirrel = { label = 'Eichhoernchen', models = { 'A_C_Squirrel_01' }, carcass = 'carcass_squirrel', size = 'small', xp = 1, quota = 20 },
    muskrat = { label = 'Bisamratte', models = { 'A_C_Muskrat_01' }, carcass = 'carcass_muskrat', size = 'small', xp = 2, quota = 15 },
    opossum = { label = 'Opossum', models = { 'A_C_Possum_01' }, carcass = 'carcass_opossum', size = 'small', xp = 2, quota = 15 },
    turkey = { label = 'Truthahn', models = { 'A_C_Turkey_01', 'A_C_Turkey_02' }, carcass = 'carcass_turkey', size = 'small', xp = 3, closed = { 'spring' }, quota = 4 },
    pheasant = { label = 'Fasan', models = { 'A_C_Pheasant_01' }, carcass = 'carcass_pheasant', size = 'small', xp = 2, closed = { 'spring' }, quota = 8 },
    duck = { label = 'Ente', models = { 'A_C_Duck_01' }, carcass = 'carcass_duck', size = 'small', xp = 2, closed = { 'spring' }, quota = 10 },
    goose = { label = 'Gans', models = { 'A_C_Goose_Canada_01' }, carcass = 'carcass_goose', size = 'small', xp = 2, closed = { 'spring' }, quota = 8 },
    -- Legendaere Tiere (Modelle Richtwerte): immer perfekt, eigenes Fell
    legendary_buck = { label = 'Legendaerer Hirsch', models = { 'MP_A_C_Buck_01' }, legendary = 'pelt_legendary_buck', size = 'medium', xp = 60, quota = 1,
        meat = { item = 'meat_mature_venison_raw', min = 3, max = 4 }, extras = { { item = 'animal_buck_antler', chance = 1.0, min = 1, max = 1 } } },
    legendary_bear = { label = 'Legendaerer Baer', models = { 'MP_A_C_Bear_01' }, legendary = 'pelt_legendary_bear', size = 'large', xp = 80, quota = 1,
        meat = { item = 'meat_big_game_raw', min = 5, max = 6 }, extras = { { item = 'animal_bear_claw', chance = 1.0, min = 3, max = 4 } } },
}

-- Wilderei: ohne Jagdschein, in der Schonzeit, ueber der Quote, geschuetzte Art -> Metadaten poached = true
Config.Poaching = {
    DetectChance = 0.25,           -- Zeuge meldet es dem Gesetz (mit Ort)
    Notoriety = 3,                 -- rm_aliases (falls vorhanden)
    Fine = 5000,                   -- Richtwert fuer den Wildhueter (Anzeige; Bussgeld ueber rm_law)
}

-- Fallen (nur der Besitzer sieht und nutzt sie; nicht in Ortschaften)
Config.Traps = {
    MaxPerCharacter = 4, MinDistance = 10.0, Radius = 2.0, Seconds = 6, DrawDistance = 80.0,
    Towns = {                      -- Sperrzonen (Mitte, Radius in m; Richtwerte)
        { coords = vector3(-297.0, 791.0, 118.0), radius = 180.0 },   -- Valentine
        { coords = vector3(2632.0, -1280.0, 52.0), radius = 450.0 },  -- Saint Denis
        { coords = vector3(1302.0, -1300.0, 77.0), radius = 180.0 },  -- Rhodes
        { coords = vector3(-800.0, -1300.0, 43.0), radius = 220.0 },  -- Blackwater
        { coords = vector3(-1790.0, -400.0, 155.0), radius = 150.0 }, -- Strawberry
        { coords = vector3(2930.0, 1320.0, 44.0), radius = 150.0 },   -- Annesburg
        { coords = vector3(-3660.0, -2600.0, -14.0), radius = 160.0 },-- Armadillo
        { coords = vector3(-5510.0, -2940.0, -2.0), radius = 140.0 }, -- Tumbleweed
        { coords = vector3(2970.0, 520.0, 44.0), radius = 120.0 },    -- Van Horn
    },
    Kinds = {
        small = { label = 'Kleintierfalle', item = 'kit_small_game_trap', prop = 'p_trap01x', hours = 2,
            catches = { { animal = 'rabbit', w = 40 }, { animal = 'squirrel', w = 25 }, { animal = 'muskrat', w = 15 }, { animal = 'opossum', w = 10 }, { animal = 'raccoon', w = 10 } } },
        large = { label = 'Tellereisen', item = 'kit_bear_trap', prop = 'p_beartrap01x', hours = 5,
            catches = { { animal = 'coyote', w = 35 }, { animal = 'fox_red', w = 25 }, { animal = 'wolf', w = 15 }, { animal = 'boar', w = 15 }, { animal = 'badger', w = 10 } } },
    },
    Baits = { bait_herbivore = 0.75, bait_predator = 0.75, bait_herbivore_potent = 0.5, bait_predator_potent = 0.5 },   -- Faktor auf die Wartezeit
    EmptyChance = 0.25,            -- Grundchance auf leere Falle (geteilt durch den Saison-Ertrag)
}

-- Gerberei (hunt.tan): Fell + Salz -> Leder nach Reifezeit
Config.Tannery = {
    Stations = {
        { id = 'valentine', label = 'Gerberei Valentine', city = 'valentine', coords = vector3(-337.20, 765.40, 116.60), blip = true },
        { id = 'saint_denis', label = 'Gerberei Saint Denis', city = 'saint_denis', coords = vector3(2832.50, -1224.90, 47.70), blip = true },
        { id = 'strawberry', label = 'Gerberei Strawberry', city = 'strawberry', coords = vector3(-1749.30, -386.70, 156.50), blip = false },
    },
    Radius = 2.5, Salt = 'provision_salt', SaltPerPelt = 1, Minutes = 45, MaxBatch = 10, MaxQueue = 20,
    Leather = 'provision_leather',
    Yield = { poor = 1, good = 2, perfect = 3, legendary = 5, hide = 1 },
    Hide = 'animal_hide_raw',
    Seconds = 4,                   -- je Fell beim Einlegen
}

-- Metzger (hunt.butcher): ganze Tiere ausnehmen
Config.Butcher = {
    Seconds = 5,
    Carcasses = {
        carcass_rabbit = { { item = 'meat_game_raw', count = 1 }, { item = 'pelt_rabbit_good', count = 1 } },
        carcass_squirrel = { { item = 'meat_game_raw', count = 1 }, { item = 'pelt_squirrel_good', count = 1 } },
        carcass_muskrat = { { item = 'meat_game_raw', count = 1 }, { item = 'pelt_muskrat_good', count = 1 } },
        carcass_opossum = { { item = 'meat_game_raw', count = 1 }, { item = 'pelt_opossum_good', count = 1 } },
        carcass_raccoon = { { item = 'meat_game_raw', count = 1 }, { item = 'pelt_raccoon_good', count = 1 } },
        carcass_turkey = { { item = 'meat_plump_bird_raw', count = 2 }, { item = 'feather_turkey', count = 3 } },
        carcass_pheasant = { { item = 'meat_bird_raw', count = 1 }, { item = 'feather_pheasant', count = 3 } },
        carcass_duck = { { item = 'meat_bird_raw', count = 1 }, { item = 'feather_duck', count = 3 } },
        carcass_goose = { { item = 'meat_plump_bird_raw', count = 1 }, { item = 'feather_goose', count = 3 } },
        carcass_bird = { { item = 'meat_bird_raw', count = 1 } },
    },
}

-- Pelzhaendler (NPC): Preis je Stueck = Basis x Qualitaet x Saisonfaktor (rm_seasons) x Saettigung; Tagesdeckel je Charakter
Config.Traders = {
    { id = 'valentine', label = 'Pelzhaendler Valentine', coords = vector3(-334.90, 773.60, 116.40), blip = true },
    { id = 'saint_denis', label = 'Fellhandel Saint Denis', coords = vector3(2831.70, -1230.10, 47.60), blip = true },
    { id = 'tumbleweed', label = 'Handelsposten Tumbleweed', coords = vector3(-5512.70, -2952.60, -2.10), blip = true },
    { id = 'trapper_bayou', label = 'Trapper am Bayou', coords = vector3(2229.80, -604.50, 41.90), blip = true },
}
Config.Fence = { id = 'fence', label = 'Hehler', coords = vector3(-1653.20, -1407.80, 84.60), blip = false, Factor = 0.6, DailyCap = 25000 }
Config.Trade = {
    Radius = 2.5, DailyCap = 60000,
    QualityFactor = { poor = 0.45, good = 1.0, perfect = 1.7 },
    Saturation = { PerUnit = 0.04, HalfLifeHours = 12, MinFactor = 0.5 },
    Pelts = {                      -- Basispreis fuer ein gutes Fell (Cent)
        deer = 240, buck = 320, elk = 520, moose = 650, pronghorn = 300, bighorn = 380, bison = 800, bear_black = 650, bear_grizzly = 900,
        wolf = 420, coyote = 180, cougar = 700, panther = 750, fox_red = 300, fox_gray = 280, fox_silver = 900, boar = 260, javelina = 160,
        alligator = 780, beaver = 400, raccoon = 140, badger = 150, rabbit = 60, squirrel = 40, muskrat = 90, opossum = 60, skunk = 70,
    },
    Items = {                      -- Fleisch, Beigaben, Legendaeres (Cent je Stueck)
        meat_venison_raw = 90, meat_mature_venison_raw = 110, meat_big_game_raw = 120, meat_game_raw = 60, meat_stringy_raw = 40, meat_pork_raw = 70,
        meat_herptile_raw = 80, meat_gristly_mutton_raw = 70, meat_prime_beef_raw = 140, meat_bird_raw = 40, meat_plump_bird_raw = 60,
        animal_buck_antler = 180, animal_elk_antler = 260, animal_moose_antler = 320, animal_bear_claw = 120, animal_wolf_fang = 80, animal_coyote_fang = 50,
        animal_cougar_fang = 140, animal_alligator_tooth = 90, animal_boar_tusk = 70, animal_beaver_tail = 60, animal_bighorn_horn = 160, animal_pronghorn_horn = 120,
        animal_bison_horn = 200, animal_sinew = 30, animal_bone = 15, animal_fat = 40, provision_leather = 260, animal_hide_raw = 80,
        feather_turkey = 25, feather_pheasant = 20, feather_duck = 12, feather_goose = 15,
        carcass_rabbit = 90, carcass_squirrel = 60, carcass_muskrat = 100, carcass_opossum = 80, carcass_turkey = 120, carcass_pheasant = 80, carcass_duck = 70, carcass_goose = 90,
        pelt_legendary_buck = 9000, pelt_legendary_bear = 12000,
    },
}

Config.Warden = { Radius = 4.0, TrapRadius = 40.0 }

-- Nur Tiere aus der Welt-Population annehmen (per Skript erzeugte Peds = Populationstyp 7 abweisen).
-- Auf false stellen, wenn andere Ressourcen Jagdtiere per Skript spawnen (z. B. legendaere Tiere).
Config.RejectScriptPeds = true

Config.Scenarios = { skin = 'WORLD_HUMAN_CROUCH_INSPECT', trap = 'WORLD_HUMAN_CROUCH_INSPECT', tan = 'WORLD_HUMAN_CROUCH_INSPECT' }
Config.Blips = { Tannery = 'blip_shop_tailor', Trader = 'blip_shop_animal_trapper' }
