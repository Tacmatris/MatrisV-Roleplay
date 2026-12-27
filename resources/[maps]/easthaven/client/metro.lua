-- Metro: Züge werden auf jedem Client aus der gemeinsamen Netzwerkzeit berechnet und als lokale Objekte bewegt.
if not Config.Metro.enabled then return end
MetroPath.init(Config.Metro)
local M, CAR, GAP = EH.metro, EH.metro.car[1], 0.1
local OX, OY = EH.origin[1], EH.origin[2]
local trains, ride = {}, nil
local MODELS = { cab = joaat('eh_metro_cab'), car = joaat('eh_metro_car'), tail = joaat('eh_metro_tail'), dl = joaat('eh_metro_dl'), dr = joaat('eh_metro_dr') }
local N = Config.Metro.cars

local function now() return (GetNetworkTimeAccurate() & 0x7fffffff) / 1000.0 end
local function carPose(P, s, i)          -- i = 1 vorne
    local c = s + ((N + 1) / 2 - i) * (CAR + GAP)
    local x1, y1 = MetroPath.point(P, c + 5.8)
    local x2, y2 = MetroPath.point(P, c - 5.8)
    return OX + (x1 + x2) / 2, OY + (y1 + y2) / 2, math.atan(y1 - y2, x1 - x2)
end
local function load()
    for _, m in pairs(MODELS) do RequestModel(m) end
    local t = GetGameTimer() + 8000
    for _, m in pairs(MODELS) do while not HasModelLoaded(m) do if GetGameTimer() > t then return false end Wait(0) end end
    return true
end
local function mk(m, x, y, z) local o = CreateObjectNoOffset(m, x, y, z, false, false, false) FreezeEntityPosition(o, true) SetEntityInvincible(o, true) return o end
local function create(dir, n)
    if not load() then return end
    local tr = { dir = dir, n = n, cars = {} }
    for i = 1, N do
        tr.cars[i] = { o = mk(i == 1 and MODELS.cab or i == N and MODELS.tail or MODELS.car, OX, OY, M.zr), l = mk(MODELS.dl, OX, OY, M.zr), r = mk(MODELS.dr, OX, OY, M.zr) }
    end
    return tr
end
local function destroy(tr) for _, c in ipairs(tr.cars) do for _, o in pairs(c) do if DoesEntityExist(o) then DeleteEntity(o) end end end end
local function key(d, n) return d * 100 + n end

local function place(tr, t)
    local P = MetroPath.dir[tr.dir]
    local s, v, door, at, nxt, rest = MetroPath.state(tr.dir, tr.n, t)
    tr.v, tr.door, tr.at, tr.nxt, tr.rest = v, door, at, nxt, rest
    for i, c in ipairs(tr.cars) do
        local x, y, a = carPose(P, s, i)
        if at ~= tr.lastAt or v > 0.0 or not tr.placed then
            SetEntityCoordsNoOffset(c.o, x, y, M.zr, false, false, false)
            SetEntityRotation(c.o, 0.0, 0.0, math.deg(a), 2, true)
        end
        if v > 0.0 or door ~= tr.lastDoor or not tr.placed then
            local k = door * 0.64
            local cx, sy = math.cos(a) * k, math.sin(a) * k
            SetEntityCoordsNoOffset(c.l, x - cx, y - sy, M.zr, false, false, false) SetEntityRotation(c.l, 0.0, 0.0, math.deg(a), 2, true)
            SetEntityCoordsNoOffset(c.r, x + cx, y + sy, M.zr, false, false, false) SetEntityRotation(c.r, 0.0, 0.0, math.deg(a), 2, true)
        end
        c.x, c.y, c.a = x, y, a
    end
    if tr.placed and door < 1.0 and (tr.lastDoor or 0) >= 1.0 then PlaySoundFromEntity(-1, 'DOOR_BUZZ', tr.cars[1].o, 'MP_PLAYER_APARTMENT', false, 0) end
    tr.lastAt, tr.lastDoor, tr.placed = at, door, true
