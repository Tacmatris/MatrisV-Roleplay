fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'loffe_robbery'
description 'Ladenüberfälle mit Ingame-Creator und knackbarem Tresor (basiert auf loffe_robbery von Loffe, MIT)'
version '2.0.0'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/creator.js',
    'html/minigames.js',
    'html/fonts/*.woff2'
}

shared_scripts {
    'config.lua',
    'shared.lua'
}

client_scripts {
    'client/main.lua',
    'client/safe.lua',
    'client/creator.lua'
}

server_scripts {
    'server/stores.lua',
    'server/main.lua'
}

dependency 'es_extended'
