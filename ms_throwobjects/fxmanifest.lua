fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'prop_throw'
author 'prop_throw'
description 'Beliebige Props realistisch aufheben, tragen, anvisieren und mit objektspezifischer Physik werfen (Standalone, optional ox_target)'
version '1.2.0'

-- Benötigt OneSync (Server-Validierung nutzt NetworkGetEntityFromNetworkId / GetEntityCoords).
-- ox_target ist OPTIONAL: Config.InteractionMode = 'auto' erkennt es selbstständig.

shared_scripts {
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    'server/main.lua'
}
