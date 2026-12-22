--[[
    rm_blacksmith :: config.lua
    Schmiede & Hufschmied: Esse, Rezepte, Qualitaet, Reparatur, Hufbeschlag, Rechnungen, Bestellungen (Treuhand), Ankauf.

    Rechte kommen aus dem Job-Creator (Preset 'blacksmith'):
      smith.craft_tool   Werkzeug, Naegel, Fallen, Schloesser schmieden
      smith.horseshoe    Hufeisen schmieden und Pferde beschlagen
      smith.craft_weapon Nahkampfwaffen schmieden (Schmiedemeister)
      smith.repair       Reparieren, Rechnungen schreiben, Bestellungen ausliefern
      job.manage_contracts  Preisliste fuer Bestellungen aendern
    Geld in Cent. Koordinaten sind Richtwerte.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'
Config.ConsentTimeoutMs = 20000
Config.Job = 'blacksmith'
Config.Radius = 2.5

Config.Caps = {
    Tool = 'smith.craft_tool', Weapon = 'smith.craft_weapon', Horseshoe = 'smith.horseshoe', Repair = 'smith.repair',
    Prices = 'job.manage_contracts',
}

Config.Stations = {
    { id = 'valentine', label = 'Schmiede Valentine', city = 'valentine', coords = vector3(-363.40, 795.80, 116.20), blip = true },
    { id = 'saint_denis', label = 'Schmiede Saint Denis', city = 'saint_denis', coords = vector3(2516.40, -1457.30, 46.30), blip = true },
    { id = 'blackwater', label = 'Schmiede Blackwater', city = 'blackwater', coords = vector3(-866.60, -1376.90, 43.60), blip = true },
    { id = 'strawberry', label = 'Schmiede Strawberry', city = 'strawberry', coords = vector3(-1817.80, -568.30, 155.90), blip = false },
}
Config.BlipSprite = 'blip_shop_blacksmith'

-- Esse: Brennstoff -> Minuten Hitze (hoechstens MaxMinutes im Voraus)
Config.Forge = {
    Fuel = { { item = 'provision_coal', minutes = 20, label = 'Kohle' }, { item = 'provision_charcoal', minutes = 12, label = 'Holzkohle' } },
    MaxMinutes = 60,
}

-- Qualitaet: Erfahrung (XP je Charakter) + Geschick (Skill-Check) + Zufall
Config.Quality = {
    Levels = { 0, 120, 360, 800, 1600 },           -- Stufe 1..5 ab so viel XP
    LevelNames = { 'Anfaenger', 'Lehrling', 'Geselle', 'Meister', 'Altmeister' },
    Tiers = {
        { key = 'poor', label = 'grob', durability = 70, min = 0.00 },
        { key = 'good', label = 'ordentlich', durability = 85, min = 0.38 },
        { key = 'fine', label = 'fein', durability = 100, min = 0.68 },
        { key = 'master', label = 'Meisterstueck', durability = 100, min = 0.92 },
    },
    LevelWeight = 0.12, SkillBonus = 0.30, Random = 0.50,
}

--[[ Rezepte
    cap = Recht, inputs = { item = Anzahl }, output = Item, count = Menge, seconds = Dauer,
    quality = true -> Qualitaetsstufe in den Metadaten (Werkzeuge, Waffen, Messer, Hufeisen)
    skill = Schwierigkeit des Skill-Checks (nur bei quality), xp = Erfahrung je Stueck
]]
Config.Recipes = {
    horseshoe = { label = 'Hufeisen (4)', cap = 'smith.horseshoe', inputs = { provision_iron_bar = 1, provision_coal = 1 }, output = 'provision_horseshoe', count = 4, seconds = 14, xp = 6 },
    nails = { label = 'Hufnaegel (20)', cap = 'smith.craft_tool', inputs = { provision_iron_bar = 1 }, output = 'provision_nails', count = 20, seconds = 10, xp = 3 },
    hammer = { label = 'Hammer', cap = 'smith.craft_tool', inputs = { provision_iron_bar = 2, provision_wood_plank = 1 }, output = 'kit_hammer', count = 1, seconds = 18, quality = true, skill = 'easy', xp = 10 },
    axe = { label = 'Axt', cap = 'smith.craft_tool', inputs = { provision_steel = 1, provision_iron_bar = 1, provision_wood_plank = 1 }, output = 'kit_axe', count = 1, seconds = 22, quality = true, skill = 'medium', xp = 14 },
    pickaxe = { label = 'Spitzhacke', cap = 'smith.craft_tool', inputs = { provision_steel = 1, provision_iron_bar = 2, provision_wood_plank = 1 }, output = 'kit_pickaxe', count = 1, seconds = 24, quality = true, skill = 'medium', xp = 14 },
    shovel = { label = 'Schaufel', cap = 'smith.craft_tool', inputs = { provision_iron_bar = 2, provision_wood_plank = 1 }, output = 'kit_shovel', count = 1, seconds = 18, quality = true, skill = 'easy', xp = 10 },
    hoe = { label = 'Hacke', cap = 'smith.craft_tool', inputs = { provision_iron_bar = 1, provision_wood_plank = 1 }, output = 'kit_hoe', count = 1, seconds = 16, quality = true, skill = 'easy', xp = 8 },
    scythe = { label = 'Sense', cap = 'smith.craft_tool', inputs = { provision_steel = 1, provision_wood_plank = 2 }, output = 'kit_scythe', count = 1, seconds = 22, quality = true, skill = 'medium', xp = 12 },
    padlock = { label = 'Vorhaengeschloss', cap = 'smith.craft_tool', inputs = { provision_iron_bar = 1, provision_steel = 1 }, output = 'kit_padlock', count = 1, seconds = 20, quality = true, skill = 'medium', xp = 12 },
    small_trap = { label = 'Kleintierfalle', cap = 'smith.craft_tool', inputs = { provision_iron_bar = 2, provision_nails = 10 }, output = 'kit_small_game_trap', count = 1, seconds = 20, quality = true, skill = 'easy', xp = 10 },
    bear_trap = { label = 'Tellereisen', cap = 'smith.craft_tool', inputs = { provision_steel = 2, provision_iron_bar = 2 }, output = 'kit_bear_trap', count = 1, seconds = 30, quality = true, skill = 'hard', xp = 20 },
    skinning_knife = { label = 'Haeutemesser', cap = 'smith.craft_tool', inputs = { provision_steel = 1, provision_leather = 1 }, output = 'kit_skinning_knife', count = 1, seconds = 22, quality = true, skill = 'medium', xp = 14 },
    knife = { label = 'Jagdmesser', cap = 'smith.craft_weapon', inputs = { provision_steel = 1, provision_leather = 1 }, output = 'WEAPON_MELEE_KNIFE', count = 1, seconds = 26, quality = true, skill = 'medium', xp = 18 },
    hatchet = { label = 'Beil', cap = 'smith.craft_weapon', inputs = { provision_steel = 1, provision_iron_bar = 1, provision_wood_plank = 1 }, output = 'WEAPON_MELEE_HATCHET', count = 1, seconds = 26, quality = true, skill = 'medium', xp = 18 },
    cleaver = { label = 'Hackmesser', cap = 'smith.craft_weapon', inputs = { provision_steel = 2, provision_wood_plank = 1 }, output = 'WEAPON_MELEE_CLEAVER', count = 1, seconds = 28, quality = true, skill = 'hard', xp = 22 },
    machete = { label = 'Machete', cap = 'smith.craft_weapon', inputs = { provision_steel = 2, provision_leather = 1 }, output = 'WEAPON_MELEE_MACHETE', count = 1, seconds = 30, quality = true, skill = 'hard', xp = 24 },
}
Config.MaxBatch = 5                -- so viele Durchgaenge auf einmal

-- Reparatur: Haltbarkeit (metadata.durability) zurueck auf das Maximum der Qualitaet; Material je angefangene 34 Punkte
Config.Repair = {
    Prefixes = { 'WEAPON_MELEE_', 'kit_' },
    Material = 'provision_iron_bar', MaterialLabel = 'Eisenbarren', PointsPerMaterial = 34,
    SecondsPerMaterial = 6, Xp = 4,
}

-- Hufbeschlag: 4 Hufeisen + Naegel; Verschleiss in Tagen nach Qualitaet der Eisen; bei 0 lahmt das Pferd (rm_stables 'lame', einmalig)
Config.Shoeing = {
    Shoes = 'provision_horseshoe', ShoesCount = 4, Nails = 'provision_nails', NailsCount = 8,
    Seconds = 25, Xp = 12, Radius = 4.0,
    Days = { poor = 10, good = 14, fine = 18, master = 24 },
    DefaultQuality = 'good',
    MinPrice = 0, MaxPrice = 50000,
}

-- Rechnungen fuer Dienstleistungen (Reparatur, Beschlag) an Personen in der Naehe -> Job-Kasse
Config.Bills = { Max = 100000, Radius = 4.0, CooldownSeconds = 20 }

-- Bestellungen: Kunde bestellt und zahlt in Treuhand; Schmied liefert; Kunde holt ab; nach Frist ohne Lieferung -> Erstattung
Config.Orders = {
    Enabled = true, DeadlineDays = 5, MaxOpenPerCustomer = 3, MaxQty = 10, MinPrice = 100, MaxPrice = 200000,
    Prices = {                     -- Standard-Preisliste je Rezept (Cent je Durchgang); Meister kann sie aendern
        horseshoe = 800, nails = 350, hammer = 1600, axe = 2600, pickaxe = 2800, shovel = 1600, hoe = 1300, scythe = 2400,
        padlock = 1800, small_trap = 2000, bear_trap = 4500, skinning_knife = 2600, knife = 3800, hatchet = 4200, cleaver = 4800, machete = 5200,
    },
}

-- Ankauf durch Haendler (Eisenbahn, Militaer, Fuhrunternehmen): feste Preise je Stueck x Qualitaet, Tagesdeckel je Charakter
Config.Buyback = {
    Enabled = true, DailyCap = 30000, Cap = 'smith.craft_tool',
    Items = {
        provision_horseshoe = 150, provision_nails = 14, kit_hammer = 900, kit_axe = 1500, kit_pickaxe = 1600, kit_shovel = 900,
        kit_hoe = 700, kit_scythe = 1300, kit_padlock = 1000, kit_small_game_trap = 1100, kit_bear_trap = 2600,
    },
    QualityFactor = { poor = 0.7, good = 1.0, fine = 1.2, master = 1.5 },
}

Config.Scenarios = { forge = 'WORLD_HUMAN_CROUCH_INSPECT', shoe = 'WORLD_HUMAN_CROUCH_INSPECT' }
