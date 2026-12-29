-- Spreizer, Rettungsschere und Stabilisatoren an echten Fahrzeugen. Ohne das Item geht nichts.
local cfg, items = Config.Tools, Config.Items

-- Geräusch für alle in der Nähe (web/app.js)
function FW.sound(coords, name, radius, bucket)
    for source, p in pairs(Scope.positions()) do
        if p.bucket == (bucket or 0) and #(p.coords - coords) <= radius then
            TriggerClientEvent('ms_firejob:sound', source, name, Util.round(1.0 - #(p.coords - coords) / radius, 2))
        end
    end
end

local function target(source, netId)
    if not FW.isFire(source) then return nil, 'Das darf nur die Feuerwehr.' end
    if FW.inVehicle(source) then return nil, 'Steig erst aus.' end
    local entity = FW.vehicle(netId)
    if not entity or not FW.near(source, GetEntityCoords(entity), 6.5) then return nil, 'Du bist zu weit weg.' end
    return entity
end

-- Der Besitzer-Client führt aus, was der Server nicht selbst kann
local function owner(entity, event, ...)
    local id = NetworkGetEntityOwner(entity)
    if id and id > 0 then TriggerClientEvent(event, id, NetworkGetNetworkIdFromEntity(entity), ...) end
end

-- Eingeklemmte Spieler (server/crash.lua) befreit man in fester Reihenfolge
local function trappedStep(entity, step)
    if Crash.count(entity) == 0 then return true end
    local state = Entity(entity).state
    if not state.ms_firejob_stable then return false, 'Es ist jemand eingeklemmt. Stützt das Fahrzeug erst ab.' end
    if step ~= 'spread' and not state.ms_firejob_open then return false, 'Spreizt erst eine Tür auf.' end
    if step == 'pull' and not state.ms_firejob_cut then return false, 'Die Person klemmt noch fest. Schneidet die Karosserie auf.' end
    return true
end

FW.on('tools', {
    -- Tür mit dem Spreizer öffnen. door = 0 bis 5
    spread = function(source, netId, door)
        local entity, reason = target(source, netId)
        door = math.tointeger(tonumber(door) or -1)
        if not entity then return false, reason end
        if not door or door < 0 or door > 5 then return false end
        if not Inv.has(source, items.spreader) then return false, 'Dafür brauchst du einen Spreizer.' end
        local ok, why = trappedStep(entity, 'spread')
        if not ok then return false, why end
        Attach.set(source, 'spreader', true)
        FW.sound(GetEntityCoords(entity), 'spreader', 25.0, GetPlayerRoutingBucket(source))
        local started = FW.action(source, { label = 'Tür aufspreizen', time = cfg.spreadTime, skill = cfg.spreadSkill, anim = 'heavy',
            cancel = function() Attach.set(source, 'spreader', false) end,
            finish = function()
                Attach.set(source, 'spreader', false)
                if not target(source, netId) or not Inv.has(source, items.spreader) then return false, 'Das Fahrzeug ist weg.' end
                Entity(entity).state:set('ms_firejob_open', true, true)
                -- Mit Eingeklemmten bleibt es zu, sonst zieht sie jemand beim Einsteigen einfach heraus
                if Crash.count(entity) == 0 then SetVehicleDoorsLocked(entity, 1) end
                owner(entity, 'ms_firejob:veh:door', door, true)
                Crash.help(entity, source)
                return true, 'Die Tür ist offen.'
            end })
        if not started then Attach.set(source, 'spreader', false) end
        return started
    end,

    -- Karosserie mit der Rettungsschere öffnen
    cut = function(source, netId)
        local entity, reason = target(source, netId)
        if not entity then return false, reason end
        if not Inv.has(source, items.cutter) then return false, 'Dafür brauchst du eine Rettungsschere.' end
        local ok, why = trappedStep(entity, 'cut')
        if not ok then return false, why end
        Attach.set(source, 'spreader', true)
        FW.sound(GetEntityCoords(entity), 'spreader', 25.0, GetPlayerRoutingBucket(source))
        local started = FW.action(source, { label = 'Karosserie aufschneiden', time = cfg.cutTime, skill = cfg.cutSkill, anim = 'heavy',
            cancel = function() Attach.set(source, 'spreader', false) end,
            finish = function()
                Attach.set(source, 'spreader', false)
                if not target(source, netId) or not Inv.has(source, items.cutter) then return false, 'Das Fahrzeug ist weg.' end
                Entity(entity).state:set('ms_firejob_open', true, true)
                -- Mit Eingeklemmten bleibt es zu, sonst zieht sie jemand beim Einsteigen einfach heraus
                if Crash.count(entity) == 0 then SetVehicleDoorsLocked(entity, 1) end
                Entity(entity).state:set('ms_firejob_cut', true, true)
                owner(entity, 'ms_firejob:veh:cut')
                Crash.help(entity, source)
                return true, 'Das Fahrzeug ist aufgeschnitten.'
            end })
        if not started then Attach.set(source, 'spreader', false) end
        return started
    end,

    stabilise = function(source, netId)
        local entity, reason = target(source, netId)
        if not entity then return false, reason end
        local state = Entity(entity).state
        local on = not state.ms_firejob_stable
        if not on and Crash.count(entity) > 0 then return false, 'Es ist noch jemand eingeklemmt.' end
        if on and not Inv.has(source, items.stabilisers) then return false, 'Dafür brauchst du Stabilisatoren.' end
        FW.action(source, { label = on and 'Fahrzeug abstützen' or 'Stützen entfernen', time = cfg.stabiliseTime, anim = 'kneel', finish = function()
            if not DoesEntityExist(entity) or (state.ms_firejob_stable or false) == on then return false, 'Hat sich erledigt.' end
            if on then
                if not Inv.remove(source, items.stabilisers, 1) then return false, 'Dir fehlen die Stabilisatoren.' end
            elseif not Inv.add(source, items.stabilisers, 1) then
                return false, 'Kein Platz im Inventar.'
            end
            state:set('ms_firejob_stable', on, true)
            FreezeEntityPosition(entity, on)
            if on then Crash.help(entity, source) end
            return true, on and 'Das Fahrzeug steht sicher.' or 'Stützen entfernt.'
        end })
        return true
    end,

    -- Insassen herausziehen, wenn das Fahrzeug offen ist
    pull = function(source, netId, seat)
        local entity, reason = target(source, netId)
        seat = math.tointeger(tonumber(seat) or -9)
        if not entity then return false, reason end
        if not Entity(entity).state.ms_firejob_open then return false, 'Das Fahrzeug muss erst geöffnet werden.' end
        local ped = seat and seat >= -1 and seat <= 8 and GetPedInVehicleSeat(entity, seat) or 0
        if ped == 0 then return false, 'Dort sitzt niemand.' end
        if Crash.byPed(ped) then
            local ok, why = trappedStep(entity, 'pull')
            if not ok then return false, why end
        end
        FW.action(source, { label = 'Person herausziehen', time = cfg.pullTime, anim = 'hand', finish = function()
            if not DoesEntityExist(entity) or GetPedInVehicleSeat(entity, seat) ~= ped then return false, 'Dort sitzt niemand mehr.' end
            local victim, id = Crash.byPed(ped), NetworkGetEntityOwner(ped)
            if victim then Crash.rescued(victim, source) end
            if id and id > 0 then TriggerClientEvent('ms_firejob:veh:pulled', id, NetworkGetNetworkIdFromEntity(ped)) end
            return true, 'Die Person ist draußen.'
        end })
        return true
    end,
})
