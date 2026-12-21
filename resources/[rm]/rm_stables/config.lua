--[[
    rm_stables :: config.lua
    Reittiere & Fuhrpark: Mietstaelle je Stadt, eigene Pferde und Wagen (Satteltaschen/Ladeflaechen ueber ox_inventory),
    Pflege & Bindung, Pferdehandel (Katalog, Stall-Bestand, Spieler-zu-Spieler, NPC-Ankauf), Pferdepapiere,
    Brandzeichen-Pruefung fuer das Gesetz und der Dienst-Fuhrpark aus den Job-Pools des Job-Creators.

    Rechte NUR ueber Capabilities aus rm_job_creator:
      stable.care    Stallbursche: fremde Pferde im Stall versorgen, Genesung beschleunigen
      stable.manage  Pferdehaendler: Stall-Bestand bepreisen und verkaufen
      stable.trade   Pferdeankauf aus der Job-Kasse (max_amount = hoechster Ankaufspreis)
      law.inspect_documents  Brandzeichen & Papiere pruefen
      law.search     Satteltaschen fremder Pferde durchsuchen (Gesetz)
    Geld in Cent. Koordinaten und Natives sind Richtwerte und an die eigene Karte anzupassen.
]]

Config = {}

Config.UseTarget = 'auto'          -- 'auto' = ox_target wenn gestartet | true | false (RM.Points-Prompts)
Config.InteractRadius = 2.0
Config.ConsentTimeoutMs = 20000
Config.Debug = false

Config.Job = 'stables'             -- Job-Key des Stall-Betriebs (Preset 'stables')
Config.JobOwner = 'job:stables'    -- owner_cid fuer Pferde im Stall-Bestand

Config.Commands = {
    Whistle = 'pferd',             -- Pferd rufen (alternativ Pfeif-Taste)
    Brand = 'brandzeichen',        -- Brandzeichen eines nahen Pferdes pruefen
    Dismiss = 'pferdweg',          -- Pferd wegschicken (wird an seinen Stall zurueckgebracht)
}

Config.WhistleKey = 0x24978A28     -- INPUT_WHISTLE (H); false = nur Befehl
Config.Blips = { stable = 'blip_shop_horse', horse = -1230993421 }

---------------------------------------------------------------------------
-- Staelle (Schluessel = Stall-ID; city = Stadt aus rm_core_bridge)
---------------------------------------------------------------------------
Config.Stables = {
    valentine = {
        label = 'Mietstall Valentine', city = 'valentine', tiers = { basic = true, mid = true },
        coords = vector3(-367.73, 787.72, 116.26), horseSpawn = vector4(-372.40, 791.43, 116.04, 180.0),
        wagonSpawn = vector4(-382.60, 784.80, 115.80, 270.0), wagons = true,
    },
    rhodes = {
        label = 'Mietstall Rhodes', city = 'rhodes', tiers = { basic = true, mid = true, draft = true },
        coords = vector3(1210.60, -189.60, 101.39), horseSpawn = vector4(1214.30, -196.90, 101.30, 110.0),
        wagonSpawn = vector4(1224.50, -201.20, 101.20, 110.0), wagons = true,
    },
    saint_denis = {
        label = 'Stallungen Saint Denis', city = 'saint_denis', tiers = { basic = true, mid = true, premium = true },
        coords = vector3(2503.15, -1449.60, 46.30), horseSpawn = vector4(2508.60, -1455.10, 46.30, 90.0),
        wagonSpawn = vector4(2515.80, -1440.40, 46.20, 180.0), wagons = true,
    },
    blackwater = {
        label = 'Mietstall Blackwater', city = 'blackwater', tiers = { basic = true, mid = true, premium = true },
        coords = vector3(-873.17, -1366.00, 43.53), horseSpawn = vector4(-867.20, -1361.50, 43.70, 90.0),
        wagonSpawn = vector4(-880.40, -1350.20, 43.30, 0.0), wagons = true,
    },
    strawberry = {
        label = 'Mietstall Strawberry', city = 'strawberry', tiers = { basic = true, draft = true },
        coords = vector3(-1817.29, -564.50, 156.07), horseSpawn = vector4(-1822.60, -560.20, 156.00, 340.0),
        wagonSpawn = vector4(-1830.40, -575.30, 155.80, 250.0), wagons = false,
    },
    tumbleweed = {
        label = 'Mietstall Tumbleweed', city = 'tumbleweed', tiers = { basic = true, mid = true },
        coords = vector3(-5514.80, -3040.10, -2.39), horseSpawn = vector4(-5520.40, -3045.00, -2.30, 180.0),
        wagonSpawn = vector4(-5528.20, -3030.60, -2.40, 90.0), wagons = true,
    },
}

