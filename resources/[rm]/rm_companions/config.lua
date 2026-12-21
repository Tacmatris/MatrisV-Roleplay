--[[
    rm_companions :: config.lua
    Begleithunde. Kauf, Ausgabe und Rueckgabe im Hundezwinger; Befehle am Hund (ox_target) oder per Befehl.

    Rechte NUR ueber Capabilities aus rm_job_creator:
      companion.train   fremde Hunde ausbilden (Besitzer stimmt zu); eigene Hunde darf jeder ausbilden
      law.k9            Spuerhund aus dem Dienst-Pool (Job-Pool Typ 'animal', Modell a_c_dog...) und Faehrte aufnehmen
    Behandlung von Leiden macht rm_vet_breeding (Exports GetCompanionByNet, GetCompanion, GetCompanionsOf, RemoveAilment).
    Geld in Cent. Koordinaten sind Richtwerte und sollten im Spiel nachgemessen werden.
]]

Config = {}

Config.UseTarget = 'auto'
Config.InteractRadius = 2.0
Config.ConsentTimeoutMs = 20000
Config.Debug = false

Config.Commands = {
    Call = 'hund', Dismiss = 'hundweg', Follow = 'fuss', Sit = 'sitz', Stay = 'bleib', Guard = 'wache',
    K9 = 'k9', K9Return = 'k9weg', Trail = 'faehrte',
}
Config.Blips = { kennel = 'blip_shop_animal_trapper', dog = 'blip_ambient_companion' }  -- Sprite-Namen sind Richtwerte

---------------------------------------------------------------------------
-- Hundezwinger (city = Steuer)
---------------------------------------------------------------------------
Config.Kennels = {
    valentine = { label = 'Hundezwinger Valentine', city = 'valentine', coords = vector3(-372.5, 789.0, 115.9), spawn = vector4(-376.0, 792.0, 115.9, 90.0) },
    saint_denis = { label = 'Hundezucht Saint Denis', city = 'saint_denis', coords = vector3(2530.0, -1305.0, 48.9), spawn = vector4(2533.0, -1308.0, 48.9, 180.0) },
    blackwater = { label = 'Hundezwinger Blackwater', city = 'blackwater', coords = vector3(-860.0, -1330.0, 43.5), spawn = vector4(-863.0, -1333.0, 43.5, 0.0) },
    rhodes = { label = 'Hundezwinger Rhodes', city = 'rhodes', coords = vector3(1325.0, -1290.0, 76.9), spawn = vector4(1328.0, -1293.0, 76.9, 0.0) },
    armadillo = { label = 'Hundezwinger Armadillo', city = 'armadillo', coords = vector3(-3650.0, -2590.0, -13.6), spawn = vector4(-3653.0, -2593.0, -13.6, 0.0) },
}

---------------------------------------------------------------------------
-- Rassen (price = Kaufpreis eines erwachsenen Hundes; learn = Ausbildungstempo)
---------------------------------------------------------------------------
Config.Breeds = {
    street     = { label = 'Strassenhund',              model = 'a_c_dogstreet_01',             price = 800,  learn = 0.9 },
    poodle     = { label = 'Pudel',                     model = 'a_c_dogpoodle_01',             price = 2800, learn = 1.2 },
    collie     = { label = 'Collie',                    model = 'a_c_dogcollie_01',             price = 3000, learn = 1.2 },
    hound      = { label = 'Jagdhund',                  model = 'a_c_doghound_01',              price = 3200, learn = 1.0 },
    aussie     = { label = 'Australian Shepherd',       model = 'a_c_dogaustraliansheperd_01',  price = 3500, learn = 1.15 },
    lab        = { label = 'Labrador',                  model = 'a_c_doglab_01',                price = 3600, learn = 1.1 },
    catahoula  = { label = 'Catahoula Leopard Dog',     model = 'a_c_dogcatahoulacur_01',       price = 3800, learn = 1.0 },
    coonhound  = { label = 'Bluetick Coonhound',        model = 'a_c_dogbluetickcoonhound_01',  price = 4000, learn = 1.0 },
    retriever  = { label = 'Chesapeake Bay Retriever',  model = 'a_c_dogchesbayretriever_01',   price = 4200, learn = 1.05 },
    foxhound   = { label = 'Amerikanischer Foxhound',   model = 'a_c_dogamericanfoxhound_01',   price = 4500, learn = 1.0 },
    husky      = { label = 'Husky',                     model = 'a_c_doghusky_01',              price = 5000, learn = 0.85 },
}
Config.BreedOrder = { 'street', 'poodle', 'collie', 'hound', 'aussie', 'lab', 'catahoula', 'coonhound', 'retriever', 'foxhound', 'husky' }

Config.Limits = { MaxDogs = 2, MaxOut = 1, NameMin = 2, NameMax = 20, RenameCooldownHours = 24 }
Config.Age = { PuppyDays = 3, CatalogAgeDays = 30 }

