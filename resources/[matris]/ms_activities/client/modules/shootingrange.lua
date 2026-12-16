if not Config.EnableShootingRange then return end
-- SCHIESSSTAND (Client): Aufklapp-Ziele, Trefferzonen, Combo-HUD, Munition zurücksetzen
local cfg = Config.ShootingRange
local active = false
local score, combo = 0, 1

local function zoneFor(dist)
    for i, z in ipairs(cfg.Zones) do if dist <= z.radius then return i end end
end

local function runSession(rangeIdx, laneIdx, schedule, rentedWeapon)
    active = true
    score, combo = 0, 1
    local lane = cfg.Ranges[rangeIdx].lanes[laneIdx]
    local base, heading = lane.coords.xyz, lane.coords.w
    SetEntityCoords(cache.ped, base.x, base.y, base.z - 1.0, false, false, false, false)
    SetEntityHeading(cache.ped, heading)

    -- Waffe & unbegrenzte Übungsmunition
    if rentedWeapon then CBridge.equipTempWeapon(rentedWeapon) Wait(800) end
    local weapon = GetSelectedPedWeapon(cache.ped)
    if weapon == `WEAPON_UNARMED` then
        Utils.notify(_L('range_no_weapon'), 'error')
        Utils.emit('range:stop')
        active = false
        return
    end
    local savedAmmo = GetAmmoInPedWeapon(cache.ped, weapon)
    SetPedInfiniteAmmo(cache.ped, true, weapon)
    SetPedInfiniteAmmoClip(cache.ped, true)

    local model = Utils.loadModel(cfg.TargetModel)
    local minDim, maxDim = GetModelDimensions(model)
    local centerZ = (minDim.z + maxDim.z) / 2.0 + 0.25
    local targets = {}
    local start = GetGameTimer()
    local lastHud = 0

    while active do
        Wait(0)
        local now = (GetGameTimer() - start) / 1000.0
        if now > cfg.RoundTime + 2.0 then break end

        -- Ziele spawnen / animieren / entfernen
        for i, tgt in ipairs(schedule) do
            local st = targets[i]
            if not st and now >= tgt.t and now < tgt.t + tgt.life then
                local pos = Shared.offset(base, heading, tgt.x, tgt.dist, -1.0)
                local obj = Utils.spawnObject(model, pos, heading + 180.0, { freeze = true })
                SetEntityRotation(obj, -90.0, 0.0, heading + 180.0, 2, false)
                targets[i] = { obj = obj, pos = pos, born = now }
            elseif st and not st.dead then
                local age = now - st.born
                if now > tgt.t + tgt.life then
                    st.dead = true
                    Utils.deleteEntity(st.obj)
                else
                    local pitch = age < 0.25 and (-90.0 + (age / 0.25) * 90.0) or 0.0
                    if st.hit then pitch = math.max(-90.0, -((now - st.hit) / 0.25) * 90.0) end
                    local p = st.pos + Shared.right(heading) * (math.sin(age * 2.2) * tgt.move * cfg.Ranges[rangeIdx].targetSpread * 0.5)
                    SetEntityCoordsNoOffset(st.obj, p.x, p.y, p.z, false, false, false)
                    SetEntityRotation(st.obj, pitch, 0.0, heading + 180.0, 2, false)
                end
            end
        end

        -- Treffererkennung
        if IsPedShooting(cache.ped) then
            local ok, impact = GetPedLastWeaponImpactCoord(cache.ped)
            local hitAny = false
            if ok then
                for i, st in pairs(targets) do
                    if not st.dead and not st.hit then
                        local off = GetOffsetFromEntityGivenWorldCoords(st.obj, impact.x, impact.y, impact.z)
                        if math.abs(off.y) < 0.35 then
                            local dist = math.sqrt(off.x * off.x + (off.z - centerZ) ^ 2)
                            local zone = zoneFor(dist)
                            if zone then
                                hitAny = true
                                st.hit = now
                                Utils.emit('range:hit', i, zone)
                                PlaySoundFrontend(-1, 'HACKING_CLICK', 'HUD_MINI_GAME_SOUNDSET', true)
                                break
                            end
                        end
                    end
                end
            end
            if not hitAny then Utils.emit('range:miss') end
        end

        if IsControlJustPressed(0, 177) and not IsPedShooting(cache.ped) then
            Utils.emit('range:stop')
            break
        end

        if GetGameTimer() - lastHud > 100 then
            lastHud = GetGameTimer()
            Utils.hud({ title = _L('range_title'), lines = {
                { label = _L('time_left'), value = ('%ds'):format(math.max(0, math.ceil(cfg.RoundTime - now))) },
                { label = _L('points'), value = score },
                { label = _L('combo'), value = ('x%d'):format(combo) },
            } })
        end
    end

    for _, st in pairs(targets) do Utils.deleteEntity(st.obj) end
    SetModelAsNoLongerNeeded(model)
    SetPedInfiniteAmmo(cache.ped, false, weapon)
    SetPedInfiniteAmmoClip(cache.ped, false)
    if not rentedWeapon then SetPedAmmo(cache.ped, weapon, savedAmmo) end
    Utils.hudHide()
    active = false
end

Utils.on('client:rangeScore', function(s, c, label)
    score, combo = s, c
    if label then lib.notify({ description = ('%s  x%d'):format(label, c), type = 'success', duration = 900 }) end
end)

Utils.on('client:rangeEnd', function(finalScore, aborted)
    active = false
    Utils.notify(aborted and _L('range_aborted') or _L('range_result', finalScore), aborted and 'error' or 'success')
end)

local function start(rangeIdx, laneIdx)
    if active then return end
    local opts = {}
    local function go(weaponIdx)
        local method = Utils.choosePayment(cfg.Price)
        if not method then return end
        local ok, schedule, rented = Utils.call('range:start', rangeIdx, laneIdx, weaponIdx, method)
        if not ok then return schedule and Utils.notify(schedule, 'error') end
        CreateThread(function() runSession(rangeIdx, laneIdx, schedule, rented) end)
    end
    for i, w in ipairs(cfg.Weapons) do
        opts[#opts + 1] = { title = w.label, description = _L('range_rent'), icon = 'gun', onSelect = function() go(i) end }
    end
    if cfg.AllowOwnWeapon then
        opts[#opts + 1] = { title = _L('range_own'), description = _L('range_own_desc'), icon = 'hand', onSelect = function() go(0) end }
    end
    lib.registerContext({ id = 'fz_range', title = _L('range_title') .. ' – ' .. Shared.formatMoney(cfg.Price), options = opts })
    lib.showContext('fz_range')
end

for r, range in ipairs(cfg.Ranges) do
    Utils.blip(range.lanes[1].coords, 313, 1, _L('range_title'))
    for l, lane in ipairs(range.lanes) do
        Target.addSphere(lane.coords.xyz, 0.8, {
            { name = 'fz_range_start', label = _L('range_start', l), icon = 'crosshairs', onSelect = function() start(r, l) end, canInteract = function() return not active end },
            { name = 'fz_range_hs', label = _L('highscores'), icon = 'trophy', onSelect = function() Utils.showHighscores('range:' .. range.id, _L('range_title')) end },
        })
    end
end
