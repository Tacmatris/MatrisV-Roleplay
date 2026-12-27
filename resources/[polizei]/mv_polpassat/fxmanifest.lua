fx_version 'cerulean'
game 'gta5'

name 'mv_polpassat'
description 'MatrisV Roleplay - VW Passat Streifenwagen (Add-on, deutsche Lackierung)'
version '1.0.0'
lua54 'yes'

shared_script 'config.lua'
client_scripts { 'client/names.lua', 'client/main.lua' }
server_script 'server/main.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/horn.js',
    'data/vehicles.meta',
    'data/carvariations.meta',
    'data/carcols.meta',
    'data/handling.meta',
}

data_file 'HANDLING_FILE' 'data/handling.meta'
data_file 'VEHICLE_METADATA_FILE' 'data/vehicles.meta'
data_file 'CARCOLS_FILE' 'data/carcols.meta'
data_file 'VEHICLE_VARIATION_FILE' 'data/carvariations.meta'
