server_script '@ElectronAC/src/include/server.lua'
client_script '@ElectronAC/src/include/client.lua'
shared_script '@Adminlog/anvil.lua'



fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'T_Antilag'
description 'Fivem Antilag system'
author 'Tilu'
version '2.2.0'

dependencies {
    'ox_lib',
    'ox_inventory'
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua'
}

client_scripts {
    'client/colorflame.lua',
    'client/main.lua'
}

server_scripts {
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/flame.js',
    'html/sounds/*.ogg',
    'textures/*.png'
}

-- https://dsc.gg/tiluja
