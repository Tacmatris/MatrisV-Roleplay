-- Anzeigenamen fuer Fahrzeug, Rueckleuchten und Folierungen
local labels = {
    DKITSUNE            = 'Kitsune',
    DKITSUNE_SLOT_TL    = 'Rückleuchten',
    DKITSUNE_TL_WEISS   = 'Rückleuchten Weiß',
    DKITSUNE_TL_CYAN    = 'Rückleuchten Cyan',
    DKITSUNE_TL_GELB    = 'Rückleuchten Gelb',
    DKITSUNE_TL_PINK    = 'Rückleuchten Pink',
    DKITSUNE_TL_LILA    = 'Rückleuchten Lila',
    DKITSUNE_TL_BLAU    = 'Rückleuchten Dunkelblau',
    DKITSUNE_LIV1       = 'Ohne Folierung',
    DKITSUNE_LIV2       = 'Dinka Motorsport',
}

CreateThread(function()
    for key, text in pairs(labels) do
        AddTextEntry(key, text)
    end
end)
