fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'

name 'rm_elections'
author 'MatrisV Roleplay'
description 'RM Wahlen: Aufstellung, Wahlkampf, geheime Stimmabgabe, Auszaehlung mit Gegenzeichnung, Amtswechsel ueber rm_job_creator'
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
