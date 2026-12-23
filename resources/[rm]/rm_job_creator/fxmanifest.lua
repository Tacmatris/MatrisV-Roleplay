fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'

name 'rm_job_creator'
author 'MatrisV Roleplay'
description 'Single Source of Truth fuer Jobs, Raenge, Capabilities, Dienst, Gehalt, Gegenzeichnung und Pflichten'
version '1.1.0'

shared_scripts {
    '@rm_core_bridge/lib/shared.lua',
    'config.lua',
    'shared/capabilities.lua',
    'shared/presets.lua',
    'shared/yaml.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@rm_core_bridge/lib/server.lua',
    'server/registry.lua',
    'server/caps.lua',
    'server/members.lua',
    'server/duty.lua',
    'server/signoff.lua',
    'server/obligations.lua',
    'server/conflicts.lua',
    'server/io.lua',
    'server/skillcheck.lua',
    'server/api.lua',
    'server/vorp_import.lua',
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
}
