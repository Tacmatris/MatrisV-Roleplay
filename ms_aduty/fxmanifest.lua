fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'ms_aduty'
author 'MatrisV Roleplay'
description 'Admin-Dienst mit Godmode, Outfits, Fahrzeugen, Blips, Names und Anhalten per Sirene'
version '2.0.0'

dependencies { '/onesync', 'es_extended' }

ui_page 'html/index.html'
files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/hls.png',
    'html/fonts/archivo.woff2',
}

shared_script 'config.lua'

client_scripts {
    'client/ui.lua',
    'client/outfits.lua',
    'client/vehicles.lua',
    'client/players.lua',
    'client/duty.lua',
    'client/freeze.lua',
    'client/main.lua',
}

-- server/config.lua bleibt auf dem Server, die Discord-IDs werden nie an Spieler geschickt
server_scripts {
    'server/config.lua',
    'server/duty.lua',
    'server/freeze.lua',
    'server/pursuit.lua',
    'server/main.lua',
}
