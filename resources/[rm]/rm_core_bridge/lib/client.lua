--[[
    rm_core_bridge :: lib/client.lua
    Client-Bibliothek fuer ALLE rm_* Ressourcen.
    Einbinden per: client_scripts { '@rm_core_bridge/lib/client.lua', ... }

    Bietet:
      * RM.TriggerCallback (await, Timeout)
      * RM.Notify
      * RM.Prompts: RedM-UiPrompt-Wrapper
      * RM.Points: Interaktionspunkte mit adaptivem Schlaf (kein Dauer-Wait(0))
      * RM.NUI: Fokus-Verwaltung ohne Fokus-Leak
      * RM.OnServerRequest: Antworten auf RM.AskClient-Anfragen des Servers
]]

assert(RM, 'rm_core_bridge/lib/shared.lua muss vor lib/client.lua geladen werden')

---------------------------------------------------------------------------
-- Callbacks
---------------------------------------------------------------------------
local cbPending = {}
local cbRegistered = {}
local cbId = 0

local function ensureResponseHandler(name)
    if cbRegistered[name] then return end
    cbRegistered[name] = true
    RegisterNetEvent('rm:cbr:' .. name, function(reqId, ...)
        local p = cbPending[reqId]
        if not p then return end
        cbPending[reqId] = nil
        p:resolve(table.pack(...))
    end)
end

--- Wie RM.TriggerCallback, aber mit eigenem Timeout (z.B. fuer Anfragen, die auf einen anderen Spieler warten).
function RM.TriggerCallbackTimeout(name, timeoutMs, ...)
    ensureResponseHandler(name)
    cbId = cbId + 1
    local id = cbId
    local p = promise.new()
    cbPending[id] = p
    TriggerServerEvent('rm:cb:' .. name, id, ...)
    SetTimeout(math.max(1000, math.min(tonumber(timeoutMs) or 15000, 120000)), function()
        if cbPending[id] then
            cbPending[id] = nil
            p:resolve(table.pack(false, 'timeout'))
        end
    end)
    local res = Citizen.Await(p)
    return table.unpack(res, 1, res.n)
end

--- Ruft einen Server-Callback auf und wartet (yield) auf die Antwort (Timeout 15 s).
--- Rueckgabe: alles, was der Server-Handler zurueckgibt (Konvention: ok, data|grund)
function RM.TriggerCallback(name, ...)
    return RM.TriggerCallbackTimeout(name, 15000, ...)
end

--- Antwort auf Server-Anfragen (RM.AskClient). handler(...) -> Rueckgabewerte
function RM.OnServerRequest(eventName, handler)
    RegisterNetEvent(eventName, function(reqId, ...)
        local args = table.pack(...)
        CreateThread(function()
            local res = table.pack(pcall(handler, table.unpack(args, 1, args.n)))
            if res[1] then
                TriggerServerEvent('rm:sreq:' .. RM.Resource, reqId, table.unpack(res, 2, res.n))
            else
                print(('[%s] Fehler in Server-Anfrage %s: %s'):format(RM.Resource, eventName, tostring(res[2])))
                TriggerServerEvent('rm:sreq:' .. RM.Resource, reqId, nil, 'client_error')
            end
        end)
    end)
end

---------------------------------------------------------------------------
-- Notify
---------------------------------------------------------------------------
function RM.Notify(msg, ntype, duration)
    TriggerEvent('rm_core_bridge:notify', { msg = msg, type = ntype or 'info', duration = duration })
end

---------------------------------------------------------------------------
-- Prompts (RedM UiPrompt)
---------------------------------------------------------------------------
RM.Prompts = {}
RM.Keys = {
    E = 0xCEFD9220, G = 0x760A9C6F, F = 0xB2F377E8, R = 0xE30CD707, B = 0x4CC0E2FE,
    ENTER = 0xC7B5340A, BACKSPACE = 0x156F7119, SPACE = 0xD9D0E1C0, LALT = 0x8AAA0AD4,
    I = 0xC1989F95, J = 0xF3830D8E, U = 0xD8F73058, X = 0x8CC9CD42, C = 0x9959A6F0,
}

function RM.Prompts.CreateGroup()
    return GetRandomIntInRange(0, 0xffffff)
end

--- opts: key, label, group, hold (ms|nil)
function RM.Prompts.Create(opts)
    local p = PromptRegisterBegin()
    PromptSetControlAction(p, opts.key or RM.Keys.E)
    PromptSetText(p, CreateVarString(10, 'LITERAL_STRING', opts.label or 'Interagieren'))
    PromptSetEnabled(p, true)
    PromptSetVisible(p, true)
    if opts.hold then
        PromptSetHoldMode(p, opts.hold)
    else
        PromptSetStandardMode(p, true)
    end
    if opts.group then PromptSetGroup(p, opts.group, 0) end
    PromptRegisterEnd(p)
    return p
end

function RM.Prompts.Completed(p, hold)
    if hold then return PromptHasHoldModeCompleted(p) end
    return PromptHasStandardModeCompleted(p)
end

