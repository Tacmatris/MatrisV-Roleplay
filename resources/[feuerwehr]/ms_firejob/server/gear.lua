-- Schutzkleidung und Atemschutz. Luft und Verbrauch rechnet der Server, der Stand steht im Item (metadata.bar).
Gear = {}
local cfg, items = Config.PA, Config.Items
local worn = {}      -- [source] = { id, bar, rate = Verbrauch je Sekunde, since, sent, saved }
local suits = {}     -- [source] = 'turnout' | 'abc'
local dirty = {}     -- [source] = true: mit Gefahrstoff in Kontakt gekommen

local function describe(bar)
    return ('Druck: %d bar'):format(math.floor(bar))
end

local function sync(source)
    local pa = worn[source]
    TriggerClientEvent('ms_firejob:gear', source, {
        suit = suits[source], pa = pa and { bar = math.floor(pa.bar), full = cfg.fullBar } or nil, contaminated = dirty[source] or false,
    })
end

function Gear.worn() return worn end
function Gear.suit(source) return suits[source] end
function Gear.hasAir(source) return worn[source] ~= nil and worn[source].bar > 0 end
function Gear.contaminated(source) return dirty[source] == true end

function Gear.contaminate(source, state)
    state = state or nil
    if dirty[source] == state then return end
    dirty[source] = state
    sync(source)
end

function Gear.setSuit(source, name)
    if suits[source] == name then return end
    suits[source] = name
    sync(source)
end

-- Das getragene Gerät im Inventar wiederfinden, es kann den Platz gewechselt haben
local function findSet(source, id)
    for _, slot in pairs(Inv.slots(source, items.scba)) do
        if slot.metadata and slot.metadata.paId == id then return slot end
    end
end

local function save(source)
    local pa = worn[source]
    local slot = pa and findSet(source, pa.id)
    if not slot then return false end
    local metadata = slot.metadata
    metadata.bar = Util.round(pa.bar, 1)
    metadata.description = describe(pa.bar)
    metadata.durability = nil
    Inv.setMetadata(source, slot.slot, metadata)
    pa.saved = GetGameTimer()
    return true
end

local function takeOff(source, silent)
    if not worn[source] then return end
    save(source)
    worn[source] = nil
    Attach.set(source, 'scba', false)
    sync(source)
    if not silent then FW.notify(source, 'inform', 'Atemschutz abgelegt.') end
end
Gear.takeOff = takeOff

FW.item(items.scba, function(source, _, slot)
    if worn[source] then return takeOff(source) end
    if not FW.isFire(source) then return FW.notify(source, 'error', 'Dafür fehlt dir die Atemschutzausbildung.') end
    FW.action(source, { label = 'Atemschutz anlegen', time = cfg.putOnTime, anim = 'gear', finish = function()
        local current = Inv.slot(source, slot.slot)
        if not current or current.name ~= items.scba then return false, 'Das Gerät ist nicht mehr da.' end
        local metadata = current.metadata or {}
        metadata.paId = metadata.paId or ('%d-%d'):format(os.time(), math.random(100000, 999999))
        metadata.bar = tonumber(metadata.bar) or cfg.fullBar
        metadata.description = describe(metadata.bar)
        Inv.setMetadata(source, current.slot, metadata)
        worn[source] = { id = metadata.paId, bar = metadata.bar, rate = cfg.fullBar / (cfg.minutes * 60), since = os.time(), saved = GetGameTimer() }
        Attach.set(source, 'scba', true)
        sync(source)
        return true, ('Atemschutz angelegt, %d bar.'):format(math.floor(metadata.bar))
    end })
end)

-- Volle Flasche ansetzen, die alte kommt mit ihrem Rest zurück ins Inventar
FW.item(items.bottle, function(source, _, slot)
    if not FW.isFire(source) then return end
    local pa = worn[source]
    local set = pa and findSet(source, pa.id)
    if not set then for _, s in pairs(Inv.slots(source, items.scba)) do set = s break end end
    if not set then return FW.notify(source, 'error', 'Du hast kein Atemschutzgerät dabei.') end
    FW.action(source, { label = 'Flasche wechseln', time = cfg.swapTime, anim = 'hand', finish = function()
        local bottle, target = Inv.slot(source, slot.slot), Inv.slot(source, set.slot)
        if not bottle or bottle.name ~= items.bottle or not target or target.name ~= items.scba then return false, 'Flasche oder Gerät fehlt.' end
        local new = tonumber(bottle.metadata and bottle.metadata.bar) or cfg.fullBar
        local current = worn[source]
        local same = current and target.metadata and target.metadata.paId == current.id
        local old = same and current.bar or tonumber(target.metadata and target.metadata.bar) or cfg.fullBar
        if not Inv.remove(source, items.bottle, 1, slot.slot) then return false, 'Flasche fehlt.' end
        local metadata = target.metadata or {}
        metadata.bar, metadata.description = new, describe(new)
        Inv.setMetadata(source, target.slot, metadata)
        if same then current.bar = new end
        Inv.add(source, items.bottle, 1, { bar = Util.round(old, 1), description = describe(old) })
        sync(source)
        return true, ('Flasche gewechselt, %d bar.'):format(math.floor(new))
    end })
end)

