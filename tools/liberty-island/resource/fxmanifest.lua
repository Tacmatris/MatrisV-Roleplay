fx_version 'cerulean'
game 'gta5'

name 'liberty-island'
description 'Liberty City als Add-on-Insel oestlich von Los Santos'

this_is_a_map 'yes'

files {
    'gtxd.meta',
    'interiorproxies.meta',
    'water_liberty.xml',
    'stream/ytyp/*.ytyp',
}

data_file 'GTXD_PARENTING_DATA' 'gtxd.meta'
data_file 'INTERIOR_PROXY_ORDER_FILE' 'interiorproxies.meta'
-- @ITYPS@

shared_script 'config.lua'
client_script 'client.lua'
server_script 'server.lua'