function RM.Prompts.ShowGroup(group, title)
    PromptSetActiveGroupThisFrame(group, CreateVarString(10, 'LITERAL_STRING', title or ''))
end

function RM.Prompts.Delete(p)
    if p then PromptDelete(p) end
end

---------------------------------------------------------------------------
-- Interaktionspunkte
-- Ein einziger Manager-Thread je Ressource. Schlafzeit passt sich der Distanz an:
--   > ScanRange: 1500 ms | in ScanRange: 300 ms | im Interaktionsradius: 0 ms (nur dann Prompts)
---------------------------------------------------------------------------
RM.Points = { list = {}, nextId = 0, running = false, scanRange = 40.0 }

--- def: coords (vector3), radius, label, title, key, hold, onUse(point), canUse(point)->bool, data
function RM.Points.Add(def)
    RM.Points.nextId = RM.Points.nextId + 1
    local id = RM.Points.nextId
    def.id = id
    def.radius = def.radius or 2.0
    def.coords = vector3(def.coords.x, def.coords.y, def.coords.z)
    RM.Points.list[id] = def
    RM.Points.Start()
    return id
end

function RM.Points.Remove(id)
    local p = RM.Points.list[id]
    if not p then return end
    if p._prompt then RM.Prompts.Delete(p._prompt) end
    RM.Points.list[id] = nil
end

function RM.Points.Clear()
    for id in pairs(RM.Points.list) do RM.Points.Remove(id) end
end

local function ensurePrompt(p)
    if p._prompt then return end
    p._group = RM.Prompts.CreateGroup()
    p._prompt = RM.Prompts.Create({ key = p.key, label = p.label, group = p._group, hold = p.hold })
end

function RM.Points.Start()
    if RM.Points.running then return end
    RM.Points.running = true
    CreateThread(function()
        while RM.Points.running do
            local ped = PlayerPedId()
            local pc = GetEntityCoords(ped)
            local nearest, nearestDist = nil, math.huge
            local anyInScan = false
            for _, p in pairs(RM.Points.list) do
                local d = #(pc - p.coords)
                if d < RM.Points.scanRange then anyInScan = true end
                if d <= p.radius and d < nearestDist and (not p.canUse or p.canUse(p)) then
                    nearest, nearestDist = p, d
                end
            end
            if nearest and not IsPauseMenuActive() and not RM.NUI.IsOpen() then
                ensurePrompt(nearest)
                RM.Prompts.ShowGroup(nearest._group, nearest.title or nearest.label)
                if RM.Prompts.Completed(nearest._prompt, nearest.hold) then
                    local target = nearest
                    CreateThread(function() target.onUse(target) end)
                    Wait(500) -- Entprellen
                end
                Wait(0)
            elseif anyInScan then
                Wait(300)
            else
                Wait(1500)
            end
            if next(RM.Points.list) == nil then RM.Points.running = false end
        end
    end)
end

---------------------------------------------------------------------------
-- NUI-Fokus-Verwaltung (verhindert Fokus-Leaks)
---------------------------------------------------------------------------
RM.NUI = { open = false, name = nil }

function RM.NUI.Open(name, payload, cursor)
    RM.NUI.open = true
    RM.NUI.name = name
    SetNuiFocus(true, cursor ~= false)
    SendNUIMessage({ action = 'open', view = name, data = payload })
end

function RM.NUI.Close(silent)
    local wasOpen = RM.NUI.open
    RM.NUI.open = false
    RM.NUI.name = nil
    SetNuiFocus(false, false)
    if wasOpen and not silent then SendNUIMessage({ action = 'close' }) end
end

function RM.NUI.IsOpen()
    return RM.NUI.open
end

function RM.NUI.Send(action, data)
    SendNUIMessage({ action = action, data = data })
end

