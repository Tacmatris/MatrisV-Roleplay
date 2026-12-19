--[[
    ox_target (RedM) :: client/main.lua
    API-kompatibel zu overextended/ox_target (Exports wie addModel, addGlobalPed, addBoxZone ...),
    eigene Implementierung fuer rdr3.

    Sicherheit: Ziel-Optionen sind reine Komfort-Oberflaeche auf dem Client. `groups`, `items`,
    `distance` und `canInteract` filtern nur die Anzeige. Jede Aktion, die etwas veraendert
    (Geld, Items, Jobs ...), MUSS der Server erneut pruefen. `serverEvent` uebergibt nur
    Kontextdaten (netId, Koordinaten, Optionsname), niemals Rechte.
]]

local L = TargetLogic

---------------------------------------------------------------------------
-- Registrierte Optionen
---------------------------------------------------------------------------
local Globals = { ped = {}, vehicle = {}, object = {}, player = {}, option = {} }
local Models = {}          -- [modelHash] = { options }
local Entities = {}        -- [netId] = { options }
local LocalEntities = {}   -- [entity] = { options }
local Zones = {}           -- [id] = zone
local ZoneByName = {}      -- [name] = id
local nextZoneId, nextOptionId = 0, 0

local disabled = false
local debugZonesDirty = true

local function isCallable(v)
    local t = type(v)
    return t == 'function' or (t == 'table' and rawget(v, '__cfx_functionReference') ~= nil)
end

local function invoker()
    return GetInvokingResource() or GetCurrentResourceName()
end

local function tagOptions(options, resource)
    local list = L.NormalizeOptions(options, resource)
    for i = 1, #list do
        nextOptionId = nextOptionId + 1
        list[i]._tid = nextOptionId
        if list[i].distance then list[i].distance = tonumber(list[i].distance) end
    end
    return list
end

