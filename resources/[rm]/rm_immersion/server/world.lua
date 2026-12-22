--[[
    rm_immersion :: server/world.lua
    Hygiene (Abnutzung, Badehaus, eigene Wanne, Seife), Lagerfeuer, Kochen, Kaelte.

    Lagerfeuer sind fluechtig (nicht in der Datenbank): ein Neustart loescht sie.
    Innenraum meldet der Client (nur fuer die Kaelte); ein falscher Wert verhindert hoechstens eine Erkaeltung.
]]
local I = Immersion
local C = Config
local L = ImmersionLogic

local function now() return os.time() end

I.Fires, I.FireSeq = {}, 0

---------------------------------------------------------------------------
-- Lagerfeuer
---------------------------------------------------------------------------
function I.PublishFires()
    local out, t = {}, now()
    for id, f in pairs(I.Fires) do
        if f['until'] > t then out[#out + 1] = { id = id, x = f.x, y = f.y, z = f.z, ['until'] = f['until'] } end
    end
    GlobalState.rm_campfires = out
end

function I.NearFire(src, radius)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    return L.NearestFire(I.Fires, pos, radius, now())
end

I.Callback('placeFire', function(src, where)
    local p = RM.V.Vec3(where)
    if not p then return false, 'invalid_input' end
    local pos = RM.GetCoords(src)
    if not pos or #(pos - p) > 3.0 then return false, 'too_far' end
    if L.InZone(p, C.Fire.Towns) then return false, 'in_town' end
    if I.Count(src, C.Fire.Item) < 1 then return false, 'missing_kit' end
    local okT, whyT = I.Timed(src, C.Fire.Seconds, 'Lagerfeuer aufschichten', 'fire')
    if not okT then return false, whyT end
    local cid = I.Cid(src)
    return RM.WithLock('imm_fires', function()
        local mine, total, t = 0, 0, now()
        for _, f in pairs(I.Fires) do
            if f['until'] > t then
                total = total + 1
                if f.owner == cid then mine = mine + 1 end
                if L.Dist(p, f) < C.Fire.MinDistance then return false, 'fire_too_close' end
            end
        end
        if mine >= C.Fire.MaxPerCharacter then return false, 'fire_limit' end
        if total >= C.Fire.MaxTotal then return false, 'too_many_fires' end
        if not RM.Bridge.RemoveItem(src, C.Fire.Item, 1, nil, nil, 'imm_campfire') then return false, 'missing_kit' end
        I.FireSeq = I.FireSeq + 1
        I.Fires[I.FireSeq] = { x = p.x, y = p.y, z = p.z, owner = cid, ['until'] = t + C.Fire.Minutes * 60 }
        I.PublishFires()
        I.Audit(src, 'campfire', { id = I.FireSeq })
        return true, { id = I.FireSeq }
    end)
end, { rate = 3, window = 10000 })

I.Callback('putOut', function(src, id)
    id = RM.V.Int(id, 1)
    local f = id and I.Fires[id]
    if not f then return false, 'unknown_fire' end
    local pos = RM.GetCoords(src)
    if not pos or L.Dist(pos, f) > C.Fire.CookRadius + 1.0 then return false, 'too_far' end
    I.Fires[id] = nil
    I.PublishFires()
    return true, {}
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Kochen (Feuer oder eigener Herd)
---------------------------------------------------------------------------
local function atStove(src)
    if not RM.IsStarted('rm_housing') then return false end
    return RM.SafeExport('rm_housing', 'HasFeature', false, src, 'stove') == true
end

local function herbHave(src)
    local list, total = {}, 0
    for _, h in ipairs(C.Cooking.Herbs) do
        local n = I.Count(src, h)
        if n > 0 then list[#list + 1] = { item = h, have = n } total = total + n end
    end
    return list, total
end

function I.CookView(src)
    local herbs, herbTotal = herbHave(src)
    local list = {}
    for _, it in pairs(RM.SafeExport('rm_core_bridge', 'GetInventoryItems', {}, src) or {}) do
        if type(it) == 'table' then
            local kind, out = L.CookKind(it.name, C.Cooking.Meats)
            if kind and (kind == 'cook' or herbTotal > 0) then
                local key = it.name
                local found
                for _, e in ipairs(list) do if e.item == key then found = e break end end
                if found then found.have = found.have + L.Int(it.count)
                else list[#list + 1] = { item = key, label = I.ItemLabel(key), kind = kind, out = I.ItemLabel(out), have = L.Int(it.count) } end
            end
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return { list = list, herbs = herbTotal, max = C.Cooking.MaxBatch }
end

I.Callback('cook', function(src, item, count)
    local kind, out = L.CookKind(item, C.Cooking.Meats)
    count = RM.V.Int(count, 1, C.Cooking.MaxBatch)
    if not kind or not count then return false, 'invalid_input' end
    local fire = I.NearFire(src, C.Fire.CookRadius)
    if not fire and not atStove(src) then return false, 'no_fire' end
    if I.Count(src, item) < count then return false, 'missing_food' end
    local _, herbTotal = herbHave(src)
    if kind == 'season' and herbTotal < count then return false, 'missing_herbs' end
    if not RM.Bridge.CanCarryItem(src, out, count) then return false, 'cannot_carry' end
    local okT, whyT = I.Timed(src, math.min(40, C.Cooking.SecondsPerItem * count), kind == 'cook' and 'Braten' or 'Wuerzen', 'cook', function()
        if fire and not I.Fires[fire] then return false, 'fire_out' end
        return true
    end)
    if not okT then return false, whyT end
    return RM.WithLock('imm_cook:' .. I.Cid(src), function()
        if I.Count(src, item) < count then return false, 'missing_food' end
        local herbs = {}
        if kind == 'season' then
            local left = count
            for _, h in ipairs(herbHave(src)) do
                if left <= 0 then break end
                local n = math.min(left, h.have)
                herbs[#herbs + 1] = { item = h.item, count = n }
                left = left - n
            end
            if left > 0 then return false, 'missing_herbs' end
        end
        if not RM.Bridge.RemoveItem(src, item, count, nil, nil, 'imm_cook') then return false, 'missing_food' end
        local removed = {}
        for _, h in ipairs(herbs) do
            if not RM.Bridge.RemoveItem(src, h.item, h.count, nil, nil, 'imm_cook_herb') then
                RM.Bridge.AddItem(src, item, count, nil, nil, 'imm_cook_rollback')
                for _, r in ipairs(removed) do RM.Bridge.AddItem(src, r.item, r.count, nil, nil, 'imm_cook_rollback') end
                return false, 'missing_herbs'
            end
            removed[#removed + 1] = h
        end
        if not RM.Bridge.AddItem(src, out, count, nil, nil, 'imm_cook') then
            RM.Bridge.AddItem(src, item, count, nil, nil, 'imm_cook_rollback')
            for _, r in ipairs(removed) do RM.Bridge.AddItem(src, r.item, r.count, nil, nil, 'imm_cook_rollback') end
            return false, 'cannot_carry'
        end
        return true, { view = I.View(src), result = { label = ('%dx %s'):format(count, I.ItemLabel(out)) } }
    end)
end, { rate = 4, window = 10000 })

---------------------------------------------------------------------------
-- Hygiene: Badehaus, eigene Wanne, Seife
---------------------------------------------------------------------------
local function bathAt(src)
    local pos = RM.GetCoords(src)
    if not pos then return nil end
    for _, b in ipairs(C.Baths) do
        if #(pos - b.coords) <= C.BathRadius + 0.5 then return b end
    end
    return nil
end

local function pay(src, amount, reason)
    if amount <= 0 then return true end
    if RM.IsStarted('rm_banking') then return RM.SafeExport('rm_banking', 'ChargeOrCash', false, src, amount, reason) == true end
    return RM.Bridge.RemoveMoney(src, amount, 'cash', reason) == true
end

I.Callback('bathe', function(src)
    local b = bathAt(src)
    if not b then return false, 'not_at_bath' end
    if not RM.Cooldown(src, 'imm_bath', 60000) then return false, 'cooldown' end
    local okT, whyT = I.Timed(src, C.BathSeconds, ('%s: Baden'):format(b.label), 'bath')
    if not okT then
        RM.ResetCooldown(src, 'imm_bath')
        return false, whyT
    end
    if not pay(src, b.fee, 'imm_bath') then return false, 'insufficient_funds' end
    if b.fee > 0 then RM.SafeExport('rm_core_bridge', 'AddCityTreasury', false, b.city, b.fee, 'Badehaus ' .. b.label, src) end
    I.SetHygiene(src, 100, 'bath')
    I.Audit(src, 'bath', { bath = b.id, fee = b.fee })
    return true, { view = I.View(src), result = { label = 'Frisch gebadet', amount = b.fee } }
end, { rate = 3, window = 10000 })

I.Callback('homeBath', function(src)
    if not RM.IsStarted('rm_housing') or RM.SafeExport('rm_housing', 'HasFeature', false, src, 'tub') ~= true then return false, 'no_tub' end
    if I.Count(src, C.Hygiene.Soap) < C.Hygiene.HomeBath.Soap then return false, 'missing_soap' end
    local okT, whyT = I.Timed(src, C.Hygiene.HomeBath.Seconds, 'In der Wanne', 'bath')
    if not okT then return false, whyT end
    if not RM.Bridge.RemoveItem(src, C.Hygiene.Soap, C.Hygiene.HomeBath.Soap, nil, nil, 'imm_home_bath') then return false, 'missing_soap' end
    I.SetHygiene(src, 100, 'home_bath')
    return true, { view = I.View(src), result = { label = 'Frisch gebadet' } }
end, { rate = 3, window = 10000 })

-- Seife aus dem Inventar: Vorab-Hook prueft die Abklingzeit, das Nach-Ereignis wirkt nur bei tatsaechlich benutzter Seife
local soapHandlers = {}
local function registerSoap()
    if not RM.IsStarted('ox_inventory') then return end
    local ok, hookId = pcall(function()
        return exports.ox_inventory:registerHook('usingItem', function(payload)
            local src = tonumber(type(payload) == 'table' and payload.source)
            if not src or not I.Ready then return false end
            local p = I.Profile(I.Cid(src))
            if not p then return false end
            local left = p.soapAt + C.Hygiene.SoapCooldownMinutes * 60 - now()
            if left > 0 then
                RM.Notify(src, ('Ihr habt Euch eben erst gewaschen (noch %d Min.).'):format(math.ceil(left / 60)), 'error')
                return false
            end
            return true
        end, { itemFilter = { [C.Hygiene.Soap] = true } })
    end)
    if not ok or not hookId then
        RM.Log('WARN', 'rm_immersion: usingItem-Hook fuer Seife konnte nicht registriert werden.')
        return
    end
    if soapHandlers[hookId] then return end
    soapHandlers[hookId] = true
    AddEventHandler(hookId, function(success, payload)
        if not success or type(payload) ~= 'table' then return end
        local src = tonumber(payload.source)
        local item = type(payload.item) == 'table' and payload.item.name or nil
        if not src or item ~= C.Hygiene.Soap then return end
        local cid = I.Cid(src)
        local p = I.Profile(cid)
        if not p then return end
        p.soapAt = now()
        I.SetHygiene(src, p.hygiene + C.Hygiene.SoapGain, 'soap')
        RM.Notify(src, 'Gewaschen - schon besser.', 'success')
    end)
end

---------------------------------------------------------------------------
-- Ort-Ansicht (Badehaus, Wanne, Feuer, Herd, Kochen)
---------------------------------------------------------------------------
function I.PlaceView(src)
    local b = bathAt(src)
    local fire = I.NearFire(src, C.Fire.CookRadius)
    local stove = atStove(src)
    local tub = RM.IsStarted('rm_housing') and RM.SafeExport('rm_housing', 'HasFeature', false, src, 'tub') == true
    return {
        bath = b and { label = b.label, fee = b.fee } or nil, tub = tub, soap = I.Count(src, C.Hygiene.Soap),
        fire = fire, stove = stove, cook = (fire or stove) and I.CookView(src) or nil, kits = I.Count(src, C.Fire.Item),
    }
end

---------------------------------------------------------------------------
-- Umgebung (Client meldet Innenraum, gedrosselt)
---------------------------------------------------------------------------
I.Callback('env', function(src, indoors)
    I.Env[src] = { indoors = indoors == true, at = now() }
    return true
end, { rate = 3, window = 30000 })

---------------------------------------------------------------------------
-- Takt: Hygiene, Kaelte, State-Bags; Feuer ablaufen lassen; Profile speichern
---------------------------------------------------------------------------
local function playerTick(src, seconds)
    local cid = I.Cid(src)
    local p = cid and I.Profile(cid)
    if not p then return end
    local t = now()
    p.hygiene = L.Decay(p.hygiene, seconds, C.Hygiene.DecayPerHour)
    p.dirty = true
    if p.hygiene < C.Hygiene.WarnBelow and t - (p.warnedAt or 0) >= C.Hygiene.WarnEveryMinutes * 60 then
        p.warnedAt = t
        RM.Notify(src, 'Ihr riecht ziemlich streng. Ein Bad wuerde helfen.', 'info', 7000)
    end
    if C.Cold.Enabled and not RM.SafeExport('rm_core_bridge', 'IsDead', false, src) then
        local temp = tonumber((RM.SafeExport('rm_core_bridge', 'GetWeatherTemp', nil, src)))
        local env = I.Env[src]
        local warm = (env and env.indoors and t - env.at < 180) or I.NearFire(src, C.Fire.WarmRadius) ~= nil
        local exposure, ev = L.ColdStep(p.cold, temp, warm, seconds / 60, C.Cold)
        p.cold = exposure
        if ev == 'warn' then
            RM.Notify(src, 'Euch ist bitterkalt. Sucht ein Feuer oder ein Dach.', 'warning', 8000)
        elseif ev == 'sick' then
            RM.Notify(src, 'Ihr habt Euch verkuehlt.', 'error', 8000)
            if RM.IsStarted('rm_doctor') then RM.SafeExport('rm_doctor', 'AddInjury', false, src, 'illness', C.Cold.SickSeverity, 'body') end
            I.Audit(src, 'cold_sick', { temp = temp })
        end
    end
    I.PublishState(src, p)
end

CreateThread(function()
    while not I.Ready do Wait(1000) end
    registerSoap()
    I.PublishFires()
    local lastSave = now()
    while true do
        Wait(C.Hygiene.TickSeconds * 1000)
        for _, p in ipairs(GetPlayers()) do
            local src = tonumber(p)
            if src and RM.IsPlayerLoaded(src) then
                local ok, err = pcall(playerTick, src, C.Hygiene.TickSeconds)
                if not ok then RM.Log('ERROR', 'rm_immersion Takt: %s', tostring(err)) end
            end
        end
        local t, changed = now(), false
        for id, f in pairs(I.Fires) do
            if f['until'] <= t then I.Fires[id] = nil changed = true end
        end
        if changed then I.PublishFires() end
        if t - lastSave >= 300 then
            lastSave = t
            for cid in pairs(I.Profiles) do I.SaveProfile(cid) end
        end
    end
end)

AddEventHandler('onResourceStart', function(res)
    if res == 'ox_inventory' and I.Ready then SetTimeout(2000, registerSoap) end
end)

--- Brennt in der Naehe ein Lagerfeuer? (coords, radius) -> true, id
exports('IsNearFire', function(coords, radius)
    local p = RM.V.Vec3(coords)
    if not p then return false end
    local id = L.NearestFire(I.Fires, p, tonumber(radius) or C.Fire.WarmRadius, now())
    return id ~= nil, id
end)
