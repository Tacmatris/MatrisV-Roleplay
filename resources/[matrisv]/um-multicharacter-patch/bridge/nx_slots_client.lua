-- NX-Coinshop: Tebex-Transaktions-ID in der Charakterauswahl einlösen
local COINSHOP_RESOURCE = 'NX-Coinshop'
local pending = {}
local counter = 0

RegisterNUICallback('nxRedeemSlot', function(data, cb)
    if type(data) ~= 'table' or type(data.code) ~= 'string' or #data.code > 64 then
        cb({ ok = false, message = 'Ungültiger Code.' })
        return
    end
    if GetResourceState(COINSHOP_RESOURCE) ~= 'started' then
        cb({ ok = false, message = 'Der Shop ist gerade nicht erreichbar.' })
        return
    end

    counter = counter + 1
    local requestId = counter
    local p = promise.new()
    pending[requestId] = p
    TriggerServerEvent('nx_coinshop:redeemCode', requestId, data.code, 'charselect')
    SetTimeout(20000, function()
        if pending[requestId] then
            pending[requestId] = nil
            p:resolve({ ok = false, message = 'Der Server antwortet nicht. Versuche es erneut.' })
        end
    end)

    local result = Citizen.Await(p)
    cb({
        ok = result.ok == true,
        message = tostring(result.message or ''),
        totalSlots = type(result.slots) == 'table' and tonumber(result.slots.total) or nil,
        maxSlots = type(result.slots) == 'table' and tonumber(result.slots.max) or nil
    })
end)

RegisterNetEvent('nx_coinshop:redeemResult', function(requestId, result, context)
    if context ~= 'charselect' then return end
    local p = pending[requestId]
    if p then
        pending[requestId] = nil
        p:resolve(type(result) == 'table' and result or { ok = false })
    end
end)
