fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'NX-Coinshop'
description 'Coinshop-Tablet mit Admin-Panel (Coins per Discord-/FiveM-ID), MySQL/KVP-Speicher und Tebex-Anbindung'
author 'NX'
version '2.0.0'

shared_scripts {
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    'server/storage.lua',
    'server/rewards.lua',
    'server/main.lua'
}

ui_page 'ui/index.html'

files {
    'ui/index.html',
    'ui/style.css',
    'ui/app.js'
}
