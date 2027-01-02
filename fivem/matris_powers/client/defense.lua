-- =====================================================================
--  C) VERTEIDIGUNG & SPEZIAL
-- =====================================================================

-- ---------------------------------------------------------------------
--  Energieschild
--  Die Kugel selbst zeichnet fx.lua bei allen Spielern in der Nähe.
--  Unverwundbar ist man ohnehin durch den Eigenschutz in main.lua.
-- ---------------------------------------------------------------------

local shieldThread = false

Abilities.shield = {
    enable = function()
        if shieldThread then return end
        shieldThread = true
        CreateThread(function()
            local cfg = Config.Shield
            while Core.active.shield do
                local ped = cache.ped
                if not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false) then
                    local pos = GetEntityCoords(ped)

                    -- Raketen und Granaten im Schild verschwinden lassen
                    ClearAreaOfProjectiles(pos.x, pos.y, pos.z, cfg.Radius + 1.0, false)

                    -- Kugeleinschläge am Schild aufblitzen lassen
                    if HasBulletImpactedInArea(pos.x, pos.y, pos.z, cfg.Radius, false, false) and Util.Ready('shieldhit', 200) then
                        local angle = math.random() * math.pi * 2
                        Fx.Cast('shieldhit', pos + vector3(math.cos(angle), math.sin(angle), 0.3) * cfg.Radius)
                    end

                    -- Alles wegstoßen, was zu nah ist oder auf uns zukommt
                    local targets = Impact.Find(pos, cfg.PushRadius, function(coords, entity)
                        if entity == Core.gripEntity then return false end
                        local distance = #(coords - pos)
                        if distance < cfg.Radius + 0.6 then return true end
                        local velocity = GetEntityVelocity(entity)
                        local to = pos - coords
                        local closing = (velocity.x * to.x + velocity.y * to.y + velocity.z * to.z) / distance
                        return closing > 2.5
                    end)
                    if #targets > 0 then
                        local pushed = false
                        Impact.Push('shield', targets, function(target)
                            if not Util.Ready('shieldpush' .. target.entity, 500) then return nil end
                            pushed = true
                            return {
                                f = Impact.Away(pos, target.coords, target.isPed and cfg.ForcePed or cfg.ForceVehicle, cfg.Up),
                                r = target.isPed and cfg.Ragdoll or nil,
                            }
                        end)
                        if pushed and Util.Ready('shieldhit', 200) then
                            Fx.Cast('shieldhit', pos + Util.Normalize(targets[1].coords - pos) * cfg.Radius)
                        end
                    end
                end
                Wait(cfg.TickMs)
            end
            shieldThread = false
        end)
    end,
}

-- ---------------------------------------------------------------------
--  EMP-Impuls
-- ---------------------------------------------------------------------

Abilities.emp = {
    press = function()
        if not Util.Ready('emp', Config.Emp.Cooldown) then return end
        Fx.Cast('emp', GetEntityCoords(cache.ped))
        TriggerServerEvent(EVENT .. 'server:emp') -- der Server schaltet die Motoren ab
    end,
}

-- ---------------------------------------------------------------------
--  Schall-Schrei
-- ---------------------------------------------------------------------

Abilities.scream = {
    press = function()
        local cfg = Config.Scream
        if not Util.Ready('scream', cfg.Cooldown) then return end
        Util.CastAnim(nil)
        local dir = Util.CamDir()
        local origin = GetEntityCoords(cache.ped) + vector3(0.0, 0.0, 0.65)
        Fx.Cast('scream', origin + dir * 0.4, dir)

        local targets = Impact.Find(origin, cfg.Range, Impact.Cone(origin, dir, cfg.ConeDot))
        Impact.Push('scream', targets, function(target)
            local strength = 1.0 - target.distance / cfg.Range * 0.6
            return {
                f = vector3(dir.x * cfg.Force * strength, dir.y * cfg.Force * strength, cfg.Up * strength),
                r = target.isPed and cfg.Ragdoll or nil,
                d = target.isPed and cfg.DamagePed or nil,
                g = not target.isPed or nil,
            }
        end)

        if cfg.BreakGlass then
            CreateThread(function()
                -- Unsichtbar, stumm und ohne Schaden: nur die Druckwelle trifft die Scheiben
                for i = 1, 3 do
                    local pos = origin + dir * (cfg.Range * i / 4)
                    AddExplosion(pos.x, pos.y, pos.z, 2, 0.0, false, true, 0.0, true)
                    Wait(100)
                end
            end)
        end
    end,
}