---------------------------------------------------------------------------
-- Grenzen
---------------------------------------------------------------------------
Config.Limits = {
    MaxHorses = 4,             -- Pferde je Charakter (inkl. Fohlen)
    MaxWagons = 2,             -- Wagen je Charakter
    MaxOutHorses = 1,          -- gleichzeitig ausgegeben
    MaxOutWagons = 1,
    NameMin = 2, NameMax = 24,
    RenameCooldownHours = 24,
    StockMax = 12,             -- Pferde im Stall-Bestand (Job)
}

---------------------------------------------------------------------------
-- Rassen: Grundwerte 0..100 (health, stamina, speed, accel). value = Richtwert des Rassenwerts in Cent.
---------------------------------------------------------------------------
Config.Breeds = {
    kentucky     = { label = 'Kentucky Saddler',      stats = { health = 45, stamina = 50, speed = 50, accel = 50 } },
    morgan       = { label = 'Morgan',                stats = { health = 45, stamina = 45, speed = 45, accel = 50 } },
    tennessee    = { label = 'Tennessee Walker',      stats = { health = 50, stamina = 50, speed = 50, accel = 50 } },
    standardbred = { label = 'American Standardbred', stats = { health = 50, stamina = 60, speed = 65, accel = 55 } },
    nokota       = { label = 'Nokota',                stats = { health = 60, stamina = 60, speed = 55, accel = 60 } },
    hungarian    = { label = 'Ungarisches Halbblut',  stats = { health = 60, stamina = 60, speed = 55, accel = 55 } },
    paint        = { label = 'American Paint',        stats = { health = 50, stamina = 55, speed = 55, accel = 60 } },
    appaloosa    = { label = 'Appaloosa',             stats = { health = 55, stamina = 55, speed = 55, accel = 55 } },
    dutch        = { label = 'Holl. Warmblut',        stats = { health = 70, stamina = 65, speed = 60, accel = 55 } },
    foxtrotter   = { label = 'Missouri Fox Trotter',  stats = { health = 65, stamina = 70, speed = 80, accel = 70 } },
    turkoman     = { label = 'Turkmene',              stats = { health = 80, stamina = 70, speed = 70, accel = 65 } },
    arabian      = { label = 'Araber',                stats = { health = 65, stamina = 70, speed = 80, accel = 80 } },
    shire        = { label = 'Shire',                 stats = { health = 80, stamina = 60, speed = 35, accel = 35 } },
    belgian      = { label = 'Belgier',               stats = { health = 75, stamina = 65, speed = 40, accel = 40 } },
    ardennes     = { label = 'Ardenner',              stats = { health = 75, stamina = 65, speed = 50, accel = 45 } },
    mustang      = { label = 'Mustang',               stats = { health = 60, stamina = 65, speed = 60, accel = 60 } },
}

