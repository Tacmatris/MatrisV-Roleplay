-- Hydrantenkarte: Clients melden Hydranten, an denen sie vorbeikommen. Hier werden sie geprüft und in data/hydrants.json gesammelt.
local cfg = Config.Hydrants
local FILE = 'data/hydrants.json'
local list, grid = {}, {}       -- grid[Feld] = Hydranten in einem Feld von 10 m
local dirty, broken = false, false
local viewers = {}

local function cell(x, y) return math.floor(x / 10), math.floor(y / 10) end

local function known(x, y, z)
    local cx, cy = cell(x, y)
    for dx = -1, 1 do
        for dy = -1, 1 do
            for _, h in ipairs(grid[(cx + dx) .. ':' .. (cy + dy)] or {}) do
                if math.abs(h.x - x) < 1.5 and math.abs(h.y - y) < 1.5 and math.abs(h.z - z) < 3.0 then return true end
            end
        end
    end
    return false
end

local function add(model, x, y, z)
    local h = { model = model, x = Util.round(x, 1), y = Util.round(y, 1), z = Util.round(z, 1) }
    list[#list + 1] = h
    local cx, cy = cell(x, y)
    local key = cx .. ':' .. cy
    grid[key] = grid[key] or {}
    table.insert(grid[key], h)
    return h
end

local text = LoadResourceFile(RESOURCE, FILE)
if text and Util.trim(text) ~= '' then
    local ok, raw = pcall(json.decode, text)
    broken = not ok or type(raw) ~= 'table'
    if broken then print(('^1[ms_firejob] %s ist kein gültiges JSON. Solange das so ist, wird nichts gespeichert.^0'):format(FILE)) end
    for _, h in ipairs(not broken and raw or {}) do
        local c = Util.vec3(h)
        if c and Config.Water.hydrants[h.model] and not known(c.x, c.y, c.z) then add(h.model, c.x, c.y, c.z) end
    end
end

local function save()
    if not dirty or broken then return end
    dirty = false
    if not SaveResourceFile(RESOURCE, FILE, json.encode(list), -1) then print(('^1[ms_firejob] %s konnte nicht gespeichert werden.^0'):format(FILE)) end
end

FW.on('hydrants', {
    found = function(source, batch)
        if not cfg.enabled or not FW.isFire(source) or type(batch) ~= 'table' then return false end
        local new = {}
        for i = 1, math.min(#batch, 20) do
            local h = batch[i]
            local c = type(h) == 'table' and Util.vec3(h)
            if c and type(h.model) == 'string' and Config.Water.hydrants[h.model] and #list < cfg.max and FW.near(source, c, 150.0) and not known(c.x, c.y, c.z) then
                new[#new + 1] = add(h.model, c.x, c.y, c.z)
            end
        end
        if #new > 0 then
            dirty = true
            for viewer in pairs(viewers) do TriggerClientEvent('ms_firejob:hydrants:add', viewer, new) end
        end
        return true
    end,

    -- Karte ein- oder ausschalten
    map = function(source, on)
        viewers[source] = nil
        if not on then return true end
        if not FW.isFire(source) then return false, 'Das ist nur für die Feuerwehr im Dienst.' end
        viewers[source] = true
        return true, list
    end,

    -- Die nächsten drei zu einem Einsatzort
    near = function(source, coords)
        coords = Util.vec3(coords)
        if not coords or not FW.isFire(source) then return false end
        local best = {}
        for _, h in ipairs(list) do
            local d = math.sqrt((h.x - coords.x) ^ 2 + (h.y - coords.y) ^ 2)
            if d < 500.0 then best[#best + 1] = { x = h.x, y = h.y, distance = math.floor(d), flow = Config.Water.hydrants[h.model] } end
        end
        table.sort(best, function(a, b) return a.distance < b.distance end)
        return true, { best[1], best[2], best[3] }
    end,
})

CreateThread(function()
    while cfg.enabled do
        Wait(60000)
        save()
    end
end)
AddEventHandler('ms_firejob:offDuty', function(source) viewers[source] = nil end)
AddEventHandler('playerDropped', function() viewers[source] = nil end)
AddEventHandler('onResourceStop', function(resource) if resource == RESOURCE then save() end end)
