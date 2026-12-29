-- NICHT auf 'cerulean' oder neuer stellen! Ab cerulean laeuft die UI unter https://
-- und der Browser blockiert dann jeden Video-Upload an http://server-ip:port.
fx_version 'bodacious'
game 'gta5'
lua54 'yes'

name 'matris_bodycam'
description 'Bodycam mit Fraktions-Terminals, Discord-Archiv, Panik- und Standort-Button'
version '1.0.0'

shared_script 'config.lua'
client_scripts {
    'client/chestcam.lua',
    'client/main.lua',
}

server_scripts {
    'server/media.js',
    'config_webhooks.lua', -- nur hier, nie bei shared_scripts oder files
    'server/framework.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/link.js',
    'html/recorder.js',
    'html/app.js',
    'html/logo.png',
    'html/fonts/*.woff2',
}
