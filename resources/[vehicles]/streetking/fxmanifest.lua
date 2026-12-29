fx_version 'cerulean'
game 'gta5'

name 'streetking'
description 'StreetKing: Simson S51 als Addon-Motorrad mit Tuningteilen und Helm als Extra'
version '1.0.0'

files {
    'data/vehicles.meta',
    'data/handling.meta',
    'data/carvariations.meta',
    'data/carcols.meta',
    'html/dials.html',
    'html/dials.png',
}

data_file 'HANDLING_FILE' 'data/handling.meta'
data_file 'VEHICLE_METADATA_FILE' 'data/vehicles.meta'
data_file 'CARCOLS_FILE' 'data/carcols.meta'
data_file 'VEHICLE_VARIATION_FILE' 'data/carvariations.meta'

client_scripts {
    'client/names.lua',
    'client/dials.lua',
    'client/paint.lua',
    'client/helm.lua',
}

server_script 'server/paint.lua'
