--[[
    rm_stables :: client/main.lua
    Stall-Punkte (ox_target oder RM.Points), Blips, NUI, Spawnen auf Server-Auftrag (Token), Pfeifen, Niederstreck-Meldung,
    Wiederbeleben, Brandzeichen-Pruefung und Zustimmungs-Abfragen.
    Der Client entscheidet nichts: Besitz, Status, Ort, Preise und Rechte prueft der Server.
    Natives (Attribute, Sattel, Besitz) sind Richtwerte fuer RedM und in pcall gekapselt.
]]

local RES = GetCurrentResourceName()
local blips, points, zones, entityBlips = {}, {}, {}, {}
local st = { anchor = nil, horse = nil, wagon = nil, pool = {} }
local threads = {}

local REASONS = {
    not_at_stable = 'Nur am Stall.', not_owner = 'Das ist nicht dein Tier.', not_stabled = 'Es steht gerade nicht im Stall.', wrong_stable = 'Es steht in einem anderen Stall.',
    horse_out = 'Du hast schon ein Pferd draussen.', wagon_out = 'Du hast schon einen Wagen draussen.', spawn_pending = 'Wird gerade gebracht ...',
    too_young = 'Das Tier ist noch zu jung zum Reiten.', horse_injured = 'Das Pferd ist verletzt.', horse_down = 'Dein Pferd ist niedergestreckt.',
    no_horse_out = 'Du hast kein Pferd draussen.', whistle_cooldown = 'Dein Pferd ist noch unterwegs - gleich nochmal versuchen.', not_now = 'Nicht jetzt.',
    horse_not_here = 'Dein Pferd muss am Stall stehen.', wagon_not_here = 'Dein Wagen muss am Stall stehen.', not_out = 'Es ist nicht unterwegs.',
    invalid_spawn = 'Bereitstellen fehlgeschlagen.', invalid_token = 'Bereitstellen abgelaufen.', timeout = 'Keine Antwort.', rate_limited = 'Bitte kurz warten.',
    not_ready = 'Der Stall oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', no_capability = 'Dazu bist du nicht befugt (Job/Dienst).',
    no_license = 'Dafuer brauchst du den Kutschen- & Fuehrerschein.', license_not_carried = 'Du traegst deinen Schein nicht bei dir.',
    license_invalid = 'Dein Schein ist ungueltig.', license_expired = 'Dein Schein ist abgelaufen.', license_revoked = 'Dein Schein wurde widerrufen.',
    pool_exhausted = 'Alle Dienst-Tiere/-Wagen sind unterwegs.', pool_already_out = 'Du hast schon eins aus dem Fuhrpark.', pool_not_here = 'Nichts davon steht am Stall.',
    not_on_duty = 'Dafuer musst du im Dienst sein.', no_horse = 'Kein Pferd in der Naehe.', too_far = 'Zu weit entfernt.', jobs_unavailable = 'Der Job-Creator ist nicht erreichbar.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

local function isHorse(ent)
    if not ent or ent == 0 or not DoesEntityExist(ent) or GetEntityType(ent) ~= 1 then return false end
    local ok, res = pcall(Citizen.InvokeNative, 0x772A1969F649E902, GetEntityModel(ent), Citizen.ResultAsInteger()) -- IS_THIS_MODEL_A_HORSE
    return ok and res ~= 0 and res ~= false
end

local function entOf(netId)
    if not netId or not NetworkDoesNetworkIdExist(netId) then return nil end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if ent and ent ~= 0 and DoesEntityExist(ent) then return ent end
    return nil
end

local function requestControl(ent, ms)
    local deadline = GetGameTimer() + (ms or 1000)
    while not NetworkHasControlOfEntity(ent) and GetGameTimer() < deadline do
        NetworkRequestControlOfEntity(ent)
        Wait(50)
    end
    return NetworkHasControlOfEntity(ent)
end

---------------------------------------------------------------------------
-- Blips, Punkte, NUI
---------------------------------------------------------------------------
local function addBlip(coords, sprite, name)
    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, coords.x, coords.y, coords.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(h, joaat(sprite), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, h, name) -- _SET_BLIP_NAME
    blips[#blips + 1] = h
    return h
end

local function entityBlip(ent, name, key)
    local ok, h = pcall(Citizen.InvokeNative, 0x23F74C2FDA6E7C61, Config.Blips.horse, ent, Citizen.ResultAsInteger()) -- BLIP_ADD_FOR_ENTITY
    if not ok or not h or h == 0 then return end
    pcall(Citizen.InvokeNative, 0x9CB1A1623062F402, h, name)
    if entityBlips[key] and DoesBlipExist(entityBlips[key]) then RemoveBlip(entityBlips[key]) end
    entityBlips[key] = h
end
local function dropBlip(key)
    if entityBlips[key] and DoesBlipExist(entityBlips[key]) then RemoveBlip(entityBlips[key]) end
    entityBlips[key] = nil
end

local function openStable(anchor)
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback(RES .. ':open')
    if not ok then return RM.Notify(reason(data), 'error') end
    st.anchor = anchor
    RM.NUI.Open('stable', data, true)
end

local function addStatic(id, coords, label, title, onUse)
    if useTarget() then
        zones[#zones + 1] = exports.ox_target:addSphereZone({
            name = 'rm_stables:' .. id, coords = coords, radius = 1.4,
            options = { { name = 'rm_stables:' .. id, label = label, icon = 'fa-solid fa-horse-head', distance = Config.InteractRadius + 0.5, onSelect = onUse } },
        })
    else
        points[#points + 1] = RM.Points.Add({ coords = coords, radius = Config.InteractRadius, key = RM.Keys.E, label = label, title = title, onUse = onUse })
    end
end

---------------------------------------------------------------------------
-- Lokale Ja/Nein-Abfrage (RedM-Prompts, kein NUI-Fokus)
---------------------------------------------------------------------------
local asking = false
local function askPrompt(title, text, yesLabel, noLabel, timeoutMs)
    if asking then return false end
    asking = true
    local group = RM.Prompts.CreateGroup()
    local yes = RM.Prompts.Create({ key = RM.Keys.G, label = yesLabel or 'Ja', group = group })
    local no = RM.Prompts.Create({ key = RM.Keys.X, label = noLabel or 'Nein', group = group })
    if text then RM.Notify(('%s - [G] %s / [X] %s'):format(text, yesLabel or 'Ja', noLabel or 'Nein'), 'info', timeoutMs) end
    local deadline = GetGameTimer() + (timeoutMs or Config.ConsentTimeoutMs) - 500
    local answer = false
    while GetGameTimer() < deadline do
        Wait(0) -- nur waehrend der Abfrage
        RM.Prompts.ShowGroup(group, title)
        if RM.Prompts.Completed(yes) then answer = true break end
        if RM.Prompts.Completed(no) then break end
    end
    RM.Prompts.Delete(yes)
    RM.Prompts.Delete(no)
    asking = false
    return answer
end

RM.OnServerRequest(RES .. ':ask', function(req)
    req = type(req) == 'table' and req or {}
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), tostring(req.yes or 'Annehmen'), tostring(req.no or 'Ablehnen'), Config.ConsentTimeoutMs)
end)

