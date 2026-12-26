-- Einstellungen, die nur der Server kennt. Du kannst jeden Eintrag weglassen, dann gilt der Wert, der hier steht.
-- Config.<Name> = false schaltet das ganze Modul ab, die App verschwindet dann bei allen Spielern.
-- Ausnahmen: Base, Mail, Photos und Bank gehören zum Kern und lassen sich nicht abschalten.

-- Jobs: Welche Fraktion bekommt welche Ansicht? Links der Name aus der Tabelle jobs.
Config.Base = {
    admins = { 'admin', 'superadmin' },
    bossGrades = { 'boss' },     -- Ränge (name aus job_grades) mit Zugriff auf Business
    kinds = {
        police = 'police', sheriff = 'police', lspd = 'police', bcso = 'police', sahp = 'police', fib = 'police',
        ambulance = 'ambulance', ems = 'ambulance', fire = 'ambulance',
        mechanic = 'mechanic', bennys = 'mechanic', lscustoms = 'mechanic', tuner = 'mechanic', tow = 'mechanic',
        reporter = 'reporter', weazelnews = 'reporter', weazel = 'reporter', news = 'reporter',
    },
}

-- Item, das die Ortung eines fremden Tablets abschaltet (nur mit ox_inventory), false = aus
Config.HackItem = 'tablet_hack'

Config.Mail = { domain = 'ls-mail.sa', max = 200 }               -- max: Mails je Postfach
Config.Photos = { max = 60, maxFiles = 100, maxBytes = 200000 }  -- je Charakter, maxBytes je Bild
Config.Bank = { max = 1000000, keepDays = 200 }                  -- höchste Überweisung, Umsätze so lange aufheben
Config.Chat = { keepDays = 14, exclude = { 'unemployed' } }      -- exclude: Jobs ohne Teamchat
Config.Ads = { max = 5, days = 14, price = 0 }                   -- Anzeigen je Charakter, Laufzeit, Gebühr
Config.Tickets = { maxPerPlayer = 30, distance = 10.0 }
Config.News = { max = 60 }
Config.Billing = { max = 100000, exclude = { 'unemployed' } }    -- exclude: Jobs, die nicht für die Firma abrechnen

-- Geld aus dem Nichts oder ins Nichts: ab Werk aus, damit sich an deiner Wirtschaft nichts ändert
Config.Tax = { rate = 0, society = 'police' }                    -- Prozent vom Gehalt, landet in dieser Firmenkasse
Config.Loans = { enabled = false, max = 50000, interest = 8, instalments = 10, everyHours = 24 }
Config.Tolls = {
    enabled = false,
    society = false,             -- Firmenkasse, die das Geld bekommt, false = niemand
    gates = {
        -- { name = 'Olympic Freeway', x = 1584.9, y = -993.5, z = 59.4, price = 12 },
    },
}

Config.Business = { fireJob = 'unemployed', fireGrade = 0, hireDistance = 10.0, keepDays = 60 }

Config.Dispatch = { keepMinutes = 45, max = 40, callCooldown = 60 } -- callCooldown: Sekunden zwischen zwei Notrufen

Config.MDT = {
    hourRate = 120,              -- Arbeitsstunde im Kostenvoranschlag der Werkstatt
    wantedDays = 30,             -- so lange bleibt eine Fahndung stehen
    fines = {
        { 'Geschwindigkeit bis 20 km/h', 120 }, { 'Geschwindigkeit über 30 km/h', 480 }, { 'Rotlichtverstoß', 260 },
        { 'Fahren ohne Führerschein', 1200 }, { 'Falschparken', 80 }, { 'Fahrerflucht', 1500 }, { 'Beleidigung', 400 },
        { 'Körperverletzung', 2500 }, { 'Diebstahl', 1800 }, { 'Widerstand gegen Beamte', 1800 },
        { 'Illegaler Waffenbesitz', 5000 }, { 'Raub', 10000 },
    },
}

Config.Traffic = {
    society = 'police',          -- Bußgelder landen in dieser Firmenkasse
    tolerance = 5,               -- km/h, die abgezogen werden
    exempt = { 'police', 'ambulance' },
    cooldown = 45,               -- Sekunden, bis derselbe Blitzer dich wieder erfasst
    alertHits = true,            -- Polizei bekommt eine Meldung, wenn ein gesuchtes Kennzeichen vorbeifährt
    fines = { { 10, 60 }, { 20, 120 }, { 30, 260 }, { 40, 480 }, { 60, 900 }, { 999, 1800 } }, -- { bis km/h zu schnell, Bußgeld }
    cameras = {
        { name = 'Grove Street', x = -524.3, y = -1776.4, z = 21.3, limit = 80 },
        { name = 'Route 68, Harmony', x = 1258.2, y = 789.4, z = 103.2, limit = 100 },
        { name = 'Mirror Park Boulevard', x = 981.0, y = 407.4, z = 92.2, limit = 100 },
        { name = 'Grapeseed Main Street', x = 2506.1, y = 4145.2, z = 38.1, limit = 100 },
        { name = 'Olympic Freeway', x = 1584.9, y = -993.5, z = 59.4, limit = 140 },
        { name = 'Palomino Freeway', x = 2442.2, y = -134.6, z = 88.8, limit = 140 },
        { name = 'Senora Freeway', x = 2871.8, y = 3540.6, z = 53.1, limit = 140 },
    },
}

