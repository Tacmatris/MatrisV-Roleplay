local visible = false
local characterLoaded = GetResourceState('es_extended') ~= 'started' and GetResourceState('qb-core') ~= 'started'
local pendingRedeems = {}
local redeemCounter = 0

local function setVisible(state)
    if state and not characterLoaded then
        -- Verhindert Fokus-Konflikte mit der Charakterauswahl
        return
    end
    visible = state
    SetNuiFocus(state, state)
    SendNUIMessage({ action = 'setVisible', visible = state })
end

RegisterCommand(ClientConfig.OpenCommand, function()
    setVisible(not visible)
end, false)

RegisterKeyMapping(ClientConfig.OpenCommand, 'Coinshop öffnen', 'keyboard', ClientConfig.OpenKey)

-- Charakterstatus (ESX / QBCore)
RegisterNetEvent('esx:playerLoaded', function() characterLoaded = true end)
RegisterNetEvent('esx:onPlayerLogout', function()
    characterLoaded = false
    if visible then setVisible(false) end
end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() characterLoaded = true end)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    characterLoaded = false
    if visible then setVisible(false) end
end)

CreateThread(function()
    -- Neustart der Ressource während des Spielens
    if GetResourceState('es_extended') == 'started' then
        local ok, ESX = pcall(function() return exports.es_extended:getSharedObject() end)
        if ok and ESX and ESX.IsPlayerLoaded and ESX.IsPlayerLoaded() then characterLoaded = true end
    elseif LocalPlayer.state.isLoggedIn then
        characterLoaded = true
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and visible then SetNuiFocus(false, false) end
end)

RegisterNUICallback('close', function(_, cb)
    setVisible(false)
    cb({})
end)

RegisterNUICallback('requestData', function(_, cb)
    TriggerServerEvent('nx_coinshop:requestData')
    cb({})
end)

local function forwardPackageId(eventName)
    return function(data, cb)
        if type(data) ~= 'table' or type(data.packageId) ~= 'string' or #data.packageId > 100 then
            cb({ ok = false, message = 'Ungültige Produkt-ID.' })
            return
        end
        TriggerServerEvent(eventName, data.packageId)
        cb({ ok = true })
    end
end

RegisterNUICallback('purchase', forwardPackageId('nx_coinshop:purchase'))
RegisterNUICallback('purchaseTebex', forwardPackageId('nx_coinshop:purchaseTebex'))
RegisterNUICallback('testPurchase', forwardPackageId('nx_coinshop:testPurchase'))

RegisterNUICallback('adminUpdate', function(data, cb)
    TriggerServerEvent('nx_coinshop:adminUpdate', data)
    cb({ ok = true })
end)

RegisterNUICallback('grantCoins', function(data, cb)
    TriggerServerEvent('nx_coinshop:grantCoins', data)
    cb({ ok = true })
end)

RegisterNUICallback('syncTebex', function(_, cb)
    TriggerServerEvent('nx_coinshop:syncTebex')
    cb({ ok = true })
end)

RegisterNUICallback('purchaseHistory', function(data, cb)
    TriggerServerEvent('nx_coinshop:purchaseHistory', data)
    cb({ ok = true })
end)

-- Tebex-Transaktions-ID einlösen (Antwort kommt asynchron vom Server)
local function requestRedeem(code, context)
    redeemCounter = redeemCounter + 1
    local requestId = redeemCounter
    local p = promise.new()
    pendingRedeems[requestId] = p
    TriggerServerEvent('nx_coinshop:redeemCode', requestId, code, context)
    SetTimeout(20000, function()
        if pendingRedeems[requestId] then
            pendingRedeems[requestId] = nil
            p:resolve({ ok = false, message = 'Der Server antwortet nicht. Versuche es erneut.' })
        end
    end)
    return Citizen.Await(p)
end

RegisterNetEvent('nx_coinshop:redeemResult', function(requestId, result, context)
    if context ~= 'shop' then return end
    local p = pendingRedeems[requestId]
    if p then
        pendingRedeems[requestId] = nil
        p:resolve(result)
    end
end)

RegisterNUICallback('redeemCode', function(data, cb)
    if type(data) ~= 'table' or type(data.code) ~= 'string' or #data.code > 64 then
        cb({ ok = false, message = 'Ungültiger Code.' })
        return
    end
    cb(requestRedeem(data.code, 'shop'))
end)

RegisterNetEvent('nx_coinshop:data', function(payload)
    SendNUIMessage({ action = 'data', data = payload })
end)

RegisterNetEvent('nx_coinshop:purchaseHistory', function(payload)
    SendNUIMessage({ action = 'purchaseHistory', data = payload })
end)

RegisterNetEvent('nx_coinshop:notice', function(payload)
    SendNUIMessage({ action = 'notice', notice = payload })
end)

RegisterNetEvent('nx_coinshop:openCheckout', function(url)
    if type(url) == 'string' and url:match('^https://[%w%-%.]+/package/%d+$') then
        SendNUIMessage({ action = 'openCheckout', url = url })
    end
end)
