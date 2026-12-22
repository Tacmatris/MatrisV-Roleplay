--[[
    rm_convoys :: config.lua
    Wagenzuege (Trecks): Treckbueros, Routen mit Wegpunkten, eigene Wagen (rm_stables) und Begleitreiter, Ereignisse unterwegs,
    Ueberfaelle (Aktivitaetsregel 'convoy_raid'), Hehler fuer gestohlene Fracht. Alle Geldbetraege in Cent.
    Koordinaten, Modelle und Wegpunkte sind Richtwerte und muessen im Spiel abgefahren werden.
]]

Config = {}

Config.UseTarget = 'auto'
Config.Radius = 2.0
Config.Debug = false
Config.Job = 'trail_company'
Config.ConsentTimeoutMs = 20000
Config.BlipSprite = 'blip_ambient_wagon'

Config.Caps = { Lead = 'convoy.lead' }

Config.Items = { Cargo = 'cargo_settler_goods', Wheel = 'provision_wagon_wheel' }

---------------------------------------------------------------------------
-- Treckbueros: desk = Schreibtisch (Planen, Uebersicht), muster = Sammelplatz der Wagen
---------------------------------------------------------------------------
Config.Offices = {
    { id = 'valentine',  label = 'Treckbuero Valentine',  city = 'valentine',  desk = vector3(-273.8, 806.3, 119.4),   muster = vector3(-300.2, 790.4, 118.0),  blip = true },
    { id = 'strawberry', label = 'Treckbuero Strawberry', city = 'strawberry', desk = vector3(-1810.6, -362.4, 164.6), muster = vector3(-1832.0, -381.0, 162.4), blip = true },
    { id = 'blackwater', label = 'Treckbuero Blackwater', city = 'blackwater', desk = vector3(-801.7, -1301.4, 43.6),  muster = vector3(-830.5, -1291.2, 43.1), blip = true },
    { id = 'rhodes',     label = 'Treckbuero Rhodes',     city = 'rhodes',     desk = vector3(1301.4, -1291.0, 75.9),  muster = vector3(1320.6, -1270.3, 76.0), blip = true },
    { id = 'armadillo',  label = 'Treckbuero Armadillo',  city = 'armadillo',  desk = vector3(-3689.5, -2601.8, -13.7), muster = vector3(-3660.4, -2620.7, -14.0), blip = true },
    { id = 'tumbleweed', label = 'Treckbuero Tumbleweed', city = 'tumbleweed', desk = vector3(-5521.3, -2949.2, -1.0), muster = vector3(-5540.8, -2969.6, -2.0), blip = true },
}

---------------------------------------------------------------------------
-- Routen: Wegpunkte in Reihenfolge (der letzte ist der Sammelplatz am Ziel), Mindestdauer, Lohn je Kiste.
-- Bezahlt wird aus der Kasse der Zielstadt (Ersatz: Kasse der Treck-Gesellschaft).
---------------------------------------------------------------------------
Config.Routes = {
    { id = 'heartland_west', label = 'Valentine -> Strawberry', from = 'valentine', to = 'strawberry', minMinutes = 8, perCrate = 320,
      waypoints = { vector3(-520.0, 690.0, 110.0), vector3(-900.0, 520.0, 95.0), vector3(-1300.0, 300.0, 110.0), vector3(-1600.0, -150.0, 150.0) } },
    { id = 'rhodes_valentine', label = 'Rhodes -> Valentine', from = 'rhodes', to = 'valentine', minMinutes = 10, perCrate = 300,
      waypoints = { vector3(1100.0, -1000.0, 70.0), vector3(700.0, -500.0, 75.0), vector3(300.0, 100.0, 100.0), vector3(-50.0, 500.0, 110.0) } },
    { id = 'great_plains', label = 'Blackwater -> Armadillo', from = 'blackwater', to = 'armadillo', minMinutes = 14, perCrate = 380,
      waypoints = { vector3(-1200.0, -1500.0, 60.0), vector3(-1900.0, -1800.0, 70.0), vector3(-2600.0, -2300.0, 45.0), vector3(-3200.0, -2500.0, 10.0) } },
    { id = 'frontier', label = 'Armadillo -> Tumbleweed', from = 'armadillo', to = 'tumbleweed', minMinutes = 9, perCrate = 340,
      waypoints = { vector3(-4100.0, -2700.0, 5.0), vector3(-4700.0, -2850.0, 0.0), vector3(-5200.0, -2900.0, -2.0) } },
}

