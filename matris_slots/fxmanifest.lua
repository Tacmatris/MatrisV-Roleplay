fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matris_slots'
description 'Charakter-Slots fuer um-multicharacter: 2 frei, 3 per Tebex-Code, VIP-Slots, serverautoritativ'
author 'MatrisV'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/db.lua',
    'server/slots.lua',
    'server/tebex.lua',
    'server/redeem.lua',
    'server/guard.lua',
}

client_scripts {
    'client/main.lua',
}

dependencies {
    'oxmysql',
    'ox_lib',
}
