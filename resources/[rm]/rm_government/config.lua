--[[
    rm_government :: config.lua
    Steuern, Preisdeckel, Gewerbescheine, Steuerschulden, Haushalt, Amtsblatt.
    Betraege in CENT, Steuersaetze in BASISPUNKTEN (100 bp = 1 %).
    Koordinaten sind Richtwerte und muessen im Spiel geprueft werden.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'
Config.OfficeRadius = 2.0
Config.ConsentTimeoutMs = 20000

-- Amtsstuben. cities = Kassen/Steuergebiete, die hier verwaltet werden (Schluessel aus rm_core_bridge Config.Treasury.Cities).
-- Genau eine Amtsstube verwaltet 'state' (Staatskasse, z. B. Lohnsteuer).
Config.Offices = {
    valentine   = { label = 'Amtsstube Valentine',       coords = vector3(-276.40, 806.10, 119.38), cities = { 'valentine' }, blip = true },
    rhodes      = { label = 'Amtsstube Rhodes',          coords = vector3(1231.90, -1297.60, 76.90), cities = { 'rhodes' }, blip = true },
    saint_denis = { label = 'Rathaus Saint Denis',       coords = vector3(2510.60, -1309.20, 48.95), cities = { 'saint_denis', 'annesburg', 'van_horn', 'state' }, blip = true },
    blackwater  = { label = 'Rathaus Blackwater',        coords = vector3(-798.30, -1199.50, 43.95), cities = { 'blackwater', 'strawberry' }, blip = true },
    armadillo   = { label = 'Amtsstube Armadillo',       coords = vector3(-3622.50, -2605.80, -13.34), cities = { 'armadillo', 'tumbleweed' }, blip = true },
}
Config.BlipSprite = 'blip_post_office'  -- bei Bedarf anpassen (eigenes Amts-Symbol)

-- Steuerarten. scope 'city' = je Stadt, 'state' = nur Staatskasse (Satz gilt ueberall).
-- default/min/max/maxStep in bp; cooldownHours = Mindestabstand zwischen zwei Aenderungen derselben Steuer.
Config.Taxes = {
    sales    = { label = 'Umsatzsteuer (Laeden)',      scope = 'city',  default = 500,  min = 0, max = 2000, maxStep = 300, cooldownHours = 24 },
    income   = { label = 'Lohnsteuer',                 scope = 'state', default = 300,  min = 0, max = 2500, maxStep = 300, cooldownHours = 48 },
    trade    = { label = 'Handelsabgabe (Warenboerse)', scope = 'city', default = 200,  min = 0, max = 1500, maxStep = 200, cooldownHours = 24 },
    market   = { label = 'Marktabgabe (Marktstaende)', scope = 'city',  default = 300,  min = 0, max = 1500, maxStep = 200, cooldownHours = 24 },
    auction  = { label = 'Auktionsabgabe',             scope = 'city',  default = 500,  min = 0, max = 1500, maxStep = 200, cooldownHours = 24 },
    property = { label = 'Grundsteuer (je Woche, vom Wert)', scope = 'city', default = 50, min = 0, max = 300, maxStep = 50, cooldownHours = 72 },
    amusement = { label = 'Vergnuegungssteuer (Eintritt, Spiel, Wetten)', scope = 'city', default = 500, min = 0, max = 2000, maxStep = 300, cooldownHours = 24 },
}

-- Preisdeckel fuer Grundbedarf (Referenzpreis in Cent). Ein Deckel darf hoechstens MaxBelowPercent unter der Referenz liegen;
-- wie weit, prueft zusaetzlich economy.price_cap (max_percent) des Job-Creators.
Config.PriceCaps = {
    MaxBelowPercent = 40,
    MaxAbovePercent = 100,            -- ein Deckel ueber der Referenz ist erlaubt (Teuerung), aber nicht beliebig
    CooldownHours = 12,
    Items = {
        consumable_bread = 50, consumable_water = 25, consumable_coffee = 80, consumable_apple = 15, consumable_canned_beans = 55,
        consumable_bandage = 80, horse_hay = 25, horse_oats = 75, provision_matches = 10, provision_lamp_oil = 55,
    },
}

-- Gewerbescheine (document_business_license). fee = Antragsgebuehr, weekly = Gewerbesteuer je Woche (als Steuerschuld).
-- npc = darf ohne Stadtschreiber im Dienst am Schalter sofort erteilt werden.
Config.Licenses = {
    Item = 'document_business_license',
    Type = 'business_license',
    ValidDays = 28,
    MaxPerChar = 3,
    MaxPending = 2,
    NameMax = 40,
    Types = {
        market_stall = { label = 'Marktstand',            fee = 1500,  weekly = 300,  npc = true },
        street_vendor = { label = 'Strassenhandel',       fee = 1000,  weekly = 200,  npc = true },
        store        = { label = 'Gemischtwarenladen',    fee = 10000, weekly = 1500, npc = false },
        saloon       = { label = 'Saloon / Schankrecht',  fee = 20000, weekly = 3000, npc = false },
        smithy       = { label = 'Schmiede',              fee = 12000, weekly = 1500, npc = false },
        stable       = { label = 'Mietstall',             fee = 12000, weekly = 1500, npc = false },
        workshop     = { label = 'Werkstatt / Handwerk',  fee = 8000,  weekly = 1000, npc = false },
        transport    = { label = 'Fuhrbetrieb',           fee = 15000, weekly = 2000, npc = false },
    },
}

-- Steuerschulden
Config.Debts = {
    DueDays = 7,                       -- Frist fuer neue Schulden
    LateFeeBp = 500,                   -- 5 % Saeumniszuschlag je Mahnlauf
    MaxLateFees = 3,                   -- hoechstens so viele Zuschlaege je Schuld
    AutoCollect = true,                -- faellige Schulden vom Girokonto (rm_banking) einziehen
    ReportAfterDays = 14,              -- danach Eintrag in der Akte (rm_law AddRecord 'tax_debt')
    MaxDeferDays = 14,                 -- Stundung je Vorgang (gov.tax_debt)
    ReasonMax = 120,
}

-- Haushalt: Zuweisungen aus der Stadtkasse an Dienststellen (Job-Kassen) und Subventionen
Config.Budget = {
    MinAllocation = 1000,
    ReasonMax = 120,
    LedgerRows = 40,
}

-- Amtsblatt
Config.Gazette = {
    Rows = 40,
    TitleMax = 64,
    BodyMax = 600,
    KeepDays = 60,
}

Config.Commands = {
    Gazette = 'amtsblatt',
}
