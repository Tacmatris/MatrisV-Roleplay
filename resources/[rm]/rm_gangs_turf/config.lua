--[[
    rm_gangs_turf :: config.lua
    Geldbetraege in CENT (Schutzgeld-Vertraege, Job-Kassen); Erpressungsbeute ist Schwarzgeld (Gegenstand, 1 Stueck = $1).
    Zonen-Koordinaten sind Richtwerte und muessen im Spiel geprueft werden.
]]
Config = {}

Config.Debug = false
Config.ConsentTimeoutMs = 20000
Config.InteractRadius = 2.0

Config.Commands = {
    Menu = 'revier',          -- Revierbuch (Bande: alles; Gesetz: Halter und Kriege)
    Extort = 'schutzgeld',    -- an einem Laden im eigenen Revier
}

-- Reviere. center/radius: Kreis; stores: Laeden, die erpresst werden koennen
Config.Zones = {
    valentine_south = { label = 'Valentine Sued', city = 'valentine', center = vector3(-290.0, 760.0, 117.0), radius = 140.0,
        stores = { { label = 'Metzger Valentine', coords = vector3(-341.20, 767.60, 116.70) } } },
    rhodes_east = { label = 'Rhodes Ost', city = 'rhodes', center = vector3(1340.0, -1300.0, 77.0), radius = 150.0,
        stores = { { label = 'Schneider Rhodes', coords = vector3(1324.80, -1288.60, 77.00) } } },
    saint_denis_docks = { label = 'Saint Denis Hafen', city = 'saint_denis', center = vector3(2660.0, -1440.0, 46.0), radius = 180.0,
        stores = { { label = 'Fischhaendler am Hafen', coords = vector3(2632.40, -1491.60, 45.97) } } },
    saint_denis_bastille = { label = 'Saint Denis Altstadt', city = 'saint_denis', center = vector3(2620.0, -1230.0, 53.0), radius = 160.0,
        stores = { { label = 'Pfandleihe Altstadt', coords = vector3(2589.60, -1211.20, 53.30) } } },
    blackwater_waterfront = { label = 'Blackwater Ufer', city = 'blackwater', center = vector3(-790.0, -1300.0, 43.0), radius = 150.0,
        stores = { { label = 'Gemischtwaren Ufer', coords = vector3(-760.40, -1279.30, 43.84) } } },
}

Config.Influence = {
    TickSeconds = 300,        -- alle 5 Minuten
    Max = 1000,
    PerMember = 6,            -- je Bandenmitglied im Dienst in der Zone
    MaxMembersCounted = 6,    -- mehr Leute bringen nicht mehr Einfluss (gegen Massenaufmarsch)
    LawPressure = 4,          -- je Gesetzeshueter im Dienst in der Zone: Abzug bei allen Banden
    Decay = 2,                -- je Tick fuer Banden ohne Praesenz
    OwnerFloor = 50,          -- der Halter faellt durch Zerfall nicht unter diesen Wert
    ClaimMin = 250,           -- freie Zone beanspruchen ab diesem Einfluss (und mehr als jede andere Bande)
    AbandonBelow = 60,        -- faellt der Halter darunter, darf eine Bande mit ClaimMin uebernehmen
}

Config.War = {
    MinInfluence = 200,       -- Angreifer braucht so viel Einfluss in der Zone
    PrepMinutes = 10,         -- Vorlauf (Ankuendigung)
    DurationMinutes = 20,
    TickSeconds = 30,         -- Wertung: lebende Mitglieder im Dienst in der Zone
    MaxCountedPerSide = 8,
    ZoneCooldownHours = 24,
    WinnerInfluence = 500,
    LoserInfluence = 100,
}

Config.Protection = {
    BusinessFactions = { 'commerce', 'craft', 'transport' },
    MinWeekly = 1000, MaxWeekly = 50000,     -- Cent je Woche
    PeriodDays = 7,
    MaxPerGang = 8,
    OfferRadius = 4.0,
    DefaultPressure = 80,     -- Einfluss-Bonus fuer die Bande, wenn ein Geschaeft nicht zahlt
}

Config.Extort = {
    DirtyItem = 'money_dirty',
    Payout = { 40, 110 },     -- Dollar Schwarzgeld je Laden und Tag
    Seconds = 15,
    CooldownHours = 24,       -- je Laden
    ReportChance = 0.5,       -- Ladenbesitzer meldet es dem Gesetz
    Radius = 2.5,
}

Config.Blips = {   -- Radius-Blips; Hashes und Farb-Modifikatoren sind Richtwerte und im Spiel zu pruefen
    Enabled = true,
    Style = -1282792512,                         -- Radius-Blip-Stil
    Free = 'BLIP_MODIFIER_MP_COLOR_32',
    Owned = 'BLIP_MODIFIER_MP_COLOR_2',
    War = 'BLIP_MODIFIER_MP_COLOR_8',
}
