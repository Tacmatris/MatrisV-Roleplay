--[[
    rm_banking :: client/main.lua
    Schalter, Schliessfaecher und Tresor (ox_target oder RM.Points-Prompt), Blips, NUI-Steuerung, Zustimmungsdialog.
    Der Client entscheidet nichts: Konten, Betraege, Rechte und Abstaende prueft der Server.
]]

local blips, points, zones = {}, {}, {}
local currentBank

local REASONS = {
    not_at_bank = 'Nur am Schalter einer Bank.', not_ready = 'Die Bank oeffnet gleich.', rate_limited = 'Bitte kurz warten.',
    timeout = 'Keine Antwort von der Bank.', no_box = 'Du hast hier kein Schliessfach.', box_locked = 'Schliessfach gesperrt - Miete offen.',
    not_at_boxes = 'Geh naeher an die Schliessfaecher.', not_at_vault = 'Geh naeher an die Tresortuer.',
    no_capability = 'Dazu bist du nicht befugt.', signoff_requested = 'Gegenzeichnung angefragt - warte auf Freigabe.',
    not_on_duty = 'Nicht im Dienst.', disabled = 'Nicht verfuegbar.', open_failed = 'Konnte nicht geoeffnet werden.',
}
local function reason(code) return REASONS[code] or ('Bank: ' .. tostring(code or 'Fehler')) end

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

local function nearestBank(kind, extra)
    local pc = GetEntityCoords(PlayerPedId())
    for id, b in pairs(Config.Banks) do
        local p = b[kind]
        if p and #(pc - p) <= (kind == 'desk' and Config.DeskRadius or kind == 'boxes' and Config.BoxRadius or Config.VaultRadius) + (extra or 0) then
            return id, b
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Ansichten
---------------------------------------------------------------------------
local function openBank()
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_banking:open')
    if not ok then return RM.Notify(reason(data), 'error') end
    currentBank = data.bank and data.bank.id or nearestBank('desk', 1.0)
    RM.NUI.Open('bank', data, true)
end

local function openStash(kind)
    local ok, why = RM.TriggerCallback(kind == 'vault' and 'rm_banking:vaultOpen' or 'rm_banking:boxOpen')
    if not ok then
        RM.Notify(reason(why), why == 'signoff_requested' and 'info' or 'error')
    end
end

RegisterCommand(Config.Commands.Bank, function()
    if not nearestBank('desk', 1.0) then return RM.Notify(reason('not_at_bank'), 'error') end
    openBank()
end, false)

---------------------------------------------------------------------------
-- Zustimmung (Gemeinschaftskonto)
---------------------------------------------------------------------------
local asking = false
local function askPrompt(title, text)
    if asking then return false end
    asking = true
    local group = RM.Prompts.CreateGroup()
    local yes = RM.Prompts.Create({ key = RM.Keys.G, label = 'Zustimmen', group = group })
    local no = RM.Prompts.Create({ key = RM.Keys.X, label = 'Ablehnen', group = group })
    RM.Notify(('%s - [G] Zustimmen / [X] Ablehnen'):format(text), 'info', Config.ConsentTimeoutMs)
    local deadline = GetGameTimer() + Config.ConsentTimeoutMs - 500
    local answer = false
    while GetGameTimer() < deadline do
        Wait(0) -- nur waehrend der Abfrage (max. ConsentTimeoutMs)
        RM.Prompts.ShowGroup(group, title)
        if RM.Prompts.Completed(yes) then answer = true break end
        if RM.Prompts.Completed(no) then break end
    end
    RM.Prompts.Delete(yes)
    RM.Prompts.Delete(no)
    asking = false
    return answer
end

RM.OnServerRequest('rm_banking:ask', function(req)
    req = type(req) == 'table' and req or {}
    return askPrompt(tostring(req.title or 'Bank'), tostring(req.text or 'Anfrage der Bank'))
end)

