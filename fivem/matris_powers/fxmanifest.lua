fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'matris_powers'
author 'MatrisV Roleplay'
description 'Superhelden-System: Kampf, Bewegung, Verteidigung (Standalone, ox_lib)'
version '1.1.0'

-- OneSync ist Pflicht: Der Server prüft Positionen und leitet Effekte an den
-- jeweiligen Besitzer (Network Owner) eines Fahrzeugs oder NPCs weiter.
dependencies {
    '/onesync',
    'ox_lib',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

server_script 'server.lua'

client_scripts {
    'client/utils.lua',     -- Raycast, Animationen, Kamera, Sound
    'client/impact.lua',    -- Knockback, Schaden, Einfrieren, EMP
    'client/fx.lua',        -- alle sichtbaren Effekte, lokal und synchronisiert
    'client/props.lua',     -- Props für die Telekinese
    'client/combat.lua',    -- A) Kampf & Angriff
    'client/movement.lua',  -- B) Bewegung & Geschwindigkeit
    'client/defense.lua',   -- C) Verteidigung & Spezial
    'client/main.lua',      -- Zustand, Menü, Hotbar, Tasten, Eigenschutz
}

-- Kleine unsichtbare Seite, die die Sounds erzeugt (keine Audiodateien nötig)
ui_page 'html/index.html'

files {
    'html/index.html',
    'html/sounds.js',
}
