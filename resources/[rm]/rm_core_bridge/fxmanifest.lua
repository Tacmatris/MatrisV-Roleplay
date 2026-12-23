fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'

name 'rm_core_bridge'
author 'MatrisV Roleplay'
description 'RM Core-Bridge: Framework-Abstraktion, Sicherheits-Lib, Migrationen, Geld, Stadtkassen, Wetter/Saison, ox_inventory-Adapter, signierte Dokumente, Dienste (Revive/Heal/Dispatch), Installations-Selbsttest'
version '1.8.0'

shared_scripts {
    'config.lua',
    'lib/shared.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'lib/server.lua',
    'server/core.lua',
    'server/audit.lua',
    'server/adapters/standalone.lua',
    'server/adapters/vorp.lua',
    'server/adapters/rsg.lua',
    'server/money.lua',
    'server/treasury.lua',
    'server/world.lua',
    'server/inventory.lua',
    'server/documents.lua',
    'server/services.lua',
    'server/vorp_migrate.lua',
    'server/main.lua',
    'server/selfcheck_data.lua',
    'server/selfcheck.lua',
}

client_scripts {
    'lib/client.lua',
    'client/main.lua',
}

ui_page 'html/notify.html'

files {
    'lib/shared.lua',
    'lib/client.lua',
    'html/notify.html',
    'html/notify.css',
    'html/notify.js',
    'html/rm_theme.css',
    'html/rm_ui.js',
    'html/fonts/*.woff2',
}

dependencies {
    'oxmysql',
}

