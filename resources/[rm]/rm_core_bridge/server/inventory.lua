--[[
    rm_core_bridge :: server/inventory.lua
    Adapter zu ox_inventory (RedM/VORP-Port). Es gibt kein eigenes RM-Inventar:
    Alle rm_*-Module nutzen ausschliesslich diese Exports (RM.Inventory.* / exports.rm_core_bridge:*).

    Sicherheit:
      * Jede Eingabe wird validiert (Item-Name, Menge als Ganzzahl im Bereich, Metadaten bereinigt).
      * Waehrungs-Items (money/gold) sind gesperrt: Geld nur ueber AddMoney/RemoveMoney (Audit, Transaktion).
      * rm_-Lager oeffnen nur ueber OpenStash: Server prueft Abstand und Rechte (Besitzer oder Job-Capability)
        und oeffnet dann per forceOpenInventory. Client-Anfragen auf rm_-Lager lehnt ein Hook ab.
      * Fremde Spielerinventare: Hook verlangt `law.search` (Job-Creator) oder ox-Raubzustand `canSteal`
        plus Server-Abstandspruefung.
]]

local CFG = Config.Inventory
Inv = {
    Stashes = {},      -- [stashId] = Metadaten
    Pending = {},      -- [src] = { base = id, kind = 'stash'|'player', expires = ms }
    HookIds = {},
    EntityGuards = {}, -- [ox-Inventar-ID] = Zugriffsregel fuer Satteltaschen/Ladeflaechen
}

local function ox() return exports[CFG.Resource] end
local function oxReady() return GetResourceState(CFG.Resource) == 'started' end

local function audit(src, action, data, severity)
    Bridge.Audit(src, 'inventory', action, data, severity or 0)
end

---------------------------------------------------------------------------
-- Validierung
---------------------------------------------------------------------------
local V = {}

function V.Item(name)
    if type(name) ~= 'string' or #name == 0 or #name > 64 then return nil end
    if not name:match('^[%w_%-%.]+$') then return nil end
    return name
end

function V.Count(c)
    return RM.V.Int(c, 1, CFG.MaxCount)
end

function V.InvId(inv)
    if type(inv) == 'number' or (type(inv) == 'string' and inv:match('^%d+$')) then
        local src = tonumber(inv)
        if src and src > 0 and src == math.floor(src) and GetPlayerName(src) then return src end
        return nil
    end
    if type(inv) ~= 'string' or #inv == 0 or #inv > 96 then return nil end
    if not inv:match('^[%w_%-:%.]+$') then return nil end
    return inv
end

