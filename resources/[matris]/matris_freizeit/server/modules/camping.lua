if not Config.EnableCamping then return end
-- CAMPING (Server): Zelt/Stuhl/Lagerfeuer als platzierbare Items, Stress-Abbau, Marshmallows, Gitarre
local cfg = Config.Camping
local I = Config.Items
local roasting, guitars = {}, {}

local function scheduleBurnout(obj)
    local remaining = cfg.FireDuration - (os.time() - (obj.data.litAt or os.time()))
    if remaining <= 0 then return Placeables.remove(obj.id) end
    SetTimeout(remaining * 1000, function()
        local o = Placeables.get(obj.id)
        if o and o.data.lit then Placeables.remove(o.id) end -- Holz ist verbrannt
    end)
end

Placeables.registerKind('tent', { item = I.tent })
Placeables.registerKind('chair', { item = I.chair })
Placeables.registerKind('campfire', {
    item = I.firewood,
    validate = function() return true, { lit = false } end,
    canPickup = function(_, obj)
        if obj.data.lit then return false, _L('camp_fire_burning') end
        return true
    end,
    onLoad = function(obj) if obj.data.lit then scheduleBurnout(obj) end end,
})

local function nearLitFire(src, radius)
    local c = FZ.coords(src)
    if not c then return nil end
    for _, o in ipairs(Placeables.nearby('campfire', c, radius)) do
        if o.data.lit then return o end
    end
end

FZ.callback('camp:light', 2000, function(src, id)
    local obj = Placeables.get(FZ.int(id) or -1)
    if not obj or obj.kind ~= 'campfire' or obj.data.lit then return false end
    if not FZ.isNear(src, obj.coords, 3.0) then return false end
    obj.data.lit, obj.data.litAt = true, os.time()
    Placeables.update(obj.id, obj.data)
    scheduleBurnout(obj)
    return true
end)

FZ.on('camp:stress', math.floor(cfg.StressTick * 1000 * 0.9), function(src)
    if nearLitFire(src, cfg.FireRadius + 1.0) then Bridge.relieveStress(src, cfg.StressRelief) end
end)

-- Marshmallow (nur am brennenden Feuer)
Bridge.registerUsable(I.marshmallow, function(src)
    if roasting[src] then return end
    if not nearLitFire(src, 3.5) then return FZ.notify(src, _L('camp_need_fire'), 'error') end
    if not Bridge.removeItem(src, I.marshmallow, 1) then return end
    local token = math.random(100000, 999999)
    roasting[src] = { token = token, start = GetGameTimer() }
    FZ.emit(src, 'client:roast', token)
end)

FZ.callback('camp:roasted', 1000, function(src, token, quality)
    local r = roasting[src]
    roasting[src] = nil
    if not r or r.token ~= FZ.int(token) or GetGameTimer() - r.start < 4000 then return false end
    if quality == 'perfect' then
        Bridge.relieveStress(src, cfg.MarshmallowStress)
        Bridge.addNeeds(src, 5, 0)
    elseif quality == 'ok' then
        Bridge.relieveStress(src, math.floor(cfg.MarshmallowStress / 2))
        Bridge.addNeeds(src, 3, 0)
    end
    return true
end)

-- Gitarre (Instrument wird nicht verbraucht)
Bridge.registerUsable(I.guitar, function(src)
    if not guitars[src] and FZ.getBusy(src) then return FZ.notify(src, _L('busy'), 'error') end
    guitars[src] = not guitars[src] or nil
    local c = FZ.coords(src)
    for _, s in ipairs(FZ.nearPlayers(c, cfg.GuitarRange + 30.0)) do FZ.emit(s, 'client:guitar', src, guitars[src] == true) end
    if guitars[src] then
        CreateThread(function()
            while guitars[src] do
                Wait(30000)
                if guitars[src] and nearLitFire(src, cfg.FireRadius) then Bridge.relieveStress(src, cfg.StressRelief) end
            end
        end)
    end
end)

FZ.on('camp:guitarStop', 1000, function(src)
    if not guitars[src] then return end
    guitars[src] = nil
    local c = FZ.coords(src)
    if c then for _, s in ipairs(FZ.nearPlayers(c, cfg.GuitarRange + 30.0)) do FZ.emit(s, 'client:guitar', src, false) end end
end)

FZ.onDrop(function(src)
    roasting[src] = nil
    if guitars[src] then guitars[src] = nil FZ.emit(-1, 'client:guitar', src, false) end
end)
