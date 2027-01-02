fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'mv_vanguard'
description 'VANGUARD: rufbarer Kampfanzug mit Flug, Energiewaffen und Vollschutz'
author 'MatrisV Roleplay'
version '1.0.0'

dependencies { '/server:6116', '/onesync' }

shared_script 'config.lua'

client_scripts {
    'client/util.lua',
    'client/skin.lua',
    'client/fx.lua',
    'client/suit.lua',
    'client/weapons.lua',
    'client/flight.lua',
    'client/main.lua',
}

-- server/config.lua bleibt auf dem Server, die Discord-ID wird nie an Spieler geschickt
server_scripts {
    'server/config.lua',
    'server/main.lua',
}

ui_page 'html/index.html'
files { 'html/index.html', 'html/style.css', 'html/app.js', 'html/archivo.woff2' }