-- Am Spind: Gerät und alle Flaschen voll machen
function Gear.refill(source)
    local n = 0
    for _, item in ipairs({ items.scba, items.bottle }) do
        for _, slot in pairs(Inv.slots(source, item)) do
            local metadata = slot.metadata or {}
            if (tonumber(metadata.bar) or cfg.fullBar) < cfg.fullBar then n = n + 1 end
            metadata.bar, metadata.description = cfg.fullBar, describe(cfg.fullBar)
            Inv.setMetadata(source, slot.slot, metadata)
        end
    end
    if worn[source] then worn[source].bar = cfg.fullBar end
    sync(source)
    return n
end

FW.item(items.abcSuit, function(source)
    if not FW.isFire(source) then return FW.notify(source, 'error', 'Damit kannst du nicht umgehen.') end
    local wearing = suits[source] == 'abc'
    FW.action(source, { label = wearing and 'ABC-Anzug ausziehen' or 'ABC-Anzug anziehen', time = 8000, anim = 'gear', finish = function()
        if not Inv.has(source, items.abcSuit) then return false, 'Der Anzug ist nicht mehr da.' end
        Gear.setSuit(source, not wearing and 'abc' or nil)
        TriggerClientEvent('ms_firejob:outfit', source, not wearing and 'abc' or nil)
        if wearing and dirty[source] then return false, 'Der Anzug war verseucht. Du musst sofort zur Dekontamination!' end
        return true, wearing and 'ABC-Anzug ausgezogen.' or 'ABC-Anzug angelegt. Denk an den Atemschutz!'
    end })
end)

-- Verbrauch, jede Sekunde
CreateThread(function()
    local base = cfg.fullBar / (cfg.minutes * 60)
    while true do
        Wait(1000)
        for source, pa in pairs(worn) do
            local ped = GetPlayerPed(source)
            if ped ~= 0 then
                local speed = GetVehiclePedIsIn(ped, false) == 0 and #GetEntityVelocity(ped) or 0.0
                local rate = base * (speed > 4.0 and cfg.runFactor or speed > 1.5 and 1.25 or 1.0)
                if Water and Water.spraying(source) then rate = rate * cfg.workFactor end
                pa.rate = pa.rate * 0.95 + rate * 0.05     -- geglättet, für die Restzeit auf der Tafel
                local before = pa.bar
                pa.bar = math.max(0.0, pa.bar - rate)
                if before > cfg.warnBar and pa.bar <= cfg.warnBar then
                    FW.notify(source, 'warning', ('Noch %d bar, Rückzug antreten!'):format(math.floor(pa.bar)), 'Atemschutz')
                elseif before > 0 and pa.bar <= 0 then
                    FW.notify(source, 'error', 'Die Flasche ist leer!', 'Atemschutz')
                end
                if math.floor(pa.bar) ~= pa.sent then
                    pa.sent = math.floor(pa.bar)
                    TriggerClientEvent('ms_firejob:air', source, pa.sent)
                end
                if GetGameTimer() - pa.saved > 20000 and not save(source) then
                    takeOff(source, true)
                    FW.notify(source, 'inform', 'Du hast dein Atemschutzgerät nicht mehr dabei.')
                end
            end
        end
    end
end)

AddEventHandler('ms_firejob:playerReady', sync)
AddEventHandler('playerDropped', function()
    local source = source
    if worn[source] then pcall(save, source) end
    worn[source], suits[source], dirty[source] = nil, nil, nil
end)
AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    for source in pairs(worn) do pcall(save, source) end
end)

exports('GetAir', function(source) return worn[source] and worn[source].bar or nil end)
