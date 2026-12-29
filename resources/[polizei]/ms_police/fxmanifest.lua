fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'ms_police'
author 'MatrisV Roleplay'
description 'Polizeijob ohne Menü: Fuhrpark aus der Fraktionskasse, Spurensicherung, Spürhund, Parkkralle, Blitzer, Nagelband, Schild, Blendgranate und Ramme'
version '1.8.2'

ui_page 'web/index.html'
files {
    'web/index.html',
    'web/items/*.png',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/util.lua',
}

client_scripts {
    'client/main.lua',
    'client/place.lua',
    'client/garage.lua',
    'client/spikes.lua',
    'client/shield.lua',
    'client/traces.lua',
    'client/evidence.lua',
    'client/lab.lua',
    'client/persons.lua',
    'client/props.lua',
    'client/ram.lua',
    'client/tracks.lua',
    'client/dog.lua',
    'client/clamp.lua',
    'client/flashbang.lua',
    'client/doorcam.lua',
    'client/setup.lua',
    'client/creator.lua',
    'client/speedcam.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/setup.lua',
    'server/treasury.lua',
    'server/fleet.lua',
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
    'server/dog.lua',
    'server/clamp.lua',
    'server/flashbang.lua',
    'server/speedcam.lua',
    'server/items.lua',
}

dependencies {
    '/onesync',
    'es_extended',
    'ox_lib',
    'ox_target',
    'ox_inventory',
    'oxmysql',
}
