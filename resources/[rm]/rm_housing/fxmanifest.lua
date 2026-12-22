fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'

name 'rm_housing'
author 'MatrisV Roleplay'
description 'RM Housing & Pacht: Kauf, Pacht, Untermiete, Schluessel, Tuerschloesser, Lager, Ausbau, Grundsteuer, Raeumung, Einbruch, Durchsuchung'
version '1.0.0'

shared_scripts {
    '@rm_core_bridge/lib/shared.lua',
    'config.lua',
    'shared/logic.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@rm_core_bridge/lib/server.lua',
    'server/main.lua',
    'server/market.lua',
    'server/access.lua',
}

client_scripts {
    '@rm_core_bridge/lib/client.lua',
    'client/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

dependencies {
    'oxmysql',
    'rm_core_bridge',
    'rm_job_creator',
}
