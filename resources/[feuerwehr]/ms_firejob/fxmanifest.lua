fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'ms_firejob'
author 'MatrisV Roleplay'
description 'Feuerwehrjob: Brände, Pumpen und Schläuche, Drehleiter, Atemschutz, Einsätze, Wachen, BMA, Brandermittlung, Fuhrpark, Einsatzberichte, Trage, Rollstuhl und Krücken'
version '1.4.0'

ui_page 'web/index.html'
files {
    'web/index.html',
    'web/style.css',
    'web/app.js',
    'web/creator.js',
    'web/creator.css',
    'web/models.js',
    'web/voice/*.ogg',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'config_zusatz.lua',
    'config_creator.lua',
    'config_meldungen.lua',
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
    'client/crash.lua',
    'client/realfires.lua',
    'client/missions.lua',
    'client/arson.lua',
    'client/bma.lua',
    'client/garage.lua',
    'client/hydrants.lua',
    'client/reports.lua',
    'client/stations.lua',
    'client/alarm.lua',
    'client/pick.lua',
    'client/creator.lua',
    'client/medical.lua',
}

server_scripts {
    'server/main.lua',
    'server/db.lua',
    'bridge/treasury.lua',
    'server/scope.lua',
    'server/fires.lua',
    'server/gear.lua',
    'server/water.lua',
    'server/ladder.lua',
    'server/monitor.lua',
    'server/place.lua',
    'server/tools.lua',
    'server/alarm.lua',
    'server/crash.lua',
    'server/reports.lua',
    'server/hydrants.lua',
    'server/missions.lua',
    'server/arson.lua',
    'server/realfires.lua',
    'server/bma.lua',
    'server/stations.lua',
    'server/fleet.lua',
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
