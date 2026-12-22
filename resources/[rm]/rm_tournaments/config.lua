--[[
    rm_tournaments :: config.lua
    Schuetzen- und Reiterverband: Turniere (Reitparcours/Lauf mit Kontrollpunkten, Zielschiessen am Stand), Startgeld-Treuhand,
    Sponsor aus der Verbandskasse, Preisaufteilung, Wetten auf den Sieger, Ranglisten je Disziplin.
    Alle Geldbetraege in Cent. Koordinaten, Modelle und Waffen-Hashes sind Richtwerte und muessen im Spiel geprueft werden.
]]

Config = {}

Config.UseTarget = 'auto'
Config.Radius = 2.0
Config.Debug = false
Config.Job = 'tournament_league'

-- Anschlagbretter (Anmeldung, Wetten, Ranglisten)
Config.Boards = {
    { id = 'valentine', label = 'Verbandsbrett Valentine', city = 'valentine', coords = vector3(-270.50, 789.20, 118.60), blip = true },
    { id = 'saint_denis', label = 'Verbandsbrett Saint Denis', city = 'saint_denis', coords = vector3(2633.10, -1222.40, 53.38), blip = true },
}

Config.Races = {
    {
        id = 'val_ride', label = 'Valentiner Reitparcours', city = 'valentine', mounted = true,
        start = vector3(-215.0, 700.0, 113.0), startRadius = 10.0, maxMinutes = 8, maxSpeed = 30.0,
        checkpoints = {
            { pos = vector3(-160.0, 760.0, 116.0), radius = 9.0 },
            { pos = vector3(-75.0, 820.0, 121.0), radius = 9.0 },
            { pos = vector3(-40.0, 920.0, 128.0), radius = 9.0 },
            { pos = vector3(-140.0, 960.0, 135.0), radius = 9.0 },
            { pos = vector3(-230.0, 860.0, 122.0), radius = 9.0 },
            { pos = vector3(-215.0, 705.0, 113.0), radius = 10.0 },
        },
    },
    {
        id = 'sd_run', label = 'Lauf am Hafen von Saint Denis', city = 'saint_denis', mounted = false,
        start = vector3(2650.0, -1230.0, 53.4), startRadius = 8.0, maxMinutes = 6, maxSpeed = 11.0,
        checkpoints = {
            { pos = vector3(2700.0, -1280.0, 49.6), radius = 6.0 },
            { pos = vector3(2760.0, -1350.0, 46.4), radius = 6.0 },
            { pos = vector3(2690.0, -1420.0, 46.2), radius = 6.0 },
            { pos = vector3(2655.0, -1235.0, 53.4), radius = 7.0 },
        },
    },
}

Config.Ranges = {
    {
        id = 'val_range', label = 'Schiessstand Valentine', city = 'valentine',
        stand = vector3(-330.0, 770.0, 117.0), standRadius = 3.0, spectatorRadius = 40.0,
        model = 'p_target01x', targetRadius = 0.55, minDistance = 12.0,
        slots = {
            vector3(-345.0, 770.0, 117.8), vector3(-348.0, 766.0, 118.0), vector3(-352.0, 773.0, 118.2), vector3(-356.0, 768.0, 118.4),
            vector3(-360.0, 775.0, 118.6), vector3(-363.0, 764.0, 118.8), vector3(-367.0, 771.0, 119.0), vector3(-372.0, 767.0, 119.2),
        },
        targets = 8, targetSeconds = 4, gapSeconds = 2, readySeconds = 6, standGraceSeconds = 15,
        weapons = { 'WEAPON_REVOLVER_CATTLEMAN', 'WEAPON_REVOLVER_SCHOFIELD', 'WEAPON_REVOLVER_DOUBLEACTION', 'WEAPON_PISTOL_VOLCANIC',
            'WEAPON_REPEATER_CARBINE', 'WEAPON_REPEATER_WINCHESTER', 'WEAPON_RIFLE_VARMINT', 'WEAPON_RIFLE_SPRINGFIELD' },
        minHitGapMs = 350,
    },
}

Config.Tournament = {
    LeadMinutesMin = 5, LeadMinutesMax = 1440,
    StartWindowMinutes = 30,          -- so lange nach dem geplanten Beginn darf der Kampfrichter starten, sonst Absage
    FeeMin = 0, FeeMax = 10000,
    EntrantsMin = 2, EntrantsMax = 12,
    SponsorMax = 50000,
    CutBp = 1000,                     -- Verbandsanteil am Topf (davon Vergnuegungssteuer)
    Splits = {
        winner = { label = 'Sieger erhaelt alles', shares = { 100 } },
        podium = { label = 'Treppchen 60/30/10', shares = { 60, 30, 10 } },
        top2 = { label = 'Erster und Zweiter 70/30', shares = { 70, 30 } },
    },
    MaxOpen = 4,
    TitleMax = 48,
    ReviewMinutes = 15,               -- Schiessen: Kampfrichter bestaetigt, sonst automatisch
    CountdownSeconds = 10,
}

Config.Bets = { Min = 50, Max = 5000, MaxPerCid = 10000, HouseCutBp = 1000 }

Config.Rating = { Start = 1000, K = 24 }

Config.Blip = { Board = 'blip_ambient_bounty_target', Checkpoint = 'blip_mp_race_checkpoint' }
Config.Marker = { Enabled = true, Color = { 226, 192, 122, 150 } }
