--[[
    rm_economy_jobs :: client/main.lua
    Interaktionspunkte (ox_target oder RM.Points), Blips, Fortschritt & Szenarien, NUI-Steuerung.
    Der Client entscheidet nichts: Rechte, Ort, Werkzeug, Zutaten, Preise und Lohn prueft der Server.
]]

local RES = GetCurrentResourceName()
local blips, points, zones = {}, {}, {}
local st = { progress = nil, anchor = nil }
local threads = {}

local REASONS = {
    too_far = 'Zu weit entfernt.', busy = 'Du bist gerade beschaeftigt.', moved = 'Abgebrochen: du hast dich bewegt.', cancelled = 'Abgebrochen.',
    dead = 'Abgebrochen.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort.', not_ready = 'Die Betriebe oeffnen gleich.',
    not_loaded = 'Charakter noch nicht geladen.', invalid_input = 'Ungueltige Eingabe.', no_capability = 'Dazu bist du nicht befugt (Job/Dienst).',
    tool_required = 'Dir fehlt das passende Werkzeug.', depleted = 'Hier ist gerade nichts mehr zu holen - spaeter wieder.',
    hourly_cap = 'Fuer diese Stunde hast du genug geschuftet.', cannot_carry = 'Kein Platz im Inventar.', licenses_unavailable = 'Das Meldeamt ist nicht erreichbar.',
    no_license = 'Du brauchst einen gueltigen Schein (Meldeamt).', license_not_carried = 'Du traegst deinen Schein nicht bei dir.',
    license_invalid = 'Dein Schein ist ungueltig (ersetzt, widerrufen oder nicht deiner).', license_expired = 'Dein Schein ist abgelaufen.',
    license_revoked = 'Dein Schein wurde widerrufen.', missing_items = 'Dir fehlen Zutaten.', skill_failed = 'Das ist misslungen.',
    signoff_invalid = 'Freigabe fehlt.', amount_exceeds_limit = 'Ueber deinem Rahmen.', jobs_unavailable = 'Der Job-Creator ist nicht erreichbar.',
}
local function reason(code) return REASONS[code] or ('Hinweis: ' .. tostring(code or 'Fehler')) end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

---------------------------------------------------------------------------
-- Blips, Punkte
---------------------------------------------------------------------------
local function addBlip(coords, sprite, name)
    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, coords.x, coords.y, coords.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(h, joaat(sprite), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, h, name) -- _SET_BLIP_NAME
    blips[#blips + 1] = h
    return h
end

local function addStatic(def)
    if def.target ~= false and useTarget() then
        zones[#zones + 1] = exports.ox_target:addSphereZone({
            name = 'rm_eco:' .. def.id, coords = def.coords, radius = def.zone or 1.2,
            options = { { name = 'rm_eco:' .. def.id, label = def.label, icon = def.icon or 'fa-solid fa-hand',
                distance = (def.radius or Config.InteractRadius) + 0.5, onSelect = function() def.onUse() end } },
        })
    else
        points[#points + 1] = RM.Points.Add({ coords = def.coords, radius = def.radius or Config.InteractRadius, key = RM.Keys.E,
            label = def.label, title = def.title or def.label, onUse = function() def.onUse() end })
    end
end

local function openView(cbName, view, anchor, ...)
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback(RES .. ':' .. cbName, ...)
    if not ok then return RM.Notify(reason(data), 'error') end
    st.anchor = anchor
    RM.NUI.Open(view, data, true)
end

local function run(name, okFn, ...)
    local args = table.pack(...)
    CreateThread(function()
        local ok, data = RM.TriggerCallbackTimeout(RES .. ':' .. name, 120000, table.unpack(args, 1, args.n))
        if not ok then RM.Notify(reason(data), 'error') elseif okFn then okFn(data) end
    end)
end

---------------------------------------------------------------------------
-- Fortschritt & Szenarien ([X] = Abbrechen)
---------------------------------------------------------------------------
local function playScenario(anim)
    local name = Config.Scenarios[anim]
    if not name then return end
    pcall(Citizen.InvokeNative, 0x524B54361229154F, PlayerPedId(), GetHashKey(name), -1, true, false, false, false) -- TASK_START_SCENARIO_IN_PLACE_HASH
end

