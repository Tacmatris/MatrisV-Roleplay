--[[
    matris_vip
    VIP-System für MatrisV Roleplay (ESX), freigeschaltet über Tebex.

    Grundprinzip: Nur die Server-Konsole (Tebex) bzw. Admins mit ACE-Recht
    dürfen VIP vergeben. Der Status liegt in der Datenbank und wird
    ausschließlich serverseitig berechnet. Der Client bekommt den Status
    nur zur Anzeige.

    Abhängigkeiten:
      - oxmysql        (Pflicht: Speicherung)
      - ox_lib         (Pflicht: Notifys)
      - es_extended    (für esx:playerLoaded)
      - ox_inventory   (optional: VIP-Traglast-Bonus)
      - matris_slots   (optional: VIP-Charakterslots, siehe README)
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matris_vip'
author 'MatrisV Roleplay'
description 'VIP-Stufen Silver/Gold/Diamond über Tebex, serverseitig geprüft'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    -- logs.lua MUSS vor main.lua geladen werden (stellt die globale Tabelle "Logs" bereit)
    'server/logs.lua',
    'server/main.lua',
}

dependencies {
    'oxmysql',
    'ox_lib',
}
