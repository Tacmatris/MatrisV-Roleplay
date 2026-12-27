fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'easthaven'
description 'Easthaven - eigenständige Ostküsten-Metropole weit im Osten der Karte (Insel, 6 begehbare MLOs, Flughafen, Metro)'
version '1.2.0'

this_is_a_map 'yes'

files { 'stream/eh_world.ytyp', 'stream/eh_interiors.ytyp' }
data_file 'DLC_ITYP_REQUEST' 'stream/eh_world.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/eh_interiors.ytyp'

shared_scripts { 'config.lua', 'shared/data.lua', 'shared/metro_path.lua' }
client_scripts { 'client/main.lua', 'client/doors.lua', 'client/metro.lua', 'client/props.lua' }
server_scripts { 'server/main.lua' }
