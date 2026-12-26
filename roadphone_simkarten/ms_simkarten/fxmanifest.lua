fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'ms_simkarten'
author 'MatrisV Roleplay'
description 'Zusatz fuer RoadPhone: Wunschnummer, freies Guthaben und Unendlich-Guthaben'
version '1.0.0'

shared_scripts { '@ox_lib/init.lua', 'config.lua' }
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'ox_lib', 'ox_target', 'ox_inventory', 'roadphone' }
