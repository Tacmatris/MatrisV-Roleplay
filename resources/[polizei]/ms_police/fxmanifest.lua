fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'ms_police'
author 'MatrisV Roleplay'
description 'Polizeijob ohne Menü: Dienstgaragen, Nagelband, ballistischer Schild, Spurensicherung, Tests, Absperrungen und Ramme'
version '1.1.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/util.lua',
}

client_scripts {
    'client/main.lua',
    'client/garage.lua',
    'client/spikes.lua',
    'client/shield.lua',
    'client/traces.lua',
    'client/evidence.lua',
    'client/lab.lua',
    'client/props.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/garage.lua',
    'server/spikes.lua',
    'server/shield.lua',
    'server/traces.lua',
    'server/evidence.lua',
    'server/lab.lua',
    'server/clean.lua',
    'server/tests.lua',
    'server/props.lua',
    'server/ram.lua',
    'server/files.lua',
}

dependencies {
    '/onesync',
    'es_extended',
    'ox_lib',
    'ox_target',
    'ox_inventory',
    'oxmysql',
}
