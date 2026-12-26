fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matrisv_photomode'
author 'MatrisV Roleplay'
description 'Fotomodus für ESX: Freeze, Freecam, 3-Punkt-Licht, Kamerafahrten, Live-Effekte und Discord-Galerie'
version '1.0.0'

shared_scripts {
    '@es_extended/imports.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua',       -- Lebenszyklus, Schutz, Eingabe, NUI-Brücke
    'client/freeze.lua',     -- Zeitstopp und selektiver Freeze
    'client/cam.lua',        -- Freecam, Fokus, Orbit, Dolly-Zoom
    'client/lights.lua',     -- 3-Punkt-Licht
    'client/muzzle.lua',     -- Mündungsfeuer an und aus
    'client/world.lua',      -- Zeit, Wetter, Timecycle, Charakter, Fahrzeug
    'client/keyframes.lua',  -- Kamerafahrt und Clip-Marker
    'client/capture.lua',    -- Auslöser, Burst, Upload
    'client/remote.lua',     -- Darstellung anderer Fotografen
    'client/contest.lua'     -- Fotowettbewerb
}

server_scripts {
    'server/webhook.lua',    -- Webhook-URLs, bleibt auf dem Server
    'server/discord.js',     -- Versand der Bilder an Discord
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/fx.js',
    'html/script.js',
    'html/logo.svg',
    'img/*.png'
}

dependencies {
    '/server:5848',
    '/onesync',
    'es_extended'
}