---------------------------------------------------------------------------
-- Pferd ausstatten (Richtwerte; Fehler werden ignoriert)
---------------------------------------------------------------------------
local ATTR = { health = 0, stamina = 1, speed = 5, accel = 6 } -- PA_* Indizes
local function setupHorse(ped, p)
    pcall(Citizen.InvokeNative, 0x283978A15512B2FE, ped, true)                       -- _SET_RANDOM_OUTFIT_VARIATION
    if p.saddle then pcall(Citizen.InvokeNative, 0xD3A7B003ED343FD9, ped, p.saddle, true, true, true) end -- _APPLY_SHOP_ITEM_TO_PED
    if type(p.ranks) == 'table' then
        for k, idx in pairs(ATTR) do
            local r = tonumber(p.ranks[k])
            if r then pcall(Citizen.InvokeNative, 0x5DA12E025D47D4E5, ped, idx, math.floor(r)) end -- _SET_ATTRIBUTE_BASE_RANK
        end
    end
    if p.bond then pcall(Citizen.InvokeNative, 0x5DA12E025D47D4E5, ped, 7, math.floor(tonumber(p.bond) or 0)) end -- PA_BONDING
    if p.scale and p.scale ~= 1.0 then pcall(Citizen.InvokeNative, 0x25ACFC650B65C538, ped, p.scale + 0.0) end   -- _SET_PED_SCALE
    if p.name then pcall(Citizen.InvokeNative, 0x4A48B6E03BABB4AC, ped, tostring(p.name)) end                    -- _SET_PED_PROMPT_NAME
    if not p.pool then
        pcall(Citizen.InvokeNative, 0xE6D4E435B56D5BD0, PlayerId(), ped)                -- _SET_PLAYER_OWNS_MOUNT
    end
    SetPedConfigFlag(ped, 297, true) -- darf gefuehrt werden
end

