--[[
    rm_church_legacy :: config.lua
    Kirche & Nachlass: Testament (Notar oder zwei Zeugen inkl. Geistlichem), Testamentsdepot, Todeserklaerung (Charaktertod),
    Nachlass (Konto, Depot, Haeuser), Trauung/Scheidung, Beerdigung mit Grabstein, Spenden, Kirchenladen.
    Betraege in CENT. Koordinaten, Modelle und Szenarien sind Richtwerte und muessen im Spiel geprueft werden.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'
Config.Radius = 2.0
Config.Job = 'parish'
Config.AskTimeoutMs = 25000
Config.NearbyRadius = 6.0
Config.Commands = { Declare = 'todesfeststellung' }

-- Pult (Kirche oder Notariat): Testament, Depot, Register, Laden, Spenden, Amtshandlungen
Config.Desks = {
    { id = 'valentine_church', label = 'Kirche Valentine',            city = 'valentine',   coords = vector3(-233.5, 795.6, 124.6), shop = true,  blip = true },
    { id = 'saint_denis_church', label = 'Kathedrale Saint Denis',    city = 'saint_denis', coords = vector3(2725.4, -1282.1, 49.9), shop = true, blip = true },
    { id = 'blackwater_church', label = 'Kirche Blackwater',          city = 'blackwater',  coords = vector3(-965.0, -1195.5, 56.5), shop = true,  blip = true },
    { id = 'saint_denis_notary', label = 'Notariat Saint Denis',      city = 'saint_denis', coords = vector3(2702.3, -1347.0, 49.1), shop = false, blip = false },
}

Config.Shop = {
    { item = 'provision_coffin',         price = 2500 },
    { item = 'provision_flower_bouquet', price = 150 },
}
Config.ShopTaxKind = 'sales'

Config.Testament = {
    MaxHeirs = 6,
    TextMax = 1200,
    WishMax = 200,
    CertifyCap = 'justice.testament_certify',   -- Notar
    WitnessCap = 'church.testament_witness',     -- Geistlicher als Zeuge
    Witnesses = 2,
    DocumentItem = 'document_testament',
    Fee = 500,                                   -- Gebuehr an die Kirchenkasse (Notar: an das Notariat)
    NotaryJob = 'notary',
}

Config.Depot = { MaxStacks = 10, MaxWeight = 60000, MaxCash = 5000000 }

Config.Death = {
    Cap = 'medical.death_certificate',
    RecentMinutes = 240,                -- Todesfall muss bei rm_doctor erfasst sein (innerhalb dieser Zeit)
    RequireOwnerConsent = true,         -- Spieler des Charakters muss den Charaktertod bestaetigen
    CertificateItem = 'document_death_certificate',
    AdminAce = 'rm.legacy.admin',       -- Todeserklaerung/-aufhebung per Befehl
    OnLogin = 'notify',                 -- 'notify' | 'kick' (Charakter ist fuer tot erklaert)
}

Config.Estate = {
    WaitHours = 48,                     -- Frist bis zur Eroeffnung (mit Testament oder Ehepartner)
    AutoExecuteHours = 96,              -- ohne Notar automatisch
    IntestateDays = 14,                 -- ohne Testament und Ehepartner: an die Stadtkasse nach dieser Frist
    ExecuteCap = 'justice.testament_certify',
    ClaimDays = 60,                     -- Erbstuecke liegen so lange in der Kirche bereit
    IntestateCity = 'state',            -- Erbloser Nachlass faellt an diese Kasse
}

Config.Marriage = {
    Cap = 'church.marry',
    DivorceCaps = { 'church.marry', 'justice.notary_seal' },
    Fee = 2000,
    DivorceFee = 3000,
    UnilateralDivorce = true,           -- Scheidung auch ohne Zustimmung (doppelte Gebuehr)
    CertificateItem = 'document_marriage_certificate',
}

-- Friedhoefe mit Grabstellen (je Stelle ein Grab)
Config.Cemeteries = {
    {
        id = 'valentine', label = 'Friedhof Valentine', city = 'valentine', coords = vector3(-235.0, 820.0, 124.5),
        plots = {
            { id = 'v1', coords = vector3(-238.2, 823.1, 124.6), heading = 90.0 },
            { id = 'v2', coords = vector3(-238.2, 826.1, 124.6), heading = 90.0 },
            { id = 'v3', coords = vector3(-238.2, 829.1, 124.6), heading = 90.0 },
            { id = 'v4', coords = vector3(-233.0, 823.1, 124.6), heading = 90.0 },
            { id = 'v5', coords = vector3(-233.0, 826.1, 124.6), heading = 90.0 },
            { id = 'v6', coords = vector3(-233.0, 829.1, 124.6), heading = 90.0 },
        },
    },
    {
        id = 'saint_denis', label = 'Friedhof Saint Denis', city = 'saint_denis', coords = vector3(2740.0, -1260.0, 50.0),
        plots = {
            { id = 'sd1', coords = vector3(2742.0, -1255.0, 50.0), heading = 0.0 },
            { id = 'sd2', coords = vector3(2745.0, -1255.0, 50.0), heading = 0.0 },
            { id = 'sd3', coords = vector3(2748.0, -1255.0, 50.0), heading = 0.0 },
            { id = 'sd4', coords = vector3(2742.0, -1260.0, 50.0), heading = 0.0 },
        },
    },
}
Config.Funeral = { Cap = 'church.funeral', CoffinItem = 'provision_coffin', EpitaphMax = 120, Seconds = 20 }
Config.Flowers = { Item = 'provision_flower_bouquet', CooldownHours = 12, ShowDays = 7, Prop = 'p_flowerbouquet01x' }   -- Prop: Richtwert
Config.Grave = { Prop = 'p_gravestone01x', DrawDistance = 80.0, Radius = 2.0 }                                   -- Prop: Richtwert

Config.Donation = { Min = 100, Max = 500000 }
Config.Blip = { Desk = 'blip_post_office' }   -- bei Bedarf anpassen (eigenes Kirchen-Symbol)
