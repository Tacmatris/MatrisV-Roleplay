--[[
    rm_civil_licenses :: config.lua
    Scheine & Ausweise, Geraeteverleih, Imkerei & Kraeutergarten, Waescherei, Sammler, Stadtfuehrer,
    Einstiegsjobs (Schuhputzer, Zeitungsjunge), Sanitaetsdienst und Grundverdienst ohne Festjob.

    Geld in CENT. Alle Koordinaten sind Beispielwerte (ungefaehr) und muessen vor dem Livebetrieb
    auf der eigenen Map geprueft werden (z. B. mit einem Koordinaten-Befehl).
    Zahlungsquellen:
      * Stadtkasse (Treasury)  : Tageloehner, Botengaenge, Sanitaetsdienst, Abdeckerei, Stadtfuehrer-Bonus
                                 (Betrag wird bei Annahme reserviert, damit keine Kasse doppelt verplant wird)
      * NPC-Kundschaft         : Schuhputzer, Zeitungen, Strassenmusik, Sammlerhaendler (mit Stunden-/Tageskappen)
      * Spieler an Spieler     : Waescherei, Trinkgeld, Spenden
]]

Config = {}

Config.UseTarget = 'auto'          -- 'auto' = ox_target wenn gestartet | true | false (RM.Points-Prompts)
Config.InteractRadius = 2.0
Config.ConsentTimeoutMs = 20000
Config.Debug = false

Config.Blips = {
    desk = 'blip_post_office', dealer = 'blip_shop_market_stall', knacker = 'blip_shop_animal_trapper',
    laundry = 'blip_shop_tailor', starter = 'blip_ambient_newspaper',
}

---------------------------------------------------------------------------
-- Meldeaemter (Scheine, Verleih, Auftragsbrett, Botengaenge)
---------------------------------------------------------------------------
Config.Desks = {
    valentine = { label = 'Meldeamt Valentine', city = 'valentine', coords = vector3(-292.10, 793.50, 118.60), blip = true,
        cartSpawn = vector4(-300.40, 780.20, 118.00, 100.0) },
    rhodes = { label = 'Meldeamt Rhodes', city = 'rhodes', coords = vector3(1297.20, -1297.80, 76.30), blip = true,
        cartSpawn = vector4(1290.50, -1310.20, 76.00, 230.0) },
    saint_denis = { label = 'Meldeamt Saint Denis', city = 'saint_denis', coords = vector3(2654.30, -1180.10, 53.20), blip = true,
        cartSpawn = vector4(2660.10, -1170.30, 53.00, 180.0) },
    blackwater = { label = 'Meldeamt Blackwater', city = 'blackwater', coords = vector3(-806.40, -1307.20, 43.70), blip = true,
        cartSpawn = vector4(-798.90, -1315.60, 43.60, 90.0) },
    strawberry = { label = 'Meldeamt Strawberry', city = 'strawberry', coords = vector3(-1798.40, -371.20, 160.40), blip = true },
    armadillo = { label = 'Meldeamt Armadillo', city = 'armadillo', coords = vector3(-3660.10, -2611.40, -13.70), blip = true },
}

---------------------------------------------------------------------------
-- Scheine & Ausweise
--   desk      = am Meldeamt selbst beantragbar (NPC-Beamter)
--   quiz      = Pruefung am Schalter (Antworten prueft der Server)
--   requires  = vorher noetige gueltige Scheine
--   issuerCap = nur durch Spieler mit dieser Capability ausstellbar (z. B. Sheriff)
--   noWarrant / noFines / cleanDays = Fuehrungszeugnis (rm_law)
-- Spieler mit civil.issue_id koennen jeden Schein ohne issuerCap auch persoenlich ausstellen (muendliche Pruefung).
---------------------------------------------------------------------------
Config.Licenses = {
    id       = { label = 'Buergerausweis', item = 'document_id_papers', fee = 500, validDays = 90, desk = true, order = 1 },
    travel   = { label = 'Reiseausweis', item = 'document_travel_pass', fee = 1500, validDays = 30, desk = true, requires = { 'id' }, noWarrant = true, order = 2 },
    fishing  = { label = 'Angelschein', item = 'document_fishing_license', fee = 800, validDays = 28, desk = true, quiz = 'fishing', requires = { 'id' }, order = 3 },
    hunting  = { label = 'Jagdschein', item = 'document_hunting_license', fee = 1500, validDays = 28, desk = true, quiz = 'hunting', requires = { 'id' }, noWarrant = true, order = 4 },
    coach    = { label = 'Kutschen- & Fuehrerschein', item = 'document_coach_license', fee = 2000, validDays = 56, desk = true, quiz = 'coach', requires = { 'id' }, order = 5 },
    mining   = { label = 'Schuerfschein', item = 'document_mining_license', fee = 2500, validDays = 28, desk = true, requires = { 'id' }, order = 6 },
    logging  = { label = 'Holzschein', item = 'document_logging_license', fee = 2000, validDays = 28, desk = true, requires = { 'id' }, order = 7 },
    trade    = { label = 'Handels- & Marktschein', item = 'document_trade_license', fee = 1500, validDays = 28, desk = true, requires = { 'id' }, noWarrant = true, order = 8 },
    weapon   = { label = 'Waffen-Trageschein', item = 'document_weapon_license', fee = 5000, validDays = 56, desk = false, issuerCap = 'civil.issue_weapon_license',
                 requires = { 'id' }, noWarrant = true, noFines = true, cleanDays = 14, order = 9 },
    guide    = { label = 'Guide-Schein', item = 'document_guide_license', fee = 3000, validDays = 56, desk = true, quiz = 'guide', requires = { 'id' }, minPlaytime = 120, order = 10 },
}
Config.LicenseRenewDays = 7            -- Verlaengerung erst in den letzten N Tagen (sonst 'not_due')
Config.LicenseRenewFactor = 0.5        -- Verlaengerung = halbe Gebuehr
-- Fuehrungszeugnis: diese Akteneintraege (rm_law) innerhalb von cleanDays sperren den Schein
Config.DisqualifyingRecords = { 'jail', 'wanted', 'warrant', 'forgery', 'escape', 'combat_log' }

-- Wer darf Scheine kontrollieren (eine Capability genuegt). Einziehen bleibt bei rm_law (law.confiscate_license).
Config.InspectCaps = { 'civil.inspect_id', 'law.inspect_documents', 'economy.customs_inspect' }

