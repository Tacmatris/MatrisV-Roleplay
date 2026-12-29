-- Brandstiftung und Brandermittlung
Arson = {}
local cfg, forensics, items = Config.Arson, Config.Forensics, Config.Items
local scenes, cooldown = {}, {}

-- Codes statt Namen: Der geheime Schlüssel entsteht beim ersten Start
local salt = GetResourceKvpString('salt')
if not salt or salt == '' then
    salt = ('%d:%d:%d'):format(os.time(), math.random(1, 2147483647), math.random(1, 2147483647))
    SetResourceKvp('salt', salt)
end
local function code(identifier) return ('FP-%08X'):format(joaat(salt .. identifier) & 0xFFFFFFFF) end

-- Abdruck am Tatort über ms_police. Gibt false zurück, wenn der Täter Handschuhe trägt. Ohne ms_police gibt es immer einen.
local function leavePrint(source, coords, label)
    if GetResourceState('ms_police') ~= 'started' then return true end
    local ok, left = pcall(function() return exports.ms_police:LeavePrint(source, coords, label) end)
    return not ok or left == true
end

for item, data in pairs(cfg.items) do
    FW.item(item, function(source)
        if FW.inVehicle(source) then return FW.notify(source, 'error', 'Steig erst aus.') end
        local player = Bridge.player(source)
        if not player then return end
        local wait = (cooldown[player.identifier] or 0) - os.time()
        if wait > 0 then return FW.notify(source, 'error', ('Das wäre gerade zu auffällig. Warte noch %d Minuten.'):format(math.ceil(wait / 60))) end
        if #Bridge.firefighters() < cfg.minFirefighters then return FW.notify(source, 'error', 'Gerade ist keine Feuerwehr im Dienst.') end
        FW.action(source, { label = ('%s verschütten'):format(data.label), time = cfg.time, anim = 'pour', finish = function()
            local coords = FW.coords(source)
            if not coords or not Inv.remove(source, item, 1) then return false, 'Das hast du nicht mehr dabei.' end
            cooldown[player.identifier] = os.time() + cfg.cooldown * 60
            local print = leavePrint(source, coords, ('Kanister, %s'):format(data.label))
            local bucket, ground = GetPlayerRoutingBucket(source), coords - vec3(0.0, 0.0, 0.95)
            SetTimeout(cfg.fuse * 1000, function()
                Fires.start({
                    coords = ground, type = data.type, size = data.nodes, max = data.max, label = 'Brand', bucket = bucket,
                    cause = { kind = 'arson', accelerant = data.label, identifier = player.identifier, print = print },
                }, source)
            end)
            return true, ('In %d Sekunden brennt es. Lauf!'):format(cfg.fuse)
        end })
    end)
end

-- Molotowcocktails. 3 = MOLOTOV
AddEventHandler('explosionEvent', function(sender, event)
    sender = tonumber(sender)
    if not cfg.molotov or not sender or type(event) ~= 'table' or event.explosionType ~= 3 or WasEventCanceled() then return end
    local coords = Util.vec3({ x = event.posX, y = event.posY, z = event.posZ })
    if not coords or not FW.near(sender, coords, 80.0) or not FW.throttle(sender, 'molotov', 8000) or Fires.nearest(coords, 8.0) then return end
    local player = Bridge.player(sender)
    Fires.start({
        coords = coords, type = 'oil', size = 4, max = 14, label = 'Brand', bucket = GetPlayerRoutingBucket(sender),
        cause = { kind = 'arson', accelerant = 'Molotowcocktail', identifier = player and player.identifier, print = false },
    }, sender)
end)

-- ---------------------------------------------------------------------------
-- Brandort
-- ---------------------------------------------------------------------------
local CAUSES = {
    arson = 'Brandstiftung', technical = 'Technischer Defekt', negligence = 'Fahrlässigkeit', cooking = 'Fettbrand beim Kochen', unknown = 'Ursache nicht feststellbar',
}

local function removeScene(id)
    scenes[id] = nil
    Scope.remove('scene', id)
end

AddEventHandler('ms_firejob:fireEnded', function(fire, reason)
    if reason == 'stopped' then return end
    local scene = {
        id = fire.id, coords = fire.origin, cause = fire.cause, label = fire.label, started = fire.started, tries = 0, damage = math.floor(fire.damage),
        expires = os.time() + forensics.sceneMinutes * 60,
    }
    scenes[fire.id] = scene
    Scope.add('scene', fire.id, fire.origin, Config.LOD.scene, function() return { x = scene.coords.x, y = scene.coords.y, z = scene.coords.z, solved = scene.solved } end, fire.bucket)
end)

-- Leere Beutel haben keine Beweisnummer, volle sind dasselbe Item
local function emptyBag(source)
    for _, slot in pairs(Inv.slots(source, items.bag)) do
        if not (slot.metadata and slot.metadata.evidence) then return slot end
    end
end