--- Standard-Close-Callback aus dem NUI (ESC/Backspace/X-Knopf)
RegisterNUICallback('rm:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

AddEventHandler('onResourceStop', function(res)
    if res == RM.Resource and RM.NUI.open then
        SetNuiFocus(false, false)
    end
end)

--- Generischer NUI->Server-Callback-Proxy: NUI ruft fetch('https://<res>/rm:call', {name, args})
--- (optional n = Anzahl Argumente, timeout in ms) und erhaelt { ok, data, extra }.
--- Nur Callbacks mit Prefix der eigenen Ressource sind erlaubt.
RegisterNUICallback('rm:call', function(body, cb)
    local name = type(body) == 'table' and body.name
    if type(name) ~= 'string' or name:sub(1, #RM.Resource + 1) ~= (RM.Resource .. ':') then
        cb({ ok = false, data = 'invalid_callback' })
        return
    end
    local args = type(body.args) == 'table' and body.args or {}
    local n = math.min(math.tointeger(tonumber(body.n)) or #args, 16)
    local timeout = tonumber(body.timeout) or 15000
    CreateThread(function()
        local res = table.pack(RM.TriggerCallbackTimeout(name, timeout, table.unpack(args, 1, n)))
        cb({ ok = res[1] == true, data = res[2], extra = res[3] })
    end)
end)

---------------------------------------------------------------------------
-- Interaktion: ox_target-Zone oder RM.Points-Prompt (konfigurierbar je Modul)
--   mode: 'auto' (ox_target, wenn gestartet) | true (immer ox_target) | false (immer Prompt-Punkt)
--   def : id, coords, radius, label, title, icon, zone (Zonenradius ox_target), onUse()
---------------------------------------------------------------------------
RM.Interact = { seq = 0 }

function RM.Interact.UseTarget(mode)
    if mode == nil or mode == 'auto' then return GetResourceState('ox_target') == 'started' end
    return mode == true
end

function RM.Interact.Add(def, mode)
    RM.Interact.seq = RM.Interact.seq + 1
    if RM.Interact.UseTarget(mode) then
        local name = ('%s:%s'):format(GetCurrentResourceName(), tostring(def.id or RM.Interact.seq))
        local ok, zid = pcall(function()
            return exports.ox_target:addSphereZone({
                name = name, coords = def.coords, radius = def.zone or 1.2,
                options = { { name = name, label = def.label, icon = def.icon or 'fa-solid fa-hand',
                    distance = (def.radius or 2.0) + 0.5, onSelect = function() def.onUse() end } },
            })
        end)
        if ok and zid then return { kind = 'target', id = zid } end
    end
    return { kind = 'point', id = RM.Points.Add({ coords = def.coords, radius = def.radius or 2.0, key = def.key or RM.Keys.E,
        label = def.label, title = def.title or def.label, onUse = function() def.onUse() end }) }
end

function RM.Interact.Remove(h)
    if type(h) ~= 'table' then return end
    if h.kind == 'target' then pcall(function() exports.ox_target:removeZone(h.id) end) else RM.Points.Remove(h.id) end
end

--- Karten-Blip an Koordinaten (Sprite als Name, z. B. 'blip_shop_store'). Rueckgabe: Blip-Handle
function RM.AddBlip(coords, sprite, name)
    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, coords.x, coords.y, coords.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(h, joaat(sprite or 'blip_shop_store'), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, h, tostring(name or '')) -- _SET_BLIP_NAME
    return h
end

---------------------------------------------------------------------------
-- Weitere Helfer
---------------------------------------------------------------------------

function RM.GetClosestPlayer(maxDist)
    local myPed = PlayerPedId()
    local myC = GetEntityCoords(myPed)
    local best, bestD = nil, maxDist or 3.0
    for _, pid in ipairs(GetActivePlayers()) do
        if pid ~= PlayerId() then
            local ped = GetPlayerPed(pid)
            local d = #(myC - GetEntityCoords(ped))
            if d <= bestD then best, bestD = GetPlayerServerId(pid), d end
        end
    end
    return best, bestD
end

function RM.LoadModel(model, timeoutMs)
    local hash = type(model) == 'number' and model or GetHashKey(model)
    if not IsModelValid(hash) then return nil end
    RequestModel(hash, false)
    local waited = 0
    while not HasModelLoaded(hash) do
        Wait(20)
        waited = waited + 20
        if waited > (timeoutMs or 5000) then return nil end
    end
    return hash
end

---------------------------------------------------------------------------
-- Schnellreise (Gegenstueck zu RM.Travel auf dem Server): abblenden, einfrieren, am Ziel Kollision laden, einblenden
---------------------------------------------------------------------------
RM.Traveling = false

local function travelRelease()
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    SetEntityInvincible(ped, false)
    if IsScreenFadedOut() or IsScreenFadingOut() then DoScreenFadeIn(1200) end
    RM.Traveling = false
end

RegisterNetEvent(GetCurrentResourceName() .. ':rm_travel', function(p)
    if type(p) ~= 'table' then return end
    if p.phase == 'start' then
        RM.Traveling = true
        if RM.NUI.IsOpen() then RM.NUI.Close() end
        DoScreenFadeOut(900)
        Wait(950)
        local ped = PlayerPedId()
        FreezeEntityPosition(ped, true)
        SetEntityInvincible(ped, true)
        RM.Notify(('%s - Ankunft in etwa %d Sekunden.'):format(tostring(p.label or 'Reise'), tonumber(p.seconds) or 0), 'info', 6000)
    elseif p.phase == 'arrive' and type(p.dest) == 'table' then
        local d = vector3(tonumber(p.dest.x) or 0.0, tonumber(p.dest.y) or 0.0, tonumber(p.dest.z) or 0.0)
        local ped = PlayerPedId()
        RequestCollisionAtCoord(d.x, d.y, d.z)
        if #(GetEntityCoords(ped) - d) > 5.0 then SetEntityCoords(ped, d.x, d.y, d.z, false, false, false, false) end
        SetEntityHeading(ped, tonumber(p.dest.h) or 0.0)
        local waited = 0
        while not HasCollisionLoadedAroundEntity(ped) and waited < 5000 do Wait(100) waited = waited + 100 end
        travelRelease()
    elseif p.phase == 'abort' then
        travelRelease()
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and RM.Traveling then travelRelease() end
end)
