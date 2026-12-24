client_script '@ElectronAC/src/include/client.lua'


fx_version 'cerulean'
game 'gta5'
lua54 'yes'

description 'Konfigurierbare Blips für ESX mit Ingame-Creator und GTA-Online-Infokarte'
author 'Tacmatris'
version '2.0.0'

shared_script 'config.lua'

client_scripts {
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
    'html/images/*'
}

dependency 'es_extended'
