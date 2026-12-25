Config = {}

-- Zündzeit in Millisekunden. So lange kommt der Flare-Rauch, danach geht der Böller hoch.
Config.FuseTime = 10000

-- Dauer des Gardening-Emotes beim Platzieren (Millisekunden)
Config.PlaceTime = 5000

-- Das "garden" Emote (gleiches Scenario wie in dpemotes / rpemotes)
Config.PlaceScenario = 'WORLD_HUMAN_GARDENER_PLANT'

-- Abstand vor dem Spieler, in dem der Böller abgelegt wird (Meter)
Config.PlaceDistance = 0.7

-- Bis zu dieser Entfernung werden Rauch, Schuss und Partikel dargestellt (Meter)
Config.EffectDistance = 300.0

-- Flare-Rauch
Config.Smoke = {
    dict = 'core',
    name = 'exp_grd_flare'
}

--[[
    Der Schlüssel ist der Itemname in ox_inventory.

    prop        Modell, das auf dem Boden steht
    smokeScale  Größe des Flare-Rauchs
    effect.type 'shot'      = nur ein Pistolenschuss, kein Schaden
                'explosion' = echte GTA-Explosion

    Nur für 'explosion':
    id      Explosionstyp: https://docs.fivem.net/natives/?_0xE3AD2BDBAEE269AC
    damage  Schadensfaktor: 0.0 = kein Schaden, 1.0 = voller Schaden
    shake   Stärke des Kamerawackelns
    orbital true = zusätzlich Partikel und Sound der Orbitalkanone
]]
Config.Boeller = {
    -- Stufe 1: nur ein kleiner Pistolenschuss
    boeller_klein = {
        prop = 'prop_flare_01',
        smokeScale = 0.4,
        effect = { type = 'shot', weapon = 'WEAPON_PISTOL' }
    },

    -- Stufe 2: kleine Explosion (Explosivmunition)
    boeller_kanonenschlag = {
        prop = 'w_ex_pipebomb',
        smokeScale = 0.6,
        effect = { type = 'explosion', id = 45, damage = 0.2, shake = 0.2 }
    },

    -- Stufe 3: mittlere Explosion (Rohrbombe)
    boeller_blitzknaller = {
        prop = 'ind_prop_firework_02',
        smokeScale = 0.8,
        effect = { type = 'explosion', id = 43, damage = 0.5, shake = 0.5 }
    },

    -- Stufe 4: große Explosion (Panzergranate)
    boeller_dynamit = {
        prop = 'prop_ld_bomb',
        smokeScale = 1.0,
        effect = { type = 'explosion', id = 5, damage = 1.0, shake = 1.0 }
    },

    -- Stufe 5: Fass mit Orbitalkanonen-Explosion
    boeller_fass = {
        prop = 'prop_wooden_barrel',
        smokeScale = 1.5,
        effect = { type = 'explosion', id = 59, damage = 1.0, shake = 2.0, orbital = true }
    }
}

Config.Text = {
    placing = 'Böller wird platziert...',
    placed = 'Der Böller ist gezündet. Geh in Deckung!',
    cancelled = 'Abgebrochen.',
    no_space = 'Hier kannst du keinen Böller platzieren.',
    in_vehicle = 'Du kannst das nicht im Fahrzeug machen.',
    in_water = 'Im Wasser geht das nicht.',
    failed = 'Der Böller konnte nicht platziert werden.'
}
