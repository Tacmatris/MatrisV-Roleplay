--[[
    rm_player_markets :: client/main.lua
    Item-Nutzung (market_stall_kit) -> Formular -> Platz waehlen (Vorschau-Objekt, drehen, aufstellen/abbrechen) -> Server prueft.
    Staende kommen per GlobalState (nur bei Aenderung): Blip, Interaktion, lokales Objekt und ggf. Verkaeufer in Sichtweite.
    Bild-fuer-Bild-Schleife nur waehrend des aktiven Platzierens (Steuerung und Anzeige).
]]

local RES = GetCurrentResourceName()
local L = MarketLogic
local stalls = {}            -- id -> { data, sig, blip, handle, obj, ped }
local offices = {}
local placing = nil
local view = nil

local KEY_LEFT, KEY_RIGHT = 0xA65EBAB4, 0xDEB34313   -- INPUT_FRONTEND_LEFT/RIGHT (Richtwerte)

local REASONS = {
    not_ready = 'Gleich geht es los.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', item_missing = 'Das Standzubehoer fehlt.',
    invalid_name = 'Ungueltiger Name.', invalid_duration = 'Ungueltige Dauer.', invalid_mode = 'Ungueltige Verkaufsart.', invalid_position = 'Ungueltiger Platz.',
    too_far = 'Der Platz ist zu weit weg.', jailed = 'Nicht in Haft.', forbidden_zone = 'Hier ist das Aufstellen verboten.', outside_not_allowed = 'Nur auf Marktplaetzen.',
    no_trade_license = 'Ausserhalb der Marktplaetze braucht Ihr einen eigenen, gueltigen Handels- & Marktschein.', no_business_license = 'Euch fehlt der Gewerbeschein fuer Marktstaende.',
    license_service_missing = 'Scheine koennen gerade nicht geprueft werden.', stall_limit = 'Ihr habt schon einen Stand.', market_full = 'Es stehen schon zu viele Staende.',
    zone_full = 'Der Marktplatz ist voll.', place_cooldown = 'Ihr habt eben erst einen Stand aufgebaut.', too_close = 'Zu nah an einem anderen Stand.',
    not_enough_money = 'Nicht genug Bargeld.', db_error = 'Fehler beim Speichern.',
}
local function reason(code, extra) return (REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler'))) .. (extra and (' (' .. tostring(extra) .. ')') or '') end

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
local function openView(name, data)
    view = name
    RM.NUI.Open(name, data, true)
end

local function fetch(cb, name, ...)
    if RM.NUI.IsOpen() or placing then return end
    local args = table.pack(...)
    CreateThread(function()
        local ok, data, extra = RM.TriggerCallback(RES .. ':' .. cb, table.unpack(args, 1, args.n))
        if not ok then return RM.Notify(reason(data, extra), 'error') end
        openView(name, data)
    end)
end

RegisterNUICallback('pm:close', function(_, cb)
    view = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- Platzieren
---------------------------------------------------------------------------
local function loadProp()
    for _, m in ipairs({ Config.Prop.model, Config.Prop.fallback }) do
        local h = m and RM.LoadModel(m, 4000)
        if h then return h end
    end
    return nil
end

local function stopPlacing()
    if placing and placing.obj and DoesEntityExist(placing.obj) then DeleteObject(placing.obj) end
    if placing then for _, p in ipairs(placing.prompts or {}) do RM.Prompts.Delete(p) end end
    placing = nil
end

local function startPlacing(slot, input)
    if placing then return end
    local hash = loadProp()
    placing = { slot = slot, input = input, heading = GetEntityHeading(PlayerPedId()), started = GetGameTimer() }
    if hash then
        local c = GetEntityCoords(PlayerPedId())
        placing.obj = CreateObject(hash, c.x, c.y, c.z, false, false, false)
        SetEntityAlpha(placing.obj, 170, false)
        SetEntityCollision(placing.obj, false, false)
        FreezeEntityPosition(placing.obj, true)
        SetModelAsNoLongerNeeded(hash)
    end
    local group = RM.Prompts.CreateGroup()
    local pOk = RM.Prompts.Create({ key = RM.Keys.ENTER, label = 'Aufstellen', group = group })
    local pNo = RM.Prompts.Create({ key = RM.Keys.BACKSPACE, label = 'Abbrechen', group = group })
    local pL = RM.Prompts.Create({ key = KEY_LEFT, label = 'Drehen', group = group })
    local pR = RM.Prompts.Create({ key = KEY_RIGHT, label = 'Drehen', group = group })
    placing.prompts = { pOk, pNo, pL, pR }
    local origin = GetEntityCoords(PlayerPedId())
    CreateThread(function()
        while placing do
            Wait(0) -- nur waehrend des Platzierens
            local ped = PlayerPedId()
            local me = GetEntityCoords(ped)
            local fwd = GetEntityForwardVector(ped)
            local pos = me + fwd * 2.8
            local okG, gz = GetGroundZFor_3dCoord(pos.x, pos.y, pos.z + 2.0, false)
            if okG then pos = vector3(pos.x, pos.y, gz) end
            if IsControlPressed(0, KEY_LEFT) then placing.heading = (placing.heading + 1.5) % 360.0 end
            if IsControlPressed(0, KEY_RIGHT) then placing.heading = (placing.heading - 1.5) % 360.0 end
            if placing.obj then
                SetEntityCoordsNoOffset(placing.obj, pos.x, pos.y, pos.z, false, false, false)
                SetEntityHeading(placing.obj, placing.heading)
            end
            local forb = L.Forbidden(pos, Config.Forbidden)
            local zone = L.ZoneAt(pos, Config.Zones)
            local title = forb and ('Gesperrt: ' .. forb) or (zone and zone.label or 'Freies Gelaende (Marktschein noetig)')
            RM.Prompts.ShowGroup(group, title)
            if placing.obj then SetEntityAlpha(placing.obj, forb and 90 or 170, false) end
            if RM.Prompts.Completed(pOk) then
                local p = { x = pos.x, y = pos.y, z = pos.z, h = placing.heading }
                local slotN, inp = placing.slot, placing.input
                stopPlacing()
                CreateThread(function()
                    local ok, res, extra = RM.TriggerCallback(RES .. ':pPlace', slotN, inp, p)
                    if ok then RM.Notify(res.label, 'success', 7000) else RM.Notify(reason(res, extra), 'error', 7000) end
                end)
                break
            end
            if RM.Prompts.Completed(pNo) or IsEntityDead(ped) or #(me - origin) > 20.0
                or GetGameTimer() - placing.started > Config.Stall.PlacementTimeoutSec * 1000 then
                stopPlacing()
                RM.Notify('Aufstellen abgebrochen.', 'info')
                break
            end
        end
    end)
end

RegisterNUICallback('pm:place', function(body, cb)
    cb({ ok = true })
    body = type(body) == 'table' and body or {}
    view = nil
    RM.NUI.Close(true)
    local input = type(body.input) == 'table' and body.input or {}
    startPlacing(tonumber(body.slot), { name = tostring(input.name or ''), hours = tonumber(input.hours), mode = tostring(input.mode or '') })
end)

--- ox_inventory: client.export = 'rm_player_markets.useStallKit'
exports('useStallKit', function(_, slot)
    if placing or RM.NUI.IsOpen() then return end
    local s = type(slot) == 'table' and tonumber(slot.slot) or nil
    if not s then return end
    fetch('pPrepare', 'setup', s)
end)

---------------------------------------------------------------------------
-- Staende (GlobalState)
---------------------------------------------------------------------------
local function removeStall(id)
    local e = stalls[id]
    if not e then return end
    if e.blip and DoesBlipExist(e.blip) then RemoveBlip(e.blip) end
    if e.handle then RM.Interact.Remove(e.handle) end
    if e.obj and DoesEntityExist(e.obj) then DeleteObject(e.obj) end
    if e.ped and DoesEntityExist(e.ped) then DeletePed(e.ped) end
    stalls[id] = nil
end

local function addStall(d)
    local pos = vector3(tonumber(d.x) or 0.0, tonumber(d.y) or 0.0, tonumber(d.z) or 0.0)
    local e = { data = d, pos = pos, sig = ('%s|%s|%s'):format(d.name, d.mode, d.h) }
    if Config.Blip.ShowStalls then e.blip = RM.AddBlip(pos, Config.Blip.Stall, ('Marktstand: %s'):format(tostring(d.name))) end
    e.handle = RM.Interact.Add({ id = 'market_stall_' .. tostring(d.id), coords = pos, radius = Config.Stall.Radius, label = 'Marktstand',
        title = tostring(d.name), icon = 'fa-solid fa-store', onUse = function() fetch('sView', 'stall', d.id) end }, Config.UseTarget)
    stalls[d.id] = e
end

local function syncStalls(list)
    local seen = {}
    for _, d in ipairs(type(list) == 'table' and list or {}) do
        if type(d) == 'table' and tonumber(d.id) then
            local id = tonumber(d.id)
            seen[id] = true
            local e = stalls[id]
            local sig = ('%s|%s|%s'):format(d.name, d.mode, d.h)
            if e and e.sig ~= sig then removeStall(id) e = nil end
            if not e then d.id = id addStall(d) else e.data = d end
        end
    end
    for id in pairs(stalls) do if not seen[id] then removeStall(id) end end
    if view == 'stall' and RM.NUI.IsOpen() then RM.NUI.Send('stalls', { ids = (function() local t = {} for id in pairs(seen) do t[#t + 1] = id end return t end)() }) end
end

AddStateBagChangeHandler('rm_markets', 'global', function(_, _, value) syncStalls(value) end)

-- Objekte und Verkaeufer nur in Sichtweite
CreateThread(function()
    while true do
        Wait(2000)
        local me = GetEntityCoords(PlayerPedId())
        for _, e in pairs(stalls) do
            local near = #(me - e.pos) <= Config.PropDrawDistance
            if near and not (e.obj and DoesEntityExist(e.obj)) then
                local hash = loadProp()
                if hash then
                    e.obj = CreateObject(hash, e.pos.x, e.pos.y, e.pos.z, false, false, false)
                    SetEntityHeading(e.obj, tonumber(e.data.h) or 0.0)
                    PlaceObjectOnGroundProperly(e.obj, false)
                    FreezeEntityPosition(e.obj, true)
                    SetModelAsNoLongerNeeded(hash)
                end
            elseif not near and e.obj then
                if DoesEntityExist(e.obj) then DeleteObject(e.obj) end
                e.obj = nil
            end
            if e.data.mode == 'npc' then
                if near and not (e.ped and DoesEntityExist(e.ped)) then
                    local hash = RM.LoadModel(Config.Npc.model, 4000)
                    if hash then
                        local hd = math.rad(tonumber(e.data.h) or 0.0)
                        local p = e.pos + vector3(math.sin(hd) * 1.2, -math.cos(hd) * 1.2, 0.0)
                        e.ped = CreatePed(hash, p.x, p.y, p.z, ((tonumber(e.data.h) or 0.0) + 180.0) % 360.0, false, false, false, false)
                        SetModelAsNoLongerNeeded(hash)
                        if e.ped and e.ped ~= 0 then
                            Citizen.InvokeNative(0x283978A15512B2FE, e.ped, true) -- SET_RANDOM_OUTFIT_VARIATION
                            SetEntityInvincible(e.ped, true)
                            SetBlockingOfNonTemporaryEvents(e.ped, true)
                            FreezeEntityPosition(e.ped, true)
                            if Config.Npc.scenario then pcall(Citizen.InvokeNative, 0x524B54361229154F, e.ped, GetHashKey(Config.Npc.scenario), -1, true, false, false, false) end
                        end
                    end
                elseif not near and e.ped then
                    if DoesEntityExist(e.ped) then DeletePed(e.ped) end
                    e.ped = nil
                end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Marktmeister
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, o in ipairs(Config.Offices) do
        offices[#offices + 1] = { handle = RM.Interact.Add({ id = 'market_office_' .. o.id, coords = o.coords, radius = Config.OfficeRadius, label = 'Marktmeister',
            title = o.label, icon = 'fa-solid fa-scale-balanced', onUse = function() fetch('oView', 'office', o.id) end }, Config.UseTarget),
            blip = RM.AddBlip(o.coords, Config.Blip.Office, o.label) }
    end
    syncStalls(GlobalState.rm_markets)
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and view and IsEntityDead(PlayerPedId()) then
            view = nil
            RM.NUI.Close()
        end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    stopPlacing()
    for id in pairs(stalls) do removeStall(id) end
    for _, o in ipairs(offices) do
        RM.Interact.Remove(o.handle)
        if o.blip and DoesBlipExist(o.blip) then RemoveBlip(o.blip) end
    end
end)
