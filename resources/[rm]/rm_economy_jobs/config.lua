--[[
    rm_economy_jobs :: config.lua
    Wirtschaft & Berufe mit Kreislaeufen:
      Rohstoff (Holz, Erz, Feldfrucht) -> Verarbeitung (Saegewerk, Schmelze, Muehle) -> Warenboerse / Auftraege / Liefervertraege.
    Betriebe sind Jobs aus rm_job_creator (Presets lumber_mill, mining_company, farm_coop). Rechte NUR ueber Capabilities:
      eco.logging / eco.mining / eco.farming (Gewinnung), eco.sawmill / eco.smelting / eco.milling (Verarbeitung),
      eco.wholesale (Grosseinkauf aus der Job-Kasse), eco.post_order (Auftraege aus der Job-Kasse), job.storage (Betriebslager).
    Freie Arbeit (ohne Job) an oeffentlichen Stellen braucht einen gueltigen Schein aus rm_civil_licenses (Holz-/Schuerfschein).
    Geld in Cent. Koordinaten bitte an die eigene Karte anpassen.
]]

Config = {}

Config.UseTarget = 'auto'          -- 'auto' = ox_target wenn gestartet | true | false (RM.Points-Prompts)
Config.InteractRadius = 2.0
Config.Debug = false

Config.Blips = { exchange = 'blip_shop_store', office = 'blip_mp_base', station = 'blip_shop_blacksmith', field = 'blip_mp_farm' }

---------------------------------------------------------------------------
-- Betriebe (Schluessel = Job-Key im Job-Creator)
---------------------------------------------------------------------------
Config.Businesses = {
    lumber_mill = {
        label = 'Holzfaeller & Saegewerk', city = 'strawberry',
        office = vector3(-1395.30, -235.60, 99.60), stash = vector3(-1391.80, -238.90, 99.60),
        stashSlots = 80, stashWeight = 2000000,
    },
    mining_company = {
        label = 'Minengesellschaft Annesburg', city = 'annesburg',
        office = vector3(2795.40, 1340.20, 71.30), stash = vector3(2791.20, 1336.70, 71.30),
        stashSlots = 80, stashWeight = 2000000,
    },
    farm_coop = {
        label = 'Farmgenossenschaft Emerald', city = 'valentine',
        office = vector3(1431.50, 315.20, 88.60), stash = vector3(1428.10, 318.40, 88.60),
        stashSlots = 80, stashWeight = 1500000,
    },
}