local function cleanValue(v, depth, budget)
    local t = type(v)
    if t == 'string' then
        if #v > 512 then return nil end
        return v
    elseif t == 'number' then
        if v ~= v or v == math.huge or v == -math.huge then return nil end
        return v
    elseif t == 'boolean' then
        return v
    elseif t == 'table' then
        if depth >= 3 then return nil end
        local out, n = {}, 0
        for k, val in pairs(v) do
            n = n + 1
            budget.n = budget.n + 1
            if n > 32 or budget.n > 128 then return nil end
            local kt = type(k)
            if kt ~= 'string' and kt ~= 'number' then return nil end
            if kt == 'string' and (#k > 64 or not k:match('^[%w_%-]+$')) then return nil end
            local c = cleanValue(val, depth + 1, budget)
            if c == nil then return nil end
            out[k] = c
        end
        return out
    end
    return nil
end

--- nil = keine Metadaten, false = ungueltig, sonst bereinigte Tabelle
function V.Meta(m)
    if m == nil then return nil end
    if type(m) ~= 'table' then return false end
    local c = cleanValue(m, 0, { n = 0 })
    if c == nil then return false end
    return c
end

Inv.V = V

local function checkItem(item)
    item = V.Item(item)
    if not item then return nil, 'invalid_item' end
    if CFG.BlockedItems[item] then return nil, 'use_money_api' end
    return item
end

local function reasonText(r)
    return r and RM.V.Text(r, 96) or nil
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
function Inv.ItemExists(name)
    name = V.Item(name)
    if not name or not oxReady() then return false end
    local ok, data = pcall(function() return ox():Items(name) end)
    return ok and type(data) == 'table'
end

function Inv.GetItemData(name)
    name = V.Item(name)
    if not name or not oxReady() then return nil end
    local ok, d = pcall(function() return ox():Items(name) end)
    if not ok or type(d) ~= 'table' then return nil end
    return {
        name = d.name or name, label = d.label, weight = d.weight, stack = d.stack ~= false,
        close = d.close, description = d.description, consume = d.consume,
    }
end

--- Fuegt Items hinzu. Rueckgabe: true, Antwort | false, Grund
function Inv.AddItem(inv, item, count, metadata, slot, reason)
    if not oxReady() then return false, 'inventory_not_running' end
    local target = V.InvId(inv)
    if not target then return false, 'invalid_inventory' end
    local name, err = checkItem(item)
    if not name then return false, err end
    count = V.Count(count)
    if not count then return false, 'invalid_count' end
    local meta = V.Meta(metadata)
    if meta == false then return false, 'invalid_metadata' end
    if slot ~= nil then
        slot = RM.V.Int(slot, 1, 1000)
        if not slot then return false, 'invalid_slot' end
    end
    if not Inv.ItemExists(name) then return false, 'invalid_item' end
    if type(target) == 'number' and not ox():CanCarryItem(target, name, count, meta) then
        return false, 'cannot_carry'
    end
    local ok, resp = ox():AddItem(target, name, count, meta, slot)
    if not ok then return false, resp or 'add_failed' end
    audit(type(target) == 'number' and target or nil, 'add_item',
        { inv = target, item = name, count = count, reason = reasonText(reason) }, 0)
    return true, resp
end

function Inv.RemoveItem(inv, item, count, metadata, slot, reason)
    if not oxReady() then return false, 'inventory_not_running' end
    local target = V.InvId(inv)
    if not target then return false, 'invalid_inventory' end
    local name, err = checkItem(item)
    if not name then return false, err end
    count = V.Count(count)
    if not count then return false, 'invalid_count' end
    local meta = V.Meta(metadata)
    if meta == false then return false, 'invalid_metadata' end
    if slot ~= nil then
        slot = RM.V.Int(slot, 1, 1000)
        if not slot then return false, 'invalid_slot' end
    end
    local ok, resp = ox():RemoveItem(target, name, count, meta, slot)
    if not ok then return false, resp or 'not_enough_items' end
    audit(type(target) == 'number' and target or nil, 'remove_item',
        { inv = target, item = name, count = count, reason = reasonText(reason) }, 0)
    return true
end

function Inv.GetItemCount(inv, item, metadata, strict)
    if not oxReady() then return 0 end
    local target, name = V.InvId(inv), V.Item(item)
    if not target or not name then return 0 end
    local meta = V.Meta(metadata)
    if meta == false then return 0 end
    return tonumber(ox():GetItemCount(target, name, meta, strict == true)) or 0
end

function Inv.HasItem(inv, item, count, metadata)
    local need = V.Count(count or 1)
    if not need then return false end
    return Inv.GetItemCount(inv, item, metadata) >= need
end

function Inv.CanCarryItem(inv, item, count, metadata)
    if not oxReady() then return false end
    local target, name, n = V.InvId(inv), V.Item(item), V.Count(count or 1)
    if not target or not name or not n then return false end
    local meta = V.Meta(metadata)
    if meta == false then return false end
    return ox():CanCarryItem(target, name, n, meta) == true
end

--- mode: 'slots' | 'count'; items: Name oder Liste von Namen
function Inv.SearchItems(inv, mode, items, metadata)
    if not oxReady() then return nil end
    local target = V.InvId(inv)
    if not target or (mode ~= 'slots' and mode ~= 'count') then return nil end
    local list = type(items) == 'table' and items or { items }
    if #list == 0 or #list > 32 then return nil end
    for i = 1, #list do
        if not V.Item(list[i]) then return nil end
    end
    local meta = V.Meta(metadata)
    if meta == false then return nil end
    return ox():Search(target, mode, type(items) == 'table' and list or list[1], meta)
end

function Inv.SetItemMetadata(inv, slot, metadata)
    if not oxReady() then return false, 'inventory_not_running' end
    local target = V.InvId(inv)
    slot = RM.V.Int(slot, 1, 1000)
    local meta = V.Meta(metadata)
    if not target or not slot then return false, 'invalid_args' end
    if not meta then return false, 'invalid_metadata' end
    ox():SetMetadata(target, slot, meta)
    return true
end

function Inv.GetInventoryItems(inv)
    if not oxReady() then return nil end
    local target = V.InvId(inv)
    if not target then return nil end
    return ox():GetInventoryItems(target)
end

---------------------------------------------------------------------------
-- Lager (Stashes)
---------------------------------------------------------------------------
local function normCoords(c)
    if type(c) ~= 'table' and type(c) ~= 'vector3' then return nil end
    local x, y, z = tonumber(c.x or c[1]), tonumber(c.y or c[2]), tonumber(c.z or c[3])
    if not (x and y and z) then return nil end
    return vector3(x, y, z)
end

--- opts: label, slots, maxWeight, owner (true = je Charakter | cid-String), coords (vec3 oder Liste),
---       radius, job, cap (Capability, Standard job.storage), public (bool),
---       managed (bool: nur die registrierende Ressource oeffnet ueber OpenStash(src, id, { managed = true }),
---                z.B. Tresor mit Gegenzeichnung oder gemietetes Schliessfach)
function Inv.RegisterStash(id, opts)
    if not oxReady() then return false, 'inventory_not_running' end
    opts = type(opts) == 'table' and opts or {}
    if type(id) ~= 'string' then return false, 'invalid_id' end
    if id:sub(1, #CFG.StashPrefix) ~= CFG.StashPrefix then id = CFG.StashPrefix .. id end
    if #id > 64 or not id:match('^[%w_%-]+$') then return false, 'invalid_id' end

    local coords
    if opts.coords then
        local c = normCoords(opts.coords)
        if c then coords = c
        elseif type(opts.coords) == 'table' then
            coords = {}
            for _, p in ipairs(opts.coords) do
                local cc = normCoords(p)
                if not cc then return false, 'invalid_coords' end
                coords[#coords + 1] = cc
            end
            if #coords == 0 or #coords > 16 then return false, 'invalid_coords' end
        end
    end

    local owner = opts.owner
    if owner ~= nil and owner ~= true and owner ~= false then
        owner = RM.V.Str(tostring(owner), 64, '^[%w_%-:]+$')
        if not owner then return false, 'invalid_owner' end
    end
    if opts.job ~= nil and not RM.V.Key(opts.job) then return false, 'invalid_job' end
    if opts.cap ~= nil and not RM.V.Key(opts.cap) then return false, 'invalid_cap' end
    if not opts.public and not owner and not opts.job and not opts.cap and not opts.managed then
        return false, 'no_access_rule' -- Zugriff muss ausdruecklich festgelegt sein
    end

    local meta = {
        id = id,
        label = RM.V.Text(opts.label or id, 48) or id,
        slots = RM.V.Int(opts.slots, 1, 500) or CFG.DefaultStash.Slots,
        maxWeight = RM.V.Int(opts.maxWeight, 1, 10000000) or CFG.DefaultStash.MaxWeight,
        owner = owner or nil,
        coords = coords,
        radius = RM.V.Num(opts.radius, 0.5, 25) or CFG.DefaultStash.Radius,
        job = opts.job, cap = opts.cap, public = opts.public == true, managed = opts.managed == true,
        resource = Bridge.InvokingResource(),
    }
    ox():RegisterStash(id, meta.label, meta.slots, meta.maxWeight, meta.owner, nil, coords)
    Inv.Stashes[id] = meta
    return true, id
end

--- Groesse eines angemeldeten Lagers aendern (nur das Modul, das es angemeldet hat; z. B. Hausausbau).
--- Wirkt sofort auf ein geladenes Lager und auf kuenftige Ladevorgaenge.
function Inv.ResizeStash(id, slots, maxWeight)
    if not oxReady() then return false, 'inventory_not_running' end
    if type(id) ~= 'string' then return false, 'invalid_id' end
    if not Inv.Stashes[id] and Inv.Stashes[CFG.StashPrefix .. id] then id = CFG.StashPrefix .. id end
    local meta = Inv.Stashes[id]
    if not meta then return false, 'unknown_stash' end
    if Bridge.InvokingResource() ~= meta.resource then return false, 'no_permission' end
    slots, maxWeight = RM.V.Int(slots, 1, 500), RM.V.Int(maxWeight, 1, 10000000)
    if not slots or not maxWeight then return false, 'invalid_size' end
    meta.slots, meta.maxWeight = slots, maxWeight
    ox():RegisterStash(id, meta.label, slots, maxWeight, meta.owner, nil, meta.coords)
    ox():SetSlotCount(id, slots)
    ox():SetMaxWeight(id, maxWeight)
    return true
end

function Inv.GetStash(id)
    local m = Inv.Stashes[id] or Inv.Stashes[CFG.StashPrefix .. tostring(id)]
    return m and RM.DeepCopy(m) or nil
end

local function nearAny(pc, coords, radius)
    if type(coords) == 'vector3' or coords.x then
        return #(pc - coords) <= radius
    end
    for i = 1, #coords do
        if #(pc - coords[i]) <= radius then return true end
    end
    return false
end

--- Darf src das Lager oeffnen? (ohne Oeffnen) -> ok, Grund
function Inv.CanAccessStash(src, id)
    local meta = Inv.Stashes[id]
    if not meta then return false, 'unknown_stash' end
    local P = Bridge.Players[src]
    if not P then return false, 'not_loaded' end
    local pc = RM.GetCoords(src)
    if not pc then return false, 'no_position' end
    if meta.coords and not nearAny(pc, meta.coords, meta.radius + CFG.DistanceTolerance) then
        return false, 'too_far'
    end
    if meta.managed then return false, 'managed_stash' end -- nur ueber die verwaltende Ressource
    if meta.public or meta.owner == true then return true end
    if type(meta.owner) == 'string' and meta.owner == P.cid then return true end
    if meta.job or meta.cap then
        local ok, why = Bridge.HasJobCapability(src, meta.cap or 'job.storage', { job = meta.job, coords = pc })
        if ok then return true end
        return false, why or 'no_permission'
    end
    return false, 'no_permission'
end

local function grant(src, kind, base)
    Inv.Pending[src] = { kind = kind, base = tostring(base), expires = GetGameTimer() + 3000 }
end

--- opts.managed = true: nur fuer Lager mit managed = true und nur von der Ressource, die es registriert hat.
--- Die Ressource hat die Rechte dann selbst geprueft; der Abstand wird hier trotzdem kontrolliert.
local function managedAccess(src, id)
    local meta = Inv.Stashes[id]
    if not meta then return false, 'unknown_stash' end
    if not meta.managed then return false, 'not_managed' end
    if Bridge.InvokingResource() ~= meta.resource then return false, 'no_permission' end
    if not Bridge.Players[src] then return false, 'not_loaded' end
    local pc = RM.GetCoords(src)
    if not pc then return false, 'no_position' end
    if meta.coords and not nearAny(pc, meta.coords, meta.radius + CFG.DistanceTolerance) then return false, 'too_far' end
    return true
end

function Inv.OpenStash(src, id, opts)
    src = tonumber(src)
    if not src or not oxReady() then return false, 'inventory_not_running' end
    if type(id) ~= 'string' then return false, 'invalid_id' end
    if not Inv.Stashes[id] and Inv.Stashes[CFG.StashPrefix .. id] then id = CFG.StashPrefix .. id end
    if not RM.RateLimit(src, 'inv_open', CFG.OpenRate.Limit, CFG.OpenRate.WindowMs) then return false, 'rate_limited' end
    local ok, why
    if type(opts) == 'table' and opts.managed == true then
        ok, why = managedAccess(src, id)
    else
        ok, why = Inv.CanAccessStash(src, id)
    end
    if not ok then
        if why ~= 'too_far' then audit(src, 'stash_denied', { stash = id, reason = why }, 1) end
        return false, why
    end
    grant(src, 'stash', id)
    local opened = ox():forceOpenInventory(src, 'stash', id)
    Inv.Pending[src] = nil
    if not opened then return false, 'open_failed' end
    audit(src, 'stash_open', { stash = id, inv = opened }, 0)
    return true, opened
end

---------------------------------------------------------------------------
-- Satteltaschen & Ladeflaechen (ox: "glovebox" = Pferd, "trunk" = Wagen)
-- Ein Modul (rm_stables) bindet das dauerhafte Lager an die Entity und legt fest, wer es oeffnen darf.
-- Ohne Regel (NPC-Pferde, fremde Wagen) bleibt das ox-Verhalten unveraendert.
---------------------------------------------------------------------------
local ENTITY_KINDS = { saddlebag = 'glove', wagon = 'trunk' }

function Inv.EntityInventoryId(kind, id)
    local prefix = ENTITY_KINDS[kind]
    if not prefix or type(id) ~= 'string' or #id > 48 or not id:match('^[%w_]+$') then return nil end
    return prefix .. id
end

local function normGuard(guard)
    if type(guard) ~= 'table' then return nil end
    local g = { allowed = {} }
    if guard.owner ~= nil then
        g.owner = RM.V.Str(tostring(guard.owner), 64, '^[%w_%-:]+$')
        if not g.owner then return nil end
    end
    if type(guard.allowed) == 'table' then
        local n = 0
        for _, cid in pairs(guard.allowed) do
            local c = RM.V.Str(tostring(cid), 64, '^[%w_%-:]+$')
            if c and n < 16 then g.allowed[c] = true n = n + 1 end
        end
    end
    if guard.job ~= nil then
        g.job = RM.V.Key(guard.job)
        if not g.job then return nil end
        g.cap = guard.cap ~= nil and RM.V.Key(guard.cap) or 'job.storage'
        if not g.cap then return nil end
    end
    if guard.lawCap ~= nil and guard.lawCap ~= false then
        g.lawCap = RM.V.Key(guard.lawCap)
        if not g.lawCap then return nil end
    end
    if not g.owner and not g.job and next(g.allowed) == nil then return nil end
    return g
end

--- Dauerhaftes Lager an eine Entity binden. kind: 'saddlebag' | 'wagon'; id: z. B. 'rmh_12'
--- guard: { owner = cid, allowed = { cid, ... }, job = key, cap = key, lawCap = key|false }
function Inv.SetEntityInventory(netId, kind, id, guard)
    if not oxReady() then return false, 'inventory_not_running' end
    local invId = Inv.EntityInventoryId(kind, id)
    if not invId then return false, 'invalid_id' end
    netId = RM.V.Int(netId, 1, 0x7fffffff)
    if not netId then return false, 'invalid_entity' end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return false, 'invalid_entity' end
    local g = normGuard(guard)
    if not g then return false, 'no_access_rule' end
    local okSet, res = pcall(function() return ox():SetEntityInventoryId(netId, id) end)
    if not okSet or res == false then return false, 'set_failed' end
    g.resource = Bridge.InvokingResource()
    Inv.EntityGuards[invId] = g
    return true, invId
end

--- Regel aendern (z. B. neuer Besitzer) ohne Entity
function Inv.SetEntityGuard(kind, id, guard)
    local invId = Inv.EntityInventoryId(kind, id)
    if not invId then return false, 'invalid_id' end
    if guard == nil or guard == false then
        Inv.EntityGuards[invId] = nil
        return true
    end
    local g = normGuard(guard)
    if not g then return false, 'no_access_rule' end
    g.resource = Bridge.InvokingResource()
    Inv.EntityGuards[invId] = g
    return true
end

--- Darf src das Lager oeffnen? -> ok, Grund (nil-Regel = frei)
function Inv.CanAccessEntityInventory(src, invId)
    local g = Inv.EntityGuards[tostring(invId)]
    if not g then return true end
    local P = Bridge.Players[src]
    if not P then return false, 'not_loaded' end
    if g.owner == P.cid or g.allowed[P.cid] then return true end
    if g.job and Bridge.HasJobCapability(src, g.cap, { job = g.job, coords = RM.GetCoords(src) }) == true then return true end
    if g.lawCap and Bridge.HasJobCapability(src, g.lawCap, { level = CFG.PlayerSearch.LawLevel, coords = RM.GetCoords(src) }) == true then
        return true, 'law'
    end
    return false, 'no_permission'
end

--- Hook: Satteltasche/Ladeflaeche nur fuer Besitzer, Freigegebene, Job (Capability) oder Gesetz
function Inv.HookEntityOpen(payload)
    local src = payload.source
    local ok, how = Inv.CanAccessEntityInventory(src, payload.inventoryId)
    if ok then
        if how == 'law' then audit(src, 'entity_inventory_law', { inv = tostring(payload.inventoryId) }, 1) end
        return
    end
    audit(src, 'entity_inventory_blocked', { inv = tostring(payload.inventoryId) }, 1)
    Bridge.Notify(src, 'Das ist nicht dein Gepaeck.', 'error')
    return false
end

---------------------------------------------------------------------------
-- Fremde Spielerinventare
---------------------------------------------------------------------------
local function targetIncapacitated(target)
    local ped = GetPlayerPed(target)
    if not ped or ped == 0 then return false end
    if GetEntityHealth(ped) <= 0 then return true end
    local st = Player(target).state
    return st.rm_cuffed == true or st.isDead == true
end

local function playerSearchCheck(src, target, level, policy)
    local PS = CFG.PlayerSearch
    if not Bridge.Players[src] then return false, 'not_loaded' end
    if not Bridge.Players[target] then return false, 'target_not_loaded' end
    if src == target then return false, 'self' end
    local a, b = RM.GetCoords(src), RM.GetCoords(target)
    if not a or not b or #(a - b) > PS.MaxDistance then return false, 'too_far' end
    if policy == 'robbery' then
        if (PS.AllowCanSteal and Player(target).state.canSteal) or targetIncapacitated(target) then return true end
        return false, 'target_not_robbable'
    end
    return Bridge.HasJobCapability(src, PS.LawCapability, { target = target, level = level, coords = a })
end

--- policy: 'law' (Standard, Capability law.search) | 'robbery' (Ziel hilflos oder canSteal)
function Inv.OpenPlayerInventory(src, target, opts)
    src, target = tonumber(src), tonumber(target)
    opts = type(opts) == 'table' and opts or {}
    if not src or not target or not oxReady() then return false, 'invalid_args' end
    if not RM.RateLimit(src, 'inv_open', CFG.OpenRate.Limit, CFG.OpenRate.WindowMs) then return false, 'rate_limited' end
    local policy = opts.policy == 'robbery' and 'robbery' or 'law'
    local level = RM.V.Int(opts.level, 1, 4) or CFG.PlayerSearch.LawLevel
    local ok, why = playerSearchCheck(src, target, level, policy)
    if not ok then
        audit(src, 'player_search_denied', { target = target, policy = policy, reason = why }, 1)
        return false, why
    end
    grant(src, 'player', target)
    local opened = ox():forceOpenInventory(src, 'player', target)
    Inv.Pending[src] = nil
    if not opened then return false, 'open_failed' end
    audit(src, 'player_search', { target = target, policy = policy, level = level }, 1)
    return true
end

--- Nur ansehen (Abtasten), keine Entnahme
function Inv.InspectPlayerInventory(src, target)
    src, target = tonumber(src), tonumber(target)
    if not src or not target or not oxReady() then return false, 'invalid_args' end
    if not RM.RateLimit(src, 'inv_open', CFG.OpenRate.Limit, CFG.OpenRate.WindowMs) then return false, 'rate_limited' end
    local ok, why = playerSearchCheck(src, target, CFG.PlayerSearch.InspectLevel, 'law')
    if not ok then return false, why end
    ox():InspectInventory(src, target)
    audit(src, 'player_inspect', { target = target }, 0)
    return true
end

function Inv.ConfiscateInventory(src, reason)
    src = tonumber(src)
    if not src or not Bridge.Players[src] or not oxReady() then return false, 'invalid_args' end
    ox():ConfiscateInventory(src)
    audit(src, 'confiscate', { reason = reasonText(reason), by = Bridge.InvokingResource() }, 1)
    return true
end

function Inv.ReturnInventory(src)
    src = tonumber(src)
    if not src or not Bridge.Players[src] or not oxReady() then return false, 'invalid_args' end
    ox():ReturnInventory(src)
    audit(src, 'return_confiscated', { by = Bridge.InvokingResource() }, 0)
    return true
end

function Inv.ClearInventory(inv, keep, reason)
    if not oxReady() then return false, 'inventory_not_running' end
    local target = V.InvId(inv)
    if not target then return false, 'invalid_inventory' end
    if keep ~= nil then
        local list = type(keep) == 'table' and keep or { keep }
        for i = 1, #list do if not V.Item(list[i]) then return false, 'invalid_item' end end
        keep = list
    end
    ox():ClearInventory(target, keep)
    audit(type(target) == 'number' and target or nil, 'clear', { inv = target, reason = reasonText(reason) }, 1)
    return true
end

---------------------------------------------------------------------------
-- ox_inventory-Hooks (serverseitige Durchsetzung auch fuer Client-Anfragen)
---------------------------------------------------------------------------
local function consumeGrant(src, kind, invId)
    local g = Inv.Pending[src]
    if not g or g.kind ~= kind or GetGameTimer() > g.expires then return false end
    local id = tostring(invId)
    -- Besitzer-Lager heissen "<name>:<owner>"
    return id == g.base or id:sub(1, #g.base + 1) == g.base .. ':'
end

--- Hook: rm_-Lager nur nach Server-Freigabe (OpenStash)
function Inv.HookStashOpen(payload)
    if not CFG.BlockClientStashOpen then return end
    local src = payload.source
    if consumeGrant(src, 'stash', payload.inventoryId) then return end
    audit(src, 'stash_client_open_blocked', { inv = tostring(payload.inventoryId) }, 1)
    return false
end

--- Hook: fremdes Spielerinventar nur mit Freigabe, law.search oder canSteal (+ Abstand)
function Inv.HookPlayerOpen(payload)
    local src, target = payload.source, tonumber(payload.inventoryId)
    if not target or target == src then return end
    if consumeGrant(src, 'player', target) then return end
    local ok = playerSearchCheck(src, target, CFG.PlayerSearch.LawLevel, 'law')
    if not ok then ok = playerSearchCheck(src, target, nil, 'robbery') end
    if ok then
        audit(src, 'player_search_client', { target = target }, 1)
        return
    end
    audit(src, 'player_search_blocked', { target = target }, 1)
    return false
end

--- Hook: Audit von Uebergaben zwischen verschiedenen Inventaren (Spieler <-> Spieler, rm_-Lager)
function Inv.HookSwap(payload)
    if payload.fromInventory == payload.toInventory then return end
    local fromS, toS = tostring(payload.fromInventory), tostring(payload.toInventory)
    local pre = CFG.StashPrefix
    local relevant = (payload.fromType == 'player' and payload.toType == 'player')
        or fromS:sub(1, #pre) == pre or toS:sub(1, #pre) == pre
        or payload.toType == 'otherplayer' or payload.fromType == 'otherplayer'
    if not relevant then return end
    local slot = type(payload.fromSlot) == 'table' and payload.fromSlot or {}
    audit(payload.source, 'transfer', {
        from = fromS, to = toS, item = slot.name, count = payload.count, action = payload.action,
    }, 0)
end

function Inv.RegisterHooks()
    if not oxReady() then return end
    local e = ox()
    Inv.HookIds = {
        e:registerHook('openInventory', Inv.HookStashOpen, {
            inventoryFilter = { '^' .. CFG.StashPrefix:gsub('%p', '%%%0') },
        }),
        e:registerHook('openInventory', Inv.HookPlayerOpen, { typeFilter = { player = true } }),
        e:registerHook('openInventory', Inv.HookEntityOpen, { typeFilter = { glovebox = true, trunk = true } }),
    }
    if CFG.AuditTransfers then
        Inv.HookIds[#Inv.HookIds + 1] = e:registerHook('swapItems', Inv.HookSwap, {})
    end
    RM.Log('INFO', 'ox_inventory-Hooks registriert (%d)', #Inv.HookIds)
end

--- Lager nach ox-Neustart erneut anmelden
function Inv.ReRegisterStashes()
    for id, m in pairs(Inv.Stashes) do
        ox():RegisterStash(id, m.label, m.slots, m.maxWeight, m.owner, nil, m.coords)
    end
end

AddEventHandler('onResourceStart', function(res)
    if res ~= CFG.Resource then return end
    SetTimeout(500, function()
        Inv.RegisterHooks()
        Inv.ReRegisterStashes()
    end)
end)

AddEventHandler('onResourceStop', function(res)
    if res == CFG.Resource then Inv.HookIds = {} return end
    -- Lager-Metadaten gestoppter Module verwerfen (ox behaelt Inhalte in der DB)
    for id, m in pairs(Inv.Stashes) do
        if m.resource == res then Inv.Stashes[id] = nil end
    end
    for id, g in pairs(Inv.EntityGuards) do
        if g.resource == res then Inv.EntityGuards[id] = nil end
    end
end)

AddEventHandler('playerDropped', function()
    Inv.Pending[source] = nil
end)

CreateThread(function()
    if oxReady() then Inv.RegisterHooks() end
end)

--- Generischer Weg fuer ox_target-Optionen: serverEvent = 'rm_core_bridge:openStash', stash = '<id>'
RegisterNetEvent('rm_core_bridge:openStash', function(data)
    local src = source
    local id = type(data) == 'table' and data.stash or data
    if type(id) ~= 'string' then return end
    local ok, why = Inv.OpenStash(src, id)
    if not ok and why ~= 'rate_limited' then
        Bridge.Notify(src, ({
            too_far = 'Du bist zu weit entfernt.',
            unknown_stash = 'Dieses Lager gibt es nicht.',
            not_on_duty = 'Du bist nicht im Dienst.',
        })[why] or 'Kein Zugriff auf dieses Lager.', 'error')
    end
end)

---------------------------------------------------------------------------
-- Exports
---------------------------------------------------------------------------
Bridge.Export('InventoryReady', oxReady)
Bridge.Export('AddItem', Inv.AddItem)
Bridge.Export('RemoveItem', Inv.RemoveItem)
Bridge.Export('GetItemCount', Inv.GetItemCount)
Bridge.Export('HasItem', Inv.HasItem)
Bridge.Export('CanCarryItem', Inv.CanCarryItem)
Bridge.Export('SearchItems', Inv.SearchItems)
Bridge.Export('ItemExists', Inv.ItemExists)
Bridge.Export('GetItemData', Inv.GetItemData)
Bridge.Export('SetItemMetadata', Inv.SetItemMetadata)
Bridge.Export('GetInventoryItems', Inv.GetInventoryItems)
Bridge.Export('RegisterStash', Inv.RegisterStash)
Bridge.Export('GetStash', Inv.GetStash)
Bridge.Export('ResizeStash', Inv.ResizeStash)
Bridge.Export('CanAccessStash', Inv.CanAccessStash)
Bridge.Export('OpenStash', Inv.OpenStash)
Bridge.Export('OpenPlayerInventory', Inv.OpenPlayerInventory)
Bridge.Export('InspectPlayerInventory', Inv.InspectPlayerInventory)
Bridge.Export('ConfiscateInventory', Inv.ConfiscateInventory)
Bridge.Export('ReturnInventory', Inv.ReturnInventory)
Bridge.Export('ClearInventory', Inv.ClearInventory)
Bridge.Export('EntityInventoryId', Inv.EntityInventoryId)
Bridge.Export('SetEntityInventory', Inv.SetEntityInventory)
Bridge.Export('SetEntityGuard', Inv.SetEntityGuard)
Bridge.Export('CanAccessEntityInventory', Inv.CanAccessEntityInventory)
