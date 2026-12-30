fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'dinkasre'
description 'Dinka SRE: Sportcoupé mit über 200 Tuningteilen und Rückleuchten-Farben als Tuningteil'
version '1.0.0'

files {
    'data/vehicles.meta',
    'data/handling.meta',
    'data/carvariations.meta',
    'data/carcols.meta',
}

data_file 'HANDLING_FILE' 'data/handling.meta'
data_file 'VEHICLE_METADATA_FILE' 'data/vehicles.meta'
data_file 'CARCOLS_FILE' 'data/carcols.meta'
data_file 'VEHICLE_VARIATION_FILE' 'data/carvariations.meta'

client_scripts {
    'client/names.lua',
    'client/taillights.lua',
    'client/wheels.lua',
}
