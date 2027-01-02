-- Verbindung zwischen Lua und der Oberfläche in html/

ESX = exports['es_extended']:getSharedObject()

UI = { isOpen = false }

local handler
local blockControlsUntil = 0

-- Wie beim Personalmenu: Schießen, Handy, Waffenrad, Radio und Pause sind gesperrt, solange das Menü offen ist.
-- Umsehen, Laufen und Fahren gehen weiter. 166 (F5) und 245 (Chat) sperren das Personalmenu und den Chat.
local blockedControls = {
    12, 13, 14, 15, 16, 17, 18, 24, 25, 27, 37, 68, 69, 70, 81, 82, 85, 91, 92, 99, 100, 106,
    114, 115, 140, 141, 142, 143, 166, 172, 173, 174, 175, 176, 177, 187, 188, 189, 190, 191, 194, 199, 200,
    201, 202, 241, 242, 245, 257, 261, 262, 263, 264, 322, 331
}

function UI.Open(menu, onAction)
    handler = onAction
    UI.isOpen = true

    -- Tastatur ja, Mauszeiger nein: die Kamera bleibt frei
    SetNuiFocus(true, false)
    SetNuiFocusKeepInput(true)
    SendNUIMessage({ action = 'open', menu = menu })

    CreateThread(function()
        -- Kurz nachlaufen lassen, sonst öffnet das ESC zum Schließen direkt das Pausemenü
        while UI.isOpen or GetGameTimer() < blockControlsUntil do
            for i = 1, #blockedControls do
                DisableControlAction(0, blockedControls[i], true)
            end
            Wait(0)
        end
    end)
end

function UI.Update(menu)
    if UI.isOpen then SendNUIMessage({ action = 'update', menu = menu }) end
end

function UI.Close()
    if not UI.isOpen then return end

    UI.isOpen = false
    blockControlsUntil = GetGameTimer() + 400
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

RegisterNUICallback('close', function(_, cb)
    cb('ok')
    UI.Close()
end)

RegisterNUICallback('action', function(data, cb)
    cb('ok')
    if UI.isOpen then handler(data.id, data.index, data.value) end
end)