end

local function localOf(c, p) local dx, dy = p.x - c.x, p.y - c.y local cs, sn = math.cos(c.a), math.sin(c.a) return dx * cs + dy * sn, -dx * sn + dy * cs, p.z - M.zr end
local function attach(ped, o, r) AttachEntityToEntity(ped, o, 0, r.x, r.y, r.z, 0.0, 0.0, r.h, false, false, false, true, 2, true) end
local function publish() LocalPlayer.state:set('ehMetro', ride and { d = ride.tr.dir, n = ride.tr.n, c = ride.c, x = ride.x, y = ride.y, z = ride.z, h = ride.h } or nil, true) end

local WALK = 'move_m@generic'
local function rideTick(ped)
    local tr = ride.tr
    local c = tr.cars[ride.c]
    -- Türen offen: normal weiterlaufen lassen
    if tr.door > 0.0 or IsEntityDead(ped) then
        DetachEntity(ped, true, false) StopAnimTask(ped, WALK, 'walk', 2.0) ride = nil publish() return
    end
    local mx, my = GetControlNormal(0, 30), -GetControlNormal(0, 31)
    local moving = math.abs(mx) + math.abs(my) > 0.25
    if moving then
        local b = math.rad(GetGameplayCamRot(2).z) - c.a
        local fx, fy = -math.sin(b), math.cos(b)
        local dx, dy = fx * my + fy * mx, fy * my - fx * mx
        local l = math.sqrt(dx * dx + dy * dy)
        local st = 1.3 * GetFrameTime()
        ride.x = math.max(-8.1, math.min(8.1, ride.x + dx / l * st))
        ride.y = math.max(-0.72, math.min(0.72, ride.y + dy / l * st))
        ride.h = math.deg(math.atan(dy, dx)) - 90.0
        ride.dirty = true
        if HasAnimDictLoaded(WALK) and not IsEntityPlayingAnim(ped, WALK, 'walk', 3) then TaskPlayAnim(ped, WALK, 'walk', 4.0, -4.0, -1, 1, 0.0, false, false, false) end
        attach(ped, c.o, ride)
    elseif ride.moving then StopAnimTask(ped, WALK, 'walk', 4.0) end
    ride.moving = moving
    if ride.dirty and GetGameTimer() > (ride.pub or 0) then ride.pub = GetGameTimer() + 300 ride.dirty = false publish() end
    BeginTextCommandPrint('STRING')
    AddTextComponentSubstringPlayerName(('Nächster Halt: ~o~%s~s~'):format(M.stations[tr.nxt].name))
    EndTextCommandPrint(300, true)
end