---------------------------------------------------------------------------
-- Gewinnung: Ressourcen-Stellen
-- job = Betriebsstelle (nur Mitglieder mit cap); public = freie Stelle (Schein noetig, geringerer Ertrag)
-- charges = Vorrat, regenMinutes = je Einheit; tool = benoetigtes Werkzeug (wird nicht verbraucht)
---------------------------------------------------------------------------
Config.Gather = {
    HourlyCap = { logging = 40, mining = 40 },    -- Aktionen je Charakter und Stunde (Bot-/Farm-Schutz)
    PublicYieldFactor = 0.6,                      -- freie Arbeiter bekommen weniger je Schlag
    Kinds = {
        logging = { cap = 'eco.logging', license = 'logging', tool = 'kit_axe', seconds = 10, anim = 'chop', label = 'Holz schlagen' },
        mining  = { cap = 'eco.mining', license = 'mining', tool = 'kit_pickaxe', seconds = 12, anim = 'mine', label = 'Erz abbauen' },
    },
    Nodes = {
        -- Saegewerk (Betrieb)
        { id = 'lm_grove_1', kind = 'logging', job = 'lumber_mill', label = 'Kiefernhain am Saegewerk', coords = vector3(-1420.40, -210.30, 101.20), radius = 6.0,
          charges = 12, regenMinutes = 6, loot = { { item = 'provision_wood_log', min = 1, max = 2 } } },
        { id = 'lm_grove_2', kind = 'logging', job = 'lumber_mill', label = 'Fichtenhang', coords = vector3(-1446.80, -251.70, 104.80), radius = 6.0,
          charges = 12, regenMinutes = 6, loot = { { item = 'provision_wood_log', min = 1, max = 2 } } },
        -- Mine (Betrieb)
        { id = 'mc_shaft_1', kind = 'mining', job = 'mining_company', label = 'Stollen A (Eisen)', coords = vector3(2758.40, 1373.50, 68.90), radius = 5.0,
          charges = 15, regenMinutes = 5, loot = { { item = 'provision_iron_ore', min = 1, max = 2 }, { item = 'provision_coal', min = 1, max = 1, chance = 0.5 } } },
        { id = 'mc_shaft_2', kind = 'mining', job = 'mining_company', label = 'Stollen B (Kupfer)', coords = vector3(2742.10, 1389.20, 66.40), radius = 5.0,
          charges = 15, regenMinutes = 5, loot = { { item = 'provision_copper_ore', min = 1, max = 2 }, { item = 'provision_coal', min = 1, max = 1, chance = 0.4 } } },
        -- Freie Stellen (Schein)
        { id = 'pub_big_valley', kind = 'logging', public = true, label = 'Wald im Big Valley', coords = vector3(-1910.20, 380.50, 140.00), radius = 8.0,
          charges = 8, regenMinutes = 10, loot = { { item = 'provision_wood_log', min = 1, max = 1 }, { item = 'provision_firewood', min = 1, max = 3, chance = 0.5 } } },
        { id = 'pub_roanoke', kind = 'logging', public = true, label = 'Wald bei Roanoke', coords = vector3(2205.60, 1180.30, 102.40), radius = 8.0,
          charges = 8, regenMinutes = 10, loot = { { item = 'provision_wood_log', min = 1, max = 1 }, { item = 'provision_firewood', min = 1, max = 3, chance = 0.5 } } },
        { id = 'pub_gaptooth', kind = 'mining', public = true, label = 'Geroellhalde Gaptooth', coords = vector3(-5970.00, -3200.00, -21.00), radius = 6.0,
          charges = 8, regenMinutes = 12, loot = { { item = 'provision_iron_ore', min = 1, max = 1 }, { item = 'provision_stone', min = 1, max = 3 } } },
        { id = 'pub_grizzlies', kind = 'mining', public = true, label = 'Felsrinne in den Grizzlies', coords = vector3(-1360.40, 1120.50, 220.30), radius = 6.0,
          charges = 8, regenMinutes = 12, loot = { { item = 'provision_copper_ore', min = 1, max = 1 }, { item = 'provision_stone', min = 1, max = 2 }, { item = 'provision_silver_ore', min = 1, max = 1, chance = 0.05 } } },
    },
}

---------------------------------------------------------------------------
-- Felder (Farmgenossenschaft): Saeen -> Wachsen (Jahreszeit aus rm_core_bridge) -> Ernten
---------------------------------------------------------------------------
Config.Farming = {
    Job = 'farm_coop', Cap = 'eco.farming',
    SowSeconds = 8, HarvestSeconds = 10, SowTool = 'kit_hoe', HarvestTool = 'kit_scythe',
    WitherHours = 24,                    -- reif und nicht geerntet -> verdorben
    Crops = {
        wheat  = { label = 'Weizen', seed = 'provision_seeds_wheat', seeds = 2, output = 'provision_wheat', yield = { 6, 10 }, growHours = 4,
                   seasons = { spring = 1.0, summer = 1.2, autumn = 0.8 } },
        corn   = { label = 'Mais', seed = 'provision_seeds_corn', seeds = 2, output = 'provision_corn', yield = { 6, 9 }, growHours = 5,
                   seasons = { spring = 0.9, summer = 1.2 } },
        potato = { label = 'Kartoffeln', seed = 'provision_seeds_potato', seeds = 2, output = 'consumable_potato', yield = { 6, 12 }, growHours = 4,
                   seasons = { spring = 1.0, summer = 1.0, autumn = 1.0 } },
        carrot = { label = 'Karotten', seed = 'provision_seeds_carrot', seeds = 2, output = 'consumable_carrot', yield = { 5, 10 }, growHours = 3,
                   seasons = { spring = 1.0, summer = 1.0, autumn = 0.9 } },
        hops   = { label = 'Hopfen', seed = 'provision_seeds_hops', seeds = 2, output = 'provision_hops', yield = { 4, 7 }, growHours = 6,
                   seasons = { summer = 1.0, autumn = 1.1 } },
    },
    Fields = {
        { id = 'emerald_1', label = 'Feld Emerald Nord', coords = vector3(1460.20, 352.40, 88.90) },
        { id = 'emerald_2', label = 'Feld Emerald Ost', coords = vector3(1482.60, 318.70, 88.40) },
        { id = 'emerald_3', label = 'Feld Emerald Sued', coords = vector3(1449.80, 280.30, 88.20) },
        { id = 'emerald_4', label = 'Feld am Bach', coords = vector3(1405.40, 296.10, 87.90) },
    },
}