---------------------------------------------------------------------------
-- Pruefungen (Antworten werden NIE an den Client geschickt; der Server mischt die Reihenfolge)
---------------------------------------------------------------------------
Config.Quiz = { FailCooldownMinutes = 10, TimeLimitSeconds = 180 }
Config.Quizzes = {
    fishing = { label = 'Angelpruefung', count = 4, pass = 3, questions = {
        { q = 'Was gehoert zu jedem Angelausflug in die Tasche?', a = { 'Der eigene, gueltige Angelschein', 'Der Schein eines Freundes', 'Eine Quittung des Kraemers' }, c = 1 },
        { q = 'Welcher Koeder eignet sich fuer Flussfische besonders?', a = { 'Fluss-Kunstkoeder', 'Kaese fuer Hechte im Salzwasser', 'Gar keiner' }, c = 1 },
        { q = 'Was tust du mit untermassigen Fischen?', a = { 'Zuruecksetzen', 'Verkaufen', 'Als Koeder verwenden' }, c = 1 },
        { q = 'Wem gehoert ein gemieteter Angelstock?', a = { 'Dem Meldeamt bis zur Rueckgabe', 'Dem Mieter fuer immer', 'Dem, der ihn findet' }, c = 1 },
        { q = 'Wo ist das Angeln mit Dynamit erlaubt?', a = { 'Nirgends', 'Am Flat Iron Lake', 'Nachts ueberall' }, c = 1 },
        { q = 'Wie lange gilt ein Angelschein?', a = { 'Vier Wochen', 'Ein Leben lang', 'Einen Tag' }, c = 1 },
    } },
    hunting = { label = 'Jaegerpruefung', count = 4, pass = 3, questions = {
        { q = 'Was ist vor dem Schuss sicherzustellen?', a = { 'Ein freies Schussfeld ohne Menschen dahinter', 'Dass der Wind von hinten kommt', 'Dass der Sheriff zusieht' }, c = 1 },
        { q = 'Welche Waffe ist fuer Kleinwild geeignet?', a = { 'Pfeil und Bogen oder Varmint-Gewehr', 'Schrotflinte aus naechster Naehe', 'Dynamit' }, c = 1 },
        { q = 'Wie wird ein Tierkadaver am Wegesrand behandelt?', a = { 'Zur Abdeckerei bringen oder melden', 'Liegen lassen', 'In den Fluss werfen' }, c = 1 },
        { q = 'Wer darf Jagdscheine kontrollieren?', a = { 'Sheriff, Marshal und Meldeamt', 'Jeder Fremde', 'Niemand' }, c = 1 },
        { q = 'Was droht bei Jagd ohne Schein?', a = { 'Bussgeld und Einzug der Beute', 'Ein Orden', 'Nichts' }, c = 1 },
        { q = 'Darf ein Jagdschein verliehen werden?', a = { 'Nein, er gilt nur fuer den Inhaber', 'Ja, gegen Gebuehr', 'Nur an Verwandte' }, c = 1 },
    } },
    coach = { label = 'Kutscherpruefung', count = 4, pass = 3, questions = {
        { q = 'Auf welcher Strassenseite faehrt man in den Staedten?', a = { 'Rechts', 'Links', 'In der Mitte' }, c = 1 },
        { q = 'Was tust du vor einer Fussgaengergruppe?', a = { 'Langsam fahren und ausweichen', 'Laut rufen und durchfahren', 'Die Peitsche knallen lassen' }, c = 1 },
        { q = 'Wann muessen Laternen brennen?', a = { 'Bei Dunkelheit und Nebel', 'Nur sonntags', 'Nie' }, c = 1 },
        { q = 'Was gehoert vor jeder Fahrt geprueft?', a = { 'Geschirr, Raeder und Bremse', 'Nur das Wetter', 'Der Fahrpreis' }, c = 1 },
        { q = 'Wer hat an Bahnuebergaengen Vorrang?', a = { 'Der Zug', 'Die Kutsche', 'Wer zuerst ruft' }, c = 1 },
        { q = 'Darf ein Mietkarren verliehen werden?', a = { 'Nein, nur der Mieter fuehrt ihn', 'Ja, jederzeit', 'Nur an Fremde' }, c = 1 },
    } },
    guide = { label = 'Fremdenfuehrer-Pruefung', count = 5, pass = 4, questions = {
        { q = 'An welchem Gewaesser liegt Saint Denis?', a = { 'Am Lannahechee und den Bayous', 'Am Flat Iron Lake', 'Am O\'Creagh\'s Run' }, c = 1 },
        { q = 'Welche zwei Familien lagen in Rhodes in Fehde?', a = { 'Gray und Braithwaite', 'Cornwall und Fussar', 'Pinkerton und Milton' }, c = 1 },
        { q = 'Wovon lebt Valentine vor allem?', a = { 'Vom Viehhandel', 'Vom Walfang', 'Vom Silberbergbau' }, c = 1 },
        { q = 'Welche Stadt ist fuer ihre Kohlemine bekannt?', a = { 'Annesburg', 'Strawberry', 'Tumbleweed' }, c = 1 },
        { q = 'Wann finden Geistertouren statt?', a = { 'Nur nach Einbruch der Nacht', 'Mittags', 'Nur im Sommer' }, c = 1 },
        { q = 'Was tut ein Guide, wenn ein Gast zurueckfaellt?', a = { 'Warten und die Gruppe zusammenhalten', 'Weiterreiten', 'Die Tour abbrechen und kassieren' }, c = 1 },
        { q = 'Wo liegt Blackwater?', a = { 'Am Flat Iron Lake in West Elizabeth', 'In den Grizzlies', 'In New Austin' }, c = 1 },
    } },
}

---------------------------------------------------------------------------
-- Geraeteverleih (an jedem Meldeamt). Kaution >= Warenwert, damit Behalten sich nie lohnt.
-- Leihgut ist an den Mieter gebunden (ox-Hook blockiert Weitergabe, Ablegen und Einlagern).
---------------------------------------------------------------------------
Config.Rentals = {
    MaxActive = 2,
    GraceMinutes = 10,          -- Kulanz nach Ablauf
    ForfeitAfterHours = 12,     -- danach: Kaution verfallen, Leihgut wird eingezogen
    Items = {
        rod     = { label = 'Angelrute', item = 'WEAPON_FISHINGROD', deposit = 2000, hourly = 100, lateFee = 250, maxHours = 8 },
        pickaxe = { label = 'Spitzhacke', item = 'kit_pickaxe', deposit = 1500, hourly = 80, lateFee = 200, maxHours = 8 },
        axe     = { label = 'Axt', item = 'kit_axe', deposit = 1500, hourly = 80, lateFee = 200, maxHours = 8 },
        camera  = { label = 'Kamera', item = 'WEAPON_KIT_CAMERA', deposit = 6000, hourly = 300, lateFee = 600, maxHours = 6 },
        handcart = { label = 'Handkarren', vehicle = 'cart01', deposit = 4000, hourly = 200, lateFee = 500, maxHours = 6, returnRadius = 15.0 },
    },
}

