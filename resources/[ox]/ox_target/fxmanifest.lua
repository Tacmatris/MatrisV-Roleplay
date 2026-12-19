fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
lua54 'yes'

name 'ox_target'
author 'MatrisV (RedM-Umsetzung, API kompatibel zu overextended/ox_target)'
description 'Ziel-/Interaktionssystem fuer RedM im 1889-Stil (Pergament, Messing, Leder)'
version '1.0.0-redm'

client_scripts {
    'config.lua',
    'shared/logic.lua',
    'client/main.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/app.js',
    'web/fonts/*.woff2',
    'web/vendor/fontawesome/css/all.min.css',
    'web/vendor/fontawesome/webfonts/*.woff2',
}
