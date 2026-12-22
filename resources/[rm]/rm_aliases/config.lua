--[[
    rm_aliases :: config.lua
    Geldbetraege in CENT. Kopfgelder werden aus der Staatskasse in eine Treuhand gebucht (keine Geldschoepfung)
    und bei sinkender Ruchlosigkeit dorthin zurueckgebucht.
]]
Config = {}

Config.Debug = false
Config.ConsentTimeoutMs = 20000

Config.Commands = {
    Menu = 'rufzeichen',      -- eigenes Rufzeichen, Ruchlosigkeit, Maske
    Mask = 'maske',           -- Maske auf/ab
    Board = 'fahndungsbuch',  -- Gesetz & Kopfgeldjaeger: bekannte Rufzeichen
    Unmask = 'demaskieren',   -- Gesetz: gefesselter, maskierter Person die Maske abnehmen
    Claim = 'kopfgeld',       -- Kopfgeldjaeger: gefesselte Person in der Dienststelle abliefern
}

Config.Alias = {
    MinLength = 3,
    MaxLength = 28,
    ChangeCooldownDays = 7,   -- Rufzeichen frei waehlbar, Wechsel nur ohne Ruchlosigkeit und Kopfgeld
    Reserved = { 'sheriff', 'marshal', 'admin', 'gesetz', 'richter', 'staat' },
}

Config.Mask = {
    Item = 'kit_bandana',
    -- Wer sich kurz nach einer Tat vor den Augen des Gesetzes demaskiert, ist enttarnt
    WitnessMinutes = 10,
    WitnessRadius = 40.0,
    CheckSeconds = 30,        -- Maske faellt, wenn das Halstuch nicht mehr im Gepaeck ist
}

Config.Notoriety = {
    Max = 1000,
    DecayPerHour = 12,        -- Abbau, sobald 30 Minuten keine neue Tat
    DecayQuietMinutes = 30,
    BoardMin = 50,            -- ab hier im Fahndungsbuch
    Levels = {
        { min = 0, label = 'Unbekannt' },
        { min = 50, label = 'Taugenichts' },
        { min = 150, label = 'Gesetzloser' },
        { min = 350, label = 'Bandit' },
        { min = 600, label = 'Beruechtigt' },
        { min = 850, label = 'Legende des Westens' },
    },
    -- Standardpunkte je Tat (Module koennen eigene Punkte uebergeben, gedeckelt auf MaxPerEvent)
    Kinds = {
        store_robbery = { points = 40, label = 'Ladenueberfall' },
        bank_robbery = { points = 160, label = 'Bankueberfall' },
        turf_war = { points = 25, label = 'Revierkampf' },
        protection = { points = 10, label = 'Schutzgelderpressung' },
        smuggling = { points = 30, label = 'Schmuggel' },
        laundering = { points = 20, label = 'Geldwaesche' },
        shooting = { points = 15, label = 'Schiesserei' },
        homicide = { points = 120, label = 'Totschlag' },
        jailbreak = { points = 90, label = 'Gefangenenbefreiung' },
        other = { points = 10, label = 'Straftat' },
    },
    MaxPerEvent = 250,
    -- Ohne Maske: Tat landet als Fahndung auf der echten Person (rm_law), Stufe = ceil(Punkte / WantedPerLevel)
    WantedPerLevel = 60,
}

Config.Bounty = {
    City = 'state',           -- Treuhand aus dieser Kasse
    MinNotoriety = 150,       -- darunter kein Kopfgeld
    PerPoint = 200,           -- $2 je Punkt
    Max = 500000,             -- hoechstens $5.000 je Rufzeichen
    MinStep = 1000,           -- kleinere Aenderungen warten
    ClaimKeepPercent = 25,    -- Ruchlosigkeit nach Auslieferung (Prozent des alten Werts)
    ClaimProtectMinutes = 90, -- danach erst wieder auslieferbar
    StationRadius = 12.0,
    HandoverRadius = 3.0,
    HunterCaps = { 'bounty.hunt_licensed', 'bounty.capture_alive' },
}

Config.Posters = {
    Item = 'document_wanted_poster',
    Caps = { 'law.wanted_set', 'law.bounty_post', 'law.identify_alias' },
    CooldownSeconds = 60,
}

Config.Board = {
    Caps = { 'law.wanted_set', 'law.identify_alias', 'bounty.hunt_licensed', 'bounty.capture_alive', 'justice.prosecute' },
    Limit = 60,
}

Config.Unmask = { Radius = 2.5, Seconds = 5 }

Config.TickSeconds = 60
