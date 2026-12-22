--[[
    rm_immersion :: config.lua
    Bekanntschaften, /me /do /wuerfeln /muenze, Emotes und Paar-Emotes, Hygiene und Badehaeuser, Lagerfeuer,
    Kochen, Kaelte, Beschreibung und Ansehen.

    Geld in Cent. Szenarien, Animationen, Props und Koordinaten sind Richtwerte und muessen auf dem Server geprueft werden.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'
Config.ConsentTimeoutMs = 15000

Config.Commands = {
    Me = 'me', Do = 'do', Dice = 'wuerfeln', Coin = 'muenze', Introduce = 'vorstellen', Names = 'namen',
    Describe = 'beschreibung', Look = 'ansehen', Menu = 'rp', Fire = 'lagerfeuer', Stop = 'stopp',
}

-- Chat-Aktionen: Reichweite in m, Anzeigedauer des 3D-Texts, Laenge, Abstand zwischen zwei Aktionen
Config.Chat = {
    Radius = { me = 15.0, ['do'] = 15.0, dice = 10.0, coin = 10.0, intro = 6.0 },
    TextSeconds = 7, MaxLength = 160, CooldownMs = 1500,
    MaxDice = 5, MaxSides = 100,
    UseChatResource = true,        -- zusaetzlich als Zeile in 'chat' (falls gestartet)
}

-- Bekanntschaften: wer sich vorstellt, wird mit dem genannten Namen gespeichert (frei waehlbar = Rollenspiel-Name)
Config.Acquaintance = {
    Radius = 3.0, MaxNameLength = 40, AllowAnyName = true, MaxKnown = 500,
    NamesSeconds = 10, NamesRadius = 12.0,
    MaskedLabel = 'Maskierte Person', UnknownLabel = 'Fremde Person',
}

-- Emotes (Szenarien als Hash-Name oder Animation dict/name). Kategorien nur fuer die Anzeige.
Config.Emotes = {
    { key = 'smoke', label = 'Rauchen', cat = 'Alltag', scenario = 'WORLD_HUMAN_SMOKE' },
    { key = 'coffee', label = 'Kaffee trinken', cat = 'Alltag', scenario = 'WORLD_HUMAN_COFFEE_DRINK' },
    { key = 'lean', label = 'Anlehnen', cat = 'Alltag', scenario = 'WORLD_HUMAN_LEAN_WALL_LEFT' },
    { key = 'sit_ground', label = 'Auf den Boden setzen', cat = 'Alltag', scenario = 'WORLD_HUMAN_SIT_GROUND' },
    { key = 'crouch', label = 'Hinknien und pruefen', cat = 'Alltag', scenario = 'WORLD_HUMAN_CROUCH_INSPECT' },
    { key = 'write', label = 'Notizen machen', cat = 'Alltag', scenario = 'WORLD_HUMAN_WRITE_NOTEBOOK' },
    { key = 'read', label = 'Zeitung lesen', cat = 'Alltag', scenario = 'WORLD_HUMAN_READ_NEWSPAPER' },
    { key = 'sweep', label = 'Fegen', cat = 'Arbeit', scenario = 'WORLD_HUMAN_BROOM_WORKING' },
    { key = 'hammer', label = 'Haemmern', cat = 'Arbeit', scenario = 'WORLD_HUMAN_HAMMER_TABLE' },
    { key = 'guitar', label = 'Gitarre spielen', cat = 'Musik', scenario = 'WORLD_HUMAN_SIT_GUITAR' },
    { key = 'fiddle', label = 'Geige spielen', cat = 'Musik', scenario = 'WORLD_HUMAN_FIDDLE' },
    { key = 'drink', label = 'Aus der Flasche trinken', cat = 'Saloon', scenario = 'WORLD_HUMAN_DRINKING' },
    { key = 'wave', label = 'Winken', cat = 'Gesten', anim = { dict = 'ai_gestures@gen_male@standing@speaking', name = 'gen_wave_r_001', ms = 2500, flag = 48 } },
    { key = 'tip_hat', label = 'Hut ziehen', cat = 'Gesten', anim = { dict = 'mech_loco_m@generic@reaction@hat_tip@unarmed', name = 'hat_tip_01', ms = 2000, flag = 48 } },
    { key = 'point', label = 'Zeigen', cat = 'Gesten', anim = { dict = 'ai_gestures@gen_male@standing@speaking', name = 'gen_point_r_001', ms = 2500, flag = 48 } },
    { key = 'arms', label = 'Arme verschraenken', cat = 'Gesten', scenario = 'WORLD_HUMAN_STAND_WAITING' },
}

-- Paar-Emotes: beide Seiten spielen ihre Animation; das Gegenueber muss zustimmen
Config.PairEmotes = {
    { key = 'handshake', label = 'Haendeschuetteln', distance = 1.2, a = { dict = 'script_common@handshake', name = 'handshake_left', ms = 3500 },
        b = { dict = 'script_common@handshake', name = 'handshake_right', ms = 3500 } },
    { key = 'hug', label = 'Umarmen', distance = 0.9, a = { dict = 'script_common@hug', name = 'hug_a', ms = 4000 },
        b = { dict = 'script_common@hug', name = 'hug_b', ms = 4000 } },
    { key = 'toast', label = 'Anstossen', distance = 1.2, a = { dict = 'script_common@toast', name = 'toast_a', ms = 3000 },
        b = { dict = 'script_common@toast', name = 'toast_b', ms = 3000 } },
}
Config.PairRadius = 3.0

-- Hygiene 0..100 (100 = frisch gebadet)
Config.Hygiene = {
    Start = 80, DecayPerHour = 3.0, TickSeconds = 60,
    Levels = { { min = 70, key = 'clean', label = 'gepflegt' }, { min = 40, key = 'dusty', label = 'staubig' },
        { min = 15, key = 'dirty', label = 'schmutzig' }, { min = 0, key = 'filthy', label = 'verdreckt' } },
    Soap = 'consumable_soap', SoapGain = 35, SoapCooldownMinutes = 10,
    HomeBath = { Seconds = 15, Soap = 1 },          -- eigene Wanne (rm_housing Ausbau "tub")
    WarnBelow = 15, WarnEveryMinutes = 30,
}

-- Badehaeuser (Gebuehr -> Stadtkasse)
Config.Baths = {
    { id = 'valentine', label = 'Badehaus Valentine', city = 'valentine', coords = vector3(-322.10, 762.60, 117.60), fee = 150, blip = true },
    { id = 'saint_denis', label = 'Badehaus Saint Denis', city = 'saint_denis', coords = vector3(2629.30, -1223.40, 59.60), fee = 250, blip = true },
    { id = 'rhodes', label = 'Badestube Rhodes', city = 'rhodes', coords = vector3(1337.10, -1377.90, 84.30), fee = 150, blip = true },
    { id = 'strawberry', label = 'Badestube Strawberry', city = 'strawberry', coords = vector3(-1812.50, -373.10, 166.50), fee = 120, blip = true },
    { id = 'blackwater', label = 'Badehaus Blackwater', city = 'blackwater', coords = vector3(-823.90, -1319.10, 43.70), fee = 200, blip = true },
}
Config.BathRadius = 2.5
Config.BathSeconds = 20

-- Lagerfeuer (fuer alle sichtbar; Liste im GlobalState nur bei Aenderung)
Config.Fire = {
    Item = 'kit_campfire', Prop = 'p_campfire05x', Minutes = 30, MaxPerCharacter = 1, MaxTotal = 80, MinDistance = 6.0,
    WarmRadius = 6.0, CookRadius = 2.5, Seconds = 6, DrawDistance = 120.0,
    Towns = {                      -- keine Lagerfeuer in Ortschaften (Mitte, Radius in m; Richtwerte)
        { coords = vector3(-297.0, 791.0, 118.0), radius = 160.0 },
        { coords = vector3(2632.0, -1280.0, 52.0), radius = 420.0 },
        { coords = vector3(1302.0, -1300.0, 77.0), radius = 160.0 },
        { coords = vector3(-800.0, -1300.0, 43.0), radius = 200.0 },
        { coords = vector3(-1790.0, -400.0, 155.0), radius = 130.0 },
        { coords = vector3(2930.0, 1320.0, 44.0), radius = 130.0 },
        { coords = vector3(-3660.0, -2600.0, -14.0), radius = 140.0 },
        { coords = vector3(-5510.0, -2940.0, -2.0), radius = 120.0 },
        { coords = vector3(2970.0, 520.0, 44.0), radius = 100.0 },
    },
}

-- Kochen: am Lagerfeuer oder am eigenen Herd (rm_housing Ausbau "stove")
--   roh -> gegart ; gegart + 1 Gewuerzkraut -> gewuerzt
Config.Cooking = {
    SecondsPerItem = 3, MaxBatch = 10, Xp = false,
    Meats = { 'game', 'big_game', 'venison', 'mature_venison', 'prime_beef', 'beef', 'pork', 'gristly_mutton', 'stringy',
        'plump_bird', 'bird', 'exotic_bird', 'herptile', 'flaky_fish', 'succulent_fish', 'crustacean' },
    Herbs = { 'herb_creeping_thyme', 'herb_oregano', 'herb_wild_mint', 'herb_wild_garlic', 'herb_english_mace', 'herb_hummingbird_sage' },
}

-- Kaelte: unter ColdBelow Grad (rm_core_bridge GetWeatherTemp) ohne Feuer, Haus oder Innenraum steigt die Auskuehlung
Config.Cold = {
    Enabled = true, ColdBelow = 2.0, FreezeBelow = -8.0,
    PerMinute = 1.0, FreezePerMinute = 2.0, WarmPerMinute = 3.0,
    WarnAt = 10, SickAt = 30, SickSeverity = 1, ResetTo = 15, Max = 40,
}

-- Beschreibung (/beschreibung) und Ansehen (/ansehen)
Config.Profile = { MaxLength = 300, LookRadius = 3.5 }

Config.Blips = { Bath = 'blip_shop_doctor' }