-- Überwachungskameras. Neue Position: im Spiel mit der Blickrichtung hinstellen und /tabletkamera eingeben,
-- die fertige Zeile steht dann in der F8-Konsole. jobs begrenzt, wer die Kamera sieht.
Config.Cameras = {
    own = 2,                     -- eigene Kameras je Charakter
    list = {
        { name = 'Pacific Standard Bank', group = 'Geschäfte', info = 'Schalterhalle', x = 257.45, y = 210.07, z = 109.08, rx = -25.0, rz = 28.05 },
        { name = 'Pacific Standard Bank, Tresor', group = 'Geschäfte', info = 'Vorraum', x = 252.27, y = 225.52, z = 103.99, rx = -35.0, rz = -74.87, jobs = { 'police' } },
        { name = 'Juwelier Vangelico', group = 'Geschäfte', info = 'Verkaufsraum', x = -620.3, y = -224.31, z = 40.23, rx = -35.0, rz = 165.78 },
        { name = '24/7 Strawberry', group = 'Geschäfte', info = 'Kasse', x = 23.89, y = -1342.44, z = 31.67, rx = -35.0, rz = -142.92 },
        { name = '24/7 Vinewood', group = 'Geschäfte', info = 'Kasse', x = 383.4, y = 328.92, z = 105.54, rx = -35.0, rz = 118.59 },
        { name = 'LTD Grove Street', group = 'Geschäfte', info = 'Kasse', x = -53.14, y = -1746.71, z = 31.55, rx = -35.0, rz = -168.92 },
        { name = 'LTD Mirror Park', group = 'Geschäfte', info = 'Kasse', x = 1151.93, y = -320.39, z = 71.33, rx = -35.0, rz = -119.45 },
        { name = 'Legion Square', group = 'Öffentlich', info = 'Blick nach Süden', x = 196.0, y = -876.0, z = 45.0, rx = -20.0, rz = 180.0 },
        { name = 'Mission Row', group = 'Öffentlich', info = 'Haupteingang', x = 408.0, y = -999.0, z = 40.0, rx = -18.0, rz = -65.0 },
        { name = 'Drohne', group = 'Drohnen', info = 'Startet an deinem Standort', drone = true, jobs = { 'police', 'reporter' } },
    },
}

-- Börse. vol = Schwankung, job = Umsatz dieser Fraktion bewegt den Kurs. Neue Werte einfach anhängen.
Config.Market = {
    fee = 1.0,                   -- Prozent je Handel
    maxValue = 250000,           -- so viel darf ein Charakter höchstens in einen Wert stecken
    assets = {
        { id = 'RON', name = 'RON Oil', kind = 'Aktie', price = 84, vol = 0.012, factor = 'Ölpreis' },
        { id = 'LSC', name = 'Los Santos Customs', kind = 'Aktie', price = 212, vol = 0.009, factor = 'Umsatz der Werkstätten', job = 'mechanic' },
        { id = 'WZL', name = 'Weazel Media', kind = 'Aktie', price = 46, vol = 0.014, factor = 'Nachrichtenlage' },
        { id = 'MAZ', name = 'Maze Bank', kind = 'Aktie', price = 318, vol = 0.006, factor = 'Zinsen' },
        { id = 'PHX', name = 'Pharmacore', kind = 'Aktie', price = 129, vol = 0.011, factor = 'Umsatz des Krankenhauses', job = 'ambulance' },
        { id = 'BIT', name = 'Bitcrawl', kind = 'Coin', price = 2840, vol = 0.026, factor = 'Zufallskurve' },
        { id = 'DGN', name = 'Dogengold', kind = 'Coin', price = 3.4, vol = 0.04, factor = 'Zufallskurve' },
    },
}

-- Versteckte App "Umlauf": Rennen und Verträge. Den Code gibst du im RP weiter, einlösen im App Store.
Config.Underground = {
    code = 'NACHTSCHICHT',       -- unbedingt ändern
    blocked = { 'police' },
    minDrivers = 2,
    maxStake = 50000,
    maxPayout = 500000,
    shares = { 0.6, 0.3, 0.1 },  -- Anteil am Startgeld für Platz 1, 2 und 3
    account = 'money',           -- Konto für Startgeld und Belohnungen, zum Beispiel 'black_money'
    raceMinutes = 20,            -- danach endet ein Rennen von selbst
}

-- Lager der Fraktionen: { Item, Höchstbestand, Mindestbestand, Stückpreis }. Items, die es bei dir nicht gibt, fehlen im Tablet.
Config.Logistics = {
    minutes = 15,                -- Lieferzeit
    driver = 'Post OP',
    orderGrades = { 'boss' },
    jobs = {
        police = { { 'bandage', 60, 10, 60 }, { 'medikit', 30, 5, 180 }, { 'radio', 40, 5, 250 } },
        ambulance = { { 'bandage', 200, 40, 60 }, { 'medikit', 100, 20, 180 } },
        mechanic = { { 'fixkit', 60, 15, 350 }, { 'carokit', 60, 15, 350 }, { 'blowpipe', 40, 10, 250 }, { 'fixtool', 60, 15, 90 }, { 'carotool', 60, 15, 90 }, { 'gazbottle', 40, 10, 120 } },
    },
}