--- Katalog der Staelle (tier muss im Stall freigeschaltet sein). price = Kaufpreis (Cent) fuer ein erwachsenes Tier mit Grundwerten.
Config.Catalog = {
    { model = 'a_c_horse_kentuckysaddle_black',          breed = 'kentucky',     coat = 'Rappe',              price = 5000,   tier = 'basic' },
    { model = 'a_c_horse_kentuckysaddle_chestnutpinto',  breed = 'kentucky',     coat = 'Fuchsschecke',       price = 5500,   tier = 'basic' },
    { model = 'a_c_horse_morgan_bay',                    breed = 'morgan',       coat = 'Brauner',            price = 5500,   tier = 'basic' },
    { model = 'a_c_horse_morgan_palomino',               breed = 'morgan',       coat = 'Palomino',           price = 6000,   tier = 'basic' },
    { model = 'a_c_horse_tennesseewalker_chestnut',      breed = 'tennessee',    coat = 'Fuchs',              price = 6000,   tier = 'basic' },
    { model = 'a_c_horse_tennesseewalker_redroan',       breed = 'tennessee',    coat = 'Rotschimmel',        price = 6500,   tier = 'basic' },
    { model = 'a_c_horse_americanstandardbred_buckskin', breed = 'standardbred', coat = 'Falbe',              price = 13000,  tier = 'mid' },
    { model = 'a_c_horse_nokota_reversedappleroan',      breed = 'nokota',       coat = 'Apfelschimmel',      price = 13000,  tier = 'mid' },
    { model = 'a_c_horse_hungarianhalfbred_darkdapplegrey', breed = 'hungarian', coat = 'Dunkler Apfelschimmel', price = 15000, tier = 'mid' },
    { model = 'a_c_horse_americanpaint_tobiano',         breed = 'paint',        coat = 'Tobiano',            price = 14000,  tier = 'mid' },
    { model = 'a_c_horse_appaloosa_leopard',             breed = 'appaloosa',    coat = 'Tigerschecke',       price = 13000,  tier = 'mid' },
    { model = 'a_c_horse_shire_darkbay',                 breed = 'shire',        coat = 'Dunkelbrauner',      price = 13000,  tier = 'draft' },
    { model = 'a_c_horse_belgian_blondchestnut',         breed = 'belgian',      coat = 'Blondfuchs',         price = 12000,  tier = 'draft' },
    { model = 'a_c_horse_ardennes_bayroan',              breed = 'ardennes',     coat = 'Braunschimmel',      price = 14000,  tier = 'draft' },
    { model = 'a_c_horse_dutchwarmblood_chocolateroan',  breed = 'dutch',        coat = 'Schokoschimmel',     price = 45000,  tier = 'premium' },
    { model = 'a_c_horse_missourifoxtrotter_amberchampagne', breed = 'foxtrotter', coat = 'Amber Champagne',  price = 95000,  tier = 'premium' },
    { model = 'a_c_horse_turkoman_gold',                 breed = 'turkoman',     coat = 'Gold',               price = 92500,  tier = 'premium' },
    { model = 'a_c_horse_arabian_white',                 breed = 'arabian',      coat = 'Weiss',              price = 115000, tier = 'premium' },
}

--- Modelle, die nur ueber Zucht/Fang ins Spiel kommen (Wildpferde aus rm_wrangler); Wert = Rassenwert
Config.ExtraModels = {
    a_c_horse_mustang_grullodun = 'mustang', a_c_horse_mustang_wildbay = 'mustang', a_c_horse_mustang_tigerstripedbay = 'mustang',
    a_c_horse_nokota_whiteroan = 'nokota', a_c_horse_appaloosa_brownleopard = 'appaloosa', a_c_horse_kentuckysaddle_grey = 'kentucky',
}

--- Rassenwert (Cent) = guenstigster Katalogpreis der Rasse; fuer Rassen ohne Katalogeintrag:
Config.BreedValueFallback = { mustang = 9000 }

---------------------------------------------------------------------------
-- Alter (Echtzeit-Tage): Fohlen -> Jaehrling -> ausgewachsen. Reiten erst ausgewachsen.
---------------------------------------------------------------------------
Config.Age = {
    FoalDays = 3, YearlingDays = 7,
    Scale = { foal = 0.55, yearling = 0.8, adult = 1.0 },
    ValueFactor = { foal = 0.35, yearling = 0.6, adult = 1.0 },
    CatalogAgeDays = 30,       -- gekaufte Tiere sind ausgewachsen
}

---------------------------------------------------------------------------
-- Pflege & Bindung (Werte 0..100)
---------------------------------------------------------------------------
Config.Care = {
    HungerPerHourOut = 6, CleanPerHourOut = 4,      -- Verbrauch nur, solange das Pferd draussen ist
    Feed = {                                         -- Item -> { hunger, bond }
        horse_hay = { hunger = 25, bond = 1 }, horse_oats = { hunger = 30, bond = 1 }, horse_oatcake = { hunger = 20, bond = 2 },
        horse_carrot = { hunger = 10, bond = 2 }, horse_apple = { hunger = 10, bond = 2 }, horse_celery = { hunger = 8, bond = 2 },
        horse_sugarcube = { hunger = 4, bond = 3 }, horse_peppermint = { hunger = 4, bond = 3 }, consumable_carrot = { hunger = 10, bond = 2 },
        horse_reviving_oats = { hunger = 40, bond = 1 },
    },
    Brush = { item = 'kit_horse_brush', clean = 100, bond = 2, cooldownSec = 300 },
    FeedCooldownSec = 20,
    BondPerTick = 1, BondTickMinutes = 10, BondRadius = 25.0, -- Bindung waechst, solange Reiter und Pferd zusammen sind
    BondMax = 100,
    -- Vernachlaessigung -> Leiden (rm_vet_breeding behandelt sie)
    StarvingAilment = 'colic', DirtyAilment = 'infection', NeglectChance = 0.25,
    -- Niedergestreckt: Wiederbeleben vor Ort oder Abtransport in den naechsten Stall
    Reviver = 'tonic_horse_reviver', DownedSeconds = 180,
    RecoveryFee = 1500, RecoveryHours = 2, RecoveryFeeCare = 500, -- Stallbursche im Dienst: guenstiger und sofort
}