---------------------------------------------------------------------------
-- Imkerei & Kraeutergarten (Pacht pro Woche, Ertrag nach Wetter & Jahreszeit aus rm_core_bridge)
---------------------------------------------------------------------------
Config.Apiary = {
    RentPerWeek = 1500, MaxPerChar = 2, MaxStock = 12, BaseRatePerHour = 0.5,
    TendSeconds = 8, HarvestSeconds = 10, TendCooldownMinutes = 60, TendBoost = 25, DecayPerDay = 12,
    WaxPerHoney = 3,           -- je 3 Honig 1 Wachs
    HoneyItem = 'consumable_honey', WaxItem = 'provision_beeswax',
    Season = { spring = 1.0, summer = 1.3, autumn = 0.7, winter = 0.1 },
    Temp = { { max = 5, f = 0.0 }, { max = 12, f = 0.4 }, { max = 30, f = 1.0 }, { max = 99, f = 0.6 } },
    Weather = { RAIN = 0.3, SHOWER = 0.3, DRIZZLE = 0.5, THUNDER = 0.2, THUNDERSTORM = 0.1, HURRICANE = 0.0, SNOW = 0.0, SNOWLIGHT = 0.1,
        BLIZZARD = 0.0, GROUNDBLIZZARD = 0.0, WHITEOUT = 0.0, SLEET = 0.1, HAIL = 0.0, FOG = 0.7, MISTY = 0.8 },
    Hives = {
        { id = 'emerald_1', label = 'Bienenstock Emerald Ranch', coords = vector3(1426.20, 318.70, 88.40) },
        { id = 'emerald_2', label = 'Bienenstock Emerald Ranch (Wiese)', coords = vector3(1436.80, 330.10, 88.90) },
        { id = 'valentine_1', label = 'Bienenstock Valentine Weide', coords = vector3(-366.40, 688.20, 116.10) },
        { id = 'rhodes_1', label = 'Bienenstock Rhodes Obstgarten', coords = vector3(1366.10, -1150.40, 79.20) },
        { id = 'strawberry_1', label = 'Bienenstock Strawberry Lichtung', coords = vector3(-1746.20, -436.90, 154.10) },
        { id = 'blackwater_1', label = 'Bienenstock Blackwater Farm', coords = vector3(-922.50, -1196.40, 51.80) },
    },
}

Config.HerbGarden = {
    RentPerWeek = 800, MaxPerChar = 2, PlantSeconds = 6, HarvestSeconds = 8, WaterSeconds = 5,
    WaterItem = 'kit_watering_can', WaterSpeedup = 0.25,       -- Giessen verkuerzt die Restzeit um 25 % (einmal je Saat)
    WitherHours = 24,                                          -- reif und nicht geerntet -> verwelkt
    Plants = {
        chamomile = { label = 'Kamille', item = 'herb_chamomile', growHours = 3, yield = { 3, 5 }, seasons = { spring = 1.0, summer = 1.0, autumn = 0.6 } },
        mint      = { label = 'Wilde Minze', item = 'herb_wild_mint', growHours = 2, yield = { 3, 5 }, seasons = { spring = 1.0, summer = 1.0, autumn = 0.8 } },
        yarrow    = { label = 'Schafgarbe', item = 'herb_yarrow', growHours = 3, yield = { 2, 4 }, seasons = { spring = 0.8, summer = 1.0, autumn = 0.8 } },
        oregano   = { label = 'Oregano', item = 'herb_oregano', growHours = 3, yield = { 2, 4 }, seasons = { summer = 1.0, autumn = 0.7 } },
        sage      = { label = 'Roter Salbei', item = 'herb_red_sage', growHours = 4, yield = { 2, 3 }, seasons = { spring = 0.7, summer = 1.0 } },
        ginseng   = { label = 'Amerikanischer Ginseng', item = 'herb_american_ginseng', growHours = 6, yield = { 1, 2 }, seasons = { autumn = 1.0, spring = 0.5 } },
    },
    Beds = {
        { id = 'valentine_bed_1', label = 'Kraeuterbeet Valentine', coords = vector3(-357.80, 694.60, 116.30) },
        { id = 'valentine_bed_2', label = 'Kraeuterbeet Valentine (Zaun)', coords = vector3(-361.20, 699.10, 116.50) },
        { id = 'rhodes_bed_1', label = 'Kraeuterbeet Rhodes', coords = vector3(1372.40, -1145.20, 79.00) },
        { id = 'saint_denis_bed_1', label = 'Kraeuterbeet Saint Denis (Hinterhof)', coords = vector3(2560.30, -1185.40, 53.40) },
        { id = 'strawberry_bed_1', label = 'Kraeuterbeet Strawberry', coords = vector3(-1752.60, -431.20, 154.40) },
    },
}

-- Verarbeitung an jedem gepachteten Stock oder Beet
Config.Crafting = {
    candle   = { label = 'Kerzen ziehen', seconds = 10, inputs = { provision_beeswax = 2 }, output = { item = 'kit_candle', count = 2 } },
    ointment = { label = 'Heilsalbe ruehren', seconds = 12, inputs = { provision_beeswax = 1, consumable_honey = 1, herb_yarrow = 1 }, output = { item = 'consumable_ointment', count = 1 } },
}

---------------------------------------------------------------------------
-- Waescherei & Schneiderei (Dienst am Mitspieler gegen Lohn/Trinkgeld)
---------------------------------------------------------------------------
Config.Laundry = {
    PairCooldownMinutes = 10, CustomerRadius = 3.0,
    Services = {
        clean = { label = 'Reinigen (Schlamm & Blut)', seconds = 10, min = 50, max = 1500 },
        mend  = { label = 'Flicken', seconds = 14, min = 100, max = 2000 },
        dye   = { label = 'Umfaerben', seconds = 18, min = 200, max = 3000 },
    },
    -- Farbnamen fuer das Umfaerben (ein Kleidungs-Skript reagiert auf 'rm_civil_licenses:clothingDyed')
    Colors = { 'schwarz', 'braun', 'grau', 'dunkelblau', 'dunkelgruen', 'weinrot', 'beige', 'ocker' },
    Spots = {
        { id = 'valentine', label = 'Waschzuber Valentine', coords = vector3(-312.60, 772.40, 117.80), blip = true },
        { id = 'saint_denis', label = 'Waescherei Saint Denis', coords = vector3(2551.40, -1171.80, 53.60), blip = true },
        { id = 'rhodes', label = 'Waschzuber Rhodes', coords = vector3(1312.70, -1340.10, 77.40) },
        { id = 'blackwater', label = 'Waescherei Blackwater', coords = vector3(-835.10, -1296.30, 43.50) },
    },
}

