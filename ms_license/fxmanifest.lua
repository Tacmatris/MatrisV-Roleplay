fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'ms_license'
description 'MatrisV RP – Ausweise & Lizenzen als ox_inventory-Items (Anzeige im jsfour-idcard-Stil)'
author 'MatrisV Roleplay'
version '1.0.0'

dependencies {
    '/onesync',
    'ox_lib',
    'ox_inventory',
    'ox_target',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/main.lua',
    'client/office.lua',
    'client/doj.lua',
    'client/nationality.lua',
}

server_scripts {
    'server/bridge.lua',
    'server/photo.lua',
    'server/nationality.lua',
    'server/main.lua',
    'server/driver.lua',
    'server/office.lua',
    'server/doj.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/cards/*.html',
    'html/img/*.jpg',
    'install/images/*.png', -- Item-Bilder für ox_inventory (nui://ms_license/...)
}
