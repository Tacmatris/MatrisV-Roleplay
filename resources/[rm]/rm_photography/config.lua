--[[
    rm_photography :: config.lua
    Fotografie und Presse: Plattenkamera im Feld (Motive und Ort bestimmt der Server), Dunkelkammer (Entwicklung -> signierte
    Fotografie), Studio-Portraits gegen Bezahlung, Presseausweise und die Zeitung mit Ausgaben und Zeitungsstand.

    Rechte NUR ueber Capabilities des Jobs (Preset 'newspaper'):
      press.photograph            Studio-Portraits, Dunkelkammer, Abzuege
      press.photograph_restricted Fotos in Sperrbereichen (zusaetzlich gueltiger Presseausweis noetig)
      press.publish               Ausgabe veroeffentlichen (Quote im Preset: 4 je Tag)
      press.issue_pass            Presseausweise ausstellen und widerrufen
    Feldfotos darf jede Person mit Kamera machen - entwickeln kann nur das Studio.

    Koordinaten, Szenarien und Modelle sind Richtwerte und muessen auf dem Server geprueft werden.
]]

Config = {}

Config.Debug = false
Config.UseTarget = true
Config.Radius = 2.0
Config.Job = 'newspaper'
Config.Outlet = 'New Hanover Courier'

Config.Items = {
    Camera = 'kit_camera', Plate = 'provision_photo_plate', Exposed = 'photo_plate_exposed', Chemicals = 'provision_photo_chemicals',
    Photo = 'document_photograph', Paper = 'document_newspaper', Pass = 'document_press_pass',
}

---------------------------------------------------------------------------
-- Kamera im Feld
---------------------------------------------------------------------------
Config.Camera = {
    SetupSeconds = 6,           -- Stativ aufstellen und belichten (stillhalten)
    CooldownSeconds = 20,
    ViewDistance = 30.0,        -- Motive bis zu dieser Entfernung
    ConeDegrees = 40,           -- halber Oeffnungswinkel um die Blickrichtung
    MaxSubjects = 6,
    CaptionMax = 80,            -- Bildunterschrift des Fotografen
    PlaceRadius = 300.0,        -- naechster benannter Ort bis zu dieser Entfernung
}

-- Sperrbereiche: Fotos nur mit press.photograph_restricted UND gueltigem Presseausweis
Config.Restricted = {
    { id = 'sisika', label = 'Gefaengnis Sisika', coords = vector3(3330.00, -650.00, 45.00), radius = 220.0 },
    { id = 'fort_wallace', label = 'Fort Wallace', coords = vector3(345.00, 1480.00, 180.00), radius = 120.0 },
    { id = 'sd_bank', label = 'Bank von Saint Denis (Tresor)', coords = vector3(2643.90, -1296.80, 52.20), radius = 12.0 },
}

-- Benannte Orte fuer die Bildbeschreibung (Ergaenzung zur Region aus rm_core_bridge)
Config.Places = {
    { label = 'Valentine', coords = vector3(-292.00, 790.00, 118.00) },
    { label = 'Saint Denis', coords = vector3(2630.00, -1250.00, 52.00) },
    { label = 'Rhodes', coords = vector3(1300.00, -1290.00, 76.00) },
    { label = 'Blackwater', coords = vector3(-800.00, -1300.00, 43.00) },
    { label = 'Strawberry', coords = vector3(-1790.00, -390.00, 160.00) },
    { label = 'Annesburg', coords = vector3(2930.00, 1290.00, 44.00) },
    { label = 'Armadillo', coords = vector3(-3660.00, -2600.00, -14.00) },
    { label = 'Tumbleweed', coords = vector3(-5510.00, -2940.00, -2.00) },
    { label = 'Emerald Ranch', coords = vector3(1420.00, 300.00, 89.00) },
    { label = 'Van Horn', coords = vector3(2950.00, 520.00, 45.00) },
}

Config.WeatherLabels = {
    SUNNY = 'sonnig', CLOUDS = 'bewoelkt', OVERCAST = 'bedeckt', RAIN = 'Regen', THUNDER = 'Gewitter', FOG = 'Nebel', MISTY = 'diesig',
    SNOW = 'Schnee', SNOWLIGHT = 'leichter Schnee', BLIZZARD = 'Schneesturm', DRIZZLE = 'Nieselregen', HURRICANE = 'Sturm', SANDSTORM = 'Sandsturm',
    HIGHPRESSURE = 'klar', SHOWER = 'Schauer', HAIL = 'Hagel', SLEET = 'Graupel', GROUNDBLIZZARD = 'Schneetreiben', WHITEOUT = 'Schneesturm',
}

---------------------------------------------------------------------------
-- Studios (Theke, Dunkelkammer, Portrait-Platz)
---------------------------------------------------------------------------
Config.Studios = {
    { id = 'saint_denis', label = 'Redaktion & Studio Saint Denis', city = 'saint_denis',
      counter = vector3(2683.80, -1166.40, 53.00), darkroom = vector3(2689.20, -1171.00, 53.00), portrait = vector3(2686.10, -1162.30, 53.00), blip = true },
    { id = 'valentine', label = 'Fotostudio Valentine', city = 'valentine',
      counter = vector3(-321.40, 773.80, 117.40), darkroom = vector3(-324.90, 770.20, 117.40), portrait = vector3(-318.70, 776.10, 117.40), blip = true },
}

Config.Darkroom = {
    DevelopSeconds = 20,
    ChemicalsPerPlate = 1,
    ReprintSeconds = 10,        -- Abzug einer vorhandenen Fotografie (Archiv)
    ReprintChemicals = 1,
    ReprintFee = 50,            -- an die Redaktionskasse
}

Config.Portrait = {
    PriceMin = 100, PriceMax = 2500,
    Seconds = 10,
    CustomerRadius = 4.0,
    AskTimeout = 30000,
    TaxKind = 'sales',
}

Config.Pass = { ValidDays = 30 }

---------------------------------------------------------------------------
-- Zeitung
---------------------------------------------------------------------------
Config.Paper = {
    HeadlineMax = 80, SublineMax = 120,
    Articles = 4, ArticleTitleMax = 64, ArticleBodyMax = 1200,
    Photos = 3,
    PriceMin = 5, PriceMax = 100, DefaultPrice = 25,
    Stands = {
        { id = 'sd_stand', label = 'Zeitungsstand Saint Denis', city = 'saint_denis', coords = vector3(2694.10, -1351.20, 49.10), blip = true },
        { id = 'val_stand', label = 'Zeitungsstand Valentine', city = 'valentine', coords = vector3(-282.30, 789.70, 118.50), blip = true },
        { id = 'rho_stand', label = 'Zeitungsstand Rhodes', city = 'rhodes', coords = vector3(1306.20, -1296.40, 76.40), blip = true },
    },
    BuyCooldownSeconds = 5,
    ArchiveEditions = 12,       -- aeltere Ausgaben am Stand nachkaufen
    TaxKind = 'sales',
}

Config.Commands = { Camera = 'kamera', Photos = 'fotos', Paper = 'zeitung' }
Config.Scenarios = { camera = 'WORLD_HUMAN_CROUCH_INSPECT', darkroom = 'WORLD_HUMAN_CROUCH_INSPECT' }
Config.Blip = { Studio = 'blip_shop_store', Stand = 'blip_ambient_newspaper' }
