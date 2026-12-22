--[[
    rm_fair_circus :: config.lua
    Wandernder Jahrmarkt mit Zirkus-Manege. Der Jahrmarkt steht eine Zeit an einem Ort und zieht dann weiter.
    Alle Geldbetraege in Cent. Koordinaten, Modelle und Versaetze sind Richtwerte und muessen im Spiel geprueft werden.
]]

Config = {}

Config.UseTarget = 'auto'
Config.Radius = 2.2
Config.Debug = false
Config.Job = 'traveling_fair'
Config.ConsentTimeoutMs = 15000

Config.Items = { Lot = 'document_tombola_lot' }

-- Standorte in Reihenfolge der Reise (center = Mitte des Platzes)
Config.Sites = {
    { id = 'valentine', label = 'Weide vor Valentine', city = 'valentine', center = vector3(-205.0, 690.0, 113.0), heading = 0.0 },
    { id = 'emerald', label = 'Feld bei Emerald Ranch', city = 'valentine', center = vector3(1405.0, 285.0, 88.5), heading = 90.0 },
    { id = 'rhodes', label = 'Anger von Rhodes', city = 'rhodes', center = vector3(1290.0, -1250.0, 80.0), heading = 180.0 },
    { id = 'blackwater', label = 'Ufer bei Blackwater', city = 'blackwater', center = vector3(-760.0, -1330.0, 43.5), heading = 270.0 },
    { id = 'strawberry', label = 'Lichtung bei Strawberry', city = 'strawberry', center = vector3(-1760.0, -420.0, 155.0), heading = 0.0 },
}

-- Buden relativ zur Platzmitte (vor Drehung um site.heading)
Config.Points = {
    gate     = { offset = vector3(0.0, -16.0, 0.0), label = 'Kasse am Tor', icon = 'fa-solid fa-ticket' },
    gallery  = { offset = vector3(-9.0, -5.0, 0.0), label = 'Schiessbude', icon = 'fa-solid fa-bullseye' },
    strength = { offset = vector3(9.0, -5.0, 0.0), label = 'Hau den Lukas', icon = 'fa-solid fa-hammer' },
    fortune  = { offset = vector3(-11.0, 6.0, 0.0), label = 'Wahrsagerin', icon = 'fa-solid fa-eye' },
    prizes   = { offset = vector3(11.0, 6.0, 0.0), label = 'Preisbude', icon = 'fa-solid fa-gift' },
    tombola  = { offset = vector3(0.0, -9.0, 0.0), label = 'Tombola', icon = 'fa-solid fa-ticket-simple' },
    ring     = { offset = vector3(0.0, 12.0, 0.0), label = 'Manege', icon = 'fa-solid fa-hat-cowboy' },
}
Config.RingRadius = 12.0
Config.SiteRadius = 45.0     -- Platzgroesse (Spiele nur auf dem Platz)

-- Aufbauten, nur lokal und nur in der Naehe (Modelle werden vor dem Laden geprueft)
Config.Props = {
    Radius = 120.0,
    List = {
        { model = 'p_tent_circus01x', offset = vector3(0.0, 14.0, 0.0), heading = 0.0 },
        { model = 'p_ambtentscrub01b', offset = vector3(-11.0, 7.0, 0.0), heading = 90.0 },
        { model = 'p_ambtentscrub01b', offset = vector3(11.0, 7.0, 0.0), heading = 270.0 },
        { model = 'p_wagon01x', offset = vector3(-16.0, -10.0, 0.0), heading = 30.0 },
        { model = 'p_wagon01x', offset = vector3(16.0, -10.0, 0.0), heading = 330.0 },
        { model = 'p_bunting01x', offset = vector3(0.0, -16.0, 2.5), heading = 0.0 },
        { model = 'p_shootinggallery01x', offset = vector3(-9.0, -6.5, 0.0), heading = 0.0 },
        { model = 'p_strengthtest01x', offset = vector3(9.0, -6.5, 0.0), heading = 0.0 },
    },
}

Config.Stay = {
    Hours = 72,                  -- Aufenthalt je Ort (Echtzeit)
    MinHours = 12,               -- frueher weiterziehen (fair.manage) erst nach dieser Zeit
}

Config.Pass = { Price = 100 }   -- Tagespass am Tor

Config.Games = {
    MaxPointsPerDay = 300,
    Gallery = {
        Fee = 50,
        Width = 1000, Height = 400,
        DurationMs = 20000,
        Targets = 9,
        Lanes = { 90, 200, 310 },     -- y je Bahn
        LaneValues = { 3, 2, 1 },     -- Punkte je Bahn (oben schnell und klein)
        Radius = 30,
        SpeedMin = 0.10, SpeedMax = 0.32,   -- Einheiten je ms
        LifeMinMs = 4000, LifeMaxMs = 9000,
        MaxShots = 12,
        MinShotGapMs = 150,
    },
    Strength = {
        Fee = 50,
        WindowMs = 8000,
        PeriodMinMs = 900, PeriodMaxMs = 1500,
        Bands = { { min = 97, points = 30, label = 'Die Glocke laeutet!' }, { min = 85, points = 15, label = 'Beinahe!' },
            { min = 65, points = 8, label = 'Kraeftig.' }, { min = 40, points = 3, label = 'Na ja.' }, { min = 0, points = 0, label = 'Mehr Fruehstueck!' } },
    },
    Tolerance = { LateMs = 8000, ClockMs = 1500 },   -- Abgabe spaetestens Spielzeit + 8 s; Serverzeit darf 1,5 s hinter den Zeitstempeln liegen
    Fortune = {
        Fee = 100,
        Sayings = {
            'Ein Fremder mit Sporen bringt Euch Glueck - oder Schulden.',
            'Hinter dem naechsten Huegel wartet, was Ihr am wenigsten erwartet.',
            'Euer Pferd weiss mehr, als es sagt. Hoert auf es.',
            'Ein Brief wird kommen. Lest ihn zweimal.',
            'Gold glaenzt, doch Kupfer ernaehrt. Waehlt weise.',
            'Wer heute teilt, isst morgen nicht allein.',
            'Meidet Wasser an einem Dienstag.',
            'Ein alter Freund schuldet Euch noch etwas.',
            'Die Karten sind gnaedig. Die Sterne sind es nicht.',
            'Ihr werdet lachen, bevor die Woche endet.',
        },
    },
}

Config.Prizes = {
    { item = 'collectible_fair_ribbon', cost = 40 },
    { item = 'collectible_fair_doll', cost = 120 },
    { item = 'collectible_tin_star', cost = 250 },
}

Config.Tombola = {
    Price = 100,
    MaxPerCid = 20,
    MaxLots = 500,
    FairShareBp = 2000,          -- 20 % des Topfs an den Jahrmarkt (davon Vergnuegungssteuer)
    MaxPerPurchase = 10,
}

Config.Perform = {
    MinMinutes = 5, MaxMinutes = 20,
    SampleSeconds = 30,
    MinAudience = 2,             -- fremde Zuschauer (keine Mitglieder des Jahrmarkts)
    PerGuest = 150, PremiumMax = 1500,
    CooldownMinutes = 60,
    TipMax = 2000, TipCooldownSeconds = 10,
}

Config.Blip = { Sprite = 'blip_mp_travelling_saleswoman' }
