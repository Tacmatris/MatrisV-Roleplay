fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'custom_einreise'
author 'MatrisV Roleplay'
description 'Einreise-System (Legal & Illegal) mit Routing-Buckets, Checkpoints und Crash-Schutz'
version '1.0.0'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/script.js',
    'html/sounds/*.mp3',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/utils.lua',
}

client_scripts {
    'client/parachute.lua',
    'client/main.lua',
    'client/legal.lua',
    'client/illegal.lua',
    'client/easteregg.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/anticheat.lua',
    'server/main.lua',
}

dependencies {
    '/onesync',
    'ox_lib',
    'ox_target',
    'ox_inventory',
    'oxmysql',
}
