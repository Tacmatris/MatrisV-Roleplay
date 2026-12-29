fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'avarongt'
author 'MatrisV Roleplay'
description 'AVARON GT - Add-on-GT mit aktivem Aero-Fluegel, Fahrmodi, NUI-Cockpit und Welcome Lights'
version '1.0.0'

dependencies {
    '/onesync', -- State Bags + serverseitige Entity-Pruefung
    'es_extended',
}

files {
    'data/handling.meta',
    'data/vehicles.meta',
    'data/carcols.meta',
    'data/carvariations.meta',
    'stream/avarongt_props.ytyp',
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

data_file 'HANDLING_FILE' 'data/handling.meta'
data_file 'CARCOLS_FILE' 'data/carcols.meta'
data_file 'VEHICLE_VARIATION_FILE' 'data/carvariations.meta'
data_file 'VEHICLE_METADATA_FILE' 'data/vehicles.meta'
data_file 'DLC_ITYP_REQUEST' 'stream/avarongt_props.ytyp' -- macht das Fluegelblatt als Modell bekannt

-- ---------------------------------------------------------------------------
-- Eigener Motorsound: erst einkommentieren, wenn die Dateien wirklich da sind.
-- Danach in data/vehicles.meta <audioNameHash>avarongt</audioNameHash> setzen.
-- Achtung Schreibweise: Datei heisst *_game.dat151.rel, in data_file steht *_game.dat.
-- ---------------------------------------------------------------------------
-- files {
--     'audio/config/avarongt_game.dat151.rel',
--     'audio/config/avarongt_sounds.dat54.rel',
--     'audio/config/avarongt_amp.dat10.rel',
--     'audio/sfx/dlc_avarongt/avarongt.awc',
--     'audio/sfx/dlc_avarongt/avarongt_npc.awc',
-- }
-- data_file 'AUDIO_SYNTHDATA' 'audio/config/avarongt_amp.dat'
-- data_file 'AUDIO_GAMEDATA'  'audio/config/avarongt_game.dat'
-- data_file 'AUDIO_SOUNDDATA' 'audio/config/avarongt_sounds.dat'
-- data_file 'AUDIO_WAVEPACK'  'audio/sfx/dlc_avarongt'

ui_page 'html/index.html'

shared_script 'config.lua'

client_scripts {
    'client/main.lua',
    'client/modes.lua',
    'client/aero.lua',
    'client/damage.lua',
    'client/welcome.lua',
    'client/hud.lua',
}

server_script 'server/main.lua'