-- Akte in ms_police anlegen, damit deren Labor den Beutel auswerten kann. Gibt die Nummer zurück oder nil.
local function policeRecord(scene, place, officer)
    if GetResourceState('ms_police') ~= 'started' or GetResourceState('oxmysql') ~= 'started' then return nil end
    local cause = scene.cause
    local data = {
        label = ('Brandort, %s'):format(cause.accelerant or 'Brandschutt'), place = place, collected = os.time(), time = scene.started,
        prints = cause.print and cause.identifier and { { id = cause.identifier, time = scene.started } } or {},
    }
    local p = promise.new()
    local ok = pcall(function()
        exports.oxmysql:insert('INSERT INTO `ms_police_evidence` (`type`, `data`, `officer`) VALUES (?, ?, ?)', { 'print', json.encode(data), officer }, function(id) p:resolve(id or false) end)
    end)
    if not ok then return nil end
    SetTimeout(5000, function() p:resolve(false) end)
    return Citizen.Await(p) or nil
end

local function secure(source, scene, place)
    local bag = emptyBag(source)
    if not bag then return false, 'Es war Brandstiftung! Du brauchst einen leeren Beweismittelbeutel, um die Probe zu sichern.' end
    scene.bagged = true
    local officer, cause = Bridge.name(source), scene.cause
    local number = policeRecord(scene, place, officer)
    bag = emptyBag(source)
    if not bag or not Inv.remove(source, items.bag, 1, bag.slot) then
        scene.bagged = nil
        return false, 'Dir fehlt ein leerer Beweismittelbeutel.'
    end
    local case = number and ('B-%05d'):format(number) or ('F-%05d'):format(scene.id)
    local print = cause.print and cause.identifier and code(cause.identifier) or nil
    local lines = {
        ('Ursache: %s'):format(CAUSES.arson), ('Brandbeschleuniger: %s'):format(cause.accelerant or 'unbekannt'), ('Fundort: %s'):format(place),
        ('Gesichert: %s von %s'):format(os.date('%d.%m.%Y %H:%M'), officer), print and ('Fingerabdruck gesichert, Labor nötig') or 'Keine Fingerabdrücke',
    }
    local added = Inv.add(source, items.bag, 1, {
        evidence = number or case, type = 'fire', case = case, label = ('%s Brandprobe'):format(case), description = table.concat(lines, '  \n'),
        cause = 'arson', accelerant = cause.accelerant, fingerprint = print, place = place, officer = officer, time = scene.started,
    })
    if not added then
        scene.bagged = nil
        Inv.add(source, items.bag, 1)
        return false, 'Kein Platz für den Beutel.'
    end
    TriggerEvent('ms_firejob:onArsonEvidence', source, scene.id, case, cause.accelerant)
    return true, { ('**%s** mit %s.'):format(CAUSES.arson, cause.accelerant or 'unbekanntem Beschleuniger'), ('Probe %s gesichert. Übergib den Beutel an die Polizei.'):format(case) }, 'Brandermittlung'
end

FW.on('arson', {
    investigate = function(source, id, street)
        local scene = scenes[tonumber(id)]
        local place = Util.text(street, 80) or 'Unbekannt'
        if not scene then return false, 'Hier gibt es nichts mehr zu finden.' end
        if not FW.isForensic(source) then return false, 'Dafür fehlt dir die Ausbildung.' end
        if not Inv.has(source, items.forensics) then return false, 'Dafür brauchst du den Forensik-Koffer.' end
        if not FW.near(source, scene.coords, 5.0) then return false, 'Du bist zu weit weg.' end
        if scene.solved then
            if scene.cause.kind ~= 'arson' or scene.bagged then return false, ('Bereits ermittelt: %s.'):format(CAUSES[scene.cause.kind] or CAUSES.unknown) end
            local ok, text = secure(source, scene, place)
            return ok, type(text) == 'table' and 'Probe gesichert.' or text
        end
        if scene.tries >= forensics.tries then return false, 'Die Spuren sind zerstört. Hier ist nichts mehr festzustellen.' end
        FW.action(source, { label = 'Brandschutt untersuchen', time = forensics.time, skill = forensics.rounds, soft = true, anim = 'kneel', finish = function(hits)
            if not scenes[scene.id] or scene.solved then return false, 'Hier gibt es nichts mehr zu finden.' end
            scene.tries = scene.tries + 1
            if hits < forensics.needed then
                return false, ('Nur %d von %d Spuren erkannt. Das reicht nicht.%s'):format(hits, #forensics.rounds, scene.tries < forensics.tries and ' Du hast noch einen Versuch.' or '')
            end
            scene.solved = true
            Scope.push('scene', scene.id, { solved = true })
            if scene.cause.kind == 'arson' then return secure(source, scene, place) end
            return true, { ('Ursache: **%s**'):format(CAUSES[scene.cause.kind] or CAUSES.unknown), ('Geschätzter Schaden: %d $'):format(scene.damage) }, 'Brandermittlung'
        end })
        return true
    end,
})

CreateThread(function()
    while true do
        Wait(60000)
        for id, scene in pairs(scenes) do if scene.expires < os.time() then removeScene(id) end end
    end
end)

-- Code, der auf dem Beutel in metadata.fingerprint steht, für andere Polizei-Scripts zum Abgleich
exports('GetFingerprintCode', function(source)
    local player = Bridge.player(source)
    return player and code(player.identifier) or nil
end)