---------------------------------------------------------------------------
-- Muenz- & Briefmarkensammler (NPC-Haendler, Sets mit Bonus, Uebergabe an rm_auctions)
---------------------------------------------------------------------------
Config.Collectors = {
    DailyCap = 30000,         -- hoechstens 300 $ Haendlerumsatz je Charakter und Tag
    Dealers = {
        { id = 'saint_denis', label = 'Muenz- & Markenhandlung Saint Denis', city = 'saint_denis', coords = vector3(2709.40, -1287.30, 49.60), blip = true },
        { id = 'valentine', label = 'Sammlerecke Valentine', city = 'valentine', coords = vector3(-320.10, 799.60, 117.90), blip = true },
        { id = 'blackwater', label = 'Kuriositaeten Blackwater', city = 'blackwater', coords = vector3(-783.60, -1318.90, 43.90) },
    },
    Prices = {
        collectible_coin_large_cent = 150, collectible_coin_indian_head_cent = 120, collectible_coin_half_dime = 200, collectible_coin_shield_nickel = 180,
        collectible_coin_seated_liberty_dollar = 900, collectible_coin_morgan_dollar = 800, collectible_coin_trade_dollar = 1200,
        collectible_coin_gold_eagle = 2500, collectible_coin_double_eagle = 4500, collectible_coin_mexican_peso = 600,
        collectible_coin_spanish_doubloon = 3500, collectible_coin_confederate_note = 400,
        collectible_stamp_franklin_1c = 80, collectible_stamp_washington_2c = 100, collectible_stamp_pony_express = 900,
        collectible_stamp_columbian_1893 = 600, collectible_stamp_trans_mississippi = 700, collectible_stamp_postmark_saint_denis = 250,
        collectible_stamp_postmark_blackwater = 250, collectible_stamp_postmark_tumbleweed = 1500,
    },
    Sets = {
        union_small = { label = 'Kleingeld der Union', bonus = 1500, items = { 'collectible_coin_large_cent', 'collectible_coin_indian_head_cent', 'collectible_coin_half_dime', 'collectible_coin_shield_nickel' } },
        silver = { label = 'Silberdollars', bonus = 2500, items = { 'collectible_coin_seated_liberty_dollar', 'collectible_coin_morgan_dollar', 'collectible_coin_trade_dollar' } },
        gold = { label = 'Goldpraegungen', bonus = 5000, items = { 'collectible_coin_gold_eagle', 'collectible_coin_double_eagle' } },
        foreign = { label = 'Fremde Waehrungen', bonus = 3000, items = { 'collectible_coin_mexican_peso', 'collectible_coin_spanish_doubloon', 'collectible_coin_confederate_note' } },
        stamps = { label = 'Briefmarken der Union', bonus = 2000, items = { 'collectible_stamp_franklin_1c', 'collectible_stamp_washington_2c', 'collectible_stamp_columbian_1893', 'collectible_stamp_trans_mississippi' } },
        postmarks = { label = 'Poststempel des Westens', bonus = 3500, items = { 'collectible_stamp_postmark_saint_denis', 'collectible_stamp_postmark_blackwater', 'collectible_stamp_postmark_tumbleweed', 'collectible_stamp_pony_express' } },
    },
    -- Funde bei Taetigkeiten (Pakete sortieren, Aufraeumen, Botengaenge). Gewichtung w.
    Drops = {
        common = { { item = 'collectible_coin_large_cent', w = 30 }, { item = 'collectible_coin_indian_head_cent', w = 30 }, { item = 'collectible_coin_shield_nickel', w = 20 },
            { item = 'collectible_coin_half_dime', w = 15 }, { item = 'collectible_stamp_franklin_1c', w = 30 }, { item = 'collectible_stamp_washington_2c', w = 25 },
            { item = 'collectible_stamp_postmark_saint_denis', w = 10 }, { item = 'collectible_stamp_postmark_blackwater', w = 10 } },
        rare = { { item = 'collectible_coin_morgan_dollar', w = 20 }, { item = 'collectible_coin_seated_liberty_dollar', w = 20 }, { item = 'collectible_coin_trade_dollar', w = 10 },
            { item = 'collectible_stamp_columbian_1893', w = 15 }, { item = 'collectible_stamp_trans_mississippi', w = 15 }, { item = 'collectible_stamp_pony_express', w = 6 },
            { item = 'collectible_coin_mexican_peso', w = 10 }, { item = 'collectible_coin_confederate_note', w = 8 }, { item = 'collectible_stamp_postmark_tumbleweed', w = 3 },
            { item = 'collectible_coin_gold_eagle', w = 3 }, { item = 'collectible_coin_spanish_doubloon', w = 1 } },
        RareShare = 0.12,     -- Anteil seltener Funde an allen Funden
    },
    Auction = { Enabled = true, MinPrice = 100, MaxPrice = 1000000 },
}

