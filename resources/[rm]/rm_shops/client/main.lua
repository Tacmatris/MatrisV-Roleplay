--[[
    rm_shops :: client/main.lua
    Interaktion (ox_target oder RM.Points-Prompt), Blips, NUI-Steuerung.
    Der Client entscheidet nichts: Katalog, Preise, Bestand und Rechte kommen vom Server.
]]

local blips, points, zones = {}, {}, {}
local currentShop

local REASONS = {
    too_far = 'Du bist zu weit vom Tresen entfernt.', unknown_shop = 'Diesen Laden gibt es nicht.',
    not_ready = 'Der Laden ist noch nicht bereit.', shop_closed = 'Der Laden ist geschlossen.',
    no_staff = 'Gerade ist kein Personal da.', rate_limited = 'Bitte kurz warten.', timeout = 'Keine Antwort vom Laden.',
}

local function useTarget()
    if Config.UseTarget == 'auto' then return GetResourceState('ox_target') == 'started' end
    return Config.UseTarget == true
end

local function myJobs()
    local out = {}
    local ok, list = pcall(function() return exports.rm_job_creator:GetMemberships() end)
    if ok and type(list) == 'table' then
        for _, m in ipairs(list) do out[m.name] = m.grade or 0 end
    end
    return out
end

local function openShop(id, asStaff)
    if RM.NUI.IsOpen() then return end
    local ok, data = RM.TriggerCallback('rm_shops:open', id)
    if not ok then
        RM.Notify(REASONS[data] or 'Der Laden ist nicht verfuegbar.', 'error')
        return
    end
    data.asStaff = asStaff == true
    currentShop = id
    RM.NUI.Open('shop', data, true)
end

---------------------------------------------------------------------------
-- Blips (offen/geschlossen ueber GlobalState, nur bei Aenderung)
---------------------------------------------------------------------------
local function createBlip(def, open)
    local c = def.coords
    local b = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, c.x, c.y, c.z) -- BLIP_ADD_FOR_COORDS
    SetBlipSprite(b, joaat(def.blip.sprite or 'blip_shop_store'), true)
    local colour = open and Config.BlipColors.Open or Config.BlipColors.Closed
    if colour then Citizen.InvokeNative(0x662D364ABF16DE2F, b, joaat(colour)) end -- BLIP_ADD_MODIFIER
    Citizen.InvokeNative(0x9CB1A1623062F402, b, (def.blip.name or def.label) .. (open and '' or ' (geschlossen)')) -- _SET_BLIP_NAME
    return b
end

--- Blip nur bei Zustandswechsel neu erzeugen (Modifier lassen sich nicht sauber ersetzen)
local function refreshBlips()
    local state = GlobalState.rm_shops_state or {}
    for id, def in pairs(Config.Shops) do
        if def.blip then
            local open = state[id] ~= false
            local b = blips[id]
            if not b or b.open ~= open then
                if b and DoesBlipExist(b.handle) then RemoveBlip(b.handle) end
                blips[id] = { handle = createBlip(def, open), open = open }
            end
        end
    end
end

AddStateBagChangeHandler('rm_shops_state', 'global', function() SetTimeout(0, refreshBlips) end)

---------------------------------------------------------------------------
-- Interaktionspunkte
---------------------------------------------------------------------------
local function setup()
    for id, def in pairs(Config.Shops) do
        local storageStash = def.job and def.storage and ('rm_shop_' .. id) or nil
        if useTarget() then
            zones[#zones + 1] = exports.ox_target:addSphereZone({
                name = 'rm_shops:' .. id, coords = def.coords, radius = 1.2,
                options = {
                    { name = 'rm_shops:buy:' .. id, label = 'Einkaufen', icon = 'fa-solid fa-store', distance = 2.5,
                      onSelect = function() openShop(id, false) end },
                    def.job and { name = 'rm_shops:staff:' .. id, label = 'Ladenverwaltung', icon = 'fa-solid fa-book', distance = 2.5,
                      groups = { [def.job] = 0 }, onSelect = function() openShop(id, true) end } or nil,
                },
            })
            if def.storage and def.job then
                zones[#zones + 1] = exports.ox_target:addSphereZone({
                    name = 'rm_shops:storage:' .. id, coords = def.storage, radius = 1.2,
                    options = {
                        { name = 'rm_shops:manage:' .. id, label = 'Ladenverwaltung', icon = 'fa-solid fa-book', distance = 2.5,
                          groups = { [def.job] = 0 }, onSelect = function() openShop(id, true) end },
                        storageStash and { name = 'rm_shops:stash:' .. id, label = 'Lager oeffnen', icon = 'fa-solid fa-box-open', distance = 2.5,
                          groups = { [def.job] = 0 }, serverEvent = 'rm_core_bridge:openStash', stash = storageStash } or nil,
                    },
                })
            end
        else
            points[#points + 1] = RM.Points.Add({
                coords = def.coords, radius = Config.PromptRadius, key = RM.Keys[Config.PromptKey] or RM.Keys.E,
                label = 'Einkaufen', title = def.label,
                onUse = function()
                    local jobs = def.job and myJobs() or {}
                    openShop(id, def.job ~= nil and jobs[def.job] ~= nil)
                end,
            })
            if def.storage and def.job then
                points[#points + 1] = RM.Points.Add({
                    coords = def.storage, radius = Config.PromptRadius, key = RM.Keys.G,
                    label = 'Lager oeffnen', title = def.label,
                    canUse = function() return myJobs()[def.job] ~= nil end,
                    onUse = function() TriggerServerEvent('rm_core_bridge:openStash', { stash = storageStash }) end,
                })
            end
        end
    end
    refreshBlips()
end

CreateThread(function()
    while not GlobalState.rm_bridge_ready do Wait(1000) end
    Wait(500)
    setup()
end)

---------------------------------------------------------------------------
-- NUI
---------------------------------------------------------------------------
RegisterNUICallback('shop:close', function(_, cb)
    currentShop = nil
    RM.NUI.Close(true)
    cb({ ok = true })
end)

-- Laden-NUI schliesst sich, wenn der Spieler sich entfernt (Abstand wird ohnehin serverseitig geprueft)
CreateThread(function()
    while true do
        if currentShop and RM.NUI.IsOpen() then
            local def = Config.Shops[currentShop]
            local pc = GetEntityCoords(PlayerPedId())
            local near = #(pc - def.coords) <= Config.PromptRadius + 4.0
                or (def.storage and #(pc - def.storage) <= Config.PromptRadius + 4.0)
            if not near or IsEntityDead(PlayerPedId()) then
                currentShop = nil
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
    for _, b in pairs(blips) do if DoesBlipExist(b.handle) then RemoveBlip(b.handle) end end
    if useTarget() then
        for _, z in ipairs(zones) do pcall(function() exports.ox_target:removeZone(z) end) end
    end
end)