---------------------------------------------------------------------------
-- Pflege, Bindung, Vernachlaessigung
---------------------------------------------------------------------------
Config.Care = {
    HungerPerHourOut = 5, CleanPerHourOut = 3,
    Food = { companion_food = { hunger = 40, bond = 1 }, companion_treat = { hunger = 8, bond = 2 } },
    Brush = { item = 'kit_pet_brush', clean = 100, bond = 2, cooldownSec = 300 },
    FeedCooldownSec = 15,
    PetCooldownSec = 120, PetBond = 1,
    BondPerTick = 1, BondTickMinutes = 10, BondRadius = 25.0, BondMax = 100,
    NeglectChance = 0.25,                 -- je Stunde ausgefuehrt: Hunger 0 -> 'sick', Pflege 0 -> 'worms' oder 'infection'
    ActionRadius = 3.5,
}
Config.Ailments = { knocked_out = 'Bewusstlos', sick = 'Krank', worms = 'Wurmbefall', infection = 'Entzuendung' }
Config.Downed = {
    Reviver = 'tonic_dog_medicine',       -- Besitzer kann den bewusstlosen Hund vor Ort wieder aufpaeppeln
    Seconds = 180,                        -- danach wird er in seinen Zwinger gebracht (verletzt)
    RecoveryHours = 2, RecoveryFee = 800, -- Erholung im Zwinger gegen Gebuehr (sonst Tierarzt)
}

---------------------------------------------------------------------------
-- Ausbildung: Gehorsam 0..100 schaltet Befehle frei
---------------------------------------------------------------------------
Config.Training = {
    Cap = 'companion.train',
    Treat = 'companion_treat',
    Seconds = 15,
    CooldownMinutes = 10,
    Gain = { 4, 9 },                      -- * Rasse.learn, +1 bei Bindung >= 50
    Radius = 4.0,
}
Config.Unlock = { follow = 0, sit = 10, stay = 25, guard = 50 }

---------------------------------------------------------------------------
-- Ausgabe, Rufen, Zurueckgeben
---------------------------------------------------------------------------
Config.Spawn = {
    TokenSeconds = 60,
    MaxSpawnDistance = 12.0,
    CallRange = 100.0,                    -- weiter weg: Hund wird hinter dem Spieler neu ausgesetzt
    CallRespawnCooldown = 120,
    StoreRadius = 15.0,
}

---------------------------------------------------------------------------
-- Handel
---------------------------------------------------------------------------
Config.Trade = {
    TaxKind = 'trade',
    BuybackFactor = 0.4,
    BuybackMinOwnedHours = 24,
    BuybackDailyCap = 6000,
    P2PMaxPrice = 100000,
    SaleCooldownHours = 12,
}
Config.Papers = { Item = 'document_dog_papers', Fee = 300, Issuer = 'Hunderegister' }

---------------------------------------------------------------------------
-- Spuerhund (K9)
---------------------------------------------------------------------------
Config.K9 = {
    Cap = 'law.k9',
    ModelPrefix = 'a_c_dog',
    Stations = {                          -- Ausgabe auch an jedem Hundezwinger
        { label = 'Sheriff Valentine', coords = vector3(-275.6, 805.0, 119.4) },
        { label = 'Polizei Saint Denis', coords = vector3(2507.0, -1307.0, 48.9) },
        { label = 'Sheriff Blackwater', coords = vector3(-757.0, -1268.0, 44.0) },
        { label = 'Sheriff Rhodes', coords = vector3(1361.0, -1302.0, 77.8) },
        { label = 'Sheriff Strawberry', coords = vector3(-1808.0, -350.0, 164.6) },
        { label = 'Sheriff Armadillo', coords = vector3(-3623.0, -2600.0, -13.3) },
        { label = 'Sheriff Tumbleweed', coords = vector3(-5527.0, -2928.0, -1.3) },
    },
    StationRadius = 6.0,
    SampleSeconds = 10,                   -- Spuren: Position jedes Spielers alle 10 s
    KeepSeconds = 600,                    -- 10 Minuten
    PickRadius = 12.0,                    -- Spur muss so nah am Hund beginnen
    MinAgeSeconds = 30,                   -- juengste Spurpunkte fehlen (Faehrte, kein Live-Ortung)
    MaxPoints = 30,                       -- hoechstens so viele Punkte (ca. 5 Minuten Weg)
    CooldownSec = 60,
    DogRadius = 6.0,                      -- Hundefuehrer muss beim Hund sein
    ShowSeconds = 90,                     -- so lange sieht der Hundefuehrer die Markierungen
}

Config.Scenarios = {
    train = 'WORLD_HUMAN_CROUCH_INSPECT',
    dogSit = 'WORLD_ANIMAL_DOG_SITTING',
}