---------------------------------------------------------------------------
-- Stadtfuehrer & Geistertouren (Guide-Schein noetig)
---------------------------------------------------------------------------
Config.Guides = {
    MaxTourists = 8, JoinRadius = 20.0, CheckpointRadius = 8.0, GroupRadius = 30.0, PresentShare = 0.5,
    MaxMinutes = 45, TipMax = 2000, TipWindowMinutes = 10,
    CityBonusPerTourist = 300, BonusMaxTourists = 6, BonusDailyMax = 6000,     -- aus der Stadtkasse, nur fuer verschiedene Gaeste
    NightFrom = 21, NightTo = 4,
    Tours = {
        valentine_cattle = { label = 'Valentine: Viehmarkt & Saloons', city = 'valentine', start = vector3(-262.80, 783.10, 118.30), checkpoints = {
            { coords = vector3(-219.60, 649.30, 113.40), title = 'Der Viehhof', text = 'Hier wechseln jeden Morgen hunderte Rinder den Besitzer. Wer in Valentine reich wird, wird es mit Hoernern und Hufen.' },
            { coords = vector3(-311.20, 805.30, 118.60), title = 'Smithfield\'s Saloon', text = 'Der aelteste Saloon der Stadt. Die Einschuesse in der Theke stammen aus dem Winter, als zwei Viehtreiber um dieselbe Taenzerin wetteten.' },
            { coords = vector3(-278.40, 805.40, 119.40), title = 'Das Sheriff-Buero', text = 'Sheriff Malloy haelt hier die Ordnung - die Zellen sind selten lange leer.' },
            { coords = vector3(-174.20, 633.70, 114.10), title = 'Der Bahnhof', text = 'Seit die Schienen hier ankamen, ist Valentine kein Kuhdorf mehr - nur noch ein grosses.' },
        } },
        rhodes_feud = { label = 'Rhodes: Die Fehde der Familien', city = 'rhodes', start = vector3(1290.10, -1290.40, 76.40), checkpoints = {
            { coords = vector3(1359.20, -1302.10, 77.80), title = 'Das Sheriff-Buero der Grays', text = 'Die Grays stellen den Sheriff, die Braithwaites das Geld. Beide behaupten, die Stadt gehoere ihnen.' },
            { coords = vector3(1340.10, -1374.50, 80.40), title = 'Der Saloon', text = 'Neutraler Boden - jedenfalls bis zum dritten Whiskey.' },
            { coords = vector3(1231.40, -1296.80, 76.90), title = 'Bahnhof Rhodes', text = 'Tabak und Baumwolle verlassen von hier den Sueden. Wer die Ladung kontrolliert, kontrolliert die Fehde.' },
        } },
        saint_denis_ghost = { label = 'Geistertour Saint Denis', city = 'saint_denis', night = true, start = vector3(2630.20, -1225.10, 53.30), checkpoints = {
            { coords = vector3(2733.60, -1199.80, 48.70), title = 'Die Gasse der Laternenanzuender', text = 'Man sagt, ein Laternenanzuender drehe hier noch immer seine Runde - nur dass seine Lampen nie brennen.' },
            { coords = vector3(2716.40, -1072.10, 47.20), title = 'Der alte Friedhof', text = 'Die Graeber liegen hier ueber der Erde, denn der Sumpf gibt nichts zurueck - fast nichts.' },
            { coords = vector3(2840.30, -1235.60, 46.90), title = 'Das verlassene Opernhaus', text = 'Bei Vollmond hoert man eine Arie aus dem leeren Saal. Niemand hat die Saengerin je gesehen.' },
            { coords = vector3(2747.50, -1397.80, 46.20), title = 'Der Hafen', text = 'Hier verschwanden in einer Nebelnacht drei Hafenarbeiter. Am Morgen lagen nur ihre Muetzen auf dem Steg.' },
        } },
        blackwater_new = { label = 'Blackwater: Die moderne Stadt', city = 'blackwater', start = vector3(-813.10, -1290.20, 43.60), checkpoints = {
            { coords = vector3(-813.70, -1277.10, 43.60), title = 'Die Bank', text = 'Blackwater ist stolz auf Recht und Ordnung - die Bank hat das sicherste Schloss westlich des Lannahechee.' },
            { coords = vector3(-875.20, -1329.40, 43.90), title = 'Der Bahnhof & Postamt', text = 'Von hier gehen Briefe bis nach New York. Briefmarkensammler zahlen fuer einen Blackwater-Stempel gutes Geld.' },
            { coords = vector3(-757.30, -1268.10, 44.00), title = 'Das Marshal-Buero', text = 'Hier sitzt die Agentur, die den Westen zaehmen will. Ob es ihr gelingt, ist eine andere Frage.' },
        } },
    },
}

---------------------------------------------------------------------------
-- Einstiegsjobs (sofort spielbar, ohne Schein). Neulinge bekommen einen Bonus.
---------------------------------------------------------------------------
Config.Starter = {
    HintMinutes = 15,             -- Hinweis + Wegpunkt fuer Spieler in ihren ersten 15 Minuten
    BonusPlaytimeMinutes = 600, BonusFactor = 1.5,
    Shoeshine = {
        Seconds = 8, CooldownSeconds = 40, Pay = { 15, 40 }, HourlyCap = 1500,
        Spots = {
            { id = 'valentine', city = 'valentine', label = 'Schuhputzstand Valentine', coords = vector3(-302.80, 795.10, 118.30) },
            { id = 'saint_denis', city = 'saint_denis', label = 'Schuhputzstand Saint Denis', coords = vector3(2640.40, -1240.20, 53.20) },
            { id = 'rhodes', city = 'rhodes', label = 'Schuhputzstand Rhodes', coords = vector3(1300.60, -1290.10, 76.30) },
            { id = 'blackwater', city = 'blackwater', label = 'Schuhputzstand Blackwater', coords = vector3(-820.30, -1300.40, 43.60) },
        },
    },
    Newspaper = {
        Item = 'document_newspaper', Bundle = 8, Seconds = 6, Price = 25, SellPerCall = { 1, 3 }, CornerCooldownMinutes = 4, HourlyCap = 2000,
        Stands = {
            { id = 'valentine', city = 'valentine', label = 'Zeitungsausgabe Valentine', coords = vector3(-286.50, 786.20, 118.50) },
            { id = 'saint_denis', city = 'saint_denis', label = 'Zeitungsausgabe Saint Denis', coords = vector3(2690.20, -1347.10, 49.10) },
            { id = 'blackwater', city = 'blackwater', label = 'Zeitungsausgabe Blackwater', coords = vector3(-800.20, -1310.50, 43.70) },
        },
        Corners = {
            { id = 'val_a', city = 'valentine', coords = vector3(-262.10, 772.40, 118.00) }, { id = 'val_b', city = 'valentine', coords = vector3(-330.40, 770.30, 116.80) },
            { id = 'val_c', city = 'valentine', coords = vector3(-200.30, 640.20, 113.40) },
            { id = 'sd_a', city = 'saint_denis', coords = vector3(2633.10, -1290.40, 52.30) }, { id = 'sd_b', city = 'saint_denis', coords = vector3(2725.20, -1240.30, 50.00) },
            { id = 'sd_c', city = 'saint_denis', coords = vector3(2745.10, -1380.20, 46.30) },
            { id = 'bw_a', city = 'blackwater', coords = vector3(-783.30, -1300.10, 43.80) }, { id = 'bw_b', city = 'blackwater', coords = vector3(-850.40, -1325.20, 43.80) },
        },
    },
}

