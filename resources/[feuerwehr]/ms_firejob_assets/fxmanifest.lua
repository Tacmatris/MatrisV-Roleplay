-- Nur Modelle für ms_firejob, kein Code. Welche Dateien hier hinein gehören, steht in der README.md daneben.
fx_version 'cerulean'
game 'gta5'

name 'ms_firejob_assets'
description 'Modelle für ms_firejob: Trage, Strahlrohr, Spreizer, Stützen, Lüfter, Krücke'
version '1.0.0'

files {
    'vehicles.meta',
    'carvariations.meta',
    'weaponarchetypes.meta',
}

data_file 'VEHICLE_METADATA_FILE' 'vehicles.meta'
data_file 'VEHICLE_VARIATION_FILE' 'carvariations.meta'
data_file 'WEAPON_METADATA_FILE' 'weaponarchetypes.meta'
data_file 'DLC_ITYP_REQUEST' 'stream/firetools.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/mads.ytyp'
