fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matris_shirts_replace'
description 'Ersetzt die beiden Cayo-Perico-Hawaiihemden (MP Male) durch 26 Miami-/Hawaii-Designs mit Bewegungsphysik'
author 'MatrisV Roleplay | Basis: HeySlickThatsMe, Rockstar Games'
version '1.0.0'

-- Die Dateien in stream/ tragen die Originalnamen und ersetzen dadurch die Vanilla-Hemden.
client_scripts {
    'config.lua',
    'client.lua'
}

server_scripts {
    'dateien.lua',
    'server.lua'
}