--- Leiden (Anzeige). Behandlung macht rm_vet_breeding.
Config.Ailments = {
    knocked_out = 'Niedergestreckt', lame = 'Lahmt', colic = 'Kolik', worms = 'Wurmbefall', infection = 'Entzuendung',
}

---------------------------------------------------------------------------
-- Ausgabe, Rufen, Umstellen
---------------------------------------------------------------------------
Config.Spawn = {
    TokenSeconds = 60,
    MaxSpawnDistance = 12.0,     -- gemeldete Entitaet muss so nah am Spawnpunkt stehen
    WhistleRange = 120.0,        -- weiter weg: Pferd wird neu in der Naehe ausgesetzt
    WhistleRespawnCooldown = 120,
    StoreRadius = 18.0,          -- zum Einstellen muss das Pferd/der Wagen so nah am Stall stehen
    DespawnOnDrop = true,
    DefaultSaddle = 0x20359E53,  -- Sattel-Komponente (Richtwert)
}

Config.Transfer = { Fee = 300, PerKm = 50, MaxFee = 2500, Minutes = 20 }

---------------------------------------------------------------------------
-- Handel
---------------------------------------------------------------------------
Config.Trade = {
    TaxKind = 'trade',              -- Handelsabgabe der Stadt (rm_government)
    BuybackFactor = 0.5,            -- NPC-Ankauf: hoechstens 50 % des Werts
    BuybackFactorBred = 0.3,        -- gezuechtete Tiere (Faucet-Bremse)
    BuybackMinOwnedHours = 24,      -- erst nach einem Tag Besitz an den NPC verkaufbar
    BuybackDailyCap = 15000,        -- NPC-Ankauf je Charakter und Tag
    JobBuyMaxFactor = 0.9,          -- Ankauf durch den Stall-Job: hoechstens 90 % des Werts
    StockPriceBand = { 0.7, 1.6 },  -- Verkaufspreis Stall-Bestand: Band um den Wert
    P2PMaxPrice = 500000,
    SaleCooldownHours = 12,         -- Weiterverkauf erst nach so vielen Stunden
}

---------------------------------------------------------------------------
-- Wagen
---------------------------------------------------------------------------
Config.Wagons = {
    { model = 'cart01',          label = 'Handwagen',               price = 3500 },
    { model = 'cart03',          label = 'Leiterwagen',             price = 6000 },
    { model = 'buggy01',         label = 'Einspaenner (Buggy)',     price = 9000 },
    { model = 'wagon02x',        label = 'Farmwagen',               price = 12000 },
    { model = 'wagon04x',        label = 'Planwagen',               price = 18000, license = 'coach' },
    { model = 'chuckwagon000x',  label = 'Proviantwagen',           price = 25000, license = 'coach' },
    { model = 'coach3',          label = 'Kutsche',                 price = 40000, license = 'coach' },
}
Config.WagonPapers = 'document_wagon_papers'
Config.HorsePapers = 'document_horse_papers'
Config.PapersFee = 500                 -- Papiere neu ausstellen (verloren, umbenannt)
Config.WagonBuybackFactor = 0.5        -- NPC-Ankauf von Wagen (Katalogpreis * Faktor)

---------------------------------------------------------------------------
-- Dienst-Fuhrpark (Pools aus rm_job_creator: type 'vehicle' oder 'animal' mit Pferdemodell)
---------------------------------------------------------------------------
Config.Pool = {
    Enabled = true,
    HorsePrefix = 'a_c_horse',      -- nur Pferde-Pools spawnt dieser Stall (Hunde: rm_companions)
    OffDutyCheckSeconds = 60,       -- aus dem Dienst -> Dienstpferd/-wagen verschwindet
    WagonStorage = true,            -- Dienstwagen haben ein Job-Ladelager (job.storage)
}

---------------------------------------------------------------------------
-- Gesetz
---------------------------------------------------------------------------
Config.Law = {
    InspectCap = 'law.inspect_documents',
    SearchCap = 'law.search',
    InspectRadius = 4.0,
}
