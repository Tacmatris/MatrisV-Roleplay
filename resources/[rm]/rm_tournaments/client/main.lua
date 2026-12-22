--[[
    rm_tournaments :: client/main.lua
    Verbandsbretter (Interaktion, Blips), Anzeige im Rennen (naechster Kontrollpunkt als Blip und Markierung, Countdown),
    Ziele am Schiessstand (lokal aufgestellt) und Treffermeldung mit Einschlagpunkt. Der Server prueft alles nach.
]]

local RES = GetCurrentResourceName()
local handles, blips = {}, {}
local race = nil      -- { tid, course, next, blip }
local targets = {}    -- idx -> obj

local REASONS = { not_ready = 'Der Verband oeffnet gleich.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.',
    not_at_board = 'Ihr steht nicht am Verbandsbrett.' }
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function raceById(id) for _, r in ipairs(Config.Races) do if r.id == id then return r end end return nil end

local function openBoard()
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':tView')
        if not ok then return RM.Notify(reason(data), 'error') end
        RM.NUI.Open('tournament', data, true)
    end)
end

---------------------------------------------------------------------------
-- Rennen
---------------------------------------------------------------------------
local function clearRace()
    if race and race.blip and DoesBlipExist(race.blip) then RemoveBlip(race.blip) end
    race = nil
end

local function setCheckpoint(idx)
    if not race then return end
    if race.blip and DoesBlipExist(race.blip) then RemoveBlip(race.blip) end
    race.next = idx
    local cp = race.course.checkpoints[idx]
    if cp then race.blip = RM.AddBlip(cp.pos, Config.Blip.Checkpoint, ('Kontrollpunkt %d/%d'):format(idx, #race.course.checkpoints)) end
end

local function drawCheckpoint(cp)
    local col = Config.Marker.Color
    -- DRAW_MARKER (Zylinder); Hash und Parameter sind Richtwerte
    Citizen.InvokeNative(0x2A32FAA57B937173, 0x94FDAE17, cp.pos.x, cp.pos.y, cp.pos.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        cp.radius * 2.0, cp.radius * 2.0, 4.0, col[1], col[2], col[3], col[4], false, false, 2, false, nil, nil, false)
end

RegisterNetEvent(RES .. ':race', function(d)
    if type(d) ~= 'table' then return end
    local course = raceById(d.course)
    if not course then return end
    clearRace()
    race = { tid = d.tid, course = course, next = 1 }
    setCheckpoint(tonumber(d.next) or 1)
    local goAt = GetGameTimer() + (tonumber(d.goIn) or 10000)
    CreateThread(function()
        local said = {}
        while race and race.tid == d.tid and GetGameTimer() < goAt do
            local left = math.ceil((goAt - GetGameTimer()) / 1000)
            if left <= 3 and not said[left] then said[left] = true RM.Notify(tostring(left) .. ' ...', 'info', 900) end
            Wait(100)
        end
        if race and race.tid == d.tid then RM.Notify('LOS!', 'success', 1500) end
    end)
    if Config.Marker.Enabled then
        CreateThread(function()
            local tid = d.tid
            while race and race.tid == tid do
                Wait(0) -- Markierung muss jedes Bild gezeichnet werden, nur waehrend des eigenen Rennens
                local cp = race.course.checkpoints[race.next]
                if cp then drawCheckpoint(cp) end
            end
        end)
    end
end)

RegisterNetEvent(RES .. ':raceCp', function(d)
    if type(d) ~= 'table' or not race or race.tid ~= d.tid then return end
    setCheckpoint(tonumber(d.next) or race.next)
    PlaySoundFrontend('CHECKPOINT_PERFECT', 'HUD_MINI_GAME_SOUNDSET', true, 0)
end)

RegisterNetEvent(RES .. ':raceEnd', function(d)
    if type(d) ~= 'table' then return end
    if race and race.tid == d.tid then clearRace() end
    RM.Notify(tostring(d.label or 'Rennen beendet.'), 'info', 8000)
end)

---------------------------------------------------------------------------
-- Schiessstand
---------------------------------------------------------------------------
RegisterNetEvent(RES .. ':shootRun', function(d)
    if type(d) ~= 'table' then return end
    if d.shooter == GetPlayerServerId(PlayerId()) then
        RM.Notify(('Euer Durchgang: %d Ziele. Bereit machen ...'):format(tonumber(d.targets) or 0), 'info', 6000)
    else
        RM.Notify(('Am Stand: %s'):format(tostring(d.name)), 'info', 5000)
    end
end)

local function loadModel(hash)
    if not IsModelInCdimage(hash) then return false end
    RequestModel(hash, false)
    local deadline = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(20) end
    return HasModelLoaded(hash)
end

RegisterNetEvent(RES .. ':target', function(d)
    if type(d) ~= 'table' then return end
    CreateThread(function()
        local hash = joaat(tostring(d.model or ''))
        if not loadModel(hash) then
            if Config.Debug then print('[rm_tournaments] Zielmodell fehlt: ' .. tostring(d.model)) end
            return
        end
        local obj = CreateObject(hash, d.x, d.y, d.z, false, false, false, false, false)
        SetModelAsNoLongerNeeded(hash)
        if not obj or obj == 0 then return end
        local heading = GetHeadingFromVector_2d(d.stand.x - d.x, d.stand.y - d.y)
        SetEntityHeading(obj, heading)
        FreezeEntityPosition(obj, true)
        targets[d.idx] = obj
        local untilT = GetGameTimer() + (tonumber(d.ms) or 4000)
        local reported = false
        while GetGameTimer() < untilT and DoesEntityExist(obj) do
            if d.mine and not reported then
                Wait(0) -- nur waehrend des eigenen Ziels
                local ped = PlayerPedId()
                if HasEntityBeenDamagedByEntity(obj, ped, true, true) then
                    reported = true
                    local okI, impact = GetPedLastWeaponImpactCoord(ped)
                    if not okI or not impact then impact = GetEntityCoords(obj) end
                    local ok, res = RM.TriggerCallback(RES .. ':tHit', d.tid, d.idx, { x = impact.x, y = impact.y, z = impact.z })
                    if ok and type(res) == 'table' then RM.Notify(('Treffer: %d Punkte (gesamt %d)'):format(res.points, res.total), 'success', 1500)
                    else RM.Notify(reason(res), 'error', 1500) end
                    untilT = math.min(untilT, GetGameTimer() + 400)
                end
            else
                Wait(100)
            end
        end
        if DoesEntityExist(obj) then DeleteObject(obj) end
        if targets[d.idx] == obj then targets[d.idx] = nil end
    end)
end)

---------------------------------------------------------------------------
-- NUI und Aufbau
---------------------------------------------------------------------------
RegisterNUICallback('tn:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, b in ipairs(Config.Boards) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'board_' .. b.id, coords = b.coords, radius = Config.Radius, label = 'Turniere & Wetten',
            title = b.label, icon = 'fa-solid fa-trophy', onUse = openBoard }, Config.UseTarget)
        if b.blip then blips[#blips + 1] = RM.AddBlip(b.coords, Config.Blip.Board, b.label) end
    end
end)

RegisterCommand('turnier', function() openBoard() end, false)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and IsEntityDead(PlayerPedId()) then RM.NUI.Close() end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    clearRace()
    for _, o in pairs(targets) do if DoesEntityExist(o) then DeleteObject(o) end end
    for _, h in ipairs(handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
end)