-- Ladung je Wagenmodell (Kisten). Unbekannte Modelle bekommen Default.
Config.Capacity = { Default = 4, wagon02x = 6, wagon03x = 6, wagon04x = 6, wagon05x = 8, wagon06x = 6, chuckwagon000x = 6, chuckwagon002x = 6,
    supplywagon = 8, cart01 = 3, cart02 = 3, cart03 = 3, cart04 = 3, cart06 = 3, buggy01 = 2, buggy02 = 2, buggy03 = 2 }

Config.Forming = { DepartMin = 2, DepartMax = 20, DepartDefault = 5, TimeoutMinutes = 30, MaxWagons = 8, MaxRiders = 8, MinWagons = 1, MusterRadius = 40.0 }

-- Unterwegs (Server prueft alle TickSeconds)
Config.Trek = {
    TickSeconds = 5, WaypointRadius = 60.0, CohesionRadius = 250.0, StrayGraceSeconds = 90,
    MaxMinutesFactor = 4,           -- Abbruch nach Mindestdauer * Faktor
    MinEscortRatio = 0.5,           -- Begleitreiter muessen mindestens so oft beim Treck gewesen sein
}

Config.Pay = {
    RiderShare = 0.25,              -- Anteil der Begleitreiter (zusaetzlich zum Wagenlohn, gleichmaessig verteilt)
    LeaderBonus = 500, LeaderPerWagon = 100,
    CompanyShare = 0.15,            -- Anteil fuer die Kasse der Treck-Gesellschaft (aus der Zielstadt)
    DailyCap = 50000,               -- hoechstens 500 $ Treck-Lohn je Charakter und Tag
}

Config.Events = {
    EveryMinMinutes = 3, EveryMaxMinutes = 6,
    Weights = { axle = 3, storm = 2, ford = 2, ambush = 2 },
    RepairSeconds = 20, RepairRadius = 5.0, BrokenMinutes = 10,
    StormMinutes = 3, StormCohesionFactor = 0.5,
    FordWarnSeconds = 60, FordEscortRadius = 30.0, FordLoss = 1,
    AmbushPedsMin = 3, AmbushPedsMax = 5, AmbushSeconds = 90, AmbushLoss = 2, AmbushDistance = 70.0,
    AmbushModels = { 'g_m_m_unibanditos_01', 'g_m_m_uniduster_01', 'g_m_m_unibrontegroup_01' },
}

-- Ueberfall: Wagen steht, Raeuber halten [G]; Ladung wird zu gestohlener Siedlerfracht
Config.Raid = {
    Rule = 'convoy_raid', Seconds = 30, Radius = 6.0, ParticipantRadius = 50.0, StopSpeed = 0.6,
    Crates = 2, PlayerCooldownMinutes = 30, Notoriety = 25, AlertLaw = 'law',
}

-- Hehler: kauft gestohlene Siedlerfracht (unter dem Kistenlohn, gedeckelt je Charakter und Tag)
Config.Fence = {
    Enabled = true, Label = 'Hehler am Fluss', coords = vector3(-1418.2, -2329.4, 43.3), Price = 200, DailyCrates = 10,
}

Config.Commands = { Convoy = 'treck' }
Config.Scenarios = { repair = 'WORLD_HUMAN_HAMMER_KNEEL_STAKE', rob = 'WORLD_HUMAN_CROUCH_INSPECT' }
