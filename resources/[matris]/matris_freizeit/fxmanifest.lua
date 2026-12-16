fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matris_freizeit'
author 'MatrisV Roleplay'
description 'Modulares Freizeitaktivitäten-Paket (18 Aktivitäten) – ESX / QBCore / Qbox / ox_core'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/utils.lua',
    'shared/cards.lua',
    'shared/scoring.lua',
}

client_scripts {
    'client/bridge.lua',
    'client/utils.lua',
    'client/target.lua',
    'client/placeables.lua',
    'client/main.lua',
    'client/modules/*.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/main.lua',
    'server/placeables.lua',
    'server/modules/*.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/cinema.html',
    'web/style.css',
    'web/app.js',
    'web/games.js',
    'web/sounds/*.wav',
}

dependencies {
    'ox_lib',
    'oxmysql',
}
