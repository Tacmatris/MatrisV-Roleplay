fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matris_camera'
author 'MatrisV Roleplay'
description 'Immersive Schulter-, Ego- und Fahrkamera (standalone, rein clientseitig)'
version '1.0.0'

shared_scripts {
    'config.lua',
    'locales.lua',
}

client_scripts {
    'client/util.lua',
    'client/settings.lua',
    'client/rig.lua',
    'client/onfoot.lua',
    'client/firstperson.lua',
    'client/effects.lua',
    'client/vehicle.lua',
    'client/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}