---------------------------------------------------------------------------
-- Blips & Interaktionspunkte
---------------------------------------------------------------------------
local function createBlip(b)
    local c = b.desk
    local h = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, c.x, c.y, c.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(h, joaat(Config.BlipSprite), true)
    Citizen.InvokeNative(0x9CB1A1623062F402, h, b.label) -- _SET_BLIP_NAME
    return h
end

local function setup()
    for id, b in pairs(Config.Banks) do
        if b.blip then blips[#blips + 1] = createBlip(b) end
        if useTarget() then
            zones[#zones + 1] = exports.ox_target:addSphereZone({
                name = 'rm_banking:desk:' .. id, coords = b.desk, radius = 1.2,
                options = { { name = 'rm_banking:open:' .. id, label = 'Bankschalter', icon = 'fa-solid fa-building-columns',
                    distance = Config.DeskRadius + 0.5, onSelect = openBank } },
            })
            if b.boxes then
                zones[#zones + 1] = exports.ox_target:addSphereZone({
                    name = 'rm_banking:boxes:' .. id, coords = b.boxes, radius = 1.2,
                    options = { { name = 'rm_banking:box:' .. id, label = 'Schliessfach oeffnen', icon = 'fa-solid fa-key',
                        distance = Config.BoxRadius, onSelect = function() openStash('box') end } },
                })
            end
            if b.vault then
                zones[#zones + 1] = exports.ox_target:addSphereZone({
                    name = 'rm_banking:vault:' .. id, coords = b.vault, radius = 1.2,
                    options = { { name = 'rm_banking:vault:' .. id, label = 'Tresor oeffnen', icon = 'fa-solid fa-vault',
                        distance = Config.VaultRadius, onSelect = function() openStash('vault') end } },
                })
            end
        else
            points[#points + 1] = RM.Points.Add({
                coords = b.desk, radius = Config.DeskRadius, key = RM.Keys.E, label = 'Bankschalter', title = b.label, onUse = openBank,
            })
            if b.boxes then
                points[#points + 1] = RM.Points.Add({
                    coords = b.boxes, radius = Config.BoxRadius, key = RM.Keys.G, label = 'Schliessfach oeffnen', title = b.label,
                    onUse = function() openStash('box') end,
                })
            end
            if b.vault then
                points[#points + 1] = RM.Points.Add({
                    coords = b.vault, radius = Config.VaultRadius, key = RM.Keys.G, label = 'Tresor oeffnen', title = b.label,
                    onUse = function() openStash('vault') end,
                })
            end
        end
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
RegisterNUICallback('bank:close', function(_, cb)
    currentBank = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

--- Naechster Spieler fuer Gemeinschaftskonto / Scheck-Empfaenger (Server prueft Abstand erneut)
RegisterNUICallback('bank:closest', function(_, cb)
    local sid, dist = RM.GetClosestPlayer(3.5)
    cb({ ok = sid ~= nil, data = sid or 'no_player_near', extra = dist })
end)

--- Schliessfach / Tresor aus der Oberflaeche: NUI schliessen, dann ox-Inventar oeffnen
RegisterNUICallback('bank:stash', function(body, cb)
    cb({ ok = true })
    currentBank = nil
    RM.NUI.Close(true)
    local kind = type(body) == 'table' and body.kind == 'vault' and 'vault' or 'box'
    CreateThread(function() Wait(150) openStash(kind) end)
end)

-- Schliesst die Oberflaeche, wenn der Spieler den Schalter verlaesst
CreateThread(function()
    while true do
        if currentBank and RM.NUI.IsOpen() then
            local b = Config.Banks[currentBank]
            local ped = PlayerPedId()
            if not b or #(GetEntityCoords(ped) - b.desk) > Config.DeskRadius + 4.0 or IsEntityDead(ped) then
                currentBank = nil
                RM.NUI.Close()
            end
            Wait(500)
        else
            Wait(1500)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RM.Resource then return end
    for _, h in ipairs(blips) do if DoesBlipExist(h) then RemoveBlip(h) end end
    for _, id in ipairs(points) do RM.Points.Remove(id) end
    if useTarget() then
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    end
end)
