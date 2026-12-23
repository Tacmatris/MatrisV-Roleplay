server_script '@ElectronAC/src/include/server.lua'
client_script '@ElectronAC/src/include/client.lua'
fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Tacmatris'
description 'Fraktionskassen mit ox_target und Ingame-Creator'
version '2.2.0'

shared_scripts {
    'config.lua',
    'shared.lua'
}

server_scripts {
    'server/access.lua',
    '@mysql-async/lib/MySQL.lua',
    'server/main.lua'
}

client_scripts {
    'client/notify.lua',
    'client/main.lua',
    'client/creator.lua'
}

files {
    'images/*.png'
}

-- Absichtlich keine dependencies: Das Script startet immer und wartet selbst auf
-- es_extended, ox_lib und ox_target. Fehlt etwas, steht es im Chat und in der Konsole.
