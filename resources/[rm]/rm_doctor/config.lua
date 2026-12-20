--[[
    rm_doctor :: config.lua
    Doktor & Medizin. Rechte ausschliesslich ueber Capabilities des Job-Creators (medical.*).
    Geld in CENT. Koordinaten sind Richtwerte - bitte im Spiel pruefen.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'                 -- 'auto' | true | false
Config.ActionDistance = 2.5
Config.ConsentTimeoutMs = 20000
Config.SessionSeconds = 300               -- nach einer Untersuchung (mit Zustimmung) darf X s behandelt werden

-- Fraktion/Job-Gruppe, an die Notrufe gehen und die fuer den NPC-Arzt gezaehlt wird (Job-Creator)
Config.MedicalRecipients = 'medical'

Config.Call = { Command = 'arzt', Cooldown = 120000, Sprite = 'blip_shop_doctor' }
Config.Commands = { Chart = 'patient', Self = 'verletzungen', Bills = 'arztrechnung' }

---------------------------------------------------------------------------
-- Verletzungen
---------------------------------------------------------------------------
Config.Injury = {
    MaxActive = 8,
    MaxSeverity = 3,
    MinDelta = 15,                         -- kleinere Schaeden erzeugen keine Verletzung
    ReportRate = { Limit = 6, WindowMs = 60000 },
    Labels = {
        bleeding = 'Blutung', gunshot = 'Schusswunde', fracture = 'Knochenbruch',
        burn = 'Verbrennung', poison = 'Vergiftung', illness = 'Krankheit',
    },
    SeverityLabels = { 'leicht', 'mittel', 'schwer' },
    -- Hinweis des Clients -> Verletzungen. steps = Schadensschwellen fuer Schwere 1/2/3
    Hints = {
        gun    = { { kind = 'gunshot', steps = { 20, 45, 80 } }, { kind = 'bleeding', steps = { 25, 60, 100 } } },
        melee  = { { kind = 'bleeding', steps = { 30, 70, 120 } } },
        fall   = { { kind = 'fracture', steps = { 30, 60, 100 } } },
        fire   = { { kind = 'burn', steps = { 20, 50, 90 } } },
        animal = { { kind = 'bleeding', steps = { 20, 50, 90 } } },
        other  = { { kind = 'bleeding', steps = { 40, 80, 120 } } },
    },
    Bones = { head = true, torso = true, arm = true, leg = true, body = true },
    -- Auswirkungen am Client (nur Darstellung; Heilung entscheidet der Server)
    Effects = {
        bleeding = { DrainPerSeverity = 1, IntervalMs = 10000, MinHealth = 20 },
        poison   = { DrainPerSeverity = 1, IntervalMs = 15000, MinHealth = 20 },
        fracture = { NoSprintFrom = 2 },
        illness  = { BlurFrom = 2, IntervalMs = 60000 },
    },
}

---------------------------------------------------------------------------
-- Behandlungen je Verletzung (erste Stufe mit severity <= maxSeverity gilt)
-- items = verbraucht, tools = muessen dabei sein. clinic = nur in einer Praxis.
---------------------------------------------------------------------------
Config.Treatments = {
    bleeding = {
        { maxSeverity = 2, cap = 'medical.treat', items = { { 'consumable_bandage', 1 } }, tools = { 'kit_medical_bag' }, seconds = 6, heal = 25 },
        { maxSeverity = 3, cap = 'medical.surgery', items = { { 'kit_sewing', 1 }, { 'consumable_bandage', 1 } },
          tools = { 'kit_medical_bag', 'kit_scalpel' }, seconds = 12, heal = 40, clinic = true },
    },
    gunshot = {
        { maxSeverity = 1, cap = 'medical.treat', items = { { 'consumable_bandage', 1 } }, tools = { 'kit_medical_bag' }, seconds = 8, heal = 20 },
        { maxSeverity = 3, cap = 'medical.surgery', items = { { 'kit_sewing', 1 }, { 'consumable_bandage', 1 } },
          tools = { 'kit_medical_bag', 'kit_scalpel' }, seconds = 18, heal = 60, clinic = true },
    },
    fracture = {
        { maxSeverity = 2, cap = 'medical.treat', items = { { 'consumable_bandage', 2 } }, tools = { 'kit_medical_bag' }, seconds = 10, heal = 15 },
        { maxSeverity = 3, cap = 'medical.surgery', items = { { 'consumable_bandage', 2 }, { 'kit_sewing', 1 } },
          tools = { 'kit_medical_bag', 'kit_scalpel' }, seconds = 16, heal = 30, clinic = true },
    },
    burn = { { maxSeverity = 3, cap = 'medical.treat', items = { { 'consumable_ointment', 1 } }, tools = { 'kit_medical_bag' }, seconds = 6, heal = 20 } },
    poison = { { maxSeverity = 3, cap = 'medical.treat', items = { { 'tonic_antidote', 1 } }, tools = { 'kit_medical_bag' }, seconds = 5, heal = 15 } },
    illness = { { maxSeverity = 3, cap = 'medical.treat', items = { { 'tonic_health_cure', 1 } }, tools = { 'kit_stethoscope' }, seconds = 6, heal = 10 } },
}
Config.TreatTolerance = 1.0               -- Bewegungsspielraum waehrend der Behandlung (m)

-- Selbstversorgung (ox_inventory "usingItem"): leichte Verletzungen heilen mit dem passenden Mittel
Config.SelfCare = {
    consumable_bandage = { bleeding = 1 },
    consumable_bandage_herbal = { bleeding = 1 },
    consumable_ointment = { burn = 1 },
    tonic_antidote = { poison = 2 },
    tonic_health_cure = { illness = 1 },
}

Config.Revive = { Item = 'consumable_smelling_salts', Tool = 'kit_medical_bag', Seconds = 10, Heal = 0 }

-- NPC-Arzt am Schalter, wenn kein Mediziner im Dienst ist (Gebuehr -> Stadtkasse)
Config.NpcDoctor = {
    Enabled = true, OnlyIfNoneOnDuty = true,
    BaseFee = 500, PerSeverity = 300, MaxFee = 6000,
    Seconds = 8, Cooldown = 300000,
}

Config.Bills = { Min = 100, Max = 50000, MaxOpenPerPatient = 5, ReceiptItem = 'document_receipt' }

-- Dokumente (alle als ox-Item document_medical_note, Typ im Siegel)
Config.Prescription = {
    Item = 'document_medical_note', Type = 'prescription', ValidDays = 7, MaxOpenPerPatient = 3,
    Items = { tonic_laudanum = 3, tonic_morphine = 2 },     -- rezeptpflichtig: Item = Hoechstmenge je Rezept
}
Config.Certificate = { Item = 'document_medical_note', Type = 'health_certificate', ValidDays = 30 }
Config.DeathCertificate = { Item = 'document_medical_note', Type = 'death_certificate', WindowMinutes = 180 }
Config.Autopsy = { Item = 'document_medical_note', Type = 'autopsy_report', WindowMinutes = 60 }

Config.Quarantine = { MaxMinutes = 60, EscapeRadius = 12.0, CheckIntervalMs = 5000 }

---------------------------------------------------------------------------
-- Todesursachen (serverseitig aus der Waffe der Todesursache)
---------------------------------------------------------------------------
Config.CauseRules = {
    { pattern = '^WEAPON_REVOLVER', cause = 'gunshot' }, { pattern = '^WEAPON_PISTOL', cause = 'gunshot' },
    { pattern = '^WEAPON_REPEATER', cause = 'gunshot' }, { pattern = '^WEAPON_RIFLE', cause = 'gunshot' },
    { pattern = '^WEAPON_SHOTGUN', cause = 'gunshot' }, { pattern = '^WEAPON_SNIPERRIFLE', cause = 'gunshot' },
    { pattern = '^WEAPON_BOW', cause = 'arrow' },
    { pattern = '^WEAPON_MELEE', cause = 'melee' }, { pattern = '^WEAPON_UNARMED', cause = 'melee' },
    { pattern = '^WEAPON_THROWN_TOMAHAWK', cause = 'melee' }, { pattern = '^WEAPON_THROWN_THROWING_KNIVES', cause = 'melee' },
    { pattern = '^WEAPON_THROWN_DYNAMITE', cause = 'explosion' }, { pattern = '^WEAPON_THROWN_MOLOTOV', cause = 'fire' },
    { pattern = '^WEAPON_EXPLOSION', cause = 'explosion' }, { pattern = '^WEAPON_FIRE', cause = 'fire' },
    { pattern = '^WEAPON_FALL', cause = 'fall' }, { pattern = '^WEAPON_DROWNING', cause = 'drowning' },
    { pattern = '^WEAPON_ANIMAL', cause = 'animal' }, { pattern = '^WEAPON_BEAR', cause = 'animal' },
    { pattern = '^WEAPON_WOLF', cause = 'animal' }, { pattern = '^WEAPON_COUGAR', cause = 'animal' },
    { pattern = '^WEAPON_ALLIGATOR', cause = 'animal' }, { pattern = '^WEAPON_RUN_OVER', cause = 'trampled' },
}
-- Ursachen ohne ox-Item (werden zusaetzlich zu den ox-Waffen gehasht)
Config.ExtraCauseNames = {
    'WEAPON_UNARMED', 'WEAPON_FALL', 'WEAPON_DROWNING', 'WEAPON_ANIMAL', 'WEAPON_BEAR', 'WEAPON_WOLF', 'WEAPON_COUGAR',
    'WEAPON_ALLIGATOR', 'WEAPON_EXPLOSION', 'WEAPON_FIRE', 'WEAPON_RUN_OVER_BY_CAR',
}
Config.CauseLabels = {
    gunshot = 'Schussverletzung', arrow = 'Pfeilverletzung', melee = 'Stich- oder Schlagverletzung', explosion = 'Explosion',
    fire = 'Verbrennung', fall = 'Sturz', drowning = 'Ertrinken', animal = 'Tierangriff', trampled = 'Ueberrollt / Niedergetrampelt',
    unknown = 'ungeklaert',
}
Config.KillerLabels = { player = 'Fremdeinwirkung (Person)', npc = 'Fremdeinwirkung (Unbekannter)', animal = 'Tier', self = 'Selbst / Unfall', unknown = 'ungeklaert' }

---------------------------------------------------------------------------
-- Praxen
---------------------------------------------------------------------------
Config.Clinics = {
    valentine = {
        label = 'Arztpraxis Valentine', job = 'doctor', city = 'valentine',
        desk = vector3(-287.40, 806.90, 119.40),
        beds = { vector3(-286.80, 812.30, 119.40), vector3(-288.60, 812.90, 119.40) },
        storage = vector3(-285.50, 809.60, 119.40),
        quarantine = vector3(-290.20, 813.80, 119.40),
        release = vector3(-289.90, 804.40, 119.40),
        blip = true,
    },
    saint_denis = {
        label = 'Klinik Saint Denis', job = 'doctor', city = 'saint_denis',
        desk = vector3(2721.30, -1233.40, 50.40),
        beds = { vector3(2723.10, -1230.90, 50.40), vector3(2724.60, -1232.20, 50.40) },
        storage = vector3(2720.20, -1229.90, 50.40),
        quarantine = vector3(2726.30, -1228.40, 50.40),
        release = vector3(2719.00, -1236.80, 50.40),
        blip = true,
    },
    strawberry = {
        label = 'Landarzt Strawberry', job = 'doctor', city = 'strawberry',
        desk = vector3(-1803.20, -431.00, 158.80),
        beds = { vector3(-1806.00, -428.90, 158.80) },
        storage = vector3(-1804.60, -429.40, 158.80),
        quarantine = vector3(-1807.40, -427.60, 158.80),
        release = vector3(-1800.60, -433.90, 158.80),
        blip = true,
    },
}
Config.ClinicRadius = 8.0                 -- "in der Praxis" (Operationen, Quarantaene)
Config.DeskRadius = 2.0
Config.BlipSprite = 'blip_shop_doctor'

-- Respawn (Framework) gilt nur, wenn der Spieler mindestens so weit vom Sterbeort entfernt wieder auftaucht
-- -> erst dann heilen die Verletzungen (kein "Tod als Heilung" am selben Ort)
Config.RespawnDistance = 40.0
-- State-Bag-Schluessel, die Frameworks fuer "tot / bewusstlos" setzen (Client-Erkennung)
Config.DeadStateKeys = { 'isDead', 'IsDead', 'dead' }

-- Knochen-IDs (GetPedLastDamageBone) -> Koerperteil. Richtwerte fuer RDR3 - bitte im Spiel pruefen;
-- unbekannte IDs zaehlen als 'body' (beeinflusst nur die Anzeige und das Zusammenfassen von Verletzungen).
Config.BoneGroups = {
    head  = { 21030, 14283, 14284, 14285 },
    torso = { 14410, 14411, 14412, 14413, 14414, 14415, 56200 },
    arm   = { 37873, 46065, 53675, 54187, 34606, 22798 },
    leg   = { 65478, 6884, 55120, 43312, 45454, 33646 },
}
