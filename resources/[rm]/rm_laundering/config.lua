--[[
    rm_laundering :: config.lua
    Geldbetraege in CENT; Schwarzgeld ist der Gegenstand money_dirty (1 Stueck = $1).
    Koordinaten sind Richtwerte und muessen im Spiel geprueft werden.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'
Config.InteractRadius = 2.0
Config.ConsentTimeoutMs = 20000

Config.Commands = { Menu = 'firma' }

-- Handelsregister (Gruenden, Uebertragen, Aufloesen, Betriebspruefung)
Config.Registry = {
    valentine = { label = 'Handelsregister Valentine', city = 'valentine', coords = vector3(-273.90, 808.20, 119.38) },
    saint_denis = { label = 'Handelsregister Saint Denis', city = 'saint_denis', coords = vector3(2516.20, -1306.80, 48.95) },
    blackwater = { label = 'Handelsregister Blackwater', city = 'blackwater', coords = vector3(-795.60, -1197.20, 43.95) },
}

-- Kontore (Hinterzimmer, in denen gewaschen wird). Keine Blips.
Config.Offices = {
    valentine = { label = 'Hinterzimmer (Valentine)', city = 'valentine', coords = vector3(-307.90, 809.80, 118.98) },
    saint_denis = { label = 'Kontor am Hafen (Saint Denis)', city = 'saint_denis', coords = vector3(2640.40, -1225.80, 53.38) },
    blackwater = { label = 'Lagerbuero (Blackwater)', city = 'blackwater', coords = vector3(-817.30, -1318.40, 43.68) },
}

Config.Fronts = {
    saloon = 'Saloon', freight = 'Fuhrbetrieb', general = 'Gemischtwaren', tailor = 'Schneiderei', laundry = 'Waescherei', hotel = 'Hotel',
}

Config.Company = {
    FoundFee = 25000,           -- an die Stadtkasse (sauberes Geld)
    NameMin = 3, NameMax = 40,
    CharterItem = 'document_company_charter',
    RefoundBlockDays = 7,       -- nach dem Einfrieren einer Firma kein neuer Eintrag fuer diesen Inhaber
    TransferRadius = 3.0,
}

Config.Wash = {
    Item = 'money_dirty',
    Cap = 'launder.operate',
    MinDollars = 50,
    FeePercent = 25,            -- verschwindet (Geldsenke)
    TaxKind = 'sales',          -- Umsatzsteuer der Stadt der Firma (rm_government), auf den gewaschenen Betrag
    MatureMinutes = { 120, 360 },
    DailyCompany = 500000,      -- hoechstens $5.000 je Firma und Tag (sauber gerechnet: Eingang)
    DailyChar = 300000,         -- hoechstens $3.000 je waschender Person und Tag
    Seconds = 12,
    HeatPerDollar = 0.05,       -- $1.000 -> +50 Verdacht
    HeatDecayPerHour = 4,
    HeatMax = 1000,
}

Config.Audit = {
    Cap = 'economy.audit_company',
    Seconds = 20,
    CompanyCooldownHours = 24,
    BaseChance = 0.05,          -- Grundwahrscheinlichkeit
    HeatFactor = 0.0009,        -- + Verdacht * Faktor (1000 Verdacht -> +90 %)
    MaxChance = 0.9,
    FinePercent = 50,           -- Bussgeld = 50 % des in 7 Tagen gewaschenen Betrags ...
    FineMax = 500000,           -- ... hoechstens $5.000
}

Config.TickSeconds = 60
Config.Blips = { registry = 'blip_post_office' }   -- Sprite-Name ist ein Richtwert; false = kein Blip