local function startHorseThreads() end -- vorwaerts deklariert

---------------------------------------------------------------------------
-- Spawn auf Server-Auftrag
---------------------------------------------------------------------------
RegisterNetEvent(RES .. ':spawn', function(p)
    if type(p) ~= 'table' or type(p.token) ~= 'string' or type(p.model) ~= 'string' or type(p.coords) ~= 'table' then return end
    CreateThread(function()
        local hash = RM.LoadModel(p.model, 8000)
        if not hash then
            RM.TriggerCallback(RES .. ':spawned', p.token, 0)
            return RM.Notify('Das Tier konnte nicht geladen werden.', 'error')
        end
        local c = p.coords
        local x, y, z, w = tonumber(c.x) or 0.0, tonumber(c.y) or 0.0, tonumber(c.z) or 0.0, tonumber(c.w) or 0.0
        if p.kind == 'horse_respawn' then
            local found, gz = GetGroundZFor_3dCoord(x, y, z + 25.0, false)
            if found then z = gz end
        end
        local ent
        if p.vehicle then
            ent = CreateVehicle(hash, x, y, z, w, true, false, false, false)
        else
            ent = CreatePed(hash, x, y, z, w, true, false, false, false)
        end
        SetModelAsNoLongerNeeded(hash)
        local waited = 0
        while (not ent or ent == 0 or not NetworkGetEntityIsNetworked(ent)) and waited < 3000 do
            Wait(50)
            waited = waited + 50
            if ent and ent ~= 0 and not NetworkGetEntityIsNetworked(ent) then NetworkRegisterEntityAsNetworked(ent) end
        end
        if not ent or ent == 0 then
            RM.TriggerCallback(RES .. ':spawned', p.token, 0)
            return RM.Notify('Bereitstellen fehlgeschlagen.', 'error')
        end
        if not p.vehicle then setupHorse(ent, p) else PlaceEntityOnGroundProperly(ent) end
        local netId = NetworkGetNetworkIdFromEntity(ent)
        SetNetworkIdExistsOnAllMachines(netId, true)
        local ok, data = RM.TriggerCallback(RES .. ':spawned', p.token, netId)
        if not ok then
            if DoesEntityExist(ent) then DeleteEntity(ent) end
            return RM.Notify(reason(data), 'error')
        end
        if p.pool then
            st.pool[netId] = true
            entityBlip(ent, p.label or 'Dienst', 'pool' .. netId)
            RM.Notify(('%s steht bereit.'):format(p.label or 'Dienst-Tier'), 'success')
        elseif p.vehicle then
            st.wagon = { id = p.id, netId = netId }
            entityBlip(ent, p.name or 'Wagen', 'wagon')
            RM.Notify(('%s steht bereit.'):format(p.name or 'Dein Wagen'), 'success')
        else
            st.horse = { id = p.id, netId = netId, name = p.name }
            entityBlip(ent, p.name or 'Pferd', 'horse')
            if p.kind == 'horse_respawn' then
                TaskGoToEntity(ent, PlayerPedId(), -1, 2.5, 2.0, 0, 0)
            else
                RM.Notify(('%s steht bereit.'):format(p.name or 'Dein Pferd'), 'success')
            end
            startHorseThreads()
        end
    end)
end)

RegisterNetEvent(RES .. ':gone', function(kind, id)
    if kind == 'horse' and st.horse and st.horse.id == id then
        st.horse = nil
        dropBlip('horse')
    elseif kind == 'wagon' and st.wagon and st.wagon.id == id then
        st.wagon = nil
        dropBlip('wagon')
    elseif kind == 'pool' and st.pool[id] then
        st.pool[id] = nil
        dropBlip('pool' .. tostring(id))
    end
end)

RegisterNetEvent(RES .. ':revive', function(netId)
    local ent = entOf(tonumber(netId))
    if not ent then return end
    CreateThread(function()
        if not requestControl(ent, 1500) then return end
        ReviveInjuredPed(ent)
        SetEntityHealth(ent, GetEntityMaxHealth(ent), 0)
        ClearPedTasksImmediately(ent)
        if st.horse and st.horse.netId == netId then st.horse.downSent = nil end
    end)
end)

---------------------------------------------------------------------------
-- Pfeifen (nur solange ein eigenes Pferd draussen ist) und Niederstreck-Meldung
---------------------------------------------------------------------------
local function whistle()
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':whistle')
        if not ok then return RM.Notify(reason(data), 'error') end
        if type(data) == 'table' and data.mode == 'call' then
            local ent = entOf(data.netId)
            if ent and requestControl(ent, 800) then
                TaskGoToEntity(ent, PlayerPedId(), -1, 2.5, 2.0, 0, 0)
            end
        elseif type(data) == 'table' and data.mode == 'respawn' then
            RM.Notify('Dein Pferd ist auf dem Weg.', 'info')
        end
    end)