---------------------------------------------------------------------------
-- Verarbeitung (Stationen). batch = Durchgaenge je Aktion (Zeit x batch, hoechstens MaxSeconds)
---------------------------------------------------------------------------
Config.Processing = {
    MaxSeconds = 60,
    Stations = {
        { id = 'lm_saw', job = 'lumber_mill', cap = 'eco.sawmill', label = 'Saegewerk', coords = vector3(-1388.00, -242.00, 99.70), anim = 'saw',
          recipes = {
              planks   = { label = 'Bretter saegen', inputs = { provision_wood_log = 1 }, output = { item = 'provision_wood_plank', count = 4 }, seconds = 12 },
              firewood = { label = 'Feuerholz spalten', inputs = { provision_wood_log = 1 }, output = { item = 'provision_firewood', count = 6 }, seconds = 8 },
              crate    = { label = 'Kisten zimmern', inputs = { provision_wood_plank = 4, provision_nails = 2 }, output = { item = 'provision_crate', count = 1 }, seconds = 15 },
          } },
        { id = 'mc_smelter', job = 'mining_company', cap = 'eco.smelting', label = 'Schmelzofen', coords = vector3(2788.30, 1335.00, 71.10), anim = 'smelt',
          recipes = {
              iron_bar   = { label = 'Eisen schmelzen', inputs = { provision_iron_ore = 3, provision_coal = 1 }, output = { item = 'provision_iron_bar', count = 1 }, seconds = 15 },
              copper_bar = { label = 'Kupfer schmelzen', inputs = { provision_copper_ore = 3, provision_coal = 1 }, output = { item = 'provision_copper_bar', count = 1 }, seconds = 15 },
              steel      = { label = 'Stahl veredeln', inputs = { provision_iron_bar = 2, provision_coal = 2 }, output = { item = 'provision_steel', count = 1 }, seconds = 20 },
              nails      = { label = 'Naegel schmieden', inputs = { provision_iron_bar = 1 }, output = { item = 'provision_nails', count = 20 }, seconds = 12 },
          } },
        { id = 'fc_mill', job = 'farm_coop', cap = 'eco.milling', label = 'Muehle', coords = vector3(1440.00, 320.00, 88.60), anim = 'mill',
          recipes = {
              flour    = { label = 'Weizen mahlen', inputs = { provision_wheat = 4 }, output = { item = 'provision_flour', count = 2 }, seconds = 10 },
              cornmeal = { label = 'Mais mahlen', inputs = { provision_corn = 4 }, output = { item = 'provision_cornmeal', count = 2 }, seconds = 10 },
              mash     = { label = 'Maische ansetzen', inputs = { provision_corn = 3, provision_hops = 1, provision_yeast = 1 }, output = { item = 'provision_mash', count = 2 }, seconds = 14 },
          } },
    },
}

