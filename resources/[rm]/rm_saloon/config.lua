--[[
    rm_saloon :: config.lua
    Saloons: Ausschank (Bedienung im Dienst oder NPC-Wirt), Bar-Bestand, Preise des Wirts, Grosshandel,
    Blackjack gegen das Haus und Poker (Five Card Draw, feste Limits) zwischen Spielern. Alle Geldbetraege in Cent.
    Koordinaten sind Richtwerte und muessen im Spiel geprueft werden.
]]

Config = {}

Config.UseTarget = 'auto'
Config.Radius = 2.5
Config.Debug = false
Config.ConsentTimeoutMs = 15000

-- Grundsortiment: base = Richtpreis am Tresen, wholesale = Einkauf fuer den Wirt (aus der Kasse)
Config.Menu = {
    { item = 'consumable_beer',        base = 50,  wholesale = 20 },
    { item = 'consumable_whiskey',     base = 150, wholesale = 60 },
    { item = 'consumable_bourbon',     base = 200, wholesale = 80 },
    { item = 'consumable_rum',         base = 150, wholesale = 60 },
    { item = 'consumable_gin',         base = 150, wholesale = 60 },
    { item = 'consumable_brandy',      base = 250, wholesale = 100 },
    { item = 'consumable_wine',        base = 200, wholesale = 80 },
    { item = 'consumable_champagne',   base = 600, wholesale = 250 },
    { item = 'consumable_sarsaparilla',base = 40,  wholesale = 15 },
    { item = 'consumable_coffee',      base = 30,  wholesale = 10 },
    { item = 'consumable_lemonade',    base = 30,  wholesale = 10 },
    { item = 'consumable_stew',        base = 80,  wholesale = 30 },
    { item = 'consumable_bread',       base = 20,  wholesale = 8 },
    { item = 'consumable_cigar',       base = 120, wholesale = 50 },
    { item = 'consumable_cigarette',   base = 15,  wholesale = 5 },
}

Config.Prices = {
    MinPercent = 60,             -- Wirt darf den Richtpreis auf 60 % senken ...
    MaxPercent = 250,            -- ... und bis 250 % anheben
    NpcMarkupPercent = 125,      -- NPC-Wirt (ohne Bedienung) verlangt 25 % mehr
}

Config.Bar = {
    MaxQty = 5,                  -- je Bestellung
    MaxStockPerItem = 200,
    WholesaleMaxPerOrder = 50,
    NpcWhenStaffOnDuty = false,  -- NPC-Wirt nur, wenn keine Bedienung im Dienst ist
    ServeRadius = 4.0,           -- Gast muss so nah am Tresen stehen
    TipMax = 2000,
    TipCooldownSeconds = 10,
}

-- Saloons ohne Job: NPC-Betrieb mit unbegrenztem Lager, Einnahmen und Spielbank ueber die Stadtkasse
Config.Saloons = {
    {
        id = 'valentine', label = 'Saloon zum Goldenen Hufeisen', city = 'valentine', job = 'saloon_valentine', blip = true,
        bar = vector3(-313.20, 805.50, 118.98),
        tables = {
            { id = 'val_bj', kind = 'blackjack', label = 'Siebzehn und Vier', coords = vector3(-306.40, 802.10, 118.98), seats = 3, minBet = 100, maxBet = 2500 },
            { id = 'val_poker', kind = 'poker', label = 'Pokertisch', coords = vector3(-309.80, 799.60, 118.98), seats = 5,
              ante = 10, smallBet = 50, bigBet = 100, buyInMin = 1000, buyInMax = 10000, rakeBp = 500, rakeCap = 300, dealer = false },
        },
    },
    {
        id = 'saint_denis', label = 'Salon Lafayette', city = 'saint_denis', job = nil, blip = true,
        bar = vector3(2640.90, -1224.60, 53.38),
        tables = {
            { id = 'sd_bj', kind = 'blackjack', label = 'Siebzehn und Vier', coords = vector3(2632.70, -1229.40, 53.38), seats = 3, minBet = 200, maxBet = 5000 },
            { id = 'sd_poker', kind = 'poker', label = 'Hohe Runde', coords = vector3(2636.10, -1232.80, 53.38), seats = 6,
              ante = 25, smallBet = 100, bigBet = 200, buyInMin = 2500, buyInMax = 25000, rakeBp = 500, rakeCap = 500, dealer = false },
        },
    },
    {
        id = 'blackwater', label = 'Blackwater Taproom', city = 'blackwater', job = nil, blip = true,
        bar = vector3(-817.70, -1319.60, 43.68),
        tables = {
            { id = 'bw_bj', kind = 'blackjack', label = 'Siebzehn und Vier', coords = vector3(-813.20, -1316.50, 43.68), seats = 3, minBet = 100, maxBet = 2000 },
        },
    },
    {
        id = 'rhodes', label = 'Rote Laterne', city = 'rhodes', job = nil, blip = true,
        bar = vector3(1338.60, -1374.60, 80.48),
        tables = {
            { id = 'rh_poker', kind = 'poker', label = 'Pokertisch', coords = vector3(1343.20, -1377.10, 80.48), seats = 5,
              ante = 10, smallBet = 50, bigBet = 100, buyInMin = 1000, buyInMax = 8000, rakeBp = 500, rakeCap = 300, dealer = false },
        },
    },
}

Config.Blackjack = {
    Decks = 6,
    ReshufflePercent = 30,       -- neu mischen, wenn weniger als 30 % im Schlitten sind
    HitSoft17 = false,           -- Haus steht auf weicher 17
    BlackjackPays = { 3, 2 },    -- 3:2
    ActionSeconds = 45,          -- danach automatisch Stehen
    BankReserveFactor = 2,       -- Haus muss je Einsatz das Doppelte vorhalten (Verdoppeln inklusive)
    MaxBetMax = 20000,           -- Obergrenze, die ein Wirt fuer Hoechsteinsatz setzen kann
}

Config.Poker = {
    MaxRaises = 3,               -- Bet + 3 Raises je Setzrunde (feste Limits)
    MaxDiscard = 3,
    TurnSeconds = 30,            -- danach Check (wenn moeglich) oder Fold
    StartDelaySeconds = 8,       -- Pause zwischen zwei Haenden
    DealerSharePercent = 30,     -- Anteil des Croupiers am Rake (nur bei dealer = true)
    MaxRakeBp = 1000,
    SpectatorRadius = 8.0,
    LeaveRadius = 6.0,           -- weiter weg = automatisch aufstehen nach der Hand
}

Config.Blip = { Saloon = 'blip_saloon' }
Config.Scenarios = { serve = 'WORLD_HUMAN_BARTENDER_CLEAN_GLASS' }
