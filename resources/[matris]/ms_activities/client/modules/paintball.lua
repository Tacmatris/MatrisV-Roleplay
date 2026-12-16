if not Config.EnablePaintball then return end
-- PAINTBALL / LASER-TAG (Client): Schutzkleidung, Markierer, Farbtreffer ohne HP-Verlust
local cfg = Config.Paintball
local inMatch, alive, team = false, false, nil
local savedOutfit
local state

local function arenaLoop()
    local ped = cache.ped
    local weapon = joaat(cfg.Weapon)
    while inMatch do
        Wait(0)
        ped = cache.ped
        SetWeaponDamageModifier(weapon, cfg.DamageModifier)
        SetPedSuffersCriticalHits(ped, false)
        if GetEntityHealth(ped) < GetEntityMaxHealth(ped) then SetEntityHealth(ped, GetEntityMaxHealth(ped)) end
        if not alive then DisablePlayerFiring(PlayerId(), true) end
        -- Arena verlassen = ausgeschieden
        if alive and #(GetEntityCoords(ped) - cfg.Center) > cfg.Radius then
            alive = false
            Utils.emit('pb:leave')
        end
    end
    SetWeaponDamageModifier(weapon, 1.0)
    SetPedSuffersCriticalHits(ped, true)
end

-- Treffer-Erkennung über Schadens-Event (nur aktiv während eines Matches)
AddEventHandler('gameEventTriggered', function(name, args)
    if not inMatch or not alive or name ~= 'CEventNetworkEntityDamage' then return end
    local victim, attacker = args[1], args[2]
    if victim ~= cache.ped or not IsPedAPlayer(attacker) then return end
    local attackerId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(attacker))
    SetEntityHealth(cache.ped, GetEntityMaxHealth(cache.ped))
    Utils.emit('pb:hit', attackerId)
end)

Utils.on('client:pbStart', function(t, spawn)
    inMatch, alive, team = true, true, t
    savedOutfit = CBridge.saveOutfit()
    CBridge.applyOutfit(cfg.Outfit[t])
    CBridge.lockInventory(false)
    Utils.fadeTeleport(vector3(spawn.x, spawn.y, spawn.z - 1.0), spawn.w)
    CBridge.equipTempWeapon(cfg.Weapon)
    Utils.notify(_L('pb_started', _L('pb_team_' .. t)), 'success')
    CreateThread(arenaLoop)
end)

Utils.on('client:pbOut', function()
    alive = false
    CBridge.disarm()
    local s = cfg.Spectate
    SetTimeout(1500, function() if inMatch then Utils.fadeTeleport(vector3(s.x, s.y, s.z - 1.0), s.w) end end)
end)

Utils.on('client:pbHitFx', function(victimSrc, victimTeam)
    local player = GetPlayerFromServerId(victimSrc)
    if player == -1 then return end
    local ped = GetPlayerPed(player)
    local fx = cfg.HitFx
    if cfg.Mode == 'paintball' then
        lib.requestNamedPtfxAsset(fx.dict)
        UseParticleFxAsset(fx.dict)
        StartParticleFxNonLoopedOnEntity(fx.name, ped, 0.0, 0.0, 0.3, 0.0, 0.0, 0.0, fx.scale, false, false, false)
        -- Farbmarkierung auf der Kleidung (Textur-Variante der Gegnerfarbe)
        local torso = GetPedDrawableVariation(ped, 11)
        local maxTex = GetNumberOfPedTextureVariations(ped, 11, torso)
        if maxTex > 2 then SetPedComponentVariation(ped, 11, torso, victimTeam == 'red' and 1 or 0, 0) end
        ApplyPedDamagePack(ped, 'Splashback_Face_0', 0.0, 1.0)
    else
        lib.requestNamedPtfxAsset('core')
        UseParticleFxAsset('core')
        StartParticleFxNonLoopedOnEntity('ent_sht_electrical_box', ped, 0.0, 0.0, 0.3, 0.0, 0.0, 0.0, 0.6, false, false, false)
        PlaySoundFromEntity(-1, 'Hit', ped, 'DLC_GR_Laser_Tag_Sounds', false, 0)
    end
end)

Utils.on('client:pbState', function(st)
    state = st
    local rows = {}
    for i, p in ipairs(st.players) do
        rows[i] = { p.name, _L('pb_team_' .. p.team), p.alive and _L('pb_alive') or _L('pb_out'), p.kills }
    end
    table.sort(rows, function(a, b) return a[2] < b[2] end)
    Utils.board({ title = _L('pb_title') .. (st.remaining and (' – ' .. _L('starts_in', st.remaining)) or ''), columns = { _L('player'), _L('team'), _L('status'), _L('hits') }, rows = rows })
end)

Utils.on('client:pbEnd', function()
    inMatch, alive, team = false, false, nil
    CBridge.restoreOutfit(savedOutfit)
    ClearPedBloodDamage(cache.ped)
    savedOutfit = nil
    Utils.boardHide()
    local l = cfg.Lobby
    Utils.fadeTeleport(vector3(l.x, l.y, l.z - 1.0), l.w)
end)

Utils.pedPoint(cfg.Lobby, cfg.PedModel, {
    { name = 'fz_pb_join', label = _L('pb_join', Shared.formatMoney(cfg.EntryPrice)), icon = 'people-group', onSelect = function()
        local method = Utils.choosePayment(cfg.EntryPrice)
        if not method then return end
        local ok, t = Utils.call('pb:join', method)
        if ok then Utils.notify(_L('pb_joined', _L('pb_team_' .. t)), 'success') elseif t then Utils.notify(t, 'error') end
    end, canInteract = function() return not inMatch end },
    { name = 'fz_pb_start', label = _L('pb_start'), icon = 'play', onSelect = function()
        local ok, err = Utils.call('pb:start')
        if not ok and err then Utils.notify(err, 'error') end
    end, canInteract = function() return state ~= nil and state.state == 'lobby' end },
    { name = 'fz_pb_leave', label = _L('leave'), icon = 'right-from-bracket', onSelect = function() Utils.emit('pb:leave') Utils.boardHide() state = nil end },
}, 'WORLD_HUMAN_GUARD_STAND', { sprite = 432, color = 1, label = _L('pb_title') })