end

startHorseThreads = function()
    if not threads.down then
        threads.down = true
        CreateThread(function()
            while st.horse do
                Wait(1000)
                local h = st.horse
                local ent = h and entOf(h.netId)
                if ent and IsEntityDead(ent) and not h.downSent then
                    h.downSent = true
                    RM.TriggerCallback(RES .. ':horseDown', h.id)
                end
            end
            threads.down = nil
        end)
    end
    if Config.WhistleKey and not threads.whistle then
        threads.whistle = true
        CreateThread(function()
            local last = 0
            while st.horse do
                Wait(0) -- nur solange ein eigenes Pferd draussen ist
                if IsControlJustPressed(0, Config.WhistleKey) and not RM.NUI.IsOpen() and GetGameTimer() - last > 2000 then
                    last = GetGameTimer()
                    whistle()
                end
            end
            threads.whistle = nil
        end)
    end
end

---------------------------------------------------------------------------
-- Brandzeichen
---------------------------------------------------------------------------
local function closestHorse(maxDist)
    local ped = PlayerPedId()
    local pc = GetEntityCoords(ped)
    local best, bestD
    local ok, pool = pcall(GetGamePool, 'CPed')
    if ok and type(pool) == 'table' then
        for _, e in ipairs(pool) do
            if e ~= ped and isHorse(e) then
                local d = #(GetEntityCoords(e) - pc)
                if d <= maxDist and (not bestD or d < bestD) then best, bestD = e, d end
            end
        end
    end
    if not best then
        local m = GetLastMount(ped)
        if m and m ~= 0 and DoesEntityExist(m) and #(GetEntityCoords(m) - pc) <= maxDist then best = m end
    end
    return best
end

local function inspectBrand(ent)
    if RM.NUI.IsOpen() then return end
    if not ent or not NetworkGetEntityIsNetworked(ent) then return RM.Notify(reason('no_horse'), 'error') end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':brand', NetworkGetNetworkIdFromEntity(ent))
        if not ok then return RM.Notify(reason(data), 'error') end
        st.anchor = GetEntityCoords(PlayerPedId())
        RM.NUI.Open('brand', data, true)
    end)
end

RegisterCommand(Config.Commands.Brand, function() inspectBrand(closestHorse(Config.Law.InspectRadius)) end, false)
RegisterCommand(Config.Commands.Whistle, function() if st.horse then whistle() else RM.Notify(reason('no_horse_out'), 'error') end end, false)
RegisterCommand(Config.Commands.Dismiss, function()
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':dismiss')
        if not ok then RM.Notify(reason(data), 'error') end
    end)
end, false)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
local function setup()
    for id, s in pairs(Config.Stables) do
        addBlip(s.coords, Config.Blips.stable, s.label)
        addStatic('stable_' .. id, s.coords, 'Stall', s.label, function() openStable(s.coords) end)
    end
    if useTarget() then
        pcall(function()
            exports.ox_target:addGlobalPed({ {
                name = 'rm_stables:brand', label = 'Brandzeichen pruefen', icon = 'fa-solid fa-stamp', distance = Config.Law.InspectRadius,
                canInteract = function(entity) return isHorse(entity) end,
                onSelect = function(data) inspectBrand(data.entity) end,
            } })
        end)
    end
end

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(500)
    setup()
end)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('stb:close', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

--- NUI schliesst sich fuer eine Ausgabe (Tier/Wagen wird gebracht)
RegisterNUICallback('stb:hide', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

CreateThread(function()
    while true do
        if st.anchor and RM.NUI.IsOpen() then
            local ped = PlayerPedId()
            if #(GetEntityCoords(ped) - st.anchor) > Config.InteractRadius + 6.0 or IsEntityDead(ped) then
                st.anchor = nil
                RM.NUI.Close()
            end
            Wait(500)
        else
            Wait(1500)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, h in ipairs(blips) do if DoesBlipExist(h) then RemoveBlip(h) end end
    for k in pairs(entityBlips) do dropBlip(k) end
    for _, id in ipairs(points) do RM.Points.Remove(id) end
    if useTarget() then
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
        pcall(function() exports.ox_target:removeGlobalPed('rm_stables:brand') end)
    end
    st.horse, st.wagon = nil, nil
end)
