--[[
    rm_player_markets :: config.lua
    Aufstellbare Marktstaende (Item market_stall_kit). Betraege in CENT. Koordinaten, Modelle und Szenarien sind Richtwerte
    und muessen im Spiel geprueft werden (vor allem Sperrzonen und Gleisabschnitte).
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'
Config.Item = 'market_stall_kit'

-- Stand-Modell (lokal gespawnt, nicht vernetzt). fallback wird genutzt, wenn das Modell im Spiel fehlt.
Config.Prop = { model = 'p_marketstall01x', fallback = 'p_table04x' }
Config.PropDrawDistance = 120.0
Config.Npc = { model = 'A_M_M_VALTOWNFOLK_01', scenario = 'WORLD_HUMAN_STAND_WAITING', wagePerHour = 150 }

-- Marktplaetze der Staedte: hier darf jeder (ohne Schein) gegen Standgeld aufstellen.
Config.Zones = {
    { id = 'valentine',   label = 'Markt Valentine',     city = 'valentine',   coords = vector3(-292.0, 797.0, 118.4),   radius = 26.0, maxStalls = 8,  rentPerHour = 40, licenseFree = true },
    { id = 'saint_denis', label = 'Markthalle Saint Denis', city = 'saint_denis', coords = vector3(2620.0, -1262.0, 52.6), radius = 38.0, maxStalls = 12, rentPerHour = 80, licenseFree = true },
    { id = 'blackwater',  label = 'Markt Blackwater',    city = 'blackwater',  coords = vector3(-790.0, -1310.0, 43.6),  radius = 28.0, maxStalls = 8,  rentPerHour = 50, licenseFree = true },
    { id = 'rhodes',      label = 'Markt Rhodes',        city = 'rhodes',      coords = vector3(1300.0, -1285.0, 75.6),  radius = 26.0, maxStalls = 6,  rentPerHour = 40, licenseFree = true },
    { id = 'strawberry',  label = 'Markt Strawberry',    city = 'strawberry',  coords = vector3(-1790.0, -390.0, 159.9), radius = 22.0, maxStalls = 5,  rentPerHour = 30, licenseFree = true },
    { id = 'armadillo',   label = 'Markt Armadillo',     city = 'armadillo',   coords = vector3(-3690.0, -2600.0, -13.7), radius = 22.0, maxStalls = 5, rentPerHour = 30, licenseFree = true },
}

-- Ausserhalb der Marktplaetze: nur mit mitgefuehrtem, eigenem Handels- & Marktschein (rm_civil_licenses 'trade'),
-- optional zusaetzlich mit Gewerbeschein 'market_stall' (rm_government) der zustaendigen Stadt.
Config.Outside = {
    Allowed = true,
    LicenseKey = 'trade',
    RequireBusinessLicense = false,
    BusinessKind = 'market_stall',
    RentPerHour = 25,              -- Pacht an die Stadt (ausserhalb aller Staedte an die Staatskasse)
}

-- Stadtgebiete fuer Steuer und Pacht ausserhalb der Marktplaetze (Mittelpunkt + Radius)
Config.Cities = {
    { city = 'valentine',   coords = vector3(-290.0, 790.0, 118.0),   radius = 450.0 },
    { city = 'saint_denis', coords = vector3(2600.0, -1250.0, 52.0),  radius = 700.0 },
    { city = 'rhodes',      coords = vector3(1300.0, -1300.0, 76.0),  radius = 400.0 },
    { city = 'blackwater',  coords = vector3(-800.0, -1280.0, 43.0),  radius = 450.0 },
    { city = 'strawberry',  coords = vector3(-1790.0, -390.0, 160.0), radius = 300.0 },
    { city = 'annesburg',   coords = vector3(2930.0, 1300.0, 44.0),   radius = 350.0 },
    { city = 'van_horn',    coords = vector3(2960.0, 540.0, 44.0),    radius = 250.0 },
    { city = 'armadillo',   coords = vector3(-3680.0, -2600.0, -14.0), radius = 350.0 },
    { city = 'tumbleweed',  coords = vector3(-5510.0, -2930.0, -2.0), radius = 300.0 },
}

-- Sperrzonen (Server prueft; der Client zeigt sie beim Aufstellen nur an).
-- points: Kreis um einen Punkt. segments: Band um eine Strecke (z. B. Bahngleise) mit halber Breite 'width'.
Config.Forbidden = {
    points = {
        { label = 'Bankeingang Valentine',    coords = vector3(-308.4, 775.3, 118.7),   radius = 12.0 },
        { label = 'Bankeingang Rhodes',       coords = vector3(1294.0, -1303.0, 77.0),  radius = 12.0 },
        { label = 'Bankeingang Saint Denis',  coords = vector3(2644.0, -1295.0, 52.2),  radius = 15.0 },
        { label = 'Bankeingang Blackwater',   coords = vector3(-813.0, -1277.0, 43.6),  radius = 12.0 },
        { label = 'Sheriffbuero Valentine',   coords = vector3(-278.0, 805.0, 119.4),   radius = 10.0 },
        { label = 'Polizeiwache Saint Denis', coords = vector3(2509.0, -1308.0, 48.9),  radius = 12.0 },
        { label = 'Gefaengnis Sisika',        coords = vector3(3330.0, -650.0, 45.0),   radius = 260.0 },
        { label = 'Bahnhof Valentine',        coords = vector3(-170.0, 630.0, 114.0),   radius = 25.0 },
        { label = 'Bahnhof Rhodes',           coords = vector3(1225.0, -1300.0, 76.9),  radius = 20.0 },
        { label = 'Bahnhof Saint Denis',      coords = vector3(2747.0, -1398.0, 46.2),  radius = 30.0 },
        { label = 'Bahnhof Blackwater',       coords = vector3(-735.0, -1235.0, 44.7),  radius = 25.0 },
    },
    segments = {
        { label = 'Bahngleise bei Valentine',   a = vector3(-260.0, 600.0, 113.0),  b = vector3(-90.0, 650.0, 113.0),   width = 6.0 },
        { label = 'Bahngleise bei Rhodes',      a = vector3(1150.0, -1330.0, 76.0), b = vector3(1300.0, -1260.0, 76.0), width = 6.0 },
        { label = 'Bahngleise Saint Denis',     a = vector3(2600.0, -1500.0, 46.0), b = vector3(2800.0, -1400.0, 46.0), width = 6.0 },
        { label = 'Bahngleise bei Blackwater',  a = vector3(-860.0, -1250.0, 43.5), b = vector3(-640.0, -1230.0, 43.5), width = 6.0 },
    },
}

Config.Stall = {
    MaxPerCid = 1,            -- gleichzeitig offene Staende je Charakter
    MaxTotal = 40,            -- gleichzeitig offene Staende auf dem Server (Blip-Spam)
    PlaceCooldownMin = 15,    -- Mindestabstand zwischen zwei Aufbauten eines Charakters
    PlaceMaxDist = 5.0,       -- Stand hoechstens so weit von der Figur entfernt
    MaxZDelta = 3.0,
    MinSpacing = 7.0,         -- Abstand zu anderen Staenden
    Hours = { 2, 4, 8, 12, 24 },
    DefaultHours = 8,
    MaxTotalHours = 72,       -- Hoechstdauer inkl. Verlaengerungen
    NameMin = 3,
    NameMax = 32,
    RenameCooldownMin = 30,
    Radius = 2.5,             -- Bedienabstand
    InspectRadius = 6.0,
    ReturnKit = true,         -- Kit kommt beim Abbau/Ablauf zurueck
    ReturnKitOnRemoval = true,
    PlacementTimeoutSec = 90,
}

Config.Stock = {
    MaxSlots = 12,
    MaxWeight = 150000,
    PriceMin = 1,
    PriceMax = 1000000,
    DenyItems = { market_stall_kit = true },
    DenyPrefix = { 'weapon_', 'document_' },
    -- Ausnahmen von DenyPrefix (Buecher, Karten, Noten usw. duerfen verkauft werden)
    AllowItems = { document_book = true, document_map = true, document_sheet_music = true, document_almanac = true, document_recipe = true,
        document_catalogue = true, document_photograph = true, document_newspaper = true, document_memoir = true },
}

Config.Modes = {
    self = { label = 'Selbstbedienungskasse', note = 'Einnahmen sammeln sich in der Kasse des Standes.' },
    npc  = { label = 'Verkaeufer (NPC)', note = 'Ein angestellter Verkaeufer; Einnahmen gehen direkt auf Euer Konto.' },
}

Config.Till = { Max = 500000 }        -- Kasse der Selbstbedienung; voll = kein Verkauf, bis geleert
Config.Sale = { MaxPerPurchase = 50, CooldownMs = 1500, TaxKind = 'market', PayoutToBank = true }
Config.Economy = { ReportSales = true, Factor = 0.5 }   -- Verkaeufe von Rohwaren an rm_economy_jobs melden (Angebotsdruck)
Config.Claims = { Days = 30 }                           -- nicht abgeholte Rueckgaben verfallen danach (Bargeld an die Stadt)

-- Marktmeister: Rueckgaben abholen, Marktordnung lesen
Config.Offices = {
    { id = 'valentine',   label = 'Marktmeister Valentine',   city = 'valentine',   coords = vector3(-296.5, 791.0, 118.3) },
    { id = 'saint_denis', label = 'Marktmeister Saint Denis', city = 'saint_denis', coords = vector3(2613.0, -1270.5, 52.6) },
    { id = 'blackwater',  label = 'Marktmeister Blackwater',  city = 'blackwater',  coords = vector3(-784.0, -1305.0, 43.6) },
    { id = 'rhodes',      label = 'Marktmeister Rhodes',      city = 'rhodes',      coords = vector3(1306.0, -1281.0, 75.6) },
}
Config.OfficeRadius = 2.0

Config.Law = {
    InspectCap = 'market.inspect',
    RemoveCap = 'market.remove_stall',
}

Config.Blip = { Stall = 'blip_shop_market_stall', Office = 'blip_shop_store', ShowStalls = true }
