--[[
    rm_elections :: config.lua
    Aemterwahlen (Standard: Buergermeister von Valentine -> Job mayor_office Rang 1). Betraege in CENT.
    Koordinaten sind Richtwerte und muessen im Spiel geprueft werden.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'
Config.Radius = 2.0
Config.Commands = { Overview = 'wahlen' }

-- Wahlausschuss (Job-Creator). Mitglieder duerfen nicht kandidieren.
Config.Board = { Job = 'election_board', SuperviseCap = 'election.supervise', CountCap = 'election.count', RunCap = 'election.run' }

-- Aemter. job/grade = Amt im Job-Creator; bisherige Amtsinhaber (gleicher Job, Rang >= grade) verlieren das Amt beim Wechsel.
-- Weitere Staedte brauchen einen eigenen Job (z. B. mayor_rhodes), da Gehalt und Rechte am Job haengen.
Config.Offices = {
    mayor_valentine = {
        label = 'Buergermeisterwahl Valentine', title = 'Buergermeister von Valentine', city = 'valentine',
        job = 'mayor_office', grade = 1, termDays = 28,
        stations = {
            { id = 'valentine_hall', label = 'Wahllokal Valentine (Amtsstube)', coords = vector3(-273.5, 809.2, 119.4) },
        },
        boards = {
            { id = 'valentine_main',    label = 'Anschlagtafel Hauptstrasse', coords = vector3(-292.0, 787.0, 118.6) },
            { id = 'valentine_saloon',  label = 'Anschlagtafel am Saloon',    coords = vector3(-313.0, 803.0, 118.9) },
        },
    },
}

Config.Schedule = {
    NominationHours = 48,
    CampaignHours = 48,
    VotingHours = 24,
    RunoffHours = 24,
    AutoCountHours = 12,      -- zaehlt der Ausschuss nicht, zaehlt der Server automatisch
    AutoSchedule = true,      -- neue Wahl, wenn die Amtszeit in Kuerze endet oder das Amt frei ist
    RetryHours = 24,          -- nach gescheiterter Wahl
}

Config.Candidate = {
    Deposit = 5000,           -- Kaution
    RefundBp = 1000,          -- Rueckzahlung ab 10 % der Stimmen
    Supporters = 3,           -- Unterstuetzungsunterschriften (je Buerger nur eine je Wahl)
    MinPlaytime = 600,        -- Minuten
    MaxCandidates = 8,
    RequireRunCap = false,    -- true: Kandidatur nur mit Recht election.run
    RequireId = true,         -- gueltige Ausweispapiere (rm_civil_licenses 'id')
    SloganMax = 60,
    PlatformMax = 600,
}

Config.Voter = {
    MinPlaytime = 120,
    RequireId = true,
    RequireSupervisor = false,    -- true: ein Wahlhelfer im Dienst muss im Wahllokal sein
    SupervisorRadius = 25.0,
}

Config.Campaign = {
    MinDonation = 100,
    MaxDonationPerDonor = 20000,
    MaxFund = 200000,
    PosterCost = 500,             -- aus der Wahlkampfkasse; Restmittel gehen nach der Wahl an die Stadtkasse
}

Config.Count = {
    MinVotes = 3,                 -- darunter ist die Wahl ungueltig
    Uncontested = 'appoint',      -- 'appoint': einziger Kandidat ist gewaehlt | 'vote': trotzdem abstimmen
    TieRunoff = true,             -- Gleichstand -> Stichwahl; Gleichstand in der Stichwahl -> Los
}

Config.Certificate = { Item = 'document_office_certificate' }
Config.Blip = { Station = 'blip_post_office', ShowStations = true }
