fx_version 'cerulean'
lua54 'yes'
game 'gta5'

name 'playershops'
description 'Spieler kaufen Läden, bestellen Ware am PC, räumen ein und verkaufen sie. Braucht das angepasste ox_inventory.'
version '1.0.0'

dependencies {
    '/onesync',
    'es_extended',
    'oxmysql',
    'ox_lib',
    'ox_target',
    'ox_inventory',
}

shared_script '@ox_lib/init.lua'

ox_libs {
    'math',
    'table',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

client_script 'client/main.lua'

ui_page 'web/index.html'

files {
    'config.lua',
    'client/*.lua',
    'web/index.html',
    'web/style.css',
    'web/app.js',
}