local others = {}
CreateThread(function()
    RequestAnimDict(WALK)
    while true do
        local ped = PlayerPedId()
        local pos, t, wait = GetEntityCoords(ped), now(), 500
        local under = pos.z < 14.7 and pos.z > 2.0 and pos.x > OX - 420.0 and pos.x < OX + 620.0 and pos.y > OY - 860.0 and pos.y < OY + 780.0
        for d = 1, 2 do
            for n = 1, Config.Metro.trainsPerDirection do
                local k, near = key(d, n), false
                if under or ride then
                    local x, y = MetroPath.point(MetroPath.dir[d], (MetroPath.state(d, n, t)))
                    near = #(vector2(pos.x, pos.y) - vector2(OX + x, OY + y)) < 230.0
                end
                if near and not trains[k] then trains[k] = create(d, n) t = now()
                elseif not near and trains[k] and not (ride and ride.tr == trains[k]) then destroy(trains[k]) trains[k] = nil end
                local tr = trains[k]
                if tr then
                    wait = 0
                    place(tr, t)
                    if not ride and not IsPedInAnyVehicle(ped, false) then
                        for i, c in ipairs(tr.cars) do
                            local lx, ly, lz = localOf(c, pos)
                            if math.abs(lx) < CAR / 2 and math.abs(ly) < 1.42 and lz > 0.6 and lz < 3.7 then
                                if tr.at and tr.door <= 0.0 and tr.rest < 3.0 or tr.v > 0.0 and lz > 1.5 then
                                    ride = { tr = tr, c = i, x = lx, y = math.max(-0.72, math.min(0.72, ly)), z = lz, h = GetEntityHeading(ped) - math.deg(c.a) }
                                    attach(ped, c.o, ride) publish()
                                    break
                                end
                            end
                            if Config.Metro.hitDamage and i == 1 and tr.v > 3.0 and lx > CAR / 2 - 1.0 and lx < CAR / 2 + 1.2 and math.abs(ly) < 1.5 and lz < 2.2 and lz > -1.0 and (tr.hit or 0) < GetGameTimer() then
                                tr.hit = GetGameTimer() + 2000
                                SetPedToRagdoll(ped, 4000, 4000, 0, false, false, false)
                                SetEntityVelocity(ped, math.cos(c.a) * tr.v, math.sin(c.a) * tr.v, 3.0)
                                ApplyDamageToPed(ped, math.floor(tr.v * 8), false)
                            end
                        end
                    end
                end
            end
        end
        if ride then rideTick(ped) end
        -- Mitfahrende Spieler auf den lokalen Zug setzen
        if wait == 0 then
            for _, id in ipairs(GetActivePlayers()) do
                if id ~= PlayerId() then
                    local sv = GetPlayerServerId(id)
                    local st, op = Player(sv).state.ehMetro, GetPlayerPed(id)
                    local tr = st and trains[key(st.d, st.n)]
                    if tr and tr.cars[st.c] then
                        local sig = ('%d:%d:%d:%.2f:%.2f'):format(st.d, st.n, st.c, st.x, st.y)
                        if others[sv] ~= sig or not IsEntityAttached(op) then attach(op, tr.cars[st.c].o, st) others[sv] = sig end
                    elseif others[sv] then DetachEntity(op, true, false) others[sv] = nil end
                end
            end
        end
        Wait(wait)
    end
end)

-- Anzeige der nächsten Abfahrten auf dem Bahnsteig
CreateThread(function()
    while true do
        local wait, pos = 1500, GetEntityCoords(PlayerPedId())
        if pos.z > 5.0 and pos.z < 8.5 and not ride then
            for i, st in ipairs(M.stations) do
                if #(vector2(pos.x, pos.y) - vector2(OX + st.x, OY + st.y)) < 44.0 then
                    wait = 0
                    local L, t = {}, now()
                    for d = 1, 2 do
                        local best, to = 1e9, nil
                        for n = 1, Config.Metro.trainsPerDirection do
                            local P = MetroPath.dir[d]
                            for _, g in ipairs(P.legs) do
                                if g.from.i == i then
                                    local q = (g.t - (t + P.cycle * (n - 1) / Config.Metro.trainsPerDirection)) % P.cycle
                                    if P.cycle - q < Config.Metro.dwell then q = 0 end
                                    if q < best then best, to = q, g.to.i end
                                end
                            end
                        end
                        L[d] = ('Gleis %d  %s  ~o~%s~s~'):format(d, M.stations[to].name, best < 1 and 'jetzt' or ('%d:%02d'):format(best // 60, math.floor(best % 60)))
                    end
                    SetTextFont(4) SetTextScale(0.42, 0.42) SetTextColour(255, 255, 255, 220) SetTextOutline() SetTextCentre(true)
                    BeginTextCommandDisplayText('STRING') AddTextComponentSubstringPlayerName('~b~' .. st.name .. '~s~~n~' .. L[1] .. '~n~' .. L[2]) EndTextCommandDisplayText(0.5, 0.03)
                end
            end
        end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    if ride then DetachEntity(PlayerPedId(), true, false) LocalPlayer.state:set('ehMetro', nil, true) end
    for _, tr in pairs(trains) do destroy(tr) end
end)
