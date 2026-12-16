--[[
    matris_moneywash
    Mehrstufiges, serverautoritatives Geldwäsche-System für ESX / QBCore / QBox.

    Abhängigkeiten:
      - ox_lib              (Pflicht: Callbacks, Skillchecks, Progressbar, Menüs, Notifys)
      - ox_target ODER qb-target
      - ox_inventory ODER qb-inventory ODER ESX-Standardinventar
      - oxmysql             (optional, nur wenn Config.Persistence.mode = 'oxmysql')
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matris_moneywash'
author 'MatrisV Roleplay'
description 'Moderne, exploitsichere Geldwäsche mit Maschinen, Business-Kassen, Alibi-Belegen und Raub-Mechanik'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    -- logs.lua MUSS vor main.lua geladen werden (stellt die globale Tabelle "Logs" bereit)
    'server/logs.lua',
    'server/main.lua',
}

dependencies {
    'ox_lib',
}
