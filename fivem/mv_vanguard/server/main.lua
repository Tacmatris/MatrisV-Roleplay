local suits = {}   -- [src] = { phase, x, y, z, h, token }
local worn = {}    -- [src] = { weapon, fly, beam }
local last = {}    -- [src] = { [art] = Zeitpunkt }

local ARRIVE_MS, LEAVE_MS, ENTER_MS = 4200, 3500, 1700
local RELAY_RANGE = 400.0

local function allowed(src)
    local id = GetPlayerIdentifierByType(src, 'discord')
    return id ~= nil and ServerConfig.AllowedDiscord[id:gsub('^discord:', '')] == true
end

local function log(src, text)
    if ServerConfig.Log then print(('[vanguard] %s (%s): %s'):format(GetPlayerName(src) or '?', src, text)) end
end

local function throttle(src, kind, ms)
    local now = GetGameTimer()
    last[src] = last[src] or {}
    if last[src][kind] and now - last[src][kind] < ms then return false end
    last[src][kind] = now
    return true
end

local function num(v) return type(v) == 'number' and v == v and v > -20000 and v < 20000 end
local function vec(t)
    if type(t) ~= 'table' or not (num(t[1]) and num(t[2]) and num(t[3])) then return nil end
    return vector3(t[1] + 0.0, t[2] + 0.0, t[3] + 0.0)
end

local function pos(src) return GetEntityCoords(GetPlayerPed(src)) end

local function setSuit(src, suit)
    suits[src] = suit
    Player(src).state:set('vgSuit', suit, true)
end

local function setWorn(src, data)
    worn[src] = data
    Player(src).state:set('vanguard', data, true)
end

-- Zustand nur ändern, wenn seitdem nichts anderes passiert ist
local function later(src, ms, token, fn)
    SetTimeout(ms, function()
        if suits[src] and suits[src].token == token then fn() end
    end)
end

local counter = 0
local function newSuit(phase, c, h)
    counter = counter + 1
    return { phase = phase, x = c.x, y = c.y, z = c.z, h = h, token = counter }
end

local function withPhase(s, phase)
    return newSuit(phase, vector3(s.x, s.y, s.z), s.h)
end

RegisterNetEvent('vanguard:hello', function()
    local src = source
    if allowed(src) then TriggerClientEvent('vanguard:allowed', src) end
end)

RegisterNetEvent('vanguard:call', function(c, h)
    local src = source
    if not allowed(src) or worn[src] or not throttle(src, 'call', 1000) then return end
    c = vec(c)
    if not c or not num(h) or #(c - pos(src)) > 12.0 then return end

    local s = suits[src]
    if s then
        if s.phase ~= 'stand' then return end
        if #(vector3(s.x, s.y, s.z) - pos(src)) < Config.RecallDistance then
            local away = withPhase(s, 'leave')
            setSuit(src, away)
            later(src, LEAVE_MS, away.token, function() setSuit(src, nil) end)
            return log(src, 'Anzug weggeschickt')
        end
    end

    local new = newSuit('arrive', c, h + 0.0)
    setSuit(src, new)
    later(src, ARRIVE_MS, new.token, function() setSuit(src, withPhase(suits[src], 'stand')) end)
    log(src, 'Anzug gerufen')
end)

RegisterNetEvent('vanguard:enter', function()
    local src = source
    local s = suits[src]
    if not allowed(src) or worn[src] or not s or s.phase ~= 'stand' then return end
    if #(vector3(s.x, s.y, s.z) - pos(src)) > Config.EnterDistance + 2.0 then return end

    local opening = withPhase(s, 'open')
    setSuit(src, opening)
    TriggerClientEvent('vanguard:entered', src, opening, ENTER_MS)
    later(src, ENTER_MS, opening.token, function()
        setSuit(src, nil)
        setWorn(src, { weapon = 1, fly = 0, beam = false })
    end)
    log(src, 'eingestiegen')
end)

RegisterNetEvent('vanguard:exit', function(h, keep)
    local src = source
    if not worn[src] then return end
    setWorn(src, nil)
    if keep and num(h) then
        local c = pos(src)
        setSuit(src, newSuit('stand', vector3(c.x, c.y, c.z - 1.0), h + 0.0))
    end
    log(src, 'ausgestiegen')
end)

RegisterNetEvent('vanguard:mode', function(weapon, fly, beam)
    local src = source
    if not worn[src] then return end
    if math.type(weapon) ~= 'integer' or not Config.Weapons[weapon] then return end
    if fly ~= 0 and fly ~= 1 and fly ~= 2 then return end
    setWorn(src, { weapon = weapon, fly = fly, beam = beam == true })
end)

-- Effekte an Spieler in der Nähe weitergeben. ms = Mindestabstand
local kinds = {
    pulse = { ms = 150 }, beam = { ms = 80 }, rocket = { ms = 60 }, blade = { ms = 300 },
    push = { ms = 900 }, slam = { ms = 900 }, emp = { ms = Config.Emp.cooldown - 500 },
}

RegisterNetEvent('vanguard:fx', function(kind, from, to, netId, seed)
    local src = source
    local rule = kinds[kind]
    if not worn[src] or not rule then return end
    from, to = vec(from), vec(to)
    local here = pos(src)
    if not from or not to or #(from - here) > 25.0 or #(to - from) > 400.0 then return end
    if netId ~= nil and math.type(netId) ~= 'integer' then return end
    if seed ~= nil and not num(seed) then return end
    -- Salven schicken bis zu sechs Raketen gleichzeitig
    if kind == 'rocket' then
        local slot = math.floor(seed or 0) % 6
        if not throttle(src, 'rocket' .. slot, Config.Weapons[3].cooldown - 200) then return end
    elseif not throttle(src, kind, rule.ms) then
        return
    end

    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if id ~= src and #(pos(id) - here) < RELAY_RANGE then
            TriggerClientEvent('vanguard:fx', id, src, kind, { from.x, from.y, from.z }, { to.x, to.y, to.z }, netId, seed)
        end
    end
end)

AddEventHandler('playerDropped', function()
    suits[source], worn[source], last[source] = nil, nil, nil
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, id in ipairs(GetPlayers()) do
        Player(id).state:set('vgSuit', nil, true)
        Player(id).state:set('vanguard', nil, true)
    end
end)