---------------------------------------------------------------------------
-- Sanitaetsdienst: Muell & Kadaver beseitigen (Stadtkasse), Abdeckerei, Seuchen-Ticks (rm_doctor)
---------------------------------------------------------------------------
Config.Sanitation = {
    SpawnIntervalMinutes = 10, MaxActivePerCity = 4, Seconds = { litter = 8, carcass = 12 },
    Pay = { litter = 60, carcass = 150 }, ServiceFactor = 1.5,   -- civil.sanitation im Dienst: x1.5
    HourlyCap = 2500, CoinChance = 0.06,
    Disease = { Threshold = 3, TickMinutes = 15, Chance = 0.08, Severity = 1 },
    Spots = {
        { id = 'val_1', city = 'valentine', kind = 'litter', coords = vector3(-270.10, 760.20, 117.60) },
        { id = 'val_2', city = 'valentine', kind = 'carcass', coords = vector3(-340.20, 740.10, 116.50) },
        { id = 'val_3', city = 'valentine', kind = 'litter', coords = vector3(-235.40, 690.30, 113.80) },
        { id = 'val_4', city = 'valentine', kind = 'litter', coords = vector3(-300.30, 820.40, 118.90) },
        { id = 'val_5', city = 'valentine', kind = 'carcass', coords = vector3(-205.20, 660.10, 113.20) },
        { id = 'sd_1', city = 'saint_denis', kind = 'litter', coords = vector3(2610.30, -1260.20, 52.80) },
        { id = 'sd_2', city = 'saint_denis', kind = 'litter', coords = vector3(2700.10, -1300.40, 49.40) },
        { id = 'sd_3', city = 'saint_denis', kind = 'carcass', coords = vector3(2780.20, -1350.10, 46.10) },
        { id = 'sd_4', city = 'saint_denis', kind = 'litter', coords = vector3(2560.40, -1220.30, 53.20) },
        { id = 'sd_5', city = 'saint_denis', kind = 'carcass', coords = vector3(2690.30, -1180.20, 52.00) },
        { id = 'rh_1', city = 'rhodes', kind = 'litter', coords = vector3(1320.10, -1310.30, 76.80) },
        { id = 'rh_2', city = 'rhodes', kind = 'carcass', coords = vector3(1260.20, -1270.10, 75.80) },
        { id = 'rh_3', city = 'rhodes', kind = 'litter', coords = vector3(1350.30, -1350.20, 78.20) },
        { id = 'bw_1', city = 'blackwater', kind = 'litter', coords = vector3(-790.30, -1280.10, 43.70) },
        { id = 'bw_2', city = 'blackwater', kind = 'carcass', coords = vector3(-860.20, -1290.30, 43.40) },
        { id = 'bw_3', city = 'blackwater', kind = 'litter', coords = vector3(-830.10, -1340.20, 43.70) },
    },
    Knackers = {
        { id = 'valentine', city = 'valentine', label = 'Abdeckerei Valentine', coords = vector3(-341.20, 767.40, 116.40), blip = true },
        { id = 'saint_denis', city = 'saint_denis', label = 'Abdeckerei Saint Denis', coords = vector3(2816.30, -1330.20, 46.40), blip = true },
        { id = 'rhodes', city = 'rhodes', label = 'Abdeckerei Rhodes', coords = vector3(1297.40, -1277.30, 75.90) },
    },
    -- Kleintier-Kadaver (Items) -> Preis je Stueck aus der Stadtkasse
    Carcasses = {
        carcass_rat = 20, carcass_bat = 15, carcass_chipmunk = 15, carcass_squirrel = 20, carcass_opossum = 30, carcass_skunk = 40,
        carcass_raccoon = 35, carcass_snake = 30, carcass_frog = 10, carcass_muskrat = 30, carcass_armadillo = 30, carcass_bird = 10,
    },
    CarcassDailyCap = 3000,
}

---------------------------------------------------------------------------
-- Grundverdienst ohne Festjob
---------------------------------------------------------------------------
Config.Fishing = {
    RequireLicense = true, Rods = { 'WEAPON_FISHINGROD' }, Seconds = { 12, 20 }, CooldownSeconds = 20, HourlyCatchCap = 40,
    MissChance = 0.25, WinterFactor = 0.6, NightBonus = 1.15,
    -- Koeder -> Eignung je Gewaessertyp (Faktor auf Fangchance) und Seltenheits-Faktor
    Baits = {
        bait_worm = { lake = 1.0, river = 1.0, swamp = 0.9, coast = 0.6 }, bait_cricket = { lake = 1.0, river = 1.1, swamp = 0.8, coast = 0.5 },
        bait_bread = { lake = 0.9, river = 0.8, swamp = 0.9, coast = 0.7 }, bait_corn = { lake = 1.0, river = 0.8, swamp = 0.8, coast = 0.5 },
        bait_cheese = { lake = 0.8, river = 0.8, swamp = 1.0, coast = 0.7 }, bait_crayfish = { lake = 0.9, river = 0.9, swamp = 1.1, coast = 1.1 },
        bait_lure_lake = { lake = 1.3, river = 0.8, swamp = 0.8, coast = 0.8 }, bait_lure_river = { lake = 0.8, river = 1.3, swamp = 0.8, coast = 0.8 },
        bait_lure_swamp = { lake = 0.8, river = 0.8, swamp = 1.3, coast = 0.9 },
        bait_lure_lake_special = { lake = 1.5, river = 0.9, swamp = 0.9, coast = 0.9, rare = 3.0 },
        bait_lure_river_special = { lake = 0.9, river = 1.5, swamp = 0.9, coast = 0.9, rare = 3.0 },
        bait_lure_swamp_special = { lake = 0.9, river = 0.9, swamp = 1.5, coast = 1.0, rare = 3.0 },
    },
    Loot = {
        lake = { { item = 'fish_bluegill', w = 30 }, { item = 'fish_perch', w = 25 }, { item = 'fish_rock_bass', w = 15 }, { item = 'fish_largemouth_bass', w = 12 },
            { item = 'fish_chain_pickerel', w = 8 }, { item = 'fish_northern_pike', w = 5 }, { item = 'fish_lake_sturgeon', w = 3 } },
        river = { { item = 'fish_rock_bass', w = 25 }, { item = 'fish_smallmouth_bass', w = 20 }, { item = 'fish_redfin_pickerel', w = 18 }, { item = 'fish_steelhead_trout', w = 14 },
            { item = 'fish_channel_catfish', w = 10 }, { item = 'fish_sockeye_salmon', w = 8 }, { item = 'fish_muskie', w = 4 } },
        swamp = { { item = 'fish_bullhead_catfish', w = 30 }, { item = 'fish_crayfish', w = 25 }, { item = 'fish_frog_legs', w = 15 }, { item = 'fish_channel_catfish', w = 15 },
            { item = 'fish_longnose_gar', w = 8 }, { item = 'fish_chain_pickerel', w = 7 } },
        coast = { { item = 'fish_crayfish', w = 30 }, { item = 'fish_channel_catfish', w = 20 }, { item = 'fish_longnose_gar', w = 15 }, { item = 'fish_bullhead_catfish', w = 20 } },
    },
    Rare = { Chance = 0.01, Items = {
        lake = { 'fish_legendary_bluegill', 'fish_legendary_largemouth_bass', 'fish_legendary_lake_sturgeon', 'fish_legendary_northern_pike', 'fish_legendary_perch' },
        river = { 'fish_legendary_smallmouth_bass', 'fish_legendary_steelhead_trout', 'fish_legendary_sockeye_salmon', 'fish_legendary_muskie', 'fish_legendary_redfin_pickerel' },
        swamp = { 'fish_legendary_bullhead_catfish', 'fish_legendary_longnose_gar', 'fish_legendary_channel_catfish', 'fish_legendary_chain_pickerel' },
        coast = { 'fish_legendary_longnose_gar' },
    } },
    Spots = {
        { id = 'flat_iron_south', label = 'Flat Iron Lake (Sued)', kind = 'lake', coords = vector3(560.40, -990.20, 41.90), radius = 30.0 },
        { id = 'flat_iron_bw', label = 'Flat Iron Lake (Blackwater-Steg)', kind = 'lake', coords = vector3(-760.20, -1380.30, 41.50), radius = 25.0 },
        { id = 'dakota_valentine', label = 'Dakota River bei Valentine', kind = 'river', coords = vector3(-412.30, 474.20, 103.10), radius = 30.0 },
        { id = 'kamassa', label = 'Kamassa River', kind = 'river', coords = vector3(2350.10, 300.40, 50.20), radius = 30.0 },
        { id = 'lagras', label = 'Bayou bei Lagras', kind = 'swamp', coords = vector3(2125.40, -620.10, 41.60), radius = 30.0 },
        { id = 'bayou_nwa', label = 'Bayou Nwa', kind = 'swamp', coords = vector3(2350.30, -900.40, 41.80), radius = 30.0 },
        { id = 'sd_harbor', label = 'Hafen Saint Denis', kind = 'coast', coords = vector3(2830.10, -1510.30, 42.40), radius = 25.0 },
        { id = 'elysian_pool', label = 'Elysian Pool (selten)', kind = 'lake', coords = vector3(1950.20, -55.40, 41.10), radius = 25.0, rareFactor = 2.0 },
    },
}

