fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matris_feuerwerk'
author 'MatrisV Roleplay'
description 'Böller-Script für ESX und ox_inventory'
version '1.0.0'

shared_scripts {
    '@es_extended/imports.lua',
    '@ox_lib/init.lua',
    'config.lua'
}

client_script 'client/main.lua'
server_script 'server/main.lua'

files {
    'images/*.png'
}

dependencies {
    '/onesync',
    'es_extended',
    'ox_lib',
    'ox_inventory'
}
