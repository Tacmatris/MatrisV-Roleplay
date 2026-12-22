--[[
    rm_theater_boxing :: config.lua
    Theater & Variete (Spielplan, Kartenverkauf, Einlass, Trinkgeld, Bewertung, Gagen) und Boxclub (Kampfansetzung mit
    Zustimmung, Ringrichter, Runden, Totalisator-Wetten, Bilanz und Rangliste). Alle Geldbetraege in Cent.
    Koordinaten sind Richtwerte und muessen im Spiel geprueft werden.
]]

Config = {}

Config.UseTarget = 'auto'
Config.Radius = 2.0
Config.Debug = false
Config.ConsentTimeoutMs = 20000

Config.Items = { Ticket = 'document_theater_ticket' }

Config.Venues = {
    {
        id = 'theater_sd', kind = 'theater', label = 'Theater & Variete Saint Denis', city = 'saint_denis', job = 'theater_saint_denis', blip = true,
        boxOffice = vector3(2546.40, -1300.90, 49.22),
        entrance = vector3(2542.10, -1306.20, 49.22),
        stage = vector3(2546.00, -1336.00, 49.60),
        hall = { center = vector3(2546.00, -1322.00, 49.40), radius = 22.0 },
        seats = 80,
    },
    {
        id = 'boxing_sd', kind = 'boxing', label = 'Boxclub Saint Denis', city = 'saint_denis', job = 'boxing_club', blip = true,
        office = vector3(2779.60, -1216.80, 47.62),
        bets = vector3(2770.20, -1209.40, 47.62),
        ring = { center = vector3(2774.00, -1213.00, 47.62), radius = 4.0 },
        spectatorRadius = 25.0,
    },
}

Config.Shows = {
    LeadMinutesMin = 10,             -- fruehester Beginn ab jetzt
    LeadMinutesMax = 2880,           -- spaetester Beginn (2 Tage)
    DurationMin = 15, DurationMax = 120,
    DoorsMinutes = 20,               -- Einlass ab 20 Min. vor Beginn
    PriceMin = 50, PriceMax = 5000,
    MaxEnsemble = 8,
    MaxPlanned = 6,                  -- geplante Vorstellungen je Spielstaette gleichzeitig
    TitleMax = 64, TextMax = 300,
    AutoEndGraceMinutes = 15,        -- nach Ende der geplanten Dauer automatisch schliessen
    RateHours = 3,                   -- so lange nach Beginn darf bewertet werden
    MaxTicketsPerPurchase = 4,
    RefundOnCancel = true,           -- abgesagte Vorstellung: Kartenpreis zurueck aus der Kasse
}

Config.Gage = {
    MinAudience = 3,                 -- zahlende Zuschauer ohne Ensemble, damit eine Gage gezahlt werden darf
    MaxPerPerformer = 2500,
}

Config.Tips = { Max = 2000, CooldownSeconds = 10 }

Config.Boxing = {
    RoundsMin = 1, RoundsMax = 6,
    RoundSeconds = 90,
    BreakSeconds = 30,
    PurseMax = 20000,                -- je Boxer, aus der Kasse des Clubs
    RingGraceSeconds = 5,            -- so lange darf ein Boxer ausserhalb der Seile sein
    KOHealthFraction = 0.2,          -- Gesundheit unter 20 % des Startwerts = K.o. (falls der Server die Gesundheit lesen kann)
    Unarmed = 'WEAPON_UNARMED',
    BetMin = 50, BetMax = 5000, BetMaxPerCid = 10000,
    HouseCutBp = 1000,               -- 10 % des Wetttopfs an den Club (davon Vergnuegungssteuer)
    MaxOpenBouts = 3,
    EloK = 32, EloStart = 1000,
    LadderSize = 20,
}

Config.Blip = { Theater = 'blip_shop_theatre', Boxing = 'blip_ambient_fighting' }
Config.Light = { Enabled = true, Range = 18.0, Intensity = 6.0, Radius = 45.0 }