Config.Gathering = {
    Seconds = 6, HourlyCap = 60,
    Nodes = {
        { id = 'val_chanterelle', label = 'Pfifferlinge', coords = vector3(-460.20, 640.30, 108.10), regrowMinutes = 30,
          loot = { { item = 'herb_chanterelle', min = 1, max = 3, chance = 1.0 } }, seasons = { summer = 1.0, autumn = 1.0, spring = 0.5 } },
        { id = 'val_berries', label = 'Brombeerstraeucher', coords = vector3(-390.20, 720.10, 114.60), regrowMinutes = 25,
          loot = { { item = 'herb_blackberry', min = 2, max = 4, chance = 1.0 }, { item = 'herb_raspberry', min = 1, max = 2, chance = 0.4 } }, seasons = { summer = 1.0, autumn = 0.8 } },
        { id = 'rh_parasol', label = 'Schirmpilze', coords = vector3(1420.30, -1180.20, 78.40), regrowMinutes = 30,
          loot = { { item = 'herb_parasol_mushroom', min = 1, max = 3, chance = 1.0 } }, seasons = { autumn = 1.0, summer = 0.7 } },
        { id = 'heartland_herbs', label = 'Wiesenkraeuter', coords = vector3(300.20, 600.10, 112.30), regrowMinutes = 20,
          loot = { { item = 'herb_yarrow', min = 1, max = 2, chance = 0.8 }, { item = 'herb_wild_mint', min = 1, max = 2, chance = 0.6 }, { item = 'herb_milkweed', min = 1, max = 1, chance = 0.3 } } },
        { id = 'bayou_herbs', label = 'Sumpfkraeuter', coords = vector3(2200.30, -700.20, 42.10), regrowMinutes = 25,
          loot = { { item = 'herb_bulrush', min = 1, max = 3, chance = 1.0 }, { item = 'herb_cardinal_flower', min = 1, max = 1, chance = 0.4 } } },
        { id = 'grizzly_ginseng', label = 'Ginseng-Hang', coords = vector3(-1500.20, 500.30, 110.10), regrowMinutes = 60,
          loot = { { item = 'herb_american_ginseng', min = 1, max = 1, chance = 0.7 }, { item = 'herb_wintergreen', min = 1, max = 2, chance = 0.6 } }, seasons = { autumn = 1.0, spring = 0.6, summer = 0.5 } },
        { id = 'strawberry_berries', label = 'Beerenhang Strawberry', coords = vector3(-1700.40, -350.10, 165.20), regrowMinutes = 25,
          loot = { { item = 'herb_huckleberry', min = 2, max = 3, chance = 1.0 }, { item = 'herb_black_currant', min = 1, max = 2, chance = 0.5 } }, seasons = { summer = 1.0, autumn = 0.9 } },
    },
}

