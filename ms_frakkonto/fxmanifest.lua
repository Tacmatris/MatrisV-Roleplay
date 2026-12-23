server_script '@ElectronAC/src/include/server.lua'
client_script '@ElectronAC/src/include/client.lua'
fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Tacmatris'
description 'Fraktionskassen mit ox_target und Ingame-Creator'
version '2.1.0'

shared_scripts {
    '@ox_lib/init.lua',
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

dependencies {
    'es_extended',
    'ox_lib',
    'ox_target'
}