local function progressLoop()
    if threads.progress then return end
    threads.progress = true
    CreateThread(function()
        local group = RM.Prompts.CreateGroup()
        local cancel = RM.Prompts.Create({ key = RM.Keys.X, label = 'Abbrechen', group = group })
        while st.progress and GetGameTimer() < st.progress.ends + 2000 do
            Wait(0) -- nur waehrend einer laufenden Taetigkeit
            RM.Prompts.ShowGroup(group, st.progress.label or 'Arbeit')
            if RM.Prompts.Completed(cancel) then
                RM.TriggerCallback(RES .. ':cancel')
                Wait(500)
            end
        end
        RM.Prompts.Delete(cancel)
        threads.progress = nil
    end)
end

RegisterNetEvent(RES .. ':progress', function(p)
    if type(p) ~= 'table' then return end
    local seconds = math.max(1, math.min(300, tonumber(p.seconds) or 5))
    st.progress = { ends = GetGameTimer() + seconds * 1000, label = tostring(p.label or 'Arbeit') }
    RM.NUI.Send('progress', { seconds = seconds, label = st.progress.label })
    playScenario(p.anim)
    progressLoop()
end)

RegisterNetEvent(RES .. ':progressEnd', function(ok)
    st.progress = nil
    RM.NUI.Send('progressEnd', { ok = ok == true })
    ClearPedTasks(PlayerPedId())
end)

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
local function lootText(items)
    local parts = {}
    for _, it in ipairs(items or {}) do parts[#parts + 1] = ('%dx %s'):format(it.count, it.label) end
    return #parts > 0 and table.concat(parts, ', ') or 'nichts'
end

local function setup()
    -- Warenboersen
    for _, ex in ipairs(Config.Market.Exchanges) do
        if ex.blip then addBlip(ex.coords, Config.Blips.exchange, ex.label) end
        addStatic({ id = 'ex_' .. ex.id, coords = ex.coords, label = 'Warenboerse', title = ex.label, icon = 'fa-solid fa-scale-balanced',
            onUse = function() openView('marketOpen', 'market', ex.coords) end })
    end
    -- Betriebe: Buero + Lager
    for job, b in pairs(Config.Businesses) do
        addBlip(b.office, Config.Blips.office, b.label)
        addStatic({ id = 'office_' .. job, coords = b.office, label = 'Betriebsbuero', title = b.label, icon = 'fa-solid fa-briefcase',
            onUse = function() openView('officeOpen', 'office', b.office) end })
        addStatic({ id = 'stash_' .. job, coords = b.stash, label = 'Betriebslager', title = b.label, icon = 'fa-solid fa-boxes-stacked',
            onUse = function() run('stashOpen') end })
    end
    -- Ressourcen-Stellen
    for _, node in ipairs(Config.Gather.Nodes) do
        local kind = Config.Gather.Kinds[node.kind]
        addStatic({ id = 'node_' .. node.id, coords = node.coords, radius = math.min(node.radius, 4.0), zone = 2.0, target = false,
            label = kind.label, title = node.label,
            onUse = function()
                if st.progress then return end
                run('gather', function(d) RM.Notify(('Ertrag: %s'):format(lootText(d and d.items)), 'success') end, node.id)
            end })
    end
    -- Felder
    for _, f in ipairs(Config.Farming.Fields) do
        addStatic({ id = 'field_' .. f.id, coords = f.coords, radius = 4.0, zone = 3.0, label = 'Feld bestellen', title = f.label,
            icon = 'fa-solid fa-wheat-awn', onUse = function() openView('fieldOpen', 'field', f.coords, f.id) end })
    end
    -- Stationen
    for _, s in ipairs(Config.Processing.Stations) do
        addBlip(s.coords, Config.Blips.station, s.label)
        addStatic({ id = 'station_' .. s.id, coords = s.coords, label = s.label, icon = 'fa-solid fa-industry',
            onUse = function() openView('stationOpen', 'station', s.coords, s.id) end })
    end
end

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(500)
    setup()
end)

RegisterCommand(Config.Commands.Market, function()
    RM.Notify('Die Warenboerse findest du in Saint Denis, Valentine, Blackwater, Annesburg und Strawberry.', 'info', 8000)
end, false)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('eco:close', function(_, cb)
    st.anchor = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

--- NUI blendet sich fuer eine laengere Taetigkeit aus (Fortschritt bleibt sichtbar), Fokus freigeben
RegisterNUICallback('eco:hide', function(_, cb)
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
    for _, id in ipairs(points) do RM.Points.Remove(id) end
    if useTarget() then
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    end
    if st.progress then ClearPedTasks(PlayerPedId()) end
end)
