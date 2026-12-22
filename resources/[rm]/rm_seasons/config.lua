--[[
    rm_seasons :: config.lua
    Jahreszeiten-Wirtschaft: Kalender, Preis- und Ertragsfaktoren je Saison, saisonale Ereignisse und Stadtbedarf.

    Zusammenspiel mit rm_core_bridge:
      * Die Bridge haelt die aktuelle Jahreszeit (GetSeason) und meldet Wechsel (Event rm:seasonChanged).
      * Calendar.Drive = false: rm_seasons folgt der Bridge (Config.Season.Mode 'cycle' oder 'manual' dort).
        DaysPerSeason sollte dann zu Config.Season.CycleRealDays der Bridge passen (nur fuer die Datumsanzeige).
      * Calendar.Drive = true: rm_seasons fuehrt die Jahreszeit. Dafuer in rm_core_bridge/config.lua
        Config.Season.Mode = 'external' setzen. Steht die Bridge auf 'cycle', faellt rm_seasons auf Folgen zurueck.
    Geld in Cent. Koordinaten sind Richtwerte.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'          -- 'auto' = ox_target, wenn gestartet | true | false (Prompt-Punkte)
Config.BlipSprite = 'blip_shop_store'

Config.Commands = {
    Almanac = 'almanach',          -- Almanach (jeder)
    Event = 'saisonereignis',      -- Admin: start <schluessel> [stunden] [region] | stop <schluessel> | liste
}

Config.Calendar = {
    Drive = false,
    DaysPerSeason = 7,             -- echte Tage je Jahreszeit
    StartYear = 1899,
    TickSeconds = 60,
}

Config.SeasonLabels = { spring = 'Fruehling', summer = 'Sommer', autumn = 'Herbst', winter = 'Winter' }
Config.SeasonOrder = { 'spring', 'summer', 'autumn', 'winter' }

-- Faktoren werden multipliziert (Saison x Ereignisse) und auf diesen Bereich begrenzt
Config.FactorRange = { Min = 0.25, Max = 3.0 }

---------------------------------------------------------------------------
-- Warengruppen (fuer Preisfaktoren). items = genaue Namen, prefixes = Namensanfaenge
---------------------------------------------------------------------------
Config.Categories = {
    pelts   = { label = 'Felle & Haeute', prefixes = { 'pelt_' }, items = { 'animal_hide_raw' } },
    leather = { label = 'Leder', items = { 'provision_leather' } },
    meat    = { label = 'Fleisch', prefixes = { 'meat_' } },
    fish    = { label = 'Fisch', prefixes = { 'fish_' } },
    crops   = { label = 'Feldfruechte & Mehl', items = { 'provision_wheat', 'provision_corn', 'provision_hops', 'consumable_potato', 'consumable_carrot',
        'provision_flour', 'provision_cornmeal' } },
    herbs   = { label = 'Kraeuter', prefixes = { 'herb_' } },
    honey   = { label = 'Honig & Wachs', items = { 'consumable_honey', 'provision_beeswax' } },
    fuel    = { label = 'Brennstoff', items = { 'provision_firewood', 'provision_coal', 'provision_charcoal' } },
    timber  = { label = 'Bauholz', items = { 'provision_wood_log', 'provision_wood_plank' } },
    metal   = { label = 'Erz & Metall', items = { 'provision_iron_ore', 'provision_copper_ore', 'provision_iron_bar', 'provision_copper_bar',
        'provision_steel', 'provision_nails', 'provision_horseshoe' } },
}

-- Taetigkeiten (fuer Ertragsfaktoren). Andere Module fragen GetYieldFactor(taetigkeit, ort).
Config.Activities = {
    hunting = 'Jagd', trapping = 'Fallenstellerei', fishing = 'Angeln', farming = 'Ackerbau', herbs = 'Kraeutersammeln',
    honey = 'Imkerei', logging = 'Holzschlag', mining = 'Bergbau',
}

---------------------------------------------------------------------------
-- Grundfaktoren je Jahreszeit (fehlender Eintrag = 1.0)
---------------------------------------------------------------------------
Config.Seasons = {
    spring = {
        price = { crops = 1.10, herbs = 0.90, fuel = 0.90, pelts = 0.90, honey = 1.05 },
        yield = { hunting = 1.0, trapping = 0.9, fishing = 1.2, farming = 1.0, herbs = 1.2, honey = 1.0, logging = 1.0, mining = 1.0 },
        text = 'Die Fluesse sind voll, die Saat geht auf. Fische beissen gut, Kraeuter spriessen.',
    },
    summer = {
        price = { crops = 0.95, fuel = 0.80, pelts = 0.80, fish = 0.90, meat = 1.10, honey = 0.90 },
        yield = { hunting = 1.0, trapping = 0.8, fishing = 1.0, farming = 1.2, herbs = 1.2, honey = 1.3, logging = 1.0, mining = 1.0 },
        text = 'Lange Tage, reiche Felder. Fleisch verdirbt schnell und ist gefragt, Brennholz will niemand.',
    },
    autumn = {
        price = { crops = 0.85, fuel = 1.10, pelts = 1.10, meat = 0.95, leather = 1.05 },
        yield = { hunting = 1.2, trapping = 1.1, fishing = 0.9, farming = 0.9, herbs = 0.8, honey = 0.7, logging = 1.1, mining = 1.0 },
        text = 'Erntezeit und Brunft. Das Wild ist fett, die Felle werden dichter.',
    },
    winter = {
        price = { crops = 1.30, fuel = 1.40, pelts = 1.35, leather = 1.15, fish = 1.20, meat = 1.15, timber = 1.10 },
        yield = { hunting = 0.8, trapping = 1.3, fishing = 0.7, farming = 0.0, herbs = 0.2, honey = 0.1, logging = 0.8, mining = 0.9 },
        text = 'Frost und Schnee. Wer Brennholz, Kohle und warme Felle hat, macht gute Geschaefte.',
    },
}

---------------------------------------------------------------------------
-- Saisonale Ereignisse
--   chance   = Wahrscheinlichkeit je echtem Tag (wird stuendlich gewuerfelt)
--   hours    = Dauer von/bis (echte Stunden)
--   regions  = eine davon wird gewuerfelt; fehlt = landesweit
--   weather  = Wetter, das zu Beginn in der Region gesetzt wird (rm_core_bridge SetWeather)
--   price/yield = Faktoren, die zusaetzlich zur Saison gelten
---------------------------------------------------------------------------
Config.Events = {
    spring_flood = {
        label = 'Fruehjahrsflut', seasons = { 'spring' }, chance = 0.06, hours = { 12, 36 }, regions = { 'lemoyne', 'new_hanover' }, weather = 'RAIN',
        price = { timber = 1.15, crops = 1.10 }, yield = { fishing = 0.6, farming = 0.8 },
        text = 'Die Fluesse treten ueber die Ufer. Felder stehen unter Wasser, Bauholz wird knapp.',
    },
    drought = {
        label = 'Duerre', seasons = { 'summer' }, chance = 0.08, hours = { 24, 72 }, regions = { 'new_austin', 'west_elizabeth', 'new_hanover' }, weather = 'HIGHPRESSURE',
        price = { crops = 1.25, meat = 1.10 }, yield = { farming = 0.6, fishing = 0.8, herbs = 0.7 },
        text = 'Seit Wochen kein Regen. Die Ernte vertrocknet, das Vieh magert ab.',
    },
    locusts = {
        label = 'Heuschreckenplage', seasons = { 'summer' }, chance = 0.03, hours = { 12, 24 }, regions = { 'new_hanover', 'west_elizabeth' },
        price = { crops = 1.30 }, yield = { farming = 0.4, herbs = 0.6 },
        text = 'Schwaerme fallen ueber die Felder her. Was uebrig bleibt, wird teuer.',
    },
    harvest_fair = {
        label = 'Erntemarkt', seasons = { 'autumn' }, chance = 0.10, hours = { 24, 48 },
        price = { crops = 1.20, honey = 1.20, meat = 1.10 },
        text = 'Die Staedte feiern die Ernte. Haendler zahlen gut fuer Feldfruechte, Honig und Fleisch.',
    },
    fur_fashion = {
        label = 'Pelzmode in Saint Denis', seasons = { 'autumn', 'winter' }, chance = 0.05, hours = { 48, 96 },
        price = { pelts = 1.30, leather = 1.15 },
        text = 'Die feinen Damen von Saint Denis tragen Pelz. Felle erzielen Spitzenpreise.',
    },
    fever = {
        label = 'Fieberzeit', seasons = { 'autumn', 'winter' }, chance = 0.05, hours = { 24, 72 },
        price = { herbs = 1.40 },
        text = 'Ein Fieber geht um. Aerzte und Kraeuterkundige sind gefragt - wascht euch und haltet euch warm.',
    },
    blizzard = {
        label = 'Schneesturm', seasons = { 'winter' }, chance = 0.10, hours = { 6, 18 }, regions = { 'ambarino', 'new_hanover' }, weather = 'BLIZZARD',
        price = { fuel = 1.30 }, yield = { hunting = 0.5, logging = 0.5, mining = 0.7, fishing = 0.5 },
        text = 'Ein Schneesturm zieht ueber die Berge. Wer kann, bleibt am Feuer.',
    },
}
Config.MaxActiveEvents = 2
Config.Announce = { Gazette = true, Notify = true }

---------------------------------------------------------------------------
-- Stadtbedarf: Die Stadt kauft je Jahreszeit bestimmte Waren an, bezahlt aus der Stadtkasse (kein neues Geld).
--   Stueckpreis = Grundpreis x Preisfaktor (Saisonbeginn) x premium, hoechstens Einkaufspreis der Warenboerse - 1 Cent
--   (sonst koennte man an der Boerse kaufen und mit Gewinn an die Stadt liefern).
---------------------------------------------------------------------------
Config.Demand = {
    Enabled = true,
    Radius = 3.0,
    MaxPerDelivery = 100,
    PersonalDailyCap = 40000,      -- Cent je Charakter und Tag
    Depots = {
        { id = 'valentine', label = 'Vorratslager Valentine', city = 'valentine', coords = vector3(-275.40, 809.80, 119.40), blip = true },
        { id = 'saint_denis', label = 'Stadtlager Saint Denis', city = 'saint_denis', coords = vector3(2637.20, -1222.90, 53.40), blip = true },
        { id = 'blackwater', label = 'Kontorlager Blackwater', city = 'blackwater', coords = vector3(-869.10, -1331.80, 43.40), blip = true },
        { id = 'strawberry', label = 'Gemeindelager Strawberry', city = 'strawberry', coords = vector3(-1788.20, -390.70, 158.80), blip = true },
        { id = 'annesburg', label = 'Werkslager Annesburg', city = 'annesburg', coords = vector3(2928.40, 1305.10, 44.50), blip = true },
    },
    -- base = Grundpreis je Stueck (Cent), falls die Warenboerse die Ware nicht fuehrt
    Seasons = {
        spring = {
            { item = 'provision_wood_plank', qty = 600, premium = 1.10, base = 45 },
            { item = 'provision_nails', qty = 1500, premium = 1.10, base = 22 },
            { item = 'provision_seeds_wheat', qty = 800, premium = 1.05, base = 10 },
        },
        summer = {
            { item = 'consumable_honey', qty = 150, premium = 1.10, base = 120 },
            { item = 'meat_game_raw', qty = 300, premium = 1.10, base = 60 },
            { item = 'provision_wheat', qty = 800, premium = 1.05, base = 30 },
        },
        autumn = {
            { item = 'provision_flour', qty = 500, premium = 1.10, base = 75 },
            { item = 'provision_firewood', qty = 1200, premium = 1.10, base = 25 },
            { item = 'provision_leather', qty = 120, premium = 1.10, base = 260 },
        },
        winter = {
            { item = 'provision_firewood', qty = 2000, premium = 1.15, base = 25 },
            { item = 'provision_coal', qty = 800, premium = 1.15, base = 60 },
            { item = 'provision_leather', qty = 200, premium = 1.15, base = 260 },
            { item = 'meat_venison_raw', qty = 300, premium = 1.10, base = 80 },
        },
    },
    -- Nur diese Staedte haben Bedarf (Schluessel aus rm_core_bridge Config.Treasury.Cities)
    Cities = { 'valentine', 'saint_denis', 'blackwater', 'strawberry', 'annesburg' },
}
