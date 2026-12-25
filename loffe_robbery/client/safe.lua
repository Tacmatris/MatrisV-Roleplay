local INTERACT_DISTANCE = 1.6

local session -- { store = id, coords = vector3 }

local function closeMinigame()
    session = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'closeMinigame' })
    ClearPedTasks(PlayerPedId())
end

-- Wird aufgerufen, wenn der Laden zurückgesetzt oder bearbeitet wird
function CancelMinigame(id)
    if session and session.store == id then
        closeMinigame()
        TriggerServerEvent('loffe_robbery:safeFinish', id, false, 0)
    end
end

local function uiTexts()
    local texts = {}
    for key in pairs(Translation['en']) do
        if key:sub(1, 3) == 'ui_' then texts[key] = T(key) end
    end
    return texts
end

local function startMinigame(id, method)
    local ok, answer
    ESX.TriggerServerCallback('loffe_robbery:safeStart', function(success, data)
        ok, answer = success, data
    end, id, method)
    local timeout = GetGameTimer() + 5000
    while ok == nil and GetGameTimer() < timeout do Wait(0) end

    if not ok then
        if answer then Notify(answer) end
        Wait(500)
        return
    end
    if not Stores[id] or not Stores[id].safe then return end

    local me = PlayerPedId()
    local coords = ToVector(Stores[id].safe)
    session = { store = id, coords = coords }
    local current = session

    SetCurrentPedWeapon(me, joaat('WEAPON_UNARMED'), true)
    TaskTurnPedToFaceCoord(me, coords.x, coords.y, coords.z, 800)
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'startMinigame', method = method, rules = answer, texts = uiTexts() })

    Wait(800)
    if session == current and LoadDict('mini@safe_cracking') then
        TaskPlayAnim(me, 'mini@safe_cracking', 'idle_base', 4.0, -4.0, -1, 1, 0.0, false, false, false)
    end

    while session == current do
        me = PlayerPedId()
        if IsPedDeadOrDying(me, true) or IsPedRagdoll(me) or #(GetEntityCoords(me) - coords) > 4.0 then
            CancelMinigame(id)
        end
        Wait(100)
    end
end

RegisterNUICallback('minigameResult', function(data, cb)
    cb('ok')
    if not session then return end
    local id = session.store
    closeMinigame()
    TriggerServerEvent('loffe_robbery:safeFinish', id, data.success == true, tonumber(data.mistakes) or 0)
end)

CreateThread(function()
    while true do
        local wait = 500
        if ESX and not session and not CreatorOpen then
            local coords = GetEntityCoords(PlayerPedId())
            for id, store in pairs(Stores) do
                if store.safe and #(coords - ToVector(store.safe)) <= INTERACT_DISTANCE then
                    wait = 0
                    local state, method = States[id], store.safe.method
                    if state.safe == 'open' then
                        ShowHelp('~INPUT_CONTEXT~ ' .. T('safe_take'))
                        if IsControlJustPressed(0, 38) then
                            TriggerServerEvent('loffe_robbery:safeTake', id)
                            wait = 1000
                        end
                    elseif state.safe == 'empty' then
                        ShowHelp(T('safe_empty'))
                    elseif not state.robbed then
                        ShowHelp(T('safe_secured'))
                    else
                        -- E startet die erste, G die zweite Methode
                        local first = method == 'dial' and 'dial' or 'lockpick'
                        local text = '~INPUT_CONTEXT~ ' .. T('safe_' .. first)
                        if method == 'choice' then text = text .. '~n~~INPUT_DETONATE~ ' .. T('safe_dial') end
                        ShowHelp(text)

                        if IsControlJustPressed(0, 38) then
                            startMinigame(id, first)
                        elseif method == 'choice' and IsControlJustPressed(0, 47) then
                            startMinigame(id, 'dial')
                        end
                    end
                    break
                end
            end
        end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() and session then closeMinigame() end
end)
