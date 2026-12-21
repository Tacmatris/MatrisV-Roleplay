--[[
    rm_vet_breeding :: config.lua
    Tierarzt & Pferdezucht. Pferde kommen aus rm_stables, Hunde aus rm_companions (optional).

    Rechte NUR ueber Capabilities aus rm_job_creator (Preset 'vet'):
      vet.treat           Tiere untersuchen und behandeln, Hengste legen
      vet.bill            Tierarztrechnung stellen (max_amount = Hoechstbetrag)
      vet.breed_certify   Deckakt beurkunden (Deckschein), nie fuer eigene Tiere (self_approval)
    Geld in Cent. Koordinaten sind Richtwerte.
]]

Config = {}

Config.UseTarget = 'auto'
Config.InteractRadius = 2.0
Config.ConsentTimeoutMs = 20000
Config.Debug = false

Config.Job = 'vet'
Config.Commands = { Examine = 'untersuchen' }
Config.Blips = { clinic = 'blip_shop_doctor' }

---------------------------------------------------------------------------
-- Praxen (stable = Stall aus rm_stables fuer Fohlen und Stall-Patienten)
---------------------------------------------------------------------------
Config.Clinics = {
    valentine = { label = 'Tierarztpraxis Valentine', city = 'valentine', stable = 'valentine', coords = vector3(-357.90, 776.40, 116.20) },
    saint_denis = { label = 'Tierklinik Saint Denis', city = 'saint_denis', stable = 'saint_denis', coords = vector3(2497.60, -1440.20, 46.30) },
    blackwater = { label = 'Tierarztpraxis Blackwater', city = 'blackwater', stable = 'blackwater', coords = vector3(-866.20, -1374.80, 43.60) },
    strawberry = { label = 'Landtierarzt Strawberry', city = 'strawberry', stable = 'strawberry', coords = vector3(-1808.40, -556.30, 156.00) },
}
Config.PracticeRadius = 25.0      -- "in der Praxis/am Stall" fuer Beurkundung und Stall-Patienten
Config.TreatRadius = 3.5          -- Tierarzt <-> Tier

---------------------------------------------------------------------------
-- Behandlungen je Tierart und Leiden: Item wird verbraucht, Dauer in Sekunden
---------------------------------------------------------------------------
Config.Treatments = {
    horse = {
        knocked_out = { item = 'tonic_horse_reviver', seconds = 8, label = 'Wiederbeleben' },
        lame = { item = 'vet_bandage', seconds = 12, label = 'Bein bandagieren' },
        colic = { item = 'tonic_horse_medicine', seconds = 10, label = 'Kolik behandeln' },
        worms = { item = 'vet_dewormer', seconds = 8, label = 'Entwurmen' },
        infection = { item = 'vet_antiseptic', seconds = 10, label = 'Wunde desinfizieren' },
    },
    dog = {
        knocked_out = { item = 'tonic_dog_medicine', seconds = 8, label = 'Wiederbeleben' },
        sick = { item = 'tonic_dog_medicine', seconds = 8, label = 'Medizin geben' },
        worms = { item = 'vet_dewormer', seconds = 8, label = 'Entwurmen' },
        infection = { item = 'vet_antiseptic', seconds = 8, label = 'Wunde desinfizieren' },
    },
}
Config.AilmentLabels = {
    knocked_out = 'Niedergestreckt', lame = 'Lahmt', colic = 'Kolik', worms = 'Wurmbefall', infection = 'Entzuendung', sick = 'Krank',
}
Config.GeldSeconds = 20           -- Hengst legen (nur in der Praxis, Besitzer stimmt zu)

---------------------------------------------------------------------------
-- Rechnungen
---------------------------------------------------------------------------
Config.Bills = { Min = 100, Max = 50000, MaxOpenPerOwner = 5 }

---------------------------------------------------------------------------
-- NPC-Tierarzt in den Praxen (nur wenn kein Tierarzt im Dienst ist)
---------------------------------------------------------------------------
Config.NpcVet = {
    Enabled = true,
    OnlyWithoutVets = true,
    FeePerAilment = 2500,          -- geht an die Stadtkasse
    Seconds = 25,
    NearRadius = 15.0,             -- ausgegebenes Tier muss so nah an der Praxis stehen
}

---------------------------------------------------------------------------
-- Zucht
---------------------------------------------------------------------------
Config.Breeding = {
    CertifyFee = 3000,             -- zahlt die Stuten-Seite an die Praxis (Job-Kasse)
    MaxStudFee = 200000,           -- Deckgeld (Stuten- an Hengst-Seite), abzgl. Handelsabgabe
    TaxKind = 'trade',
    PairRadius = 8.0,              -- Stute und Hengst nebeneinander
    GestationHours = 48,
    MareCooldownDays = 5,          -- nach dem Abfohlen
    StallionCooldownHours = 24,
    Mutation = 6,                  -- +/- je Wert beim Vererben
    MaxAboveBase = 20,             -- Zucht kann Werte hoechstens so weit ueber die Rassen-Grundwerte heben
    ClaimLateDays = 7,             -- spaeter nicht abgeholte Fohlen bleiben (kein Verfall), Hinweis an den Besitzer
    CertItem = 'document_breeding_cert',
    SameBreedOnly = false,         -- true = nur gleiche Rasse
}

--- Szenarien waehrend zeitgesteuerter Taetigkeiten (Richtwerte)
Config.Scenarios = { treat = 'WORLD_HUMAN_CROUCH_INSPECT', wait = 'WORLD_HUMAN_STAND_WAITING' }
