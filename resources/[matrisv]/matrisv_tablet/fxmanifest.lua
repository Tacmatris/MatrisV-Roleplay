fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matrisv_tablet'
description 'MatrisV Tablet: zentrales Tablet für Alltag, Fraktionen und Business'
version '0.3.0'

dependencies { 'es_extended', 'oxmysql' }

shared_scripts {
    '@es_extended/imports.lua',
    'config/config.lua',
}

client_scripts {
    'client/world.lua',
    'client/main.lua',
    'client/bridge.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/util.lua',
    'server/router.lua',
    'server/device.lua',
    'server/main.lua',
    'server/modules/*.lua',
}

-- Webseiten im Browser des Tablets dürfen keine Funktionen des Tablets aufrufen
nui_callback_strict_mode 'true'

ui_page 'web/index.html'
files { 'web/**/*' }
