-- Bruchlogik fuer das Fluegelblatt. Alles andere (Splitter, Diffusor, Tueren, Glas) bricht GTA
-- selbst ueber bumper_f / bumper_r / door_* / window_*, siehe docs/avarongt/BAUPLAN.md Abschnitt 6.
if not Config.Damage.enabled or Config.Aero.backend ~= 'prop' then return end

local function throwWing(veh, data)
    local wing = data.wing
    data.wing = nil
    if not wing or not DoesEntityExist(wing) then return end
    local v = GetEntityVelocity(veh)
    DetachEntity(wing, true, true)
    SetEntityCollision(wing, true, true)
    ActivatePhysics(wing)
    SetEntityVelocity(wing, v.x * 0.6, v.y * 0.6, v.z + 3.0)
    SetTimeout(Config.Damage.debrisMs, function()
        if DoesEntityExist(wing) then DeleteEntity(wing) end
    end)
end

Avaron.on('state', function(veh, data, key, value)
    if key ~= 'wingBroken' then return end
    local broken = value == true
    if broken and not data.wingBroken then throwWing(veh, data) end
    data.wingBroken = broken
end)

Avaron.on('driverStart', function(veh)
    CreateThread(function()
        local last, reportedAt = GetEntitySpeed(veh) * 3.6, 0
        while Avaron.isDriver and Avaron.veh == veh and DoesEntityExist(veh) do
            local data = Avaron.tracked[veh]
            local speed, body = GetEntitySpeed(veh) * 3.6, GetVehicleBodyHealth(veh)
            local now = GetGameTimer()
            if data and now - reportedAt > 2000 then
                local crash = last - speed > Config.Damage.wingBreakDelta and HasEntityCollidedWithAnything(veh)
                if not data.wingBroken and (crash or body < Config.Damage.wingBreakBody) then
                    reportedAt = now
                    Avaron.setState('wingBroken', true)
                    Avaron.notify(Config.Text.wingLost, 'error')
                elseif data.wingBroken and body >= 990.0 then
                    reportedAt = now
                    Avaron.setState('wingBroken', false) -- repariert
                end
            end
            last = speed
            Wait(100)
        end
    end)
end)
