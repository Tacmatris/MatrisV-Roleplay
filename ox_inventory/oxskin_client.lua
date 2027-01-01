--[[
    OX-SKIN · Befehl /invconfig
    ---------------------------------------------------------------------------
    Datei:   ox_inventory/oxskin_client.lua
    Laden:   in ox_inventory/fxmanifest.lua ganz unten eintragen:
                 client_script 'oxskin_client.lua'

    Befehle für Spieler:
        /invconfig              Inventar + Bearbeitungsmenü öffnen
        /invconfig design       Reiter "Design"  (Vorlagen, Hintergrund, Schrift …)
        /invconfig layout       Reiter "Layout"  (Größe, Position, Raster …)
        /invconfig anzeige      Reiter "Anzeige" (Namen, Gewicht, Abzeichen …)
        /invconfig farben       Reiter "Farben"
        /invconfig verschieben  direkt den Verschiebe-Modus starten
        /invconfig reset        alles zurücksetzen
---------------------------------------------------------------------------]]

local COMMAND = 'invconfig'   -- Befehlsname ändern? Hier anpassen.

local function notify(text, kind)
    if lib and lib.notify then
        lib.notify({ title = 'Inventar', description = text, type = kind or 'inform' })
    else
        BeginTextCommandThefeedPost('STRING')
        AddTextComponentSubstringPlayerName(text)
        EndTextCommandThefeedPostTicker(false, false)
    end
end

local TABS = {
    design = 'design', aussehen = 'design',
    layout = 'layout', position = 'layout',
    anzeige = 'display', display = 'display',
    farben = 'colors', colors = 'colors'
}

local function openEditor(tab, move)
    -- Inventar öffnen, falls es noch zu ist (gleich wie die Inventar-Taste)
    if not LocalPlayer.state.invOpen then
        exports.ox_inventory:openInventory()

        local timeout = GetGameTimer() + 2000
        while not LocalPlayer.state.invOpen and GetGameTimer() < timeout do
            Wait(50)
        end
    end

    -- z. B. tot, gefesselt oder in einer Animation → ox_inventory blockiert
    if not LocalPlayer.state.invOpen then
        return notify('Das Inventar kann gerade nicht geöffnet werden.', 'error')
    end

    if move then
        SendNUIMessage({ action = 'oxSkin', data = { move = true } })
    else
        SendNUIMessage({ action = 'oxSkin', data = { openMenu = true, tab = tab } })
    end
end

RegisterCommand(COMMAND, function(_, args)
    local option = args[1] and args[1]:lower() or nil

    if option == 'reset' then
        SendNUIMessage({ action = 'oxSkin', data = { reset = true } })
        return notify('Dein Inventar-Design wurde zurückgesetzt.', 'success')
    end

    CreateThread(function()
        local move = option == 'verschieben' or option == 'move'
        openEditor(option and TABS[option] or nil, move)
    end)
end, false)

-- Vorschlag im Chat (/inv… → zeigt Hilfe an)
CreateThread(function()
    Wait(1000)
    TriggerEvent('chat:addSuggestion', '/' .. COMMAND, 'Aussehen deines Inventars bearbeiten', {
        { name = 'option', help = 'leer = Menü · design · layout · anzeige · farben · verschieben · reset' }
    })
end)

--[[ Solange ein Spieler im Hex-Farbfeld tippt, werden die Spiel-Tasten
     pausiert. ox_inventory lässt sie sonst parallel weiterlaufen, und Tasten
     wie E oder B würden Aktionen anderer Scripts auslösen.                  ]]
RegisterNUICallback('oxSkinTyping', function(data, cb)
    if LocalPlayer.state.invOpen then
        SetNuiFocusKeepInput(not (data and data.typing))
    end
    cb(1)
end)

--[[ =========================================================================
     PERSISTENZ – Einstellungen kommen aus der Datenbank (oxskin_server.lua)
     ========================================================================= ]]

local function loadFromServer()
    local ok, data = pcall(lib.callback.await, 'oxskin:load', false)
    return ok and data or false
end

-- Das Inventar-UI fragt beim Start selbst nach den gespeicherten Einstellungen
RegisterNUICallback('oxSkinLoad', function(_, cb)
    CreateThread(function()
        cb({ settings = loadFromServer() })
    end)
end)

-- Änderungen aus dem Menü → Server (der bündelt und speichert)
RegisterNUICallback('oxSkinSave', function(data, cb)
    cb(1)
    if type(data) == 'table' and type(data.settings) == 'string' then
        TriggerServerEvent('oxskin:save', data.settings)
    end
end)

-- Spieler/Charakter wurde (neu) geladen → passende Einstellungen nachladen
RegisterNetEvent('ox_inventory:setPlayerInventory', function()
    CreateThread(function()
        Wait(500)
        SendNUIMessage({ action = 'oxSkin', data = { load = loadFromServer() } })
    end)
end)
