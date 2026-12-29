fx_version 'cerulean'
game 'gta5'

name 'schwalbe'
description 'Simson Schwalbe KR51/1 - Add-on-Fahrzeug mit Tuningteilen und beweglichem Tacho'
version '1.0.0'

files {
    'data/handling.meta',
    'data/vehicles.meta',
    'data/carcols.meta',
    'data/carvariations.meta',
    'stream/schwalbe_needle.ytyp',
}

data_file 'HANDLING_FILE'          'data/handling.meta'
data_file 'VEHICLE_METADATA_FILE'  'data/vehicles.meta'
data_file 'CARCOLS_FILE'           'data/carcols.meta'
data_file 'VEHICLE_VARIATION_FILE' 'data/carvariations.meta'
data_file 'DLC_ITYP_REQUEST'       'stream/schwalbe_needle.ytyp'

client_scripts {
    'config.lua',
    'client/labels.lua',
    'client/main.lua',
}
