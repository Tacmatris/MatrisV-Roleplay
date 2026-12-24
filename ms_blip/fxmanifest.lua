-- Anticheat: Beide Zeilen gehören zusammen und müssen ganz oben stehen.
server_script '@ElectronAC/src/include/server.lua'
client_script '@ElectronAC/src/include/client.lua'


fx_version 'cerulean'
game 'gta5'
lua54 'yes'

description 'Konfigurierbare Blips für ESX mit Ingame-Creator und GTA-Online-Infokarte'
author 'Tacmatris'
version '3.0.1'

shared_script 'config.lua'

client_scripts {
    'client/symbols.lua',
    'client/main.lua',
    'client/card.lua',
    'client/editor.lua'
}

server_script 'server/main.lua'

ui_page 'html/index.html'

files {
    'html/*.html',
    'html/*.css',
    'html/*.js',
    'html/images/*',
    'html/map/*.webp',
    'overlay.gfx'
}

dependency 'es_extended'
