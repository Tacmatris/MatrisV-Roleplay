-- Anzeige für Atemluft und Strahlrohr, dazu alle Geräusche (web/app.js erzeugt sie selbst, es gibt keine Dateien)
Hud = {}

function Hud.air(bar, full) SendNUIMessage({ type = 'air', bar = bar, full = full, warn = Config.PA.warnBar }) end
function Hud.hose(data) SendNUIMessage({ type = 'hose', data = data }) end
function Hud.sound(name, volume) SendNUIMessage({ type = 'sound', name = name, volume = volume or 1.0 }) end
function Hud.loop(name, volume) SendNUIMessage({ type = 'loop', name = name, volume = volume or 0.0 }) end   -- 0 = aus

RegisterNetEvent('ms_firejob:sound', Hud.sound)

-- Im Pausenmenü ausblenden
CreateThread(function()
    local hidden = false
    while true do
        Wait(400)
        local pause = IsPauseMenuActive()
        if pause ~= hidden then
            hidden = pause
            SendNUIMessage({ type = 'hide', state = pause })
        end
    end
end)
