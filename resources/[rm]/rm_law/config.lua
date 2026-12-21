--[[
    rm_law :: config.lua
    Sheriff & Marshal. Rechte kommen ausschliesslich aus dem Job-Creator (law.*), nie aus Job-Namen.
    Geld in CENT. Koordinaten sind Richtwerte - bitte im Spiel pruefen und an Map/MLOs anpassen.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'                -- 'auto' | true | false (Spieler-Optionen ueber ox_target)

Config.ActionDistance = 2.5              -- Abstand Beamter <-> Ziel fuer Fesseln, Durchsuchen ...
Config.ConsentTimeoutMs = 20000          -- Zustimmungs-Abfrage beim Buerger

Config.Cuff = {
    Item = 'kit_handcuffs',              -- Beamter braucht Handschellen
    KeyItem = 'kit_handcuff_key',        -- Loesen ohne Recht nur mit Schluessel
    Cooldown = 3000,
    -- Gesperrte Steuerungen solange gefesselt (RedM-Control-Hashes)
    DisabledControls = {
        0x07CE1E61, -- INPUT_ATTACK
        0xF84FA74F, -- INPUT_AIM
        0xB2F377E8, -- INPUT_MELEE_ATTACK
        0xD9D0E1C0, -- INPUT_JUMP
        0x8FFC75D6, -- INPUT_SPRINT
        0xCEFD9220, -- INPUT_ENTER (aufsteigen)
        0xAC4BD4F1, -- INPUT_OPEN_WHEEL_MENU
        0xFD0F0C2C, -- INPUT_NEXT_WEAPON
        0xCC1075A7, -- INPUT_PREV_WEAPON
        0xDE794E3E, -- INPUT_COVER
        0xC1989F95, -- INPUT_OPEN_SATCHEL_MENU (Inventar)
    },
}

Config.Fines = {
    DueDays = 3,                         -- danach "ueberfaellig" -> automatische Fahndung (Stufe 1)
    OverdueWanted = true,
    Split = { Treasury = 80, Job = 20 }, -- Prozent: Stadtkasse / Kasse des ausstellenden Jobs
    MaxOpenPerPerson = 10,
    ReceiptItem = 'document_receipt',
}

Config.Wanted = { MaxLevel = 5 }

Config.Warrants = {
    Item = 'document_warrant',
    ValidDays = 7,
}

Config.Bounty = {
    PosterItem = 'document_wanted_poster',
    MinAmount = 1000,
    DeadFactor = 50,                     -- Prozent bei Ablieferung tot (nur wenn erlaubt)
    AllowDead = false,
    HunterCaps = { 'bounty.hunt_licensed', 'law.arrest' },   -- wer abliefern darf
    PaidCaps = { 'bounty.hunt_licensed' },                   -- wer dafuer Geld erhaelt (Gesetz: Betrag zurueck an den Job)
}

Config.Jail = {
    EscapeRadius = 18.0,                 -- weiter weg = Fluchtversuch -> zurueck in die Zelle
    CheckIntervalMs = 5000,
    ConfiscateInventory = true,
    MaxMinutes = 240,
}

Config.Posse = {
    MaxMembers = 4,
    MaxMinutes = 60,
    Radius = 60.0,                       -- Hilfssheriffs handeln nur in Reichweite des Anfuehrers
    AllowedActions = { cuff = true, escort = true },
}

-- Dienst-Ausruestung: Grundausstattung + Eskalations-Ausruestung aus dem Job-Creator
Config.Equipment = {
    Base = { 'kit_handcuffs', 'kit_handcuff_key' },
    Aliases = { lasso = 'WEAPON_LASSO' }, -- Namen aus den Eskalationsstufen -> ox_inventory-Items
    LostCooldownMinutes = 60,            -- nach "verloren" erst wieder ausgeben nach X Minuten
}

-- Dokumente, die bei einer Dokumentenpruefung angesehen werden (ox_inventory-Itemnamen, max. 32)
Config.DocumentItems = {
    'document_id_papers', 'document_hunting_license', 'document_fishing_license', 'document_weapon_license',
    'document_horse_papers', 'document_wagon_papers', 'document_medical_note', 'document_warrant',
    'document_receipt', 'document_contract', 'document_deed', 'document_marriage_certificate',
    'document_bounty_notice', 'document_wanted_poster', 'document_bond', 'document_cheque',
    -- rm_civil_licenses / rm_government
    'document_travel_pass', 'document_coach_license', 'document_mining_license', 'document_logging_license',
    'document_trade_license', 'document_guide_license', 'document_business_license',
    -- Teil 4: Tiere
    'document_breeding_cert', 'document_dog_papers',
}

-- Wer sieht was im Dienstbuch (Capabilities aus dem Job-Creator, eine genuegt)
Config.Access = {
    Officer = { 'law.fine', 'law.arrest', 'law.wanted_set' },     -- Akten, Bussgelder, Haft
    Hunter = { 'bounty.hunt_licensed' },                            -- nur Fahndungen + Kopfgelder
}

-- Freigaben (Gegenzeichnung) fuer Durchsuchung ohne Beschluss / Immunitaet: Gueltigkeit nach Erteilung
Config.ApprovalSeconds = 85      -- etwas kuerzer als das Token des Job-Creators (90 s)

-- ox_inventory-Laden "SheriffArmory" verteilt Waffen kostenlos an Gruppen -> hier absichern
-- 'block' = gesperrt (Ausgabe nur ueber die nachverfolgte Dienstausgabe) | 'cap' = nur mit law.armory | false = unveraendert
Config.OxArmory = { Mode = 'block', ShopType = 'SheriffArmory' }

-- Buerger-Notruf
Config.Call = { Command = 'sheriff', Cooldown = 120000, Recipients = 'law', Sprite = 'blip_ambient_sheriff' }

Config.Commands = {
    Records = 'akte',          -- Dienstbuch (Beamte)
    MyFines = 'bussgeld',      -- eigene Bussgelder bezahlen
    Cuff = 'fesseln',
    Escort = 'abfuehren',
    Search = 'durchsuchen',
    Documents = 'papiere',
}

-- Dienststellen
Config.Stations = {
    valentine = {
        label = 'Sheriff-Buero Valentine',
        city = 'valentine',
        desk = vector3(-275.60, 806.30, 119.38),
        armory = vector3(-277.50, 805.00, 119.38),
        evidence = vector3(-278.40, 807.80, 119.38),
        cells = {
            vector3(-272.90, 810.90, 118.40),
            vector3(-274.60, 810.20, 118.40),
        },
        release = vector3(-280.80, 801.90, 119.38),
        handover = vector3(-276.20, 803.40, 119.38),   -- Kopfgeld-Ablieferung
    },
    saint_denis = {
        label = 'Polizeirevier Saint Denis',
        city = 'saint_denis',
        desk = vector3(2507.10, -1308.20, 48.95),
        armory = vector3(2508.30, -1309.00, 48.95),
        evidence = vector3(2509.80, -1311.20, 48.95),
        cells = {
            vector3(2502.30, -1308.70, 48.95),
            vector3(2500.40, -1307.10, 48.95),
        },
        release = vector3(2511.90, -1301.60, 48.95),
        handover = vector3(2506.20, -1304.90, 48.95),
    },
}
Config.StationRadius = 2.0
