--[[
    rm_immersion :: client/main.lua
    Befehle, 3D-Text ueber Koepfen (nur solange etwas anzuzeigen ist), Emotes und Paar-Emotes, Lagerfeuer als lokale Props
    aus dem GlobalState, Badehaus-Punkte, NUI, Fortschritt und Zustimmung. Der Client entscheidet nichts.
]]

local RES = GetCurrentResourceName()
local handles, blips, fireProps = {}, {}, {}
local st = { progress = nil, bubbles = {}, names = nil }
local threads = {}

local REASONS = {
    not_ready = 'Gleich bereit.', not_loaded = 'Charakter noch nicht geladen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.',
    cooldown = 'Nicht so schnell.', empty_text = 'Ohne Text geht das nicht.', invalid_dice = 'Beispiel: /wuerfeln 2w6', invalid_target = 'Niemand in der Naehe.',
    target_too_far = 'Die Person steht zu weit weg.', masked = 'Mit Maske stellt man sich nicht vor.', invalid_name = 'Ungueltiger Name.', name_not_allowed = 'Dieser Name ist nicht erlaubt.',
    nobody_near = 'Niemand in der Naehe.', declined = 'Abgelehnt.', too_far = 'Zu weit weg.', in_town = 'In Ortschaften kein offenes Feuer.',
    missing_kit = 'Du hast kein Lagerfeuer-Set.', fire_too_close = 'Hier brennt schon ein Feuer.', fire_limit = 'Du hast schon ein Feuer.',
    too_many_fires = 'Zu viele Feuer im Land.', moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.', busy = 'Du bist beschaeftigt.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function call(name, ...)
    local ok, data = RM.TriggerCallback(RES .. ':' .. name, ...)
    if not ok then RM.Notify(reason(data), 'error') end
    return ok, data
end

local function openView(tab)
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, data = RM.TriggerCallback(RES .. ':view')
        if not ok then return RM.Notify(reason(data), 'error') end
        data.tab = tab
        data.emotes = Config.Emotes
        data.pairs = Config.PairEmotes
        RM.NUI.Open('immersion', data, true)
    end)
end

---------------------------------------------------------------------------
-- Zustimmung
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
    if RM.NUI.IsOpen() then RM.NUI.Close() end
    return askPrompt(tostring(req.title or 'Anfrage'), tostring(req.text or ''), tostring(req.yes or 'Annehmen'), tostring(req.no or 'Ablehnen'), Config.ConsentTimeoutMs)
end)

---------------------------------------------------------------------------
-- Fortschritt
---------------------------------------------------------------------------
local SCEN = { fire = 'WORLD_HUMAN_CROUCH_INSPECT', cook = 'WORLD_HUMAN_CROUCH_INSPECT', bath = 'WORLD_HUMAN_STAND_WAITING' }
local function scenario(name)
    pcall(Citizen.InvokeNative, 0x524B54361229154F, PlayerPedId(), GetHashKey(name), -1, true, false, false, false) -- TASK_START_SCENARIO_IN_PLACE_HASH
end

local function progressLoop()
    if threads.progress then return end
    threads.progress = true
    CreateThread(function()
        local group = RM.Prompts.CreateGroup()
        local cancel = RM.Prompts.Create({ key = RM.Keys.X, label = 'Abbrechen', group = group })
        while st.progress and GetGameTimer() < st.progress.ends + 2000 do
            Wait(0) -- nur waehrend einer laufenden Handlung
            if not RM.NUI.IsOpen() then
                RM.Prompts.ShowGroup(group, st.progress.label)
                if RM.Prompts.Completed(cancel) then
                    RM.TriggerCallback(RES .. ':cancel')
                    Wait(500)
                end
            end
        end
        RM.Prompts.Delete(cancel)
        threads.progress = nil
    end)
end

RegisterNetEvent(RES .. ':progress', function(p)
    if type(p) ~= 'table' then return end
    local seconds = math.max(1, math.min(300, tonumber(p.seconds) or 5))
    st.progress = { ends = GetGameTimer() + seconds * 1000, label = tostring(p.label or 'Handlung') }
    RM.NUI.Send('progress', { seconds = seconds, label = st.progress.label })
    if SCEN[p.anim] then scenario(SCEN[p.anim]) end
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function(ok)
    st.progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
    ClearPedTasks(PlayerPedId())
end)

