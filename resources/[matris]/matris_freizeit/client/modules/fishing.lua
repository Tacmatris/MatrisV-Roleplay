if not Config.EnableFishing then return end
-- ANGELN (Client): Auswerfen, Biss, NUI-Spannungs-Minispiel, Verkauf
local cfg = Config.Fishing
local fishing, rod = false, nil
local minigameResult

local function cleanup()
    Utils.deleteEntity(rod)
    rod = nil
    ClearPedTasks(cache.ped)
    fishing = false
    lib.hideTextUI()
end

local function facingWater()
    if cache.vehicle and GetVehicleClass(cache.vehicle) == 14 then return true end
    local pos = GetOffsetFromEntityInWorldCoords(cache.ped, 0.0, 8.0, -3.0)
    local hit = TestProbeAgainstWater(pos.x, pos.y, pos.z + 6.0, pos.x, pos.y, pos.z - 25.0)
    if hit then return true end
    local ok = GetWaterHeight(pos.x, pos.y, pos.z + 6.0)
    return ok
end

RegisterNUICallback('fishResult', function(data, cb)
    minigameResult = data.success == true
    Utils.focus(false)
    cb('ok')
end)

local function chooseBait()
    local opts = {}
    for item, b in pairs(cfg.Baits) do opts[#opts + 1] = { value = item, label = b.label } end
    table.sort(opts, function(a, b) return a.label < b.label end)
    local input = lib.inputDialog(_L('fish_bait'), { { type = 'select', label = _L('fish_bait'), options = opts, required = true } })
    return input and input[1]
end

local function startFishing()
    if fishing then return end
    if not facingWater() then return Utils.notify(_L('fish_no_water'), 'error') end
    local bait = chooseBait()
    if not bait then return end
    local inBoat = cache.vehicle ~= false and cache.vehicle ~= nil
    local ok, token, bite, difficulty = Utils.call('fish:cast', bait, inBoat)
    if not ok then return token and Utils.notify(token, 'error') end
    fishing = true
    CBridge.disarm()
    if inBoat then
        rod = Utils.attachProp(cache.ped, cfg.RodProp, 60309, vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0))
    else
        TaskStartScenarioInPlace(cache.ped, 'WORLD_HUMAN_STAND_FISHING', 0, true) -- Szenario bringt eigene Rute mit
    end
    lib.showTextUI(_L('fish_waiting'), { icon = 'fish' })
    local biteAt = GetGameTimer() + bite
    while GetGameTimer() < biteAt do
        Wait(100)
        if IsControlJustPressed(0, 177) or IsPedRagdoll(cache.ped) or IsEntityDead(cache.ped) then
            Utils.emit('fish:cancel')
            return cleanup()
        end
    end
    lib.hideTextUI()
    PlaySoundFrontend(-1, 'Beep_Red', 'DLC_HEIST_HACKING_SNAKE_SOUNDS', true)
    Utils.notify(_L('fish_bite'), 'warning')
    minigameResult = nil
    Utils.nui('fishing', { difficulty = difficulty })
    Utils.focus(true, false)
    local timeout = GetGameTimer() + 45000
    while minigameResult == nil and GetGameTimer() < timeout do Wait(100) end
    Utils.focus(false)
    local success, label, weight, rarity = Utils.call('fish:reel', token, minigameResult == true)
    if success then
        local r = cfg.Rarity[rarity]
        lib.notify({ title = _L('fish_caught'), description = ('%s – %.2f kg (%s)'):format(label, weight, r.label), type = 'success', icon = 'fish', iconColor = r.color })
    elseif label then
        Utils.notify(label, 'error')
    end
    cleanup()
end

Utils.on('client:fishStart', function() CreateThread(startFishing) end)

for idx, p in ipairs(cfg.SellPeds) do
    Utils.pedPoint(p.coords, cfg.PedModel, {
        { name = 'fz_fish_sell', label = _L('fish_sell'), icon = 'sack-dollar', onSelect = function()
            local ok, count, total = Utils.call('fish:sell', idx)
            if ok then Utils.notify(_L('fish_sold', count, Shared.formatMoney(total)), 'success')
            elseif count then Utils.notify(count, 'error') end
        end },
    }, 'WORLD_HUMAN_SMOKING', { sprite = 68, color = 3, label = p.label })
end

for _, z in ipairs(cfg.Zones) do
    if z.type == 'sphere' then
        local b = AddBlipForRadius(z.coords.x, z.coords.y, z.coords.z, z.radius)
        SetBlipColour(b, 3)
        SetBlipAlpha(b, 80)
    end
end

AddEventHandler('onResourceStop', function(res) if res == RES and rod then Utils.deleteEntity(rod) end end)
