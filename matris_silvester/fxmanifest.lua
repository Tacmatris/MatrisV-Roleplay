fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matris_silvester'
description 'Dauerhaftes, synchrones Silvester-Feuerwerk am Himmel über der ganzen Map'
version '1.0.0'

shared_script 'config.lua'

client_scripts {
    'client/plan.lua',
    'client/main.lua',
}

server_script 'server/main.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/sound.js',
}
