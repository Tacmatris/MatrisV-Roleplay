fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'ms_firejob'
author 'MatrisV Roleplay'
description 'Feuerwehrjob: Brände, Pumpen und Schläuche, Drehleiter, Atemschutz, Einsätze, Wachen, BMA, Brandermittlung, Trage, Rollstuhl und Krücken'
version '1.0.0'

ui_page 'web/index.html'
files {
    'web/index.html',
    'web/style.css',
    'web/app.js',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/util.lua',
    'bridge/framework.lua',
    'bridge/inventory.lua',
}

client_scripts {
    'client/main.lua',
    'client/attach.lua',
    'client/hud.lua',
    'client/fires.lua',
    'client/gear.lua',
    'client/water.lua',
    'client/ladder.lua',
    'client/monitor.lua',
    'client/place.lua',
    'client/tools.lua',
    'client/missions.lua',
    'client/arson.lua',
    'client/bma.lua',
    'client/stations.lua',
    'client/alarm.lua',
    'client/creator.lua',
    'client/medical.lua',
}

server_scripts {
    'server/main.lua',
    'server/scope.lua',
    'server/fires.lua',
    'server/gear.lua',
    'server/water.lua',
    'server/ladder.lua',
    'server/monitor.lua',
    'server/place.lua',
    'server/tools.lua',
    'server/alarm.lua',
    'server/missions.lua',
    'server/arson.lua',
    'server/bma.lua',
    'server/stations.lua',
    'server/garage.lua',
    'server/medical.lua',
    'server/admin.lua',
}

dependencies {
    '/server:7290',
    '/onesync',
    'ox_lib',
    'ox_target',
    'ox_inventory',
}
