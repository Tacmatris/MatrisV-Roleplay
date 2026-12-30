-- Kern des Clients: Meldungen, Hinweise, Fortschritt, Modelle und der Empfang von server/scope.lua
FW = {}
RESOURCE = GetCurrentResourceName()

function FW.notify(kind, text, title)
    lib.notify({ type = kind, title = title, description = text, duration = 6000 })
end

-- Hinweise unten am Bildschirm. Mehrere Stellen dürfen gleichzeitig einen haben, nil nimmt den eigenen weg.
local hints, shown = {}, nil
function FW.hint(key, text)
    if hints[key] == text then return end
    hints[key] = text
    local keys, lines = {}, {}
    for k in pairs(hints) do keys[#keys + 1] = k end
    table.sort(keys)
    for i, k in ipairs(keys) do lines[i] = hints[k] end
    local full = #lines > 0 and table.concat(lines, '  \n') or nil
    if full == shown then return end
    shown = full
    if full then lib.showTextUI(full) else lib.hideTextUI() end
end

function FW.result(title, lines)
    lib.alertDialog({ header = title, content = table.concat(lines, '  \n'), centered = true, size = 'md', labels = { confirm = 'Schließen' } })
end

-- Anfrage an den Server. Zeigt die Antwort an und gibt Erfolg und Daten zurück.
function FW.request(name, op, ...)
    local ok, message, data = lib.callback.await('ms_firejob:' .. name, false, op, ...)
    if type(message) == 'string' then FW.notify(ok and 'success' or 'error', message) end
    return ok, data or message
end

-- Erstes Modell aus der Liste, das es gibt. Lädt es und gibt den Hash zurück, sonst nil.
local missing = {}
function FW.model(list)
    if type(list) ~= 'table' then list = { list } end
    for _, name in ipairs(list) do
        local hash = type(name) == 'number' and name or joaat(name)
        if IsModelInCdimage(hash) and pcall(lib.requestModel, hash, 10000) then return hash, name end
    end
    local first = tostring(list[1])
    if not missing[first] then print(('[ms_firejob] Kein Modell gefunden: %s'):format(table.concat(list, ', '))) end
    missing[first] = true
end

-- Lokales Objekt, das nur dieser Client sieht
function FW.object(list, coords, heading, ground)
    local model = FW.model(list)
    if not model then return nil end
    local entity = CreateObjectNoOffset(model, coords.x, coords.y, coords.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    if entity == 0 then return nil end
    SetEntityHeading(entity, heading or 0.0)
    if ground then PlaceObjectOnGroundProperly(entity) end
    FreezeEntityPosition(entity, true)
    return entity
end

function FW.delete(entity)
    if entity and DoesEntityExist(entity) then
        SetEntityAsMissionEntity(entity, true, true)
        DeleteEntity(entity)
    end
end

-- Animation auf einem beliebigen Ped. Gibt false zurück, wenn es sie nicht gibt.
function FW.anim(ped, dict, clip, flag)
    if not DoesAnimDictExist(dict) or not pcall(lib.requestAnimDict, dict, 5000) or not DoesEntityExist(ped) then return false end
    TaskPlayAnim(ped, dict, clip, 4.0, 4.0, -1, flag or 1, 0.0, false, false, false)
    RemoveAnimDict(dict)
    return true
end

function FW.control(entity)
    if not DoesEntityExist(entity) then return false end
    local stop = GetGameTimer() + 2000
    while not NetworkHasControlOfEntity(entity) and GetGameTimer() < stop do
        NetworkRequestControlOfEntity(entity)
        Wait(20)
    end
    return NetworkHasControlOfEntity(entity)
end

-- Entity zu einer Netzwerk-ID, wartet kurz, bis sie bei diesem Client ankommt
function FW.netEntity(netId, wait)
    local stop = GetGameTimer() + (wait or 0)
    repeat
        if netId and NetworkDoesNetworkIdExist(netId) then
            local entity = NetworkGetEntityFromNetworkId(netId)
            if entity ~= 0 and DoesEntityExist(entity) then return entity end
        end
        if GetGameTimer() < stop then Wait(50) end
    until GetGameTimer() >= stop
end

function FW.camDirection()
    local rot = GetGameplayCamRot(2)
    local pitch, yaw = math.rad(rot.x), math.rad(rot.z)
    return vec3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch)), rot
end

-- Stelle im Visier. 1 = Welt, 2 = Fahrzeuge, 16 = Objekte. Zweiter Wert: hat etwas getroffen
function FW.aim(range, flags)
    local from, dir = GetGameplayCamCoord(), FW.camDirection()
    local to = from + dir * range
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags or 19, cache.ped, 4)
    local _, hit, coords = GetShapeTestResult(handle)
    hit = hit == true or hit == 1
    return hit and coords or to, hit, from, dir
end

-- ---------------------------------------------------------------------------
-- Handlungen, die der Server startet (FW.action in server/main.lua)
-- ---------------------------------------------------------------------------
local ANIMS = {
    hand = { dict = 'mp_common', clip = 'givetake1_a', flag = 49 },
    kneel = { dict = 'amb@medic@standing@kneel@base', clip = 'base', flag = 1 },
    pickup = { dict = 'pickup_object', clip = 'putdown_low', flag = 1 },
    gear = { dict = 'clothingtie', clip = 'try_tie_negative_a', flag = 49 },
    wash = { dict = 'mp_safehouseshower@male@', clip = 'male_shower_idle_b', flag = 1 },
    heavy = { dict = 'weapons@heavy@minigun', clip = 'idle_2_aim_right_med', flag = 1 },
    pour = { dict = 'weapon@w_sp_jerrycan', clip = 'fire', flag = 49 },
    sweep = { dict = 'amb@world_human_janitor@male@idle_a', clip = 'idle_a', flag = 1 },
}

