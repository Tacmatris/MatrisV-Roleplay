fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'ms_aduty'
author 'MatrisV Roleplay'
description 'Admin-Dienst mit Outfits und Fahrzeugen'
version '1.0.0'

dependencies { '/onesync', 'es_extended' }

ui_page 'html/index.html'
files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/fonts/archivo.woff2',
}

shared_script 'config.lua'

client_scripts {
    'client/ui.lua',
    'client/outfits.lua',
    'client/vehicles.lua',
    'client/main.lua',
}

-- server/config.lua bleibt auf dem Server, die Discord-IDs werden nie an Spieler geschickt
server_scripts {
    'server/config.lua',
    'server/main.lua',
}
