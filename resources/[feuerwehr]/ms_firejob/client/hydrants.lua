-- Hydrantenkarte (/hydranten): Hydranten im Vorbeigehen melden und als Punkte auf der Karte zeigen
Hydrants = {}
local cfg = Config.Hydrants
local list, blips = nil, {}      -- list = nil: Karte aus
local names, seen = {}, {}
for model in pairs(Config.Water.hydrants) do names[joaat(model) & 0xFFFFFFFF] = model end

CreateThread(function()
    while cfg.enabled do
        Wait(5000)
        if Bridge.isFire() then
            local batch, me = {}, GetEntityCoords(cache.ped)
            for _, object in ipairs(GetGamePool('CObject')) do
                local model = names[GetEntityModel(object) & 0xFFFFFFFF]
                -- nur aus der Welt: nichts, was ein Script hingestellt hat, und nichts Umgefahrenes
                if model and #batch < 20 and not NetworkGetEntityIsNetworked(object) and not IsEntityAMissionEntity(object) and not HasObjectBeenBroken(object) then
                    local c = GetEntityCoords(object)
                    local key = ('%d:%d'):format(math.floor(c.x + 0.5), math.floor(c.y + 0.5))
                    if not seen[key] and #(c - me) < 100.0 then
                        seen[key] = true
                        batch[#batch + 1] = { model = model, x = c.x, y = c.y, z = c.z }
                    end
                end
            end
            if #batch > 0 then lib.callback.await('ms_firejob:hydrants', false, 'found', batch) end
        end
    end
end)

local function clear()
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
    blips = {}
end

local function draw()
    clear()
    if not list then return end
    local me, near = GetEntityCoords(cache.ped), {}
    for i, h in ipairs(list) do near[i] = { h = h, d = (h.x - me.x) ^ 2 + (h.y - me.y) ^ 2 } end
    if #near > cfg.maxBlips then table.sort(near, function(a, b) return a.d < b.d end) end
    for i = 1, math.min(#near, cfg.maxBlips) do
        local h = near[i].h
        local blip = AddBlipForCoord(h.x, h.y, h.z)
        SetBlipSprite(blip, cfg.blip.sprite)
        SetBlipColour(blip, cfg.blip.colour)
        SetBlipScale(blip, cfg.blip.scale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('Hydrant')
        EndTextCommandSetBlipName(blip)
        blips[i] = blip
    end
end

RegisterNetEvent('ms_firejob:hydrants:add', function(new)
    if not list then return end
    for _, h in ipairs(new) do list[#list + 1] = h end
    draw()
end)

function Hydrants.shown() return list ~= nil end

function Hydrants.toggle()
    if not cfg.enabled then return FW.notify('error', 'Die Hydrantenkarte ist ausgeschaltet.') end
    local on = list == nil
    local ok, result = lib.callback.await('ms_firejob:hydrants', false, 'map', on)
    if not ok then return result and FW.notify('error', result) end
    list = on and result or nil
    draw()
    if not on then return FW.notify('inform', 'Hydranten ausgeblendet.') end
    FW.notify('success', #result > 0 and ('%d Hydranten auf der Karte.'):format(#result) or 'Noch keine Hydranten bekannt. Fahrt durch euer Gebiet, sie tragen sich von selbst ein.')
end

RegisterCommand('hydranten', Hydrants.toggle, false)
TriggerEvent('chat:addSuggestion', '/hydranten', 'Feuerwehr: Hydranten auf der Karte ein- und ausblenden')

-- Bei mehr Hydranten als Punkten wandert die Auswahl mit. Nach Dienstende verschwindet alles.
CreateThread(function()
    local at
    while cfg.enabled do
        Wait(5000)
        if list then
            local me = GetEntityCoords(cache.ped)
            if not Bridge.isFire() then
                list = nil
                clear()
            elseif #list > cfg.maxBlips and (not at or #(at - me) > 400.0) then
                at = me
                draw()
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resource) if resource == RESOURCE then clear() end end)