local function append(store, key, options, resource)
    local list = tagOptions(options, resource)
    if #list == 0 then return end
    local bucket = store[key]
    if not bucket then bucket = {} store[key] = bucket end
    for i = 1, #list do
        -- Gleichnamige Option derselben Ressource ersetzen statt doppeln
        local o = list[i]
        if o.name then L.RemoveByName(bucket, o.name) end
        bucket[#bucket + 1] = o
    end
end

local function toList(v)
    if type(v) == 'table' then return v end
    return { v }
end

local function modelHash(m)
    if type(m) == 'string' then return joaat(m) end
    return tonumber(m)
end

---------------------------------------------------------------------------
-- Globale Optionen
---------------------------------------------------------------------------
local function addGlobal(kind)
    return function(options)
        local list = tagOptions(options, invoker())
        local bucket = Globals[kind]
        for i = 1, #list do
            if list[i].name then L.RemoveByName(bucket, list[i].name) end
            bucket[#bucket + 1] = list[i]
        end
    end
end

local function removeGlobal(kind)
    return function(names)
        L.RemoveByName(Globals[kind], names, names == nil and invoker() or nil)
    end
end

exports('addGlobalPed', addGlobal('ped'))
exports('removeGlobalPed', removeGlobal('ped'))
exports('addGlobalVehicle', addGlobal('vehicle'))
exports('removeGlobalVehicle', removeGlobal('vehicle'))
exports('addGlobalObject', addGlobal('object'))
exports('removeGlobalObject', removeGlobal('object'))
exports('addGlobalPlayer', addGlobal('player'))
exports('removeGlobalPlayer', removeGlobal('player'))
exports('addGlobalOption', addGlobal('option'))
exports('removeGlobalOption', removeGlobal('option'))

---------------------------------------------------------------------------
-- Modelle / Entities
---------------------------------------------------------------------------
exports('addModel', function(models, options)
    local res = invoker()
    for _, m in ipairs(toList(models)) do
        local hash = modelHash(m)
        if hash then append(Models, hash, options, res) end
    end
end)

exports('removeModel', function(models, names)
    for _, m in ipairs(toList(models)) do
        local hash = modelHash(m)
        if hash and Models[hash] then
            if names == nil then Models[hash] = nil
            else
                L.RemoveByName(Models[hash], names)
                if #Models[hash] == 0 then Models[hash] = nil end
            end
        end
    end
end)

exports('addEntity', function(netIds, options)
    local res = invoker()
    for _, id in ipairs(toList(netIds)) do
        id = tonumber(id)
        if id then append(Entities, id, options, res) end
    end
end)

exports('removeEntity', function(netIds, names)
    for _, id in ipairs(toList(netIds)) do
        id = tonumber(id)
        if id and Entities[id] then
            if names == nil then Entities[id] = nil
            else
                L.RemoveByName(Entities[id], names)
                if #Entities[id] == 0 then Entities[id] = nil end
            end
        end
    end
end)

exports('addLocalEntity', function(entities, options)
    local res = invoker()
    for _, e in ipairs(toList(entities)) do
        e = tonumber(e)
        if e and e ~= 0 then append(LocalEntities, e, options, res) end
    end
end)

exports('removeLocalEntity', function(entities, names)
    for _, e in ipairs(toList(entities)) do
        e = tonumber(e)
        if e and LocalEntities[e] then
            if names == nil then LocalEntities[e] = nil
            else
                L.RemoveByName(LocalEntities[e], names)
                if #LocalEntities[e] == 0 then LocalEntities[e] = nil end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Zonen
---------------------------------------------------------------------------
local function addZone(kind)
    return function(data)
        local zone, err = L.MakeZone(kind, data)
        if not zone then
            print(('^3[ox_target] Zone abgelehnt (%s): %s^0'):format(invoker(), err))
            return nil
        end
        if zone.name and ZoneByName[zone.name] then
            Zones[ZoneByName[zone.name]] = nil
        end
        nextZoneId = nextZoneId + 1
        zone.id = nextZoneId
        zone.resource = invoker()
        zone.options = tagOptions(data.options or {}, zone.resource)
        Zones[zone.id] = zone
        if zone.name then ZoneByName[zone.name] = zone.id end
        debugZonesDirty = true
        return zone.id
    end
end

exports('addSphereZone', addZone('sphere'))
exports('addBoxZone', addZone('box'))
exports('addPolyZone', addZone('poly'))

exports('removeZone', function(id)
    if type(id) == 'string' then id = ZoneByName[id] end
    local zone = id and Zones[id]
    if not zone then return end
    if zone.name then ZoneByName[zone.name] = nil end
    Zones[id] = nil
    debugZonesDirty = true
end)

exports('zoneExists', function(id)
    if type(id) == 'string' then return ZoneByName[id] ~= nil end
    return Zones[id] ~= nil
end)

---------------------------------------------------------------------------
-- Spielerzustand: Gruppen (Berufe) und Items, gecacht
---------------------------------------------------------------------------
local groupCache, groupCacheUntil = {}, 0

local function myGroups()
    local now = GetGameTimer()
    if now < groupCacheUntil then return groupCache end
    local g = {}
    if GetResourceState('rm_job_creator') == 'started' then
        local ok, ms = pcall(function() return exports.rm_job_creator:GetMemberships() end)
        if ok and type(ms) == 'table' then
            for _, m in ipairs(ms) do
                if type(m) == 'table' and type(m.name) == 'string' and m.status ~= 'suspended' and m.status ~= 'inactive' then
                    g[m.name] = tonumber(m.grade) or 0
                end
            end
        end
    end
    local job = LocalPlayer.state.rm_job
    if type(job) == 'table' and type(job.name) == 'string' and job.name ~= 'unemployed' and g[job.name] == nil then
        g[job.name] = tonumber(job.grade) or 0
    end
    local ch = LocalPlayer.state.Character -- VORP
    if type(ch) == 'table' and type(ch.Job) == 'string' and g[ch.Job] == nil then
        g[ch.Job] = tonumber(ch.Grade) or 0
    end
    groupCache, groupCacheUntil = g, now + Config.GroupCacheMs
    return g
end

RegisterNetEvent('rm_job_creator:state', function() groupCacheUntil = 0 end)

local function newItemCounter()
    local cache = {}
    local hasInv = GetResourceState('ox_inventory') == 'started'
    return function(name)
        if cache[name] then return cache[name] end
        local n = 0
        if hasInv and type(name) == 'string' then
            local ok, c = pcall(function() return exports.ox_inventory:GetItemCount(name) end)
            n = ok and tonumber(c) or 0
        end
        cache[name] = n
        return n
    end
end

---------------------------------------------------------------------------
-- Raycast (nicht blockierend)
---------------------------------------------------------------------------
local function camForward()
    local rot = GetFinalRenderedCamRot(2)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local c = math.abs(math.cos(rx))
    return vector3(-math.sin(rz) * c, math.cos(rz) * c, math.sin(rx))
end

local probe

local function startProbe(ped)
    local cam = GetFinalRenderedCamCoord()
    local len = Config.MaxDistance + #(cam - GetEntityCoords(ped))
    local dest = cam + camForward() * len
    probe = StartShapeTestLosProbe(cam.x, cam.y, cam.z, dest.x, dest.y, dest.z, Config.RayFlags, ped, Config.RayIgnore)
end

--- nil = noch ausstehend, sonst hit, endCoords, entity
local function pollProbe()
    if not probe then return nil end
    local ret, hit, endCoords, _, entity = GetShapeTestResult(probe)
    if ret == 1 then return nil end
    probe = nil
    if ret ~= 2 then return false end
    return (hit == 1 or hit == true), endCoords, entity or 0
end

---------------------------------------------------------------------------
-- Zustand und NUI
---------------------------------------------------------------------------
local S = {
    active = false, focused = false,
    candidates = {},      -- { { option, ctx } } am aktuellen Ziel
    visible = {},         -- [tid] = { option, ctx }
    menuStack = {},
    signature = '', eyeOn = false,
    ctx = nil,
    session = 0,          -- schuetzt vor zwei parallelen Schleifen nach schnellem Neustart
}

local function send(action, data)
    data = data or {}
    data.action = action
    SendNUIMessage(data)
end

local function currentMenu()
    return S.menuStack[#S.menuStack]
end

local function boneOk(option, ctx)
    if not option.bones then return true end
    if not ctx.entity or ctx.entity == 0 then return false end
    for _, b in ipairs(toList(option.bones)) do
        local idx = GetEntityBoneIndexByName(ctx.entity, b)
        if idx and idx ~= -1 then
            local pos = GetWorldPositionOfEntityBone(ctx.entity, idx)
            if #(pos - ctx.coords) <= Config.BoneDistance then
                ctx.bone = idx
                return true
            end
        end
    end
    return false
end

local function optionValid(option, ctx, groups, countItems)
    if option.distance and ctx.distance > option.distance then return false end
    if not option.distance and ctx.distance > Config.DefaultDistance then return false end
    if option.groups and not L.HasGroup(option.groups, groups) then return false end
    if option.items and not L.HasItems(option.items, option.anyItem, countItems) then return false end
    if not boneOk(option, ctx) then return false end
    if option.canInteract and isCallable(option.canInteract) then
        local ok, res = pcall(option.canInteract, ctx.entity, ctx.distance, ctx.coords, option.name, ctx.bone)
        if not ok then
            if Config.Debug then print(('^1[ox_target] canInteract-Fehler (%s): %s^0'):format(option.resource, res)) end
            return false
        end
        if not res then return false end
    end
    return true
end

--- Baut die sichtbare Liste aus den Kandidaten fuer das aktuelle Menue und sendet bei Aenderung
local function refreshVisible()
    local menu = currentMenu()
    local groups = myGroups()
    local countItems = newItemCounter()
    local out, sig, visible = {}, {}, {}
    for _, c in ipairs(S.candidates) do
        local o = c.option
        if o.menuName == menu and optionValid(o, c.ctx, groups, countItems) then
            visible[o._tid] = c
            out[#out + 1] = {
                id = o._tid, label = tostring(o.label or o.name or '?'),
                icon = type(o.icon) == 'string' and o.icon or nil,
                iconColor = type(o.iconColor) == 'string' and o.iconColor or nil,
                submenu = o.openMenu ~= nil,
            }
            sig[#sig + 1] = o._tid
        end
    end
    S.visible = visible
    local signature = (menu or '') .. ':' .. table.concat(sig, ',')
    if signature ~= S.signature then
        S.signature = signature
        send('options', { options = out, back = menu ~= nil, backLabel = Config.Text.back })
    end
    local eye = #out > 0
    if eye ~= S.eyeOn then
        S.eyeOn = eye
        send('eye', { state = eye })
    end
    return #out
end

local function addCandidates(list, ctx)
    if not list then return end
    for i = 1, #list do S.candidates[#S.candidates + 1] = { option = list[i], ctx = ctx } end
end

--- Kandidaten fuer einen Treffer sammeln
local function collect(ped, hit, endCoords, entity)
    S.candidates = {}
    S.ctx = nil
    if not hit then return end
    local pc = GetEntityCoords(ped)
    local dist = #(pc - endCoords)
    local etype = (entity and entity ~= 0) and GetEntityType(entity) or 0
    if etype > 0 then
        local ctx = { entity = entity, coords = endCoords, distance = dist, model = GetEntityModel(entity) }
        if etype == 1 then
            addCandidates(IsPedAPlayer(entity) and Globals.player or Globals.ped, ctx)
        elseif etype == 2 then
            addCandidates(Globals.vehicle, ctx)
        elseif etype == 3 then
            addCandidates(Globals.object, ctx)
        end
        addCandidates(Globals.option, ctx)
        addCandidates(Models[ctx.model], ctx)
        if NetworkGetEntityIsNetworked(entity) then
            addCandidates(Entities[NetworkGetNetworkIdFromEntity(entity)], ctx)
        end
        addCandidates(LocalEntities[entity], ctx)
        S.ctx = ctx
    end
    local p = { x = endCoords.x, y = endCoords.y, z = endCoords.z }
    for id, zone in pairs(Zones) do
        if L.ZoneContains(zone, p) then
            local zctx = { entity = etype > 0 and entity or 0, coords = endCoords, distance = dist, zone = id }
            addCandidates(zone.options, zctx)
            S.ctx = S.ctx or zctx
        end
    end
end

local function blocked()
    if disabled then return true end
    if IsPauseMenuActive() then return true end
    if IsNuiFocused() and not S.focused then return true end
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedCuffed(ped) then return true end
    return false
end

local function resetState()
    S.active, S.candidates, S.visible, S.menuStack = false, {}, {}, {}
    S.signature, S.eyeOn, S.ctx = '', false, nil
    probe = nil
end

local function closeTarget()
    if S.focused then
        S.focused = false
        SetNuiFocus(false, false)
    end
    if S.active then send('hide') end
    resetState()
end

local function actionPressed()
    return IsControlPressed(0, Config.ActivationKey) or IsDisabledControlPressed(0, Config.ActivationKey)
end

---------------------------------------------------------------------------
-- Ausfuehrung einer Auswahl
---------------------------------------------------------------------------
local function execute(option, ctx)
    local data = L.SelectionData(option, ctx)
    data._tid = nil
    CreateThread(function()
        local ok, err = true, nil
        if option.onSelect and isCallable(option.onSelect) then
            local full = {}
            for k, v in pairs(option) do full[k] = v end
            for k, v in pairs(ctx) do full[k] = v end
            ok, err = pcall(option.onSelect, full)
        elseif option.export then
            local res, fn = option.export:match('^([%w_%-]+)%.([%w_]+)$')
            res, fn = res or option.resource, fn or option.export
            ok, err = pcall(function() return exports[res][fn](nil, data) end)
        elseif option.event then
            TriggerEvent(option.event, data)
        elseif option.serverEvent then
            -- Nur Kontext an den Server, Entity als netId (Server prueft alles neu)
            local sdata = {}
            for k, v in pairs(data) do sdata[k] = v end
            sdata.entity = (ctx.entity and ctx.entity ~= 0 and NetworkGetEntityIsNetworked(ctx.entity))
                and NetworkGetNetworkIdFromEntity(ctx.entity) or 0
            TriggerServerEvent(option.serverEvent, sdata)
        elseif option.command then
            ExecuteCommand(option.command)
        end
        if not ok then print(('^1[ox_target] Fehler in Option "%s" (%s): %s^0'):format(tostring(option.label), tostring(option.resource), tostring(err))) end
    end)
end

---------------------------------------------------------------------------
-- NUI-Callbacks
---------------------------------------------------------------------------
RegisterNUICallback('select', function(data, cb)
    cb(1)
    if not S.active then return end
    local id = type(data) == 'table' and tonumber(data.id)
    local entry = id and S.visible[id]
    if not entry then return end
    local option, ctx = entry.option, entry.ctx
    -- Frisch pruefen: Abstand neu berechnen, Bedingungen erneut auswerten
    ctx.distance = #(GetEntityCoords(PlayerPedId()) - ctx.coords)
    if ctx.entity and ctx.entity ~= 0 and not DoesEntityExist(ctx.entity) then return closeTarget() end
    if not optionValid(option, ctx, myGroups(), newItemCounter()) then
        refreshVisible()
        return
    end
    if option.openMenu then
        S.menuStack[#S.menuStack + 1] = option.openMenu
        refreshVisible()
        return
    end
    closeTarget()
    execute(option, ctx)
end)

RegisterNUICallback('back', function(_, cb)
    cb(1)
    if not S.active then return end
    S.menuStack[#S.menuStack] = nil
    refreshVisible()
end)

RegisterNUICallback('close', function(_, cb)
    cb(1)
    closeTarget()
end)

---------------------------------------------------------------------------
-- Hauptschleife
---------------------------------------------------------------------------
local DC = Config.DisableControls

local function focusMenu()
    S.focused = true
    SetNuiFocus(true, true)
    send('focus', { state = true })
end

local function menuStillValid()
    local ctx = S.ctx
    if not ctx then return false end
    if ctx.entity and ctx.entity ~= 0 and not DoesEntityExist(ctx.entity) then return false end
    local d = #(GetEntityCoords(PlayerPedId()) - ctx.coords)
    for _, c in ipairs(S.candidates) do c.ctx.distance = d end
    return refreshVisible() > 0 or currentMenu() ~= nil
end

local function runTargeting()
    S.session = S.session + 1
    local session = S.session
    S.active = true
    send('show', { hint = Config.Text.hint })
    local nextRay = 0
    while S.active and S.session == session do
        if S.focused then
            if blocked() or not menuStillValid() then break end
            Wait(Config.MenuCheckMs)
        else
            for i = 1, #DC do DisableControlAction(0, DC[i], true) end
            if blocked() then break end
            if Config.ToggleMode then
                if IsDisabledControlJustPressed(0, Config.ActivationKey) then break end
            elseif not actionPressed() then
                break
            end
            local ped = PlayerPedId()
            local now = GetGameTimer()
            if probe then
                local hit, endCoords, entity = pollProbe()
                if hit ~= nil then
                    collect(ped, hit, endCoords, entity)
                    refreshVisible()
                end
            elseif now >= nextRay then
                nextRay = now + Config.RayIntervalMs
                startProbe(ped)
            end
            if S.eyeOn and IsDisabledControlJustPressed(0, Config.FocusKey) then
                focusMenu()
            end
            Wait(0)
        end
    end
    -- Nur schliessen, wenn nicht schon durch Auswahl/NUI geschlossen (und keine neuere Sitzung laeuft)
    if S.session == session and (S.active or S.focused) then closeTarget() end
end

CreateThread(function()
    local wasPressed = false
    while true do
        if not S.active then
            local pressed = actionPressed()
            local trigger = Config.ToggleMode and (pressed and not wasPressed) or (not Config.ToggleMode and pressed)
            wasPressed = pressed
            if trigger and not blocked() then
                runTargeting()
                -- Bei Toggle erst nach Loslassen erneut ausloesbar
                wasPressed = true
            end
        end
        Wait(Config.IdlePollMs)
    end
end)

---------------------------------------------------------------------------
-- Weitere Exports
---------------------------------------------------------------------------
exports('disableTargeting', function(state)
    disabled = state == true
    if disabled and S.active then closeTarget() end
end)

exports('isActive', function() return S.active end)

---------------------------------------------------------------------------
-- Aufraeumen bei Ressourcen-Stopp
---------------------------------------------------------------------------
AddEventHandler('onClientResourceStop', function(res)
    if res == GetCurrentResourceName() then
        if S.focused then SetNuiFocus(false, false) end
        return
    end
    for _, list in pairs(Globals) do L.RemoveByResource(list, res) end
    for _, store in ipairs({ Models, Entities, LocalEntities }) do
        for key, list in pairs(store) do
            L.RemoveByResource(list, res)
            if #list == 0 then store[key] = nil end
        end
    end
    for id, zone in pairs(Zones) do
        if zone.resource == res then
            if zone.name then ZoneByName[zone.name] = nil end
            Zones[id] = nil
            debugZonesDirty = true
        end
    end
    if S.active then closeTarget() end
end)

---------------------------------------------------------------------------
-- Debug-Darstellung von Zonen (nur wenn Debug-Zonen existieren)
---------------------------------------------------------------------------
local function drawLine(a, b, r, g, bl)
    Citizen.InvokeNative(0x6B7256074AE34680, a.x, a.y, a.z, b.x, b.y, b.z, r, g, bl, 200) -- DRAW_LINE
end

local function zoneCorners(z)
    if z.kind == 'box' then
        local hx, hy = z.size.x / 2, z.size.y / 2
        local pts = {}
        for _, s in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
            local lx, ly = s[1] * hx, s[2] * hy
            pts[#pts + 1] = { x = z.coords.x + lx * z._cos - ly * z._sin, y = z.coords.y + lx * z._sin + ly * z._cos }
        end
        return pts, z.coords.z - z.size.z / 2, z.coords.z + z.size.z / 2
    elseif z.kind == 'poly' then
        return z.points, z.minZ, z.maxZ
    end
end

CreateThread(function()
    local list = {}
    while true do
        if debugZonesDirty then
            debugZonesDirty = false
            list = {}
            for _, z in pairs(Zones) do
                if Config.Debug or z.debug then list[#list + 1] = z end
            end
        end
        if #list == 0 then
            Wait(1000)
        else
            local pc = GetEntityCoords(PlayerPedId())
            local near = false
            for i = 1, #list do
                local z = list[i]
                if #(pc - vector3(z.coords.x, z.coords.y, z.coords.z)) < 60.0 then
                    near = true
                    if z.kind == 'sphere' then
                        local c, r = z.coords, z.radius
                        for k = 0, 15 do
                            local a1, a2 = k / 16 * math.pi * 2, (k + 1) / 16 * math.pi * 2
                            drawLine({ x = c.x + math.cos(a1) * r, y = c.y + math.sin(a1) * r, z = c.z },
                                { x = c.x + math.cos(a2) * r, y = c.y + math.sin(a2) * r, z = c.z }, 220, 184, 116)
                        end
                    else
                        local pts, minZ, maxZ = zoneCorners(z)
                        for k = 1, #pts do
                            local a, b = pts[k], pts[k % #pts + 1]
                            drawLine({ x = a.x, y = a.y, z = minZ }, { x = b.x, y = b.y, z = minZ }, 220, 184, 116)
                            drawLine({ x = a.x, y = a.y, z = maxZ }, { x = b.x, y = b.y, z = maxZ }, 220, 184, 116)
                            drawLine({ x = a.x, y = a.y, z = minZ }, { x = a.x, y = a.y, z = maxZ }, 125, 44, 32)
                        end
                    end
                end
            end
            Wait(near and 0 or 500)
        end
    end
end)
