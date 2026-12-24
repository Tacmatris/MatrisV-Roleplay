local S = { open = false }
MCam.settings = S

local U = MCam.util
local KVP = 'mcam:settings'

local ranges = {
    distance = { 0.7, 1.4 }, fov = { -10, 15 }, sensitivity = { 0.3, 2.5 }, headBob = { 0.0, 1.0 },
}

local own = {}
local values = {}                       -- wirksame Werte: Spielerwerte plus Serversperren
local views = { foot = 2, vehicle = 2 } -- 1-3 Abstand, 4 Ego
S.values, S.views, S.side = values, views, 1

local function sanitize(key, v)
    local default = Config.Defaults[key]
    if default == nil then return nil end
    if type(default) == 'boolean' then
        if type(v) == 'boolean' then return v end
        return nil
    end
    if key == 'effects' then return Config.EffectLevels[v] and v or nil end
    v = tonumber(v)
    if not v or v ~= v then return nil end
    return U.clamp(v, ranges[key][1], ranges[key][2]) + 0.0
end

local function rebuild()
    for key, default in pairs(Config.Defaults) do
        local v = Config.Locks[key]
        if v == nil then v = own[key] end
        if v == nil then v = default end
        values[key] = v
    end
end

function S.save()
    SetResourceKvp(KVP, json.encode({ own = own, views = views, side = S.side }))
end

local function load()
    local raw = GetResourceKvpString(KVP)
    local ok, data = pcall(json.decode, raw or '{}')
    if ok and type(data) == 'table' then
        for key, v in pairs(type(data.own) == 'table' and data.own or {}) do own[key] = sanitize(key, v) end
        for key in pairs(views) do
            local v = type(data.views) == 'table' and math.tointeger(data.views[key])
            if v and v >= 1 and v <= 4 then views[key] = v end
        end
        S.side = data.side == -1 and -1 or 1
    end
    rebuild()
end

local function push(action)
    local locks = {}
    for key in pairs(Config.Locks) do locks[key] = true end
    SendNUIMessage({
        action = action, values = values, locks = locks,
        text = Locales[Config.Locale] or Locales.de, ranges = ranges,
    })
end

function S.show()
    if S.open then return end
    S.open = true
    SetNuiFocus(true, true)
    push('open')
end

function S.hide()
    if not S.open then return end
    S.open = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

RegisterNUICallback('set', function(data, cb)
    local v
    if type(data) == 'table' and data.key ~= nil then v = sanitize(data.key, data.value) end
    if v ~= nil and Config.Locks[data.key] == nil then
        own[data.key] = v
        rebuild()
        S.save()
    end
    cb({})
end)

RegisterNUICallback('reset', function(_, cb)
    own = {}
    rebuild()
    S.save()
    push('open')
    cb({})
end)

RegisterNUICallback('close', function(_, cb)
    S.hide()
    cb({})
end)

load()
