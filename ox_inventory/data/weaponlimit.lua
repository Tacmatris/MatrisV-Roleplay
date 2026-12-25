--[[
    WAFFEN-LIMIT  (zusammen mit ms_sling / wx_sling)
    ===========================================================================
    OHNE Holster : maximal  `default.total`  Waffen (egal welche Art) -> 2
    MIT  Holster : pro Klasse ein Platz       -> 1 Taser + 1 Pistole + 1 Langwaffe
                   (+ `holster.other` Nahkampf-/Wurfwaffen)

    "Holster" = der Spieler trägt eines der Holster, die in der config.lua von
    ms_sling unter Config.Holster.drawables eingetragen sind. ms_sling meldet
    das automatisch an ox_inventory (State "wx_holster").

    Klassen:  taser | pistol | long | other (Nahkampf, Wurfwaffen, Sonstiges)
    Die Klasse wird so bestimmt (erste passende Regel gewinnt):
      1. exempt     -> zählt gar nicht (Werkzeug, Handschellen, Fallschirm …)
      2. overrides  -> feste Zuordnung pro Waffe
      3. taser / pistol Listen, dann Namensmuster (patterns.pistol)
      4. Wurfwaffe oder Waffe ohne Munition -> other
      5. alles andere (hat Munition) -> long

    Add-on-Waffen, die als "long" erkannt werden, aber Pistolen sind, einfach
    unten in `pistol` eintragen.
]]

return {
    default = { total = 2 },

    holster = { taser = 1, pistol = 1, long = 1, other = 1 },

    -- ACE-Recht, das das Limit komplett umgeht (z. B. für Admins):
    --   add_ace group.admin ox_inventory.weaponlimit.bypass allow
    bypassAce = 'ox_inventory.weaponlimit.bypass',

    taser = {
        'WEAPON_STUNGUN', 'WEAPON_STUNGUN_MP',
    },

    pistol = {
        'WEAPON_PISTOL', 'WEAPON_PISTOL_MK2', 'WEAPON_PISTOL50', 'WEAPON_COMBATPISTOL', 'WEAPON_APPISTOL',
        'WEAPON_HEAVYPISTOL', 'WEAPON_SNSPISTOL', 'WEAPON_SNSPISTOL_MK2', 'WEAPON_VINTAGEPISTOL',
        'WEAPON_CERAMICPISTOL', 'WEAPON_PISTOLXM3', 'WEAPON_MARKSMANPISTOL', 'WEAPON_REVOLVER',
        'WEAPON_REVOLVER_MK2', 'WEAPON_DOUBLEACTION', 'WEAPON_NAVYREVOLVER', 'WEAPON_GADGETPISTOL',
        'WEAPON_FLAREGUN', 'WEAPON_RAYPISTOL',
        -- wie in ms_sling (Config.WeaponOverrides) als Pistole behandelt:
        'WEAPON_MACHINEPISTOL', 'WEAPON_MICROSMG',
        -- Add-ons
        'WEAPON_GLOCK19GEN4', 'WEAPON_M9A1', 'WEAPON_SIG_SAUCER', 'WEAPON_M9A3', 'WEAPON_ILLGLOCK19X',
        'WEAPON_SR9', 'WEAPON_GX4', 'WEAPON_TGLOCK45', 'WEAPON_G19XD', 'WEAPON_G17B', 'WEAPON_GLOCK18',
        'WEAPON_GLOCK20S', 'WEAPON_GLOCK22', 'WEAPON_GLOCK22S', 'WEAPON_GLOCK45', 'WEAPON_GLOCKDEMON',
        'WEAPON_BAGGLOCK', 'WEAPON_3DGLOCK', 'WEAPON_TP9SF', 'WEAPON_G20X', 'WEAPON_TANG18X',
        'WEAPON_TANFN', 'WEAPON_ROYAL18C', 'WEAPON_ROYALFN',
    },

    -- Namensmuster (Lua-Pattern) für weitere Pistolen-Add-ons
    patterns = {
        pistol = { 'PISTOL', 'REVOLVER', 'GLOCK' },
    },

    -- feste Zuordnung (schlägt alles andere)
    overrides = {
        WEAPON_TECPISTOL = 'long',      -- "Tactical SMG"
    },

    -- zählen nicht als Waffe
    exempt = {
        'WEAPON_UNARMED', 'WEAPON_PARACHUTE', 'WEAPON_HANDCUFFS', 'WEAPON_GARBAGEBAG', 'WEAPON_HOSE',
        'WEAPON_FIREHOSE', 'WEAPON_FLASHLIGHT', 'WEAPON_NIGHTSTICK', 'WEAPON_FIREEXTINGUISHER',
        'WEAPON_PETROLCAN', 'WEAPON_HAZARDCAN', 'WEAPON_FERTILIZERCAN', 'WEAPON_METALDETECTOR',
        'WEAPON_HACKINGDEVICE', 'WEAPON_PICKAXE',
    },

    -- Texte (ox_lib Benachrichtigungen)
    messages = {
        total  = 'Du kannst ohne Holster nur %s Waffen tragen.',
        taser  = 'Du kannst nur %s Taser tragen.',
        pistol = 'Du kannst nur %s Pistole tragen.',
        long   = 'Du kannst nur %s Langwaffe tragen.',
        other  = 'Du kannst nur %s Nahkampf-/Wurfwaffe(n) zusätzlich tragen.',
        none   = 'Du kannst diese Waffenart mit deinem Holster nicht tragen.',
        hint   = 'Tipp: Mit einem Holster kannst du Taser + Pistole + Langwaffe tragen.',
    },
}
