--[[
    rm_job_creator :: config.lua
]]
Config = {}

Config.Debug = false
Config.AdminAce = 'rm.jobcreator'          -- zusaetzlich zu rm.admin
Config.SeedPresetsOnFirstStart = true       -- legt Presets/Departments/Zonen an, wenn rm_jobs leer ist
Config.SeedLatePresets = true               -- Presets spaeterer Etappen (PresetLateSeed) einmalig nachtragen
Config.MirrorFrameworkJob = true            -- aktiven Job in VORP/RSG spiegeln: ox_inventory-Gruppen (Shops, Polizei) folgen so dem Job-Creator
                                            -- Achtung VORP: Wer hier keinen Beruf hat, steht danach auch in VORP auf "unemployed".
                                            -- Alte VORP-Jobs vorher uebernehmen: Konsole "rmvorpjobs" (Vorschau), dann "rmvorpjobs import".

-- Zuordnung alter VORP-Jobnamen zu Berufen des Job-Creators (fuer rmvorpjobs).
-- Wert: Berufsschluessel ('sheriff'), { job = 'sheriff', grade = 0 } fuer einen festen Rang, false = auslassen.
-- Nicht eingetragene VORP-Jobs gehen an einen gleichnamigen Beruf, sonst nennt die Vorschau sie "ohne Ziel".
-- Vorbelegt mit den Jobnamen aus den Vorlagen der offiziellen VORP-Skripte (vorp_paycheck, vorp_billing, vorp_police).
Config.VorpJobMap = {
    ValSheriff = 'sheriff', RhoSheriff = 'sheriff', BWSheriff = 'sheriff', SDSheriff = 'sheriff',
    StrSheriff = 'sheriff', ArmSheriff = 'sheriff', BwPolice = 'sheriff', SdPolice = 'sheriff', Police = 'sheriff',
    Doctor = 'doctor', headdoctor = { job = 'doctor', grade = 3 },  -- Chefarzt
    shaman = false, Shaman = false,
}

Config.MaxJobsPerCharacter = 3
Config.DefaultMatrixRule = 'allow_offduty'  -- 'allow' | 'allow_offduty' | 'deny'

-- Fraktionspaar-Regeln (Doppeljob-Matrix, Standard). Job-Paar-Regeln in der DB haben Vorrang.
Config.FactionMatrix = {
    { 'law', 'criminal', 'deny' },
    { 'justice', 'criminal', 'deny' },
    { 'government', 'criminal', 'deny' },
    { 'law', 'law', 'allow_offduty' },
    { 'law', 'justice', 'deny' },
}

Config.Commands = {
    MyJobs = 'beruf',
    Duty = 'dienst',
    Signoffs = 'gegenzeichnen',
    Admin = 'jobadmin',
    Boss = 'leitung',
}

Config.Duty = {
    ToggleCooldownMs = 15000,
    DutyZoneCheck = true,                    -- Dienstbeginn nur in dutyZones (falls definiert)
}

Config.Payroll = {
    IntervalMinutes = 10,                    -- Auszahlung pro Intervall anteilig (Gehalt ist pro Stunde)
    AfkTicks = 2,                            -- so viele Intervalle ohne Bewegung = keine Zahlung
    AfkDistance = 2.0,
    MintSourceAllowed = true,                -- Quelle 'mint' (Geld aus dem Nichts) erlaubt
}

Config.Hire = {
    MaxDistance = 5.0,
    OfferTimeoutSec = 60,
}

Config.Delegation = {
    MaxMinutes = 240,
    MaxActivePerDelegator = 5,
}

Config.Signoff = {
    ExpireSeconds = 300,
    TokenTTLSeconds = 90,
}

Config.SkillCheck = {
    Difficulty = {
        easy   = { keys = 3, windowMs = 2200 },
        medium = { keys = 5, windowMs = 1600 },
        hard   = { keys = 7, windowMs = 1100 },
    },
    MinHumanMsPerKey = 140,                  -- schneller als das = Bot/Exploit
    Keys = { 'W', 'A', 'S', 'D', 'E', 'Q' },
}

Config.Obligations = {
    CheckIntervalMinutes = 30,               -- Pruefung von Quoten, Vertraegen, Fristen
    SuspiciousUsesPerHour = 40,              -- Capability-Missbrauch -> Audit-Flag
}

Config.Escalation = {
    DefaultDecayMinutes = 60,
}

-- Standard-Zonen (Richtwerte! Koordinaten bei Bedarf in-game per Admin-UI "Zone hier anlegen" neu setzen)
-- Zonen-Schluessel 'region:<key>' referenzieren automatisch die Bundesstaaten aus rm_core_bridge.
Config.DefaultZones = {
    { key = 'valentine',   label = 'Valentine',     type = 'circle', center = { x = -297.0, y = 791.0, z = 118.0 }, radius = 260.0 },
    { key = 'rhodes',      label = 'Rhodes',        type = 'circle', center = { x = 1297.0, y = -1278.0, z = 75.0 }, radius = 260.0 },
    { key = 'saint_denis', label = 'Saint Denis',   type = 'circle', center = { x = 2632.0, y = -1312.0, z = 52.0 }, radius = 520.0 },
    { key = 'blackwater',  label = 'Blackwater',    type = 'circle', center = { x = -813.0, y = -1324.0, z = 43.0 }, radius = 300.0 },
    { key = 'strawberry',  label = 'Strawberry',    type = 'circle', center = { x = -1791.0, y = -386.0, z = 160.0 }, radius = 200.0 },
    { key = 'annesburg',   label = 'Annesburg',     type = 'circle', center = { x = 2930.0, y = 1300.0, z = 44.0 }, radius = 230.0 },
    { key = 'armadillo',   label = 'Armadillo',     type = 'circle', center = { x = -3685.0, y = -2623.0, z = -14.0 }, radius = 230.0 },
    { key = 'tumbleweed',  label = 'Tumbleweed',    type = 'circle', center = { x = -5512.0, y = -2952.0, z = -2.0 }, radius = 230.0 },
    { key = 'van_horn',    label = 'Van Horn',      type = 'circle', center = { x = 2985.0, y = 570.0, z = 44.0 }, radius = 200.0 },
    { key = 'saint_denis_port', label = 'Hafen Saint Denis', type = 'circle', center = { x = 2780.0, y = -1480.0, z = 44.0 }, radius = 150.0 },
    { key = 'van_horn_port', label = 'Hafen Van Horn', type = 'circle', center = { x = 3030.0, y = 500.0, z = 41.0 }, radius = 120.0 },
}
