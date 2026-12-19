--[[
    rm_core_bridge :: server/world.lua
    Server-autoritative Spielzeit, Jahreszeit, Regionen-Wetter und Temperatur.
    Sync zu Clients nur bei Aenderung (GlobalState).
]]

local World = {
    Season = 'spring',
    Weather = {},       -- [region] = { type, since, jitter }
    LastPublishedTemps = {},
}
Bridge.World = World

---------------------------------------------------------------------------
-- Zeit
---------------------------------------------------------------------------
function World.GetGameTime()
    local secsPerDay = Config.Time.MinutesPerGameDay * 60
    local frac = (os.time() % secsPerDay) / secsPerDay
    local totalMinutes = math.floor(frac * 24 * 60)
    return totalMinutes // 60, totalMinutes % 60
end

---------------------------------------------------------------------------
-- Saison
---------------------------------------------------------------------------
local function kvGet(k)
    local row = MySQL.single.await('SELECT v FROM rm_kv WHERE namespace = ? AND k = ?', { 'bridge', k })
    return row and row.v or nil
end

local function kvSet(k, v)
    MySQL.insert('INSERT INTO rm_kv (namespace, k, v) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)', { 'bridge', k, tostring(v) })
end

local seasonEpoch

local function computeCycleSeason()
    local order = Config.Season.Order
    local period = Config.Season.CycleRealDays * 86400
    local idx = ((os.time() - seasonEpoch) // period) % #order + 1
    return order[idx]
end

local function setSeasonInternal(season, reason)
    if season == World.Season then return end
    local old = World.Season
    World.Season = season
    GlobalState.rm_season = season
    TriggerEvent('rm:seasonChanged', season, old, reason)
    RM.Log('INFO', 'Jahreszeit gewechselt: %s -> %s (%s)', tostring(old), season, tostring(reason))
end

function World.InitSeason()
    seasonEpoch = tonumber(kvGet('season_epoch'))
    if not seasonEpoch then
        seasonEpoch = os.time()
        kvSet('season_epoch', seasonEpoch)
    end
    if Config.Season.Mode == 'cycle' then
        World.Season = computeCycleSeason()
    else
        World.Season = kvGet('season_manual') or Config.Season.Order[1]
    end
    GlobalState.rm_season = World.Season
    CreateThread(function()
        while true do
            Wait(60000)
            if Config.Season.Mode == 'cycle' then
                setSeasonInternal(computeCycleSeason(), 'cycle')
            end
        end
    end)
end

function World.SetSeason(season, reason)
    if not RM.Contains(Config.Season.Order, season) then return false, 'invalid_season' end
    if Config.Season.Mode == 'cycle' then return false, 'cycle_mode_active' end
    kvSet('season_manual', season)
    setSeasonInternal(season, reason or Bridge.InvokingResource())
    return true
end

---------------------------------------------------------------------------
-- Wetter & Temperatur
---------------------------------------------------------------------------
local function poolFor(region, season)
    local pools = Config.Weather.Pools
    local r = pools[region]
    if r then
        if r[season] then return r[season] end
        if r.default then return r.default end
    end
    return pools.default
end

local function weightedPick(pool)
    local total = 0
    for _, w in pairs(pool) do total = total + w end
    local roll = math.random() * total
    local keys = RM.Keys(pool)
    for _, k in ipairs(keys) do
        roll = roll - pool[k]
        if roll <= 0 then return k end
    end
    return keys[#keys]
end

function World.TempFor(region, weatherType)
    local base = (Config.Weather.BaseTemp[region] or {})[World.Season] or 15
    local hour, minute = World.GetGameTime()
    local h = hour + minute / 60
    local diurnal = Config.Weather.DiurnalAmplitude * math.sin(((h - 9) / 24) * 2 * math.pi)
    local w = World.Weather[region]
    local mod = Config.Weather.TempModifier[weatherType or (w and w.type) or 'SUNNY'] or 0
    local jitter = w and w.jitter or 0
    return RM.Round(base + diurnal + mod + jitter, 1)
end

local function publishWeather(force)
    local state, changed = {}, force
    for _, r in ipairs(Config.Regions) do
        local w = World.Weather[r.key]
        if w then
            local temp = World.TempFor(r.key)
            state[r.key] = { type = w.type, temp = temp }
            local last = World.LastPublishedTemps[r.key]
            if not last or math.abs(last.temp - temp) >= 1.0 or last.type ~= w.type then
                changed = true
            end
        end
    end
    if changed then
        for k, v in pairs(state) do World.LastPublishedTemps[k] = v end
        GlobalState.rm_weather = state
    end
end

local function rollWeather(region, force)
    local w = World.Weather[region]
    if w and not force and math.random() < Config.Weather.KeepChance then
        w.jitter = RM.Round((math.random() - 0.5) * 3, 1)
        return false
    end
    local newType = weightedPick(poolFor(region, World.Season))
    local old = w and w.type
    World.Weather[region] = { type = newType, since = os.time(), jitter = RM.Round((math.random() - 0.5) * 3, 1) }
    if old ~= newType then TriggerEvent('rm:weatherChanged', region, newType, old) end
    return old ~= newType
end

function World.InitWeather()
    for _, r in ipairs(Config.Regions) do rollWeather(r.key, true) end
    publishWeather(true)
    CreateThread(function()
        local elapsed = 0
        while true do
            Wait(60000)
            elapsed = elapsed + 1
            if elapsed >= Config.Weather.ChangeIntervalMinutes then
                elapsed = 0
                for _, r in ipairs(Config.Regions) do rollWeather(r.key, false) end
            end
            publishWeather(false)
        end
    end)
    AddEventHandler('rm:seasonChanged', function()
        for _, r in ipairs(Config.Regions) do rollWeather(r.key, true) end
        publishWeather(true)
    end)
end

function World.SetWeather(region, wtype)
    if not World.Weather[region] then return false, 'unknown_region' end
    if not Config.Weather.TempModifier[wtype] then return false, 'unknown_weather' end
    local old = World.Weather[region].type
    World.Weather[region].type = wtype
    World.Weather[region].since = os.time()
    TriggerEvent('rm:weatherChanged', region, wtype, old)
    publishWeather(true)
    return true
end

local function resolveRegion(where)
    if type(where) == 'string' then return where end
    if type(where) == 'number' then
        local c = RM.GetCoords(where)
        return c and RM.GetRegionAt(c, Config.Regions) or 'unknown'
    end
    if where then return RM.GetRegionAt(where, Config.Regions) end
    return 'new_hanover'
end

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
--- where: Regionsschluessel | vector3 | Server-ID eines Spielers
Bridge.Export('GetWeatherTemp', function(where)
    local region = resolveRegion(where)
    return World.TempFor(region), region
end)
Bridge.Export('GetWeather', function(where)
    local region = resolveRegion(where)
    local w = World.Weather[region]
    return w and w.type or 'SUNNY', region
end)
Bridge.Export('GetRegionAt', function(where) return resolveRegion(where) end)
Bridge.Export('GetRegions', function() return RM.DeepCopy(Config.Regions) end)
Bridge.Export('GetSeason', function() return World.Season end)
Bridge.Export('SetSeason', function(season, reason) return World.SetSeason(season, reason) end)
Bridge.Export('SetWeather', function(region, wtype) return World.SetWeather(region, wtype) end)
Bridge.Export('GetGameTime', function() return World.GetGameTime() end)
