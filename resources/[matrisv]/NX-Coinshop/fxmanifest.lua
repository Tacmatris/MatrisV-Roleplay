fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'NX-Coinshop'
description 'Coinshop mit Tebex, Charakter-Slots und VIP'
author 'Tilu / MatrisV'
version '2.0.0'

client_scripts {
    'client/config.lua',
    'client/main.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config.lua',
    'server/sha256.lua',
    'server/main.lua'
}

dependency 'oxmysql'

ui_page 'ui/index.html'

files {
    'ui/index.html',
    'ui/style.css',
    'ui/app.js',
    'ui/logo.png',
    'ui/img/*.png'
}
