--[[
    rm_auctions :: client/main.lua
    Auktionshaeuser (Theke, Saal), fahrende Haendler (Ped nur in der Naehe), Befehl /auktionen (Katalog).
    Saal-Zustand kommt per GlobalState und wird an ein offenes Fenster weitergereicht. Der Server prueft alles.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local view = { name = nil, house = nil }
local merchants = { list = {}, peds = {}, handles = {}, blips = {} }

local REASONS = { not_ready = 'Gleich geht es los.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.',
    not_at_counter = 'Ihr steht nicht an der Theke.', not_in_hall = 'Ihr seid nicht im Saal.', not_at_merchant = 'Ihr steht nicht beim Haendler.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function open(cb, name, house, tab, ...)
    if RM.NUI.IsOpen() then return end
    local args = table.pack(...)
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':' .. cb, table.unpack(args, 1, args.n))
        if not ok then return RM.Notify(reason(data), 'error') end
        data.tab = tab
        view.name, view.house = name, house
        RM.NUI.Open(name, data, true)
    end)
end

RegisterNUICallback('au:close', function(_, cb)
    view.name, view.house = nil, nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

RegisterCommand(Config.Commands.Catalogue, function() open('aCatalogue', 'catalogue', nil, nil) end, false)

---------------------------------------------------------------------------
-- Saal-Zustand an das offene Fenster
---------------------------------------------------------------------------
AddStateBagChangeHandler('rm_auction_live', 'global', function(_, _, value)
    if view.name == 'house' and view.house and RM.NUI.IsOpen() then
        RM.NUI.Send('live', { house = view.house, live = type(value) == 'table' and value[view.house] or nil })
    end
end)

---------------------------------------------------------------------------
-- Fahrende Haendler
---------------------------------------------------------------------------
local function clearMerchant(id)
    local p = merchants.peds[id]
    if p and DoesEntityExist(p) then DeletePed(p) end
    merchants.peds[id] = nil
    if merchants.handles[id] then RM.Interact.Remove(merchants.handles[id]) end
    merchants.handles[id] = nil
    if merchants.blips[id] and DoesBlipExist(merchants.blips[id]) then RemoveBlip(merchants.blips[id]) end
    merchants.blips[id] = nil
end

local function buildMerchants(list)
    for id in pairs(merchants.list) do clearMerchant(id) end
    merchants.list = {}
    for _, m in ipairs(type(list) == 'table' and list or {}) do
        if type(m) == 'table' and type(m.site) == 'table' then
            local pos = vector3(tonumber(m.site.x) or 0.0, tonumber(m.site.y) or 0.0, tonumber(m.site.z) or 0.0)
            merchants.list[m.id] = { id = m.id, label = m.label, model = m.model, pos = pos, heading = tonumber(m.site.h) or 0.0, place = m.site.label }
            merchants.handles[m.id] = RM.Interact.Add({ id = 'merchant_' .. tostring(m.id), coords = pos, radius = Config.MerchantRadius, label = 'Waren ansehen',
                title = tostring(m.label), icon = 'fa-solid fa-cart-shopping', onUse = function() open('mView', 'merchant', nil, nil, m.id) end }, Config.UseTarget)
            merchants.blips[m.id] = RM.AddBlip(pos, Config.Blip.Merchant, tostring(m.label))
        end
    end
end

AddStateBagChangeHandler('rm_auction_merchants', 'global', function(_, _, value) buildMerchants(value) end)

CreateThread(function()
    while true do
        Wait(2000)
        local me = GetEntityCoords(PlayerPedId())
        for id, m in pairs(merchants.list) do
            local d = #(me - m.pos)
            local ped = merchants.peds[id]
            if d <= Config.MerchantSpawnRadius and not (ped and DoesEntityExist(ped)) then
                local hash = GetHashKey(m.model or 'A_M_M_VALTOWNFOLK_01')
                if RM.LoadModel(hash) then
                    ped = CreatePed(hash, m.pos.x, m.pos.y, m.pos.z - 1.0, m.heading, false, false, false, false)
                    SetModelAsNoLongerNeeded(hash)
                    if ped and ped ~= 0 then
                        Citizen.InvokeNative(0x283978A15512B2FE, ped, true) -- SET_RANDOM_OUTFIT_VARIATION
                        SetEntityInvincible(ped, true)
                        SetBlockingOfNonTemporaryEvents(ped, true)
                        FreezeEntityPosition(ped, true)
                        local sc = Config.Scenarios.merchant
                        if sc then pcall(Citizen.InvokeNative, 0x524B54361229154F, ped, GetHashKey(sc), -1, true, false, false, false) end -- TASK_START_SCENARIO_IN_PLACE_HASH
                        merchants.peds[id] = ped
                    end
                end
            elseif d > Config.MerchantSpawnRadius + 20.0 and ped then
                if DoesEntityExist(ped) then DeletePed(ped) end
                merchants.peds[id] = nil
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Auktionshaeuser
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, h in ipairs(Config.Houses) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'auction_counter_' .. h.id, coords = h.counter, radius = Config.Radius, label = 'Auktionshaus',
            title = h.label, icon = 'fa-solid fa-gavel', onUse = function() open('aHouse', 'house', h.id, 'catalog', h.id) end }, Config.UseTarget)
        handles[#handles + 1] = RM.Interact.Add({ id = 'auction_hall_' .. h.id, coords = h.hall, radius = Config.Radius + 1.5, label = 'Saal-Auktion',
            title = h.label, icon = 'fa-solid fa-users', onUse = function() open('aHouse', 'house', h.id, 'live', h.id) end }, Config.UseTarget)
        if h.blip then blips[#blips + 1] = RM.AddBlip(h.counter, Config.Blip.House, h.label) end
    end
    buildMerchants(GlobalState.rm_auction_merchants)
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and view.name and IsEntityDead(PlayerPedId()) then
            view.name, view.house = nil, nil
            RM.NUI.Close()
        end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, h in ipairs(handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    for id in pairs(merchants.list) do clearMerchant(id) end
end)
