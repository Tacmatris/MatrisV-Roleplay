-- Kein einziger Thread/Loop: Der Client arbeitet nur event-basiert -> 0.00 ms im Resmon.

local isOpen = false
local pending, nextId = {}, 0

-- Anfrage an den Server mit Antwort (alle Prüfungen passieren serverseitig)
local function request(name, payload)
    nextId = nextId + 1
    local id = nextId
    local p = promise.new()
    pending[id] = p
    TriggerServerEvent('nx_coinshop:request', id, name, payload or {})
    SetTimeout(10000, function()
        if pending[id] then
            pending[id] = nil
            p:resolve({ ok = false, error = 'Der Server antwortet nicht.' })
        end
    end)
    return Citizen.Await(p)
end

RegisterNetEvent('nx_coinshop:response', function(id, result)
    local p = pending[id]
    if p then
        pending[id] = nil
        p:resolve(result)
    end
end)

local function setOpen(state, view)
    if isOpen == state then return end
    isOpen = state
    SetNuiFocus(state, state)
    SendNUIMessage({ action = state and 'open' or 'close', view = view })
end

RegisterCommand(Config.OpenCommand, function()
    setOpen(not isOpen)
end, false)
RegisterKeyMapping(Config.OpenCommand, 'Coinshop öffnen', 'keyboard', Config.OpenKey)

RegisterCommand(Config.AdminCommand, function()
    setOpen(true, 'admin')
end, false)

-- NUI -> Client
RegisterNUICallback('close', function(_, cb)
    setOpen(false)
    cb({})
end)

-- Erlaubte Aktionen aus der UI (alles andere wird ignoriert)
local allowed = {
    getData = true, purchase = true,
    ['admin:overview'] = true, ['admin:search'] = true, ['admin:account'] = true,
    ['admin:setCoins'] = true, ['admin:createAccount'] = true, ['admin:deleteAccount'] = true,
    ['admin:saveItem'] = true, ['admin:deleteItem'] = true, ['admin:moveItem'] = true,
    ['admin:savePackage'] = true, ['admin:deletePackage'] = true,
    ['admin:saveDesign'] = true, ['admin:resetDesign'] = true,
    ['admin:clearLogs'] = true, ['admin:syncTebex'] = true,
}

RegisterNUICallback('call', function(data, cb)
    if type(data) ~= 'table' or not allowed[data.name] then
        cb({ ok = false, error = 'Ungültige Aktion.' })
        return
    end
    cb(request(data.name, data.payload))
end)

RegisterNUICallback('openUrl', function(data, cb)
    if type(data) == 'table' and type(data.url) == 'string' and data.url:match('^https://') then
        SendNUIMessage({ action = 'openUrl', url = data.url })
    end
    cb({})
end)

-- Server -> Client
RegisterNetEvent('nx_coinshop:balance', function(balance)
    SendNUIMessage({ action = 'balance', balance = balance })
end)

RegisterNetEvent('nx_coinshop:notify', function(payload)
    if type(payload) ~= 'table' then return end
    if isOpen then
        SendNUIMessage({ action = 'notify', notice = payload })
    else
        BeginTextCommandThefeedPost('STRING')
        AddTextComponentSubstringPlayerName(tostring(payload.text or ''))
        EndTextCommandThefeedPostTicker(false, true)
    end
end)

RegisterNetEvent('nx_coinshop:refresh', function()
    if isOpen then SendNUIMessage({ action = 'refresh' }) end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and isOpen then
        SetNuiFocus(false, false)
    end
end)
