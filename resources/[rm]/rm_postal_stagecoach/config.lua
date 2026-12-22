--[[
    rm_postal_stagecoach :: config.lua
    Postaemter, Postfaecher, Briefe, Pakete, Telegramme, Eilboten (NPC), Brieftraeger, Postkutschen und Kutschfahrten.
    Alle Geldbetraege in Cent. Koordinaten, Kutschen- und Boten-Modelle sind Richtwerte.
]]

Config = {}

Config.UseTarget = 'auto'
Config.Radius = 2.0
Config.Debug = false
Config.Job = 'postal'               -- Einnahmen aus Porto, Paketen, Eilboten und Kutschfahrten
Config.TelegraphJob = 'telegraph'   -- Einnahmen aus Telegrammen (Preset 'telegraph' aus dem Job-Creator)
Config.ConsentTimeoutMs = 20000
Config.BlipSprite = 'blip_post_office'

Config.Caps = {
    Deliver = 'post.deliver',               -- Brieftraeger: Zustelltasche fuellen und persoenlich zustellen
    Drive = 'post.stagecoach_drive',        -- Postkutscher: Postsack laden und abgeben
    Operate = 'telegraph.operate',          -- Telegrafist: Telegramme aus der Warteschlange senden
    Intercept = 'telegraph.intercept',      -- Telegramme eines Fachs abschreiben (Preset: Gegenzeichnung durch Marshal)
}

Config.Items = {
    Letter = 'document_letter',
    Telegram = 'document_telegram',
    Ticket = 'document_coach_ticket',
    Paper = 'provision_paper',              -- ein Bogen je Brief (Config.Letters.NeedPaper)
}

---------------------------------------------------------------------------
-- Postaemter: code = Kuerzel fuer Postfachnummern, coach = Haltestelle der Postkutsche (Einsteigen, Postsack)
---------------------------------------------------------------------------
Config.Offices = {
    { id = 'valentine',   label = 'Postamt Valentine',   city = 'valentine',   code = 'VAL',
      counter = vector3(-178.4, 626.6, 114.1),  coach = vector4(-186.2, 640.3, 113.6, 60.0),   blip = true },
    { id = 'strawberry',  label = 'Postamt Strawberry',  city = 'strawberry',  code = 'STW',
      counter = vector3(-1791.4, -386.2, 160.3), coach = vector4(-1797.4, -393.0, 159.9, 230.0), blip = true },
    { id = 'blackwater',  label = 'Postamt Blackwater',  city = 'blackwater',  code = 'BLW',
      counter = vector3(-876.4, -1336.2, 43.9),  coach = vector4(-866.3, -1342.7, 43.3, 90.0),   blip = true },
    { id = 'rhodes',      label = 'Postamt Rhodes',      city = 'rhodes',      code = 'RHO',
      counter = vector3(1231.9, -1299.2, 76.9),  coach = vector4(1242.4, -1305.0, 76.4, 320.0),  blip = true },
    { id = 'saint_denis', label = 'Hauptpostamt Saint Denis', city = 'saint_denis', code = 'STD',
      counter = vector3(2731.3, -1402.3, 46.2),  coach = vector4(2720.9, -1410.3, 45.8, 30.0),   blip = true },
    { id = 'annesburg',   label = 'Postamt Annesburg',   city = 'annesburg',   code = 'ANB',
      counter = vector3(2932.2, 1282.0, 44.6),   coach = vector4(2922.7, 1291.4, 44.2, 160.0),  blip = true },
    { id = 'armadillo',   label = 'Postamt Armadillo',   city = 'armadillo',   code = 'ARM',
      counter = vector3(-3733.7, -2597.5, -12.9), coach = vector4(-3721.0, -2591.6, -13.5, 270.0), blip = true },
    { id = 'tumbleweed',  label = 'Postamt Tumbleweed',  city = 'tumbleweed',  code = 'TUM',
      counter = vector3(-5487.2, -2938.0, -0.4), coach = vector4(-5497.6, -2930.4, -1.0, 200.0), blip = true },
}

