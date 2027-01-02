-- Der leere Anzug: jeder Client zeigt ihn als lokales Ped, der Server gibt nur Ort und Phase vor.
local shown = {}   -- [serverId] = { ped, token, start, from }
local ARRIVE, LEAVE = 3800, 3300

local function drop(src)
    if shown[src] and DoesEntityExist(shown[src].ped) then DeleteEntity(shown[src].ped) end
    shown[src] = nil
end

local function spawnPed(s)
    local hash = loadModel(Config.Model)
    if not hash then
        print('[vanguard] Modell nicht gefunden: ' .. Config.Model)
        return nil
    end
    local ped = CreatePed(4, hash, s.x, s.y, s.z, s.h, false, false)
    SetModelAsNoLongerNeeded(hash)
    SetPedDefaultComponentVariation(ped)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    FreezeEntityPosition(ped, true)
    SetEntityCollision(ped, false, false)
    loadAnim('move_m@generic')
    TaskPlayAnim(ped, 'move_m@generic', 'idle', 8.0, 8.0, -1, 1, 0.0, false, false, false)
    return ped
end

local function place(ped, p, pitch, h)
    SetEntityCoordsNoOffset(ped, p.x, p.y, p.z, false, false, false)
    SetEntityRotation(ped, pitch, 0.0, h, 2, true)
end

local function animate(e, s, now)
    local ground = vector3(s.x, s.y, s.z + 1.0)
    local rad = math.rad(s.h)
    -- Der Anzug schaut zum Spieler und kommt aus dessen Blickrichtung angeflogen
    local sky = ground - vector3(-math.sin(rad), math.cos(rad), 0.0) * 90.0 + vector3(0.0, 0.0, 65.0)
    local t, p, pitch
    if s.phase == 'arrive' then
        t = math.min(1.0, (now - e.start) / ARRIVE)
        local k = 1.0 - (1.0 - t) ^ 3
        p, pitch = sky + (ground - sky) * k, -70.0 * (1.0 - k)
    else
        t = math.min(1.0, (now - e.start) / LEAVE)
        p, pitch = ground + vector3(0.0, 0.0, 130.0) * (t * t * t), 0.0
    end
    place(e.ped, p, pitch, s.h)
    if t < 1.0 then
        local down = vector3(0.0, 0.0, -1.0)
        for _, b in ipairs({ BONE.footL, BONE.footR }) do DrawFlame(bonePos(e.ped, b), down, 0.9) end
        for _, b in ipairs({ BONE.handL, BONE.handR }) do DrawFlame(bonePos(e.ped, b), down, 0.4) end
    elseif s.phase == 'leave' then
        SetEntityVisible(e.ped, false, false)
    end
end

CreateThread(function()
    while true do
        local wait, here, now = 300, GetFinalRenderedCamCoord(), GetGameTimer()
        local seen = {}
        for _, pid in ipairs(GetActivePlayers()) do
            local src = GetPlayerServerId(pid)
            local s = Player(src).state.vgSuit
            if s and #(vector3(s.x, s.y, s.z) - here) < 250.0 then
                seen[src] = true
                local e = shown[src]
                if not e then
                    local ped = spawnPed(s)
                    if ped then
                        e = { ped = ped }
                        shown[src] = e
                    end
                end
                if e and e.token ~= s.token then
                    e.token, e.start = s.token, GetGameTimer()
                    if s.phase == 'stand' or s.phase == 'open' then place(e.ped, vector3(s.x, s.y, s.z + 1.0), 0.0, s.h) end
                end
                if e and (s.phase == 'arrive' or s.phase == 'leave') then
                    wait = 0
                    animate(e, s, now)
                end
            end
        end
        for src in pairs(shown) do
            if not seen[src] then drop(src) end
        end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(shown) do drop(src) end
end)