RegisterNUICallback('im:cancel', function(_, cb)
    CreateThread(function() RM.TriggerCallback(RES .. ':cancel') end)
    cb({ ok = true })
end)

---------------------------------------------------------------------------
-- 3D-Text
---------------------------------------------------------------------------
local function drawText3D(pos, text, r, g, b)
    local onScreen, sx, sy = GetScreenCoordFromWorldCoord(pos.x, pos.y, pos.z)
    if not onScreen then return end
    SetTextScale(0.32, 0.32)
    SetTextFontForCurrentCommand(1)
    SetTextColor(r or 245, g or 232, b or 200, 230)
    SetTextCentre(true)
    SetTextDropshadow(1, 0, 0, 0, 200)
    DisplayText(CreateVarString(10, 'LITERAL_STRING', text), sx, sy)
end

local function drawLoop()
    if threads.draw then return end
    threads.draw = true
    CreateThread(function()
        while next(st.bubbles) ~= nil or st.names do
            Wait(0) -- nur solange Text oder Namen angezeigt werden
            local t = GetGameTimer()
            for from, list in pairs(st.bubbles) do
                local pid = GetPlayerFromServerId(from)
                local ped = pid ~= -1 and GetPlayerPed(pid) or 0
                local keep = {}
                for _, b in ipairs(list) do if b.ends > t then keep[#keep + 1] = b end end
                if #keep == 0 or ped == 0 or not DoesEntityExist(ped) then
                    st.bubbles[from] = nil
                else
                    st.bubbles[from] = keep
                    local c = GetEntityCoords(ped)
                    for i, b in ipairs(keep) do drawText3D(vector3(c.x, c.y, c.z + 1.05 + 0.13 * (#keep - i)), b.text, b.r, b.g, b.b) end
                end
            end
            if st.names then
                if t > st.names.ends then st.names = nil
                else
                    for _, n in ipairs(st.names.list) do
                        local pid = GetPlayerFromServerId(n.id)
                        local ped = pid ~= -1 and GetPlayerPed(pid) or 0
                        if ped ~= 0 and DoesEntityExist(ped) then
                            local c = GetEntityCoords(ped)
                            drawText3D(vector3(c.x, c.y, c.z + 1.0), n.name, 220, 200, 150)
                        end
                    end
                end
            end
        end
        threads.draw = nil
    end)
end

local COLORS = { me = { 214, 170, 255 }, ['do'] = { 160, 210, 255 }, dice = { 255, 220, 140 }, coin = { 255, 220, 140 }, intro = { 200, 240, 200 } }
RegisterNetEvent(RES .. ':say', function(m)
    if type(m) ~= 'table' or type(m.text) ~= 'string' then return end
    local from = tonumber(m.from)
    if not from then return end
    local col = COLORS[m.kind] or COLORS.me
    local shown = m.kind == 'do' and ('* %s *'):format(m.text) or ('* %s'):format(m.text)
    st.bubbles[from] = st.bubbles[from] or {}
    table.insert(st.bubbles[from], { text = shown, ends = GetGameTimer() + Config.Chat.TextSeconds * 1000, r = col[1], g = col[2], b = col[3] })
    while #st.bubbles[from] > 3 do table.remove(st.bubbles[from], 1) end
    drawLoop()
    if Config.Chat.UseChatResource and GetResourceState('chat') == 'started' then
        local line = m.kind == 'do' and ('* %s (%s)'):format(m.text, tostring(m.name or '')) or ('* %s %s'):format(tostring(m.name or ''), m.text)
        TriggerEvent('chat:addMessage', { color = col, multiline = true, args = { line } })
    end
end)

---------------------------------------------------------------------------
-- Befehle
---------------------------------------------------------------------------
local function joinArgs(args) return table.concat(args or {}, ' ') end

RegisterCommand(Config.Commands.Me, function(_, args)
    local text = joinArgs(args)
    CreateThread(function() call('say', 'me', text) end)
end, false)
RegisterCommand(Config.Commands.Do, function(_, args)
    local text = joinArgs(args)
    CreateThread(function() call('say', 'do', text) end)
end, false)
RegisterCommand(Config.Commands.Dice, function(_, args)
    CreateThread(function() call('dice', args[1] or false) end)
end, false)
RegisterCommand(Config.Commands.Coin, function()
    CreateThread(function() call('coin') end)
end, false)

RegisterCommand(Config.Commands.Introduce, function(_, args)
    local target = RM.GetClosestPlayer(Config.Acquaintance.Radius)
    if not target then return RM.Notify(reason('invalid_target'), 'error') end
    local name = joinArgs(args)
    CreateThread(function()
        local ok, res = call('introduce', target, name ~= '' and name or false)
        if ok then RM.Notify(('Ihr habt Euch vorgestellt als %s.'):format(res.name), 'success') end
    end)
end, false)

RegisterCommand(Config.Commands.Names, function()
    CreateThread(function()
        local ok, res = call('names')
        if not ok then return end
        st.names = { list = res.list or {}, ends = GetGameTimer() + (res.seconds or 10) * 1000 }
        drawLoop()
    end)
end, false)

RegisterCommand(Config.Commands.Describe, function(_, args)
    local text = joinArgs(args)
    if text == '' then return openView('profile') end
    CreateThread(function()
        local ok = call('setDescription', text)
        if ok then RM.Notify('Beschreibung gespeichert.', 'success') end
    end)
end, false)

RegisterCommand(Config.Commands.Look, function()
    if RM.NUI.IsOpen() then return end
    CreateThread(function()
        local ok, res = call('look')
        if ok then RM.NUI.Open('look', res, true) end
    end)
end, false)

RegisterCommand(Config.Commands.Menu, function() openView() end, false)
RegisterCommand(Config.Commands.Stop, function() ClearPedTasks(PlayerPedId()) end, false)

---------------------------------------------------------------------------
-- Emotes
---------------------------------------------------------------------------
local EMOTE, PAIR = {}, {}
for _, e in ipairs(Config.Emotes) do EMOTE[e.key] = e end
for _, e in ipairs(Config.PairEmotes) do PAIR[e.key] = e end

local function playAnim(a)
    if not a then return end
    RequestAnimDict(a.dict)
    local t = GetGameTimer() + 3000
    while not HasAnimDictLoaded(a.dict) and GetGameTimer() < t do Wait(50) end
    if not HasAnimDictLoaded(a.dict) then return RM.Notify('Animation nicht verfuegbar.', 'error') end
    TaskPlayAnim(PlayerPedId(), a.dict, a.name, 4.0, -4.0, a.ms or -1, a.flag or 0, 0.0, false, false, false)
    RemoveAnimDict(a.dict)
end

local function playEmote(key)
    local e = EMOTE[key]
    if not e then return end
    local ped = PlayerPedId()
    if IsPedOnMount(ped) or IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) then return RM.Notify('Jetzt nicht.', 'error') end
    ClearPedTasks(ped)
    if e.scenario then scenario(e.scenario) else CreateThread(function() playAnim(e.anim) end) end
end

RegisterNUICallback('im:emote', function(data, cb)
    cb({ ok = true })
    RM.NUI.Close(true)
    playEmote(type(data) == 'table' and data.key or nil)
end)

RegisterNetEvent(RES .. ':pair', function(m)
    if type(m) ~= 'table' then return end
    local e = PAIR[m.key]
    local pid = GetPlayerFromServerId(tonumber(m.partner) or -1)
    if not e or pid == -1 then return end
    CreateThread(function()
        local ped, other = PlayerPedId(), GetPlayerPed(pid)
        if m.role == 'b' then
            -- vor das Gegenueber stellen und zuwenden
            local oc, oh = GetEntityCoords(other), GetEntityHeading(other)
            local rad = math.rad(oh)
            local pos = vector3(oc.x - math.sin(rad) * e.distance, oc.y + math.cos(rad) * e.distance, oc.z)
            if #(GetEntityCoords(ped) - pos) < 3.0 then SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z, false, false, false) end
            SetEntityHeading(ped, (oh + 180.0) % 360.0)
        end
        ClearPedTasks(ped)
        playAnim(m.role == 'a' and e.a or e.b)
    end)
end)

RegisterNUICallback('im:pair', function(data, cb)
    data = type(data) == 'table' and data or {}
    CreateThread(function()
        local ok, res = RM.TriggerCallback(RES .. ':pair', data.target, data.key)
        cb({ ok = ok, data = res })
    end)
end)

---------------------------------------------------------------------------
-- Lagerfeuer (Liste aus GlobalState; lokale Props in Sichtweite)
---------------------------------------------------------------------------
local function syncFires()
    local list = GlobalState.rm_campfires or {}
    local alive = {}
    local pc = GetEntityCoords(PlayerPedId())
    for _, f in ipairs(list) do
        local c = vector3(f.x, f.y, f.z)
        if #(pc - c) <= Config.Fire.DrawDistance then
            alive[f.id] = true
            if not fireProps[f.id] then
                local hash = RM.LoadModel(Config.Fire.Prop, 3000)
                if hash then
                    local obj = CreateObject(hash, c.x, c.y, c.z, false, false, false)
                    PlaceObjectOnGroundProperly(obj)
                    FreezeEntityPosition(obj, true)
                    SetModelAsNoLongerNeeded(hash)
                    fireProps[f.id] = obj
                end
            end
        end
    end
    for id, obj in pairs(fireProps) do
        if not alive[id] then
            if DoesEntityExist(obj) then DeleteObject(obj) end
            fireProps[id] = nil
        end
    end
end

AddStateBagChangeHandler('rm_campfires', 'global', function() SetTimeout(0, syncFires) end)
CreateThread(function()
    while true do
        Wait(5000)
        syncFires()
    end
end)

RegisterCommand(Config.Commands.Fire, function()
    local ped = PlayerPedId()
    local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.2, 0.0)
    local okG, gz = GetGroundZFor_3dCoord(pos.x, pos.y, pos.z + 1.0, false)
    if okG and gz and gz ~= 0.0 then pos = vector3(pos.x, pos.y, gz) end
    CreateThread(function()
        local ok = call('placeFire', { x = pos.x, y = pos.y, z = pos.z })
        if ok then RM.Notify('Das Feuer brennt.', 'success') end
    end)
end, false)

local function nearestFireId(radius)
    local pc = GetEntityCoords(PlayerPedId())
    local best, bestD
    for _, f in ipairs(GlobalState.rm_campfires or {}) do
        local d = #(pc - vector3(f.x, f.y, f.z))
        if d <= radius and (not bestD or d < bestD) then best, bestD = f.id, d end
    end
    return best
end

RegisterNUICallback('im:putOut', function(_, cb)
    CreateThread(function()
        local id = nearestFireId(Config.Fire.CookRadius + 1.0)
        if not id then return cb({ ok = false, data = 'unknown_fire' }) end
        local ok, res = RM.TriggerCallback(RES .. ':putOut', id)
        cb({ ok = ok, data = res })
    end)
end)

RegisterNUICallback('im:placeFire', function(_, cb)
    RM.NUI.Close(true)
    ExecuteCommand(Config.Commands.Fire)
    cb({ ok = true })
end)

-- Innenraum melden (nur fuer die Kaelte)
CreateThread(function()
    while true do
        Wait(60000)
        local ped = PlayerPedId()
        RM.TriggerCallback(RES .. ':env', GetInteriorFromEntity(ped) ~= 0)
    end
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(1500)
    for _, b in ipairs(Config.Baths) do
        handles[#handles + 1] = RM.Interact.Add({ id = 'imm_bath_' .. b.id, coords = b.coords, radius = Config.BathRadius, label = 'Baden',
            title = b.label, icon = 'fa-solid fa-bath', onUse = function() openView('care') end }, Config.UseTarget)
        if b.blip then blips[#blips + 1] = RM.AddBlip(b.coords, Config.Blips.Bath, b.label) end
    end
    syncFires()
end)

RegisterNUICallback('im:close', function(_, cb)
    RM.NUI.Close(true)
    cb({ ok = true })
end)

CreateThread(function()
    while true do
        if RM.NUI.IsOpen() and IsEntityDead(PlayerPedId()) then RM.NUI.Close() end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, h in ipairs(handles) do RM.Interact.Remove(h) end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    for _, obj in pairs(fireProps) do if DoesEntityExist(obj) then DeleteObject(obj) end end
end)