---------------------------------------------------------------------------
-- Postkutschen-Strecken (Fahrminuten zwischen Nachbaraemtern). Grundlage fuer Laufzeit, Paketgebuehr und Kutschfahrten.
---------------------------------------------------------------------------
Config.Routes = {
    { id = 'heartlands', label = 'Heartlands-Strasse', offices = { 'strawberry', 'valentine', 'rhodes', 'saint_denis' }, minutes = { 9, 10, 11 } },
    { id = 'north',      label = 'Nordstrasse',        offices = { 'saint_denis', 'annesburg' },                 minutes = { 12 } },
    { id = 'west',       label = 'Weststrasse',        offices = { 'strawberry', 'blackwater' },                 minutes = { 8 } },
    { id = 'frontier',   label = 'Grenzstrasse',       offices = { 'blackwater', 'armadillo', 'tumbleweed' },    minutes = { 16, 9 } },
}

-- Postfaecher: jede Figur bekommt beim ersten Besuch ein Fach am Amt (z. B. VAL-104). Umzug an ein anderes Amt kostet.
Config.Boxes = { Start = 100, MoveFee = 500 }

-- Laufzeit der Post mit der NPC-Kutsche: Fahrminuten * Faktor (Echtzeit-Minuten), am selben Amt sofort
-- KeepDays: abgeholte Pakete werden danach geloescht (Briefe und Telegramme bleiben, damit ihr Poststempel lesbar bleibt)
Config.Mail = { EtaFactor = 1.0, TickSeconds = 30, KeepDays = 30 }

Config.Letters = { Postage = 50, CourierFee = 150, MaxSubject = 60, MaxText = 1200, PerHour = 8, NeedPaper = true }

Config.Parcels = {
    BaseFee = 200, PerKg = 10, PerMinute = 5, MaxStacks = 6, MaxWeight = 60000, MaxOpen = 6,
    Deny = { document_letter = true, document_telegram = true },
}

Config.Telegrams = {
    PerWord = 15, Minimum = 100, MaxWords = 40, MaxLength = 320, PerHour = 10,
    NpcAfterSeconds = 180,          -- sendet kein Telegrafist vorher, uebernimmt das Amt nach dieser Zeit
    OperatorBonus = 20,             -- je gesendetem Telegramm aus der Kasse des Telegraphenamts
    InterceptKeepMinutes = 30, InterceptDays = 14,
}

-- Eilbote (NPC): bringt Telegramme und Eilbriefe zu Empfaengern, die gerade online sind
Config.Courier = {
    Enabled = true, Models = { 'a_m_m_valtownfolk_01', 'a_m_y_valtownfolk_01' }, SpawnDistance = 35.0,
    TimeoutSeconds = 75, ReachRadius = 2.5,
}

-- Brieftraeger (post.deliver): Zustelltasche mit Post fuer Empfaenger, die online sind; Praemie aus der Postkasse
Config.Postman = { BagMax = 10, Radius = 3.0, Bonus = 40, TimeoutMinutes = 45 }

-- Postkutsche (post.stagecoach_drive): Postsack laden/abgeben, Kutsche muss an der Haltestelle stehen
Config.Coach = {
    Models = { 'coach2', 'coach3', 'coach4', 'coach5', 'coach6', 'stagecoach001x', 'stagecoach002x', 'stagecoach003x' },
    BagMax = 30, Bonus = 30, TimeoutHours = 3,
    MinSecondsPerMinute = 15,       -- Mindestfahrzeit je Streckenminute zwischen Laden und Abgeben (gegen Abkuerzungen)
}

-- Kutschfahrten (NPC-Postkutsche) zwischen den Aemtern
Config.Fares = { PerMinute = 25, Minimum = 100, ValidHours = 24, MaxUnused = 4 }
Config.Travel = { SecondsPerMinute = 2.5, MinSeconds = 15, MaxSeconds = 120, BoardRadius = 10.0 }

Config.Revenue = { CityShare = 0.10 }

Config.Commands = { Read = 'briefe' }
Config.Scenarios = { telegraph = 'WORLD_HUMAN_WRITE_NOTEBOOK' }