---------------------------------------------------------------------------
-- Warenboerse: ein gemeinsamer Markt, Preis folgt dem Lagerbestand.
--   Preis = base * clamp(1 + elasticity * (target - stock) / target, MinFactor, MaxFactor)
--   NPC-Nachfrage/-Angebot ziehen den Bestand stuendlich Richtung target (Drift) -> Preise erholen sich.
--   Ankauf durch Betriebe kostet Spread mehr als der Verkaufspreis (kein Hin-und-her-Gewinn).
---------------------------------------------------------------------------
Config.Market = {
    TaxKind = 'trade',               -- Steuerart in rm_government (Handelsabgabe)
    Spread = 0.15,                   -- Grosseinkauf: +15 % auf den Marktpreis
    MinFactor = 0.4, MaxFactor = 1.6,
    Elasticity = 0.6,
    DriftPerHour = 0.06,             -- 6 % des Abstands zum Ziel je Stunde
    MaxPerTrade = 200,               -- Stueck je Verkauf/Einkauf
    PersonalDailyCap = 60000,        -- privater Erloes je Charakter und Tag (Geldschoepfung begrenzen)
    BusinessDailyCap = 400000,       -- Erloes je Betrieb und Tag (Verkauf auf Firmenkasse)
    Exchanges = {
        { id = 'saint_denis', label = 'Warenboerse Saint Denis', city = 'saint_denis', coords = vector3(2632.40, -1225.60, 53.40), blip = true },
        { id = 'valentine', label = 'Viehhof & Warenannahme Valentine', city = 'valentine', coords = vector3(-280.60, 812.90, 119.40), blip = true },
        { id = 'blackwater', label = 'Handelskontor Blackwater', city = 'blackwater', coords = vector3(-865.20, -1335.40, 43.40), blip = true },
        { id = 'annesburg', label = 'Erzannahme Annesburg', city = 'annesburg', coords = vector3(2932.50, 1301.70, 44.50), blip = true },
        { id = 'strawberry', label = 'Holzplatz Strawberry', city = 'strawberry', coords = vector3(-1784.30, -394.60, 158.80), blip = true },
    },
    -- Waren: base (Cent), target (Ziel-Lagerbestand), buy = false -> nur Verkauf an die Boerse
    Commodities = {
        provision_wood_log     = { base = 120, target = 600 },
        provision_wood_plank   = { base = 45, target = 1500 },
        provision_firewood     = { base = 25, target = 2000 },
        provision_crate        = { base = 260, target = 200 },
        provision_stone        = { base = 12, target = 1500 },
        provision_coal         = { base = 60, target = 800 },
        provision_iron_ore     = { base = 90, target = 800 },
        provision_copper_ore   = { base = 80, target = 800 },
        provision_silver_ore   = { base = 600, target = 80, buy = false },
        provision_iron_bar     = { base = 380, target = 300 },
        provision_copper_bar   = { base = 340, target = 300 },
        provision_steel        = { base = 1100, target = 120 },
        provision_nails        = { base = 22, target = 3000 },
        provision_wheat        = { base = 30, target = 1500 },
        provision_corn         = { base = 28, target = 1500 },
        provision_hops         = { base = 45, target = 600 },
        provision_flour        = { base = 75, target = 800 },
        provision_cornmeal     = { base = 70, target = 800 },
        provision_mash         = { base = 120, target = 300 },
        consumable_potato      = { base = 20, target = 1500 },
        consumable_carrot      = { base = 18, target = 1500 },
        provision_seeds_wheat  = { base = 10, target = 3000 },
        provision_seeds_corn   = { base = 10, target = 3000 },
        provision_seeds_potato = { base = 12, target = 3000 },
        provision_seeds_carrot = { base = 10, target = 3000 },
        provision_seeds_hops   = { base = 18, target = 2000 },
        provision_yeast        = { base = 25, target = 800 },
    },
}

---------------------------------------------------------------------------
-- Auftraege (eco.post_order): Betrieb schreibt Ankauf aus, Treuhand aus der Job-Kasse.
-- Stueckpreis muss im Band [MinFactor, MaxFactor] x Basispreis liegen (kein Geldabfluss ueber Fantasiepreise).
-- Mitglieder des ausschreibenden Betriebs koennen NICHT liefern (Kasse nicht ueber Auftraege leeren).
---------------------------------------------------------------------------
Config.Orders = {
    MinFactor = 0.5, MaxFactor = 1.5,
    MaxQuantity = 1000, MaxOpenPerBusiness = 8, MinDays = 1, MaxDays = 14,
    DeliverMax = 200,
}

---------------------------------------------------------------------------
-- Liefervertraege (rm_job_creator): Lieferant liefert an der Boerse, Ware landet im Frachtlager des Auftraggebers
---------------------------------------------------------------------------
Config.Freight = { Slots = 50, MaxWeight = 2000000 }

Config.Commands = { Market = 'boerse' }

-- Szenarien fuer zeitgesteuerte Taetigkeiten
Config.Scenarios = {
    chop = 'WORLD_HUMAN_TREE_CHOP_NEW', mine = 'WORLD_HUMAN_PICKAXE_WALL', sow = 'WORLD_HUMAN_FARMER_RAKE',
    harvest = 'WORLD_HUMAN_FARMER_WEEDING', saw = 'WORLD_HUMAN_HAMMER_TABLE', smelt = 'WORLD_HUMAN_CROUCH_INSPECT',
    mill = 'WORLD_HUMAN_CROUCH_INSPECT',
}