RegisterNetEvent('ms_firejob:action', function(a)
    if lib.progressActive() or IsEntityDead(cache.ped) or IsPedSwimming(cache.ped) then return TriggerServerEvent('ms_firejob:action:cancel', a.id) end
    Inv.close()
    local anim = not cache.vehicle and ANIMS[a.anim] or nil
    local hits = 0

    if a.skill then
        if anim then
            lib.requestAnimDict(anim.dict)
            TaskPlayAnim(cache.ped, anim.dict, anim.clip, 4.0, 4.0, -1, anim.flag, 0.0, false, false, false)
        end
        if a.soft then
            for _, difficulty in ipairs(a.skill) do
                if lib.skillCheck(difficulty, { 'w', 'a', 's', 'd' }) then hits = hits + 1 end
                Wait(300)
            end
        elseif lib.skillCheck(a.skill, { 'w', 'a', 's', 'd' }) then
            hits = #a.skill
        else
            ClearPedTasks(cache.ped)
            FW.notify('error', 'Abgerutscht. Versuch es noch einmal.')
            return TriggerServerEvent('ms_firejob:action:cancel', a.id)
        end
    end

    local done = lib.progressCircle({
        duration = a.time, label = a.label, position = 'bottom', canCancel = true, anim = anim, disable = { move = true, car = true, combat = true },
    })
    ClearPedTasks(cache.ped)
    if not done then return TriggerServerEvent('ms_firejob:action:cancel', a.id) end
    local ok, message, title = lib.callback.await('ms_firejob:action:finish', false, a.id, hits)
    if type(message) == 'table' then
        FW.result(title or 'Feuerwehr', message)
    elseif message then
        FW.notify(ok and 'success' or 'error', message, title)
    end
end)

-- ---------------------------------------------------------------------------
-- Dinge in der Welt. Stream.on('fire', { enter = f(id, data), update = f(id, data), leave = f(id) })
-- Die Funktionen dürfen nicht warten, sonst überholen sich die Meldungen. Laden gehört in einen eigenen Thread.
-- ---------------------------------------------------------------------------
Stream = {}
local handlers, active = {}, {}

function Stream.on(kind, h)
    handlers[kind], active[kind] = h, {}
end

local function leaveAll()
    for kind, ids in pairs(active) do
        for id in pairs(ids) do handlers[kind].leave(id) end
        active[kind] = {}
    end
end

RegisterNetEvent('ms_firejob:scope', function(list)
    for _, message in ipairs(list) do
        local op, kind, id, data = message[1], message[2], message[3], message[4]
        local h = handlers[kind]
        if h then
            if op == 'leave' then
                if active[kind][id] then active[kind][id] = nil h.leave(id) end
            elseif op == 'enter' then
                if active[kind][id] then h.leave(id) end
                active[kind][id] = true
                h.enter(id, data)
            elseif active[kind][id] and h.update then
                h.update(id, data)
            end
        end
    end
end)

CreateThread(function()
    while not NetworkIsPlayerActive(PlayerId()) or not DoesEntityExist(PlayerPedId()) do Wait(500) end
    Wait(1000)
    TriggerServerEvent('ms_firejob:ready')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    leaveAll()
    if shown then lib.hideTextUI() end
end)

-- /fwcheck: Was fehlt auf diesem Server?
RegisterNetEvent('ms_firejob:check', function(vehicles)
    local bad, seen = {}, {}
    local function models(list, note)
        local found = false
        for _, name in ipairs(type(list) == 'table' and list or { list }) do found = found or IsModelInCdimage(joaat(name)) end
        local key = type(list) == 'table' and table.concat(list, ' / ') or list
        if not found and not seen[key] then seen[key] = true bad[#bad + 1] = ('Modell %s (%s)'):format(key, note) end
    end
    models(Config.Ladder.basket, 'Korb')
    for _, p in pairs(Config.Placeables) do models(p.models, p.label) end
    for name, c in pairs(Config.Carry) do models(c.models, name) end
    for _, v in ipairs(vehicles) do models(v.model, 'Garage') end
    models({ Config.Medical.stretcher.model, Config.Medical.stretcher.fallback }, 'Trage')
    models(Config.Medical.wheelchair.model, 'Rollstuhl')
    for name, t in pairs(Config.FireTypes) do
        for _, fx in ipairs({ t.flame, t.smoke }) do
            if not pcall(lib.requestNamedPtfxAsset, fx[1], 5000) then bad[#bad + 1] = ('Effekt %s (%s)'):format(fx[1], name) end
        end
    end
    if #bad == 0 then bad[1] = 'Alle Modelle und Effekte sind da.' end
    -- Zum Eintragen in Config.Outfits und Config.ScbaClothes
    local worn = {}
    for _, component in ipairs({ 1, 3, 4, 5, 6, 8, 9, 11 }) do
        worn[#worn + 1] = ('[%d] = { %d, %d }'):format(component, GetPedDrawableVariation(cache.ped, component), GetPedTextureVariation(cache.ped, component))
    end
    bad[#bad + 1] = ('Deine Kleidung: %s'):format(table.concat(worn, ', '))
    FW.result('Feuerwehr-Prüfung', bad)
end)