-- Tageloehner-Auftraege (Auftragsbrett am Meldeamt). Lohn aus der Stadtkasse, bei Annahme reserviert.
Config.DayLabor = {
    MaxPerHour = 4, DailyCap = 3000, CooldownSeconds = 60, TimeLimitMinutes = 20, StepRadius = 3.0, StampChance = 0.15,
    Tasks = {
        valentine_water = { desk = 'valentine', label = 'Wasser tragen', pay = 250, steps = {
            { label = 'Eimer am Brunnen fuellen', coords = vector3(-290.40, 765.20, 118.00), seconds = 6, anim = 'bucket' },
            { label = 'Pferdetraenke am Mietstall fuellen', coords = vector3(-365.20, 790.40, 116.20), seconds = 6, anim = 'bucket' },
            { label = 'Eimer am Brunnen fuellen', coords = vector3(-290.40, 765.20, 118.00), seconds = 6, anim = 'bucket' },
            { label = 'Traenke am Viehhof fuellen', coords = vector3(-225.30, 655.20, 113.30), seconds = 6, anim = 'bucket' },
        } },
        valentine_hay = { desk = 'valentine', label = 'Heu stapeln', pay = 300, steps = {
            { label = 'Heuballen aufnehmen', coords = vector3(-372.10, 795.30, 116.10), seconds = 7, anim = 'lift' },
            { label = 'Ballen im Schober stapeln', coords = vector3(-380.20, 786.10, 116.00), seconds = 7, anim = 'lift' },
            { label = 'Heuballen aufnehmen', coords = vector3(-372.10, 795.30, 116.10), seconds = 7, anim = 'lift' },
            { label = 'Ballen im Schober stapeln', coords = vector3(-380.20, 786.10, 116.00), seconds = 7, anim = 'lift' },
        } },
        rhodes_fence = { desk = 'rhodes', label = 'Zaeune flicken', pay = 350, steps = {
            { label = 'Zaunlatte richten', coords = vector3(1380.20, -1240.10, 79.30), seconds = 9, anim = 'hammer' },
            { label = 'Zaunlatte richten', coords = vector3(1392.40, -1230.30, 79.60), seconds = 9, anim = 'hammer' },
            { label = 'Pfosten festschlagen', coords = vector3(1404.10, -1222.20, 79.90), seconds = 9, anim = 'hammer' },
        } },
        saint_denis_parcels = { desk = 'saint_denis', label = 'Pakete sortieren', pay = 300, stamps = true, steps = {
            { label = 'Paketberg sichten', coords = vector3(2747.50, -1396.10, 46.20), seconds = 8, anim = 'inspect' },
            { label = 'Fuer den Westen stapeln', coords = vector3(2750.20, -1392.40, 46.20), seconds = 8, anim = 'lift' },
            { label = 'Fuer den Osten stapeln', coords = vector3(2744.10, -1390.30, 46.20), seconds = 8, anim = 'lift' },
        } },
        blackwater_parcels = { desk = 'blackwater', label = 'Pakete sortieren', pay = 300, stamps = true, steps = {
            { label = 'Paketberg sichten', coords = vector3(-875.20, -1329.40, 43.90), seconds = 8, anim = 'inspect' },
            { label = 'Fuer die Kutsche stapeln', coords = vector3(-870.30, -1335.20, 43.90), seconds = 8, anim = 'lift' },
        } },
        strawberry_wood = { desk = 'strawberry', label = 'Brennholz stapeln', pay = 280, steps = {
            { label = 'Holz aufnehmen', coords = vector3(-1785.20, -400.30, 159.20), seconds = 7, anim = 'lift' },
            { label = 'Am Hotel stapeln', coords = vector3(-1815.20, -370.10, 162.40), seconds = 7, anim = 'lift' },
        } },
        armadillo_water = { desk = 'armadillo', label = 'Wasser tragen', pay = 320, steps = {
            { label = 'Eimer am Brunnen fuellen', coords = vector3(-3670.20, -2600.30, -13.50), seconds = 6, anim = 'bucket' },
            { label = 'Traenke fuellen', coords = vector3(-3705.10, -2580.20, -13.30), seconds = 6, anim = 'bucket' },
        } },
    },
}

-- Strassenmusik / Hutspenden
Config.Busking = {
    Instruments = { 'kit_harmonica', 'kit_banjo', 'kit_fiddle' }, MaxMinutes = 10, TickSeconds = 30, NpcTip = { 5, 30 },
    AudienceBonus = 5, HourlyCap = 1500, DonationMax = 5000, SpotRadius = 3.0, CooldownMinutes = 5,
    Scenarios = { kit_harmonica = 'WORLD_HUMAN_STAND_WAITING', kit_banjo = 'WORLD_HUMAN_STAND_WAITING', kit_fiddle = 'WORLD_HUMAN_STAND_WAITING' },
    Spots = {
        { id = 'valentine', city = 'valentine', label = 'Strassenecke Valentine', coords = vector3(-296.30, 780.20, 118.30) },
        { id = 'saint_denis', city = 'saint_denis', label = 'Marktplatz Saint Denis', coords = vector3(2640.20, -1270.40, 52.50) },
        { id = 'saint_denis_2', city = 'saint_denis', label = 'Hafenpromenade', coords = vector3(2730.10, -1360.30, 47.40) },
        { id = 'rhodes', city = 'rhodes', label = 'Bahnhofsvorplatz Rhodes', coords = vector3(1240.30, -1290.10, 76.60) },
        { id = 'blackwater', city = 'blackwater', label = 'Uferpromenade Blackwater', coords = vector3(-810.40, -1350.20, 43.40) },
    },
}

-- Botengaenge (versiegelte Umschlaege, nicht weitergebbar). Lohn aus der Stadtkasse des Absenders.
Config.Errands = {
    Item = 'document_envelope', MinDistance = 300.0, Base = 150, PerKm = 250, MaxPay = 1500, SpeedMps = 7.0, TimeFactor = 2.0, MinMinutes = 4,
    MaxPerHour = 3, DailyCap = 3000, StampChance = 0.1, Radius = 3.0,
    Destinations = {
        { id = 'val_station', label = 'Bahnhof Valentine', city = 'valentine', coords = vector3(-174.20, 633.70, 114.10) },
        { id = 'emerald', label = 'Emerald Ranch', city = 'valentine', coords = vector3(1420.30, 300.20, 88.50) },
        { id = 'rh_station', label = 'Bahnhof Rhodes', city = 'rhodes', coords = vector3(1231.40, -1296.80, 76.90) },
        { id = 'sd_post', label = 'Postamt Saint Denis', city = 'saint_denis', coords = vector3(2747.50, -1397.80, 46.20) },
        { id = 'bw_post', label = 'Postamt Blackwater', city = 'blackwater', coords = vector3(-875.20, -1329.40, 43.90) },
        { id = 'sb_hotel', label = 'Hotel Strawberry', city = 'strawberry', coords = vector3(-1815.20, -370.10, 162.40) },
        { id = 'flatneck', label = 'Flatneck Station', city = 'valentine', coords = vector3(-337.10, -360.30, 87.90) },
        { id = 'annesburg', label = 'Bahnhof Annesburg', city = 'annesburg', coords = vector3(2938.30, 1282.20, 44.60) },
    },
}

Config.Commands = { Licenses = 'scheine', Office = 'amt' }

-- Szenarien fuer Taetigkeiten (TASK_START_SCENARIO_IN_PLACE). Ungueltige Namen bewirken nur "keine Animation".
Config.Scenarios = {
    inspect = 'WORLD_HUMAN_CROUCH_INSPECT', craft = 'WORLD_HUMAN_CROUCH_INSPECT', plant = 'WORLD_HUMAN_FARMER_WEEDING',
    water = 'WORLD_HUMAN_BUCKET_POUR_LOW', gather = 'WORLD_HUMAN_CROUCH_INSPECT', bucket = 'WORLD_HUMAN_BUCKET_POUR_LOW',
    lift = 'WORLD_HUMAN_PITCH_HAY_SCOOP', hammer = 'WORLD_HUMAN_CROUCH_INSPECT', scrub = 'WORLD_HUMAN_CROUCH_INSPECT',
    shine = 'WORLD_HUMAN_CROUCH_INSPECT', shout = 'WORLD_HUMAN_STAND_WAITING', sweep = 'WORLD_HUMAN_SWEEP_GROUND',
    fish = 'WORLD_HUMAN_STAND_FISHING',
}
