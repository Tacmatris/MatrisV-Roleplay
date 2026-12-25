fx_version 'cerulean'
game 'gta5'

author 'Dein Name'
description 'Schlichter FiveM Loadingscreen mit Bilder-Diashow und Musik-Player'
version '2.0.0'

-- Sagt FiveM, dass diese Resource als Loadingscreen verwendet wird
loadscreen 'index.html'

-- Erlaubt es, den Ladebildschirm per NUI-Message manuell zu beenden
-- (client.lua meldet 'Spiel geladen', script.js beendet dann nach Video +
-- Sicherheitshinweis den Loadingscreen)
loadscreen_manual_shutdown 'yes'

client_script 'client.lua'

-- Alle Dateien, die im Loadingscreen geladen werden können müssen hier
-- registriert werden, sonst greift FiveM nicht darauf zu.
files {
    'index.html',
    'style.css',
    'script.js',
    'images/*.png',
    'images/*.jpg',
    'audio/*.mp3',
    'video/*.webm',
    'video/*.mp4'
}
