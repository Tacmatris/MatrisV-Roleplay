fx_version 'cerulean'
use_experimental_fxv2_oal 'yes'
lua54 'yes'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'

name 'ox_inventory'
author 'Overextended (original), MatrisV Roleplay (RedM / VORP port)'
version '2.48.3-redm.1'
repository 'https://github.com/overextended/ox_inventory'
description 'Slot-based inventory with item metadata support - RedM / VORP edition (1889 theme)'

dependencies {
    '/server:6116',
    '/onesync',
    'oxmysql',
    'ox_lib',
}

-- Lets VORP resources that depend on / call `vorp_inventory` run against this resource.
-- Do NOT start the original vorp_inventory alongside this resource.
provide 'vorp_inventory'

shared_script '@ox_lib/init.lua'

ox_libs {
    'locale',
    'table',
    'math',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'init.lua'
}

client_script 'init.lua'

ui_page 'web/build/index.html'

files {
    'client.lua',
    'server.lua',
    'locales/*.json',
    'web/build/index.html',
    'web/build/assets/*.js',
    'web/build/assets/*.css',
    'web/build/assets/*.woff2',
    'web/build/assets/*.woff',
    'web/build/assets/*.svg',
    'web/build/assets/*.png',
    'web/images/*.png',
    'web/images/*.webp',
    'modules/**/shared.lua',
    'modules/**/client.lua',
    'modules/bridge/**/client.lua',
    'data/*.lua',
}
