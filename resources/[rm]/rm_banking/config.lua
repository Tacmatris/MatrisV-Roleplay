--[[
    rm_banking :: config.lua
    Alle Geldbetraege in CENT (Integer). 100 = $1.00
    Koordinaten sind Richtwerte und muessen im Spiel geprueft werden (/rmpos o.ae.).
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'           -- 'auto' = ox_target, wenn gestartet; true/false erzwingt
Config.DeskRadius = 2.0             -- Abstand zum Schalter (m)
Config.BoxRadius = 2.5              -- Abstand zum Schliessfach-Raum
Config.VaultRadius = 3.0            -- Abstand zur Tresortuer
Config.ConsentTimeoutMs = 20000     -- Zustimmungsdialog (Gemeinschaftskonto)

-- Filialen. city = Schluessel der Stadtkasse (rm_core_bridge Config.Treasury.Cities)
Config.Banks = {
    valentine = {
        label = 'Bank von Valentine', city = 'valentine',
        desk = vector3(-308.50, 774.10, 118.70),
        boxes = vector3(-306.90, 767.90, 118.70),
        vault = vector3(-307.80, 766.30, 118.70),
        blip = true,
    },
    rhodes = {
        label = 'Rhodes Parish Bank', city = 'rhodes',
        desk = vector3(1294.20, -1303.00, 77.04),
        boxes = vector3(1286.30, -1307.20, 77.04),
        vault = vector3(1282.50, -1309.60, 77.04),
        blip = true,
    },
    saint_denis = {
        label = 'Bank von Saint Denis', city = 'saint_denis',
        desk = vector3(2644.60, -1292.40, 52.25),
        boxes = vector3(2647.00, -1299.20, 52.25),
        vault = vector3(2643.00, -1300.40, 52.25),
        blip = true,
    },
    blackwater = {
        label = 'Union Bank Blackwater', city = 'blackwater',
        desk = vector3(-813.20, -1277.40, 43.64),
        boxes = vector3(-816.40, -1275.10, 43.64),
        vault = vector3(-817.80, -1274.40, 43.64),
        blip = true,
    },
}
Config.BlipSprite = 'blip_shop_bank'   -- Name wird zu Hash; bei Bedarf anpassen

-- Konten
Config.Accounts = {
    NumberPrefix = 'MV',                -- Kontonummer: MV-12345678
    MaxSharedPerChar = 3,               -- eigene Gemeinschaftskonten je Charakter
    MaxMembers = 6,                     -- Mitglieder je Gemeinschaftskonto (inkl. Inhaber)
    MaxMemberships = 8,                 -- Mitgliedschaften je Charakter
    LabelMax = 32,
    StatementPage = 25,                 -- Buchungen je Seite im Kontoauszug
    SalaryToBank = true,                -- Lohn aus dem Job-Creator aufs Konto (Spieler kann umstellen)
}

-- Bargeld am Schalter
Config.Cash = {
    MaxDeposit = 5000000,               -- je Einzahlung ($50.000)
    DailyWithdraw = 500000,             -- Tageslimit Auszahlung je Charakter ($5.000)
    DailyWithdrawTeller = 2500000,      -- Tageslimit, wenn ein Kassierer (bank.teller) im Dienst in der Filiale ist
}

-- Ueberweisungen
Config.Transfer = {
    FeeBp = 50,                         -- Gebuehr in Basispunkten (50 = 0,5 %)
    FeeMin = 5,                         -- $0.05
    FeeMax = 500,                       -- $5.00
    MaxAmount = 10000000,               -- je Ueberweisung ($100.000)
    DailyCount = 30,                    -- Ueberweisungen je Charakter und Tag
    MemoMax = 64,
}

-- Schecks (document_cheque, signiert): Betrag wird beim Ausstellen vom Konto in Treuhand genommen
Config.Cheques = {
    Item = 'document_cheque',
    Type = 'bank_cheque',
    MinAmount = 100,
    MaxAmount = 5000000,
    ValidDays = 30,                     -- danach nur noch Rueckbuchung an den Aussteller
    MaxOpenPerChar = 10,
    Fee = 25,                           -- $0.25 Ausstellungsgebuehr an die Bankreserve
}

-- Bankreserve (eine Reserve fuer alle Filialen): Quelle fuer Kredite und Zinsen, Ziel fuer Gebuehren/Tilgung
Config.Reserve = {
    StartBalance = 5000000,             -- $50.000 beim ersten Start
    MinForLoans = 100000,               -- unter $1.000 Reserve keine neuen Kredite
}

-- Sparzinsen (woechentlich, aus der Reserve; reicht die Reserve nicht, werden sie gekuerzt)
Config.Interest = {
    Enabled = true,
    RateBp = 10,                        -- 0,10 % pro Woche
    MaxBalance = 1000000,               -- verzinst wird hoechstens $10.000 je Konto
    IntervalDays = 7,
}

-- Kredite. Laufzeit in Wochen, Zins in Basispunkten pro Woche (einfacher Zins)
Config.Loans = {
    MaxActivePerChar = 1,
    MaxPendingPerChar = 1,
    InstallmentDays = 7,                -- Rate alle 7 Tage (Echtzeit)
    LateFeeBp = 500,                    -- 5 % der Rate je verpasster Rate
    DefaultAfterMissed = 3,             -- nach 3 verpassten Raten: Zahlungsausfall
    PurposeMax = 120,
    MinPlaytimeMinutes = 120,           -- Mindest-Spielzeit fuer Kredite
    Products = {
        small = { label = 'Kleinkredit', min = 5000, max = 50000, minWeeks = 1, maxWeeks = 4, rateBp = 150,
            npcApproval = true, minScore = 40 },     -- Schalter genehmigt selbst, wenn kein Kreditberater im Dienst ist
        standard = { label = 'Ratenkredit', min = 50000, max = 500000, minWeeks = 2, maxWeeks = 8, rateBp = 120,
            npcApproval = false, minScore = 50 },
        large = { label = 'Geschaeftskredit', min = 500000, max = 5000000, minWeeks = 4, maxWeeks = 12, rateBp = 100,
            npcApproval = false, minScore = 65 },
    },
    ContractItem = 'document_contract',
    ContractType = 'loan_contract',
    -- Zahlungsausfall: Eintrag in der Akte bei rm_law (weich)
    ReportDefaultToLaw = true,
}

-- Bonitaet (0-100)
Config.Score = {
    Start = 50,
    InstallmentOnTime = 3,
    LoanRepaid = 10,
    Missed = -15,
    Default = -40,
}

-- Schliessfaecher (ox-Lager, nur ueber rm_banking zu oeffnen)
Config.Boxes = {
    Enabled = true,
    WeeklyRent = 1500,                  -- $15.00 pro Woche, vom Girokonto
    Slots = 20,
    MaxWeight = 30000,
    MaxPrepayWeeks = 8,
    GraceDays = 3,                      -- nach Ablauf noch 3 Tage offen, dann gesperrt bis bezahlt
}

-- Tresor je Filiale (Wertsachen der Bank; Oeffnen nur mit bank.vault_open, i.d.R. mit Gegenzeichnung)
Config.Vault = {
    Slots = 60,
    MaxWeight = 500000,
}

-- Kontosperre (economy.freeze_account, laut Preset mit Gegenzeichnung durch den Notar)
Config.Freeze = {
    ReasonMax = 120,
}

Config.Commands = {
    Bank = 'bank',                      -- nur in einer Filiale (Alternative zum Schalter-Prompt)
}
