-- Nationalität nach der Charaktererstellung (um-multicharacter) einmalig auswählen
local C = Config.NationalitySelect
local asking = false

local function waitUntilInGame()
    -- warten, bis Charakterauswahl/Kamera/Ladebildschirm weg sind
    repeat Wait(1000) until IsScreenFadedIn() and not IsPlayerSwitchInProgress()
        and not GetIsLoadingScreenActive() and IsEntityVisible(cache.ped)
    Wait(3000)
end

local function askNationality(isNew)
    if asking or not C.Enabled then return end
    if not isNew and not C.AskExisting then return end
    asking = true

    waitUntilInGame()
    local data = lib.callback.await('ms_license:nat:needs', false)
    if not data then asking = false return end

    local options = {}
    for _, v in ipairs(data.options) do options[#options + 1] = { value = v, label = v } end

    while true do
        local fields = {
            { type = 'select', label = 'Nationalität', options = options, required = true, searchable = true,
              description = 'Steht auf deinem Ausweis und kann später nur vom Team geändert werden.' },
        }
        if data.allowCustom then
            fields[#fields + 1] = { type = 'input', label = 'Andere Nationalität (optional)', placeholder = 'z.B. Island' }
        end

        local input = lib.inputDialog('Deine Nationalität', fields, { allowCancel = false })
        local value = input and ((input[2] and input[2] ~= '' and input[2]) or input[1])
        if value and lib.callback.await('ms_license:nat:set', false, value) then
            lib.notify({ type = 'success', description = ('Nationalität gespeichert: %s'):format(value) })
            break
        end
        Wait(500)
    end
    asking = false
end

-- ESX: (xPlayer, isNew, skin) – isNew = gerade erstellter Charakter
RegisterNetEvent('esx:playerLoaded', function(_, isNew)
    CreateThread(function() askNationality(isNew == true) end)
end)

-- Resource-Neustart während man im Spiel ist
CreateThread(function()
    Wait(5000)
    if LocalPlayer.state.isLoggedIn or (GetResourceState('es_extended') == 'started' and exports.es_extended:getSharedObject().IsPlayerLoaded()) then
        askNationality(false)
    end
end)
