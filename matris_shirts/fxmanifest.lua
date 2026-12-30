fx_version 'cerulean'
game 'gta5'

name 'matris_shirts'
description 'Hawaii- & Miami-Hemden als eigenstaendige Addon-Kollektion (MP Male) mit Wind-/Bewegungsphysik'
author 'MatrisV Roleplay | Basis: HeySlickThatsMe, Rockstar Games'
version '1.0.0'

files {
    'mp_m_freemode_01_matris_shirts.meta'
}

-- Registriert eine NEUE Kleidungs-Kollektion. Es wird keine Vanilla-Datei ersetzt.
data_file 'SHOP_PED_APPAREL_META_FILE' 'mp_m_freemode_01_matris_shirts.meta'

client_scripts {
    'config.lua',
    'client.lua'
}
