-- Aufgestellte Geräte: Verteiler, Lüfter, Dekon-Zelt, Sperrzone, Leitkegel, Lichtmast
Place = {}
local objects, nextId = {}, 0

function Place.get(id) return objects[tonumber(id)] end

-- Nächstes Gerät dieser Art, radius nil = Wirkradius aus der Config
function Place.near(kind, coords, radius)
    for _, o in pairs(objects) do
        if o.kind == kind and #(o.coords - coords) <= (radius or o.cfg.radius or 5.0) then return o end
    end
end

local function data(o)
    return { item = o.item, x = o.coords.x, y = o.coords.y, z = o.coords.z, h = o.heading }
end

local function remove(o)
    if not objects[o.id] then return end
    objects[o.id] = nil
    Scope.remove('prop', o.id)
    if o.kind == 'tape' then Scope.remove('zone', o.id) end
    if o.kind == 'distributor' then Water.dropDistributor(o.id) end
end

FW.on('place', {
    set = function(source, item, coords, heading)
        local cfg = Config.Placeables[item]
        coords, heading = Util.vec3(coords), Util.number(heading, -720, 720)
        if not cfg or not coords or not heading then return false end
        if not FW.isFire(source) then return false, 'Das darf nur die Feuerwehr.' end
        if not FW.near(source, coords, Config.PlaceReach + 1.5) then return false, 'Das ist zu weit weg.' end
        local n = 0
        for _, o in pairs(objects) do if o.owner == source and o.item == item then n = n + 1 end end
        if n >= cfg.max then return false, ('Mehr als %d davon kannst du nicht aufstellen.'):format(cfg.max) end
        if not Inv.remove(source, item, 1) then return false, 'Das hast du nicht dabei.' end
        nextId = nextId + 1
        local o = {
            id = nextId, item = item, kind = cfg.kind, cfg = cfg, coords = coords, heading = heading, owner = source,
            bucket = GetPlayerRoutingBucket(source), expires = os.time() + Config.PlaceLifetime * 60,
        }
        objects[o.id] = o
        Scope.add('prop', o.id, coords, Config.LOD.prop, function() return data(o) end, o.bucket)
        if o.kind == 'tape' then
            Scope.add('zone', o.id, coords, 350.0, function() return { x = coords.x, y = coords.y, z = coords.z, radius = cfg.radius } end, o.bucket)
        end
        return true
    end,

    take = function(source, id)
        local o = Place.get(id)
        if not o then return false, 'Das ist nicht mehr da.' end
        if not FW.isFire(source) then return false, 'Das darf nur die Feuerwehr.' end
        if not FW.near(source, o.coords, 4.5) then return false, 'Du bist zu weit weg.' end
        if o.kind == 'distributor' and Water.distributorUsed(o.id) then return false, 'Es hängen noch Schläuche am Verteiler.' end
        if not Inv.add(source, o.item, 1) then return false, 'Kein Platz im Inventar.' end
        remove(o)
        return true, ('%s abgebaut.'):format(o.cfg.label)
    end,

    -- Dekontamination, das kann jeder am Zelt
    decon = function(source, id)
        local o = Place.get(id)
        if not o or o.kind ~= 'tent' or not FW.near(source, o.coords, o.cfg.radius + 1.0) then return false, 'Du bist zu weit weg.' end
        if not Gear.contaminated(source) then return false, 'Du bist nicht verseucht.' end
        FW.action(source, { label = 'Dekontamination', time = 12000, anim = 'wash', finish = function()
            Gear.contaminate(source, false)
            return true, 'Du bist wieder sauber.'
        end })
        return true
    end,
})

for item in pairs(Config.Placeables) do
    FW.item(item, function(source)
        if not FW.isFire(source) then return FW.notify(source, 'error', 'Damit kannst du nichts anfangen.') end
        if FW.inVehicle(source) then return FW.notify(source, 'error', 'Steig erst aus.') end
        TriggerClientEvent('ms_firejob:place', source, item)
    end)
end

CreateThread(function()
    while true do
        Wait(60000)
        for _, o in pairs(objects) do
            if o.expires < os.time() then remove(o) end
        end
    end
end)
