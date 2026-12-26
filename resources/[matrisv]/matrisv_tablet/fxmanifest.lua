fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matrisv_tablet'
description 'MatrisV Tablet: zentrales Tablet für Alltag, Fraktionen und Business'
version '0.1.1'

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

ui_page 'web/index.html'
files { 'web/**/*' }
