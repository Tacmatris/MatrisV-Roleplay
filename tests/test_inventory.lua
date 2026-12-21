-- Tests: rm_core_bridge/server/inventory.lua (ox_inventory-Adapter) gegen ein gefaelschtes ox_inventory
SetTestResource('rm_core_bridge')
local B = 'resources/[rm]/rm_core_bridge/'

-- Vektoren mit Rechenoperatoren
local vmt = {}
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, vmt) end
vmt.__sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end
vmt.__add = function(a, b) return vector3(a.x + b.x, a.y + b.y, a.z + b.z) end
vmt.__len = function(a) return math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z) end

-- Spielerwelt
local online = { [1] = true, [2] = true, [3] = true }
local pos = { [1] = vector3(0, 0, 0), [2] = vector3(1, 0, 0), [3] = vector3(50, 0, 0) }
local health = {}
local states = { [1] = {}, [2] = {}, [3] = {} }
function GetPlayerName(id) return online[tonumber(id)] and ('P' .. id) or nil end
function GetPlayerPed(id) return online[id] and id or 0 end
function GetEntityCoords(ped) return pos[ped] end
function GetEntityHealth(ped) return health[ped] or 200 end
function Player(id) return { state = states[id] or {} } end
function GetResourceState(res) return (res == 'ox_inventory' or res == 'rm_job_creator') and 'started' or 'stopped' end

-- Gefaelschtes ox_inventory (Hook-Filter wie im Original)
local fake = { items = { bread = { name = 'bread', label = 'Brot', weight = 100 }, WEAPON_REVOLVER_CATTLEMAN = { name = 'WEAPON_REVOLVER_CATTLEMAN', label = 'Revolver' }, money = { name = 'money' } },
    counts = {}, carry = true, calls = {}, hooks = {}, stashes = {} }
local function call(name, ...) fake.calls[#fake.calls + 1] = { name, ... } end
local function lastCall(name)
    for i = #fake.calls, 1, -1 do if fake.calls[i][1] == name then return fake.calls[i] end end
end
local function runHooks(event, payload)
    for _, h in ipairs(fake.hooks) do
        if h.event == event then
            local o = h.opts or {}
            local ok = true
            if o.inventoryFilter then
                ok = false
                local id = tostring(payload.inventoryId or payload.fromInventory)
                local to = payload.toInventory and tostring(payload.toInventory)
                for _, pat in ipairs(o.inventoryFilter) do
                    if id:match(pat) or (to and to:match(pat)) then ok = true end
                end
            end
            if ok and o.typeFilter then ok = o.typeFilter[payload.inventoryType or payload.fromType] or false end
            if ok and h.fn(payload) == false then return false end
        end
    end
    return true
end
function fake:Items(n) return fake.items[n] end
function fake:CanCarryItem() return fake.carry end
function fake:AddItem(inv, n, c, m, s) call('AddItem', inv, n, c, m, s) return true, { count = c } end
function fake:RemoveItem(inv, n, c) call('RemoveItem', inv, n, c)
    if (fake.counts[n] or 0) < c then return false, 'not_enough_items' end
    return true
end
function fake:GetItemCount(inv, n) return fake.counts[n] or 0 end
function fake:Search(inv, mode, items) call('Search', inv, mode, items) return 0 end
function fake:SetMetadata(inv, slot, m) call('SetMetadata', inv, slot, m) end
function fake:RegisterStash(id, label, slots, w, owner, groups, coords) fake.stashes[id] = { owner = owner, coords = coords } end
function fake:registerHook(event, fn, opts) fake.hooks[#fake.hooks + 1] = { event = event, fn = fn, opts = opts } return 'h' .. #fake.hooks end
function fake:InspectInventory(src, t) call('InspectInventory', src, t) end
function fake:ConfiscateInventory(src) call('Confiscate', src) end
function fake:ReturnInventory(src) call('Return', src) end
function fake:ClearInventory(inv, keep) call('Clear', inv, keep) end
-- Schlimmster Fall: auch forceOpen loest openInventory-Hooks aus
function fake:forceOpenInventory(src, invType, data)
    local id = data
    if invType == 'stash' and fake.stashes[data] and fake.stashes[data].owner == true then
        id = data .. ':C' .. src
    end
    local payload = { source = src, inventoryId = id, inventoryType = invType == 'stash' and 'stash' or 'player' }
    if not runHooks('openInventory', payload) then return nil end
    call('forceOpen', src, invType, id)
    return id
end
--- Simuliert eine Client-Anfrage (ox_inventory:openInventory) nur bis zu den Hooks
local function clientOpen(src, invType, id)
    return runHooks('openInventory', { source = src, inventoryId = id, inventoryType = invType })
end

rawset(exports, 'ox_inventory', fake)

dofile(B .. 'config.lua')
dofile(B .. 'lib/shared.lua')
dofile(B .. 'lib/server.lua')
dofile(B .. 'server/core.lua')

local audits = {}
function Bridge.Audit(src, cat, action, data, sev) audits[#audits + 1] = { src = src, action = action, data = data, sev = sev } end
local function lastAudit(action)
    for i = #audits, 1, -1 do if audits[i].action == action then return audits[i] end end
end
local caps = {} -- [src] = { [cap] = level|true, job = 'sheriff' }
function Bridge.HasJobCapability(src, cap, ctx)
    local c = caps[src]
    if not c or not c[cap] then return false, 'no_capability' end
    if ctx and ctx.job and c.job ~= ctx.job then return false, 'no_capability' end
    if ctx and ctx.level and type(c[cap]) == 'number' and ctx.level > c[cap] then return false, 'level_exceeds_limit' end
    return true
end
function Bridge.Notify() end
Bridge.Players[1] = { source = 1, cid = 'C1' }
Bridge.Players[2] = { source = 2, cid = 'C2' }
Bridge.Players[3] = { source = 3, cid = 'C3' }

dofile(B .. 'server/inventory.lua')
Inv.RegisterHooks()

---------------------------------------------------------------------------
print('== inventory: Validierung')
local ok, why = Inv.AddItem(1, 'bread;DROP', 1)
Check('item mit sonderzeichen', not ok and why == 'invalid_item')
ok, why = Inv.AddItem(1, '', 1)
Check('leeres item', not ok and why == 'invalid_item')
ok, why = Inv.AddItem(1, string.rep('a', 65), 1)
Check('zu langer itemname', not ok and why == 'invalid_item')
ok, why = Inv.AddItem(1, 'money', 100)
Check('geld-item gesperrt', not ok and why == 'use_money_api')
ok, why = Inv.RemoveItem(1, 'gold', 1)
Check('gold-item gesperrt', not ok and why == 'use_money_api')
for _, bad in ipairs({ 0, -1, 1.5, 0 / 0, math.huge, 1e9, 'fuenf', {}, nil }) do
    ok, why = Inv.AddItem(1, 'bread', bad)
    Check('ungueltige menge ' .. tostring(bad), not ok and why == 'invalid_count')
end
ok, why = Inv.AddItem(1, 'bread', 1, { fn = function() end })
Check('metadaten mit funktion', not ok and why == 'invalid_metadata')
ok, why = Inv.AddItem(1, 'bread', 1, { a = { b = { c = { d = 1 } } } })
Check('metadaten zu tief', not ok and why == 'invalid_metadata')
ok, why = Inv.AddItem(1, 'bread', 1, { ['bad key!'] = 1 })
Check('metadaten-schluessel ungueltig', not ok and why == 'invalid_metadata')
ok, why = Inv.AddItem(1, 'bread', 1, { note = string.rep('x', 600) })
Check('metadaten-text zu lang', not ok and why == 'invalid_metadata')
ok, why = Inv.AddItem(1, 'bread', 1, 'quality=100')
Check('metadaten kein table', not ok and why == 'invalid_metadata')
for _, bad in ipairs({ 99, 0, -1, 1.5, '../etc', 'a b', string.rep('x', 97) }) do
    ok, why = Inv.AddItem(bad, 'bread', 1)
    Check('ungueltiges inventar ' .. tostring(bad), not ok and why == 'invalid_inventory')
end
ok, why = Inv.AddItem(1, 'bread', 1, nil, 0)
Check('ungueltiger slot', not ok and why == 'invalid_slot')

print('== inventory: Items')
ok, why = Inv.AddItem(1, 'unknown_item', 1)
Check('unbekanntes item', not ok and why == 'invalid_item')
fake.carry = false
ok, why = Inv.AddItem(1, 'bread', 3)
Check('nicht tragbar', not ok and why == 'cannot_carry')
fake.carry = true
ok = Inv.AddItem(1, 'bread', 3, { quality = 90 }, nil, 'Test <b>Kauf</b>')
local c = lastCall('AddItem')
Check('additem ok', ok and c and c[2] == 1 and c[3] == 'bread' and c[4] == 3 and c[5].quality == 90)
Check('additem audit', lastAudit('add_item') and lastAudit('add_item').data.count == 3 and not lastAudit('add_item').data.reason:find('[<>]'))
ok = Inv.AddItem('rm_sheriff_val', 'WEAPON_REVOLVER_CATTLEMAN', 1)
Check('additem in lager, item mit grossbuchstaben', ok and lastCall('AddItem')[2] == 'rm_sheriff_val')
fake.counts.bread = 2
ok, why = Inv.RemoveItem(1, 'bread', 3)
Check('removeitem zu wenig', not ok and why == 'not_enough_items')
ok = Inv.RemoveItem(1, 'bread', 2)
Check('removeitem ok', ok == true)
Check('hasitem', Inv.HasItem(1, 'bread', 2) and not Inv.HasItem(1, 'bread', 3) and not Inv.HasItem(1, 'bread', -1))
Check('getitemcount ungueltig', Inv.GetItemCount(1, 'x;y') == 0)
Check('search ungueltig', Inv.SearchItems(1, 'all', 'bread') == nil and Inv.SearchItems(1, 'count', { 'ok', 'b a d' }) == nil)
Check('search ok', Inv.SearchItems(1, 'count', { 'bread' }) == 0)
Check('itemdata', Inv.GetItemData('bread').label == 'Brot' and Inv.GetItemData('nope') == nil)
ok, why = Inv.SetItemMetadata(1, 2, nil)
Check('setmetadata ohne meta', not ok)
Check('setmetadata ok', Inv.SetItemMetadata(1, 2, { durability = 50 }) == true)

print('== inventory: Lager registrieren')
ok, why = Inv.RegisterStash('kiste', { label = 'Kiste' })
Check('lager ohne zugriffsregel abgelehnt', not ok and why == 'no_access_rule')
ok, why = Inv.RegisterStash('bad id!', { public = true })
Check('lager-id ungueltig', not ok and why == 'invalid_id')
ok, why = Inv.RegisterStash('x', { public = true, coords = { { x = 1 } } })
Check('lager-koordinaten ungueltig', not ok and why == 'invalid_coords')
ok, why = Inv.RegisterStash('sheriff_val', { label = 'Waffenkammer', job = 'sheriff', cap = 'law.armory', coords = vector3(0, 2, 0), radius = 2.0 })
Check('lager praefix erzwungen', ok and why == 'rm_sheriff_val' and fake.stashes.rm_sheriff_val ~= nil)
Check('lager metadaten', Inv.GetStash('rm_sheriff_val').cap == 'law.armory')
Inv.RegisterStash('rm_public', { public = true, coords = { vector3(0, 0, 0), vector3(100, 0, 0) } })
Inv.RegisterStash('rm_private', { owner = true, coords = vector3(0, 0, 0) })
Inv.RegisterStash('rm_house_c2', { owner = 'C2', coords = vector3(0, 0, 0) })

print('== inventory: Lager oeffnen (Server-Pruefung + Hook)')
ok, why = Inv.OpenStash(1, 'rm_nope')
Check('unbekanntes lager', not ok and why == 'unknown_stash')
ok, why = Inv.OpenStash(3, 'rm_sheriff_val')
Check('zu weit weg', not ok and why == 'too_far')
ok, why = Inv.OpenStash(1, 'rm_sheriff_val')
Check('ohne capability verweigert', not ok and why == 'no_capability')
Check('verweigerung auditiert', lastAudit('stash_denied') ~= nil)
caps[1] = { ['law.armory'] = true, ['law.search'] = 2, job = 'sheriff' }
ok, why = Inv.OpenStash(1, 'sheriff_val')
Check('mit capability geoeffnet (ohne praefix angefragt)', ok and why == 'rm_sheriff_val' and lastCall('forceOpen')[4] == 'rm_sheriff_val')
Check('freigabe verbraucht', Inv.Pending[1] == nil)
Check('client-oeffnung rm_ blockiert', clientOpen(1, 'stash', 'rm_sheriff_val') == false)
Check('client-blockade auditiert', lastAudit('stash_client_open_blocked') ~= nil)
Check('fremde ox-lager unberuehrt', clientOpen(1, 'stash', 'evidence-1') == true)
pos[3] = vector3(100.5, 0, 0)
ok = Inv.OpenStash(3, 'rm_public')
Check('oeffentliches lager an zweitem standort', ok == true)
ok, why = Inv.OpenStash(2, 'rm_private')
Check('besitzer-lager je charakter', ok and why == 'rm_private:C2')
ok, why = Inv.OpenStash(1, 'rm_house_c2')
Check('fremdes hauslager verweigert', not ok and why == 'no_permission')
ok = Inv.OpenStash(2, 'rm_house_c2')
Check('eigenes hauslager', ok == true)
Inv.Pending[2] = { kind = 'stash', base = 'rm_public', expires = GetGameTimer() + 3000 }
AdvanceTimer(4000)
Check('abgelaufene freigabe greift nicht', clientOpen(2, 'stash', 'rm_public') == false)
Inv.Pending[2] = { kind = 'stash', base = 'rm_pub', expires = GetGameTimer() + 3000 }
Check('freigabe nur fuer exakte id', clientOpen(2, 'stash', 'rm_public') == false)
Inv.Pending[2] = nil
local limited = false
for _ = 1, 8 do
    local o, w = Inv.OpenStash(3, 'rm_public')
    if not o and w == 'rate_limited' then limited = true end
end
Check('rate-limit', limited)

print('== inventory: verwaltete Lager (Schliessfach/Tresor)')
AdvanceTimer(20000)
local realInvoker = GetInvokingResource
GetInvokingResource = function() return 'rm_banking' end
ok, why = Inv.RegisterStash('bank_box_1', { managed = true, coords = vector3(0, 0, 0), radius = 2.0 })
Check('verwaltetes lager ohne weitere regel erlaubt', ok and why == 'rm_bank_box_1' and Inv.GetStash('rm_bank_box_1').resource == 'rm_banking')
ok, why = Inv.CanAccessStash(1, 'rm_bank_box_1')
Check('verwaltet: allgemeiner zugriff gesperrt', not ok and why == 'managed_stash')
ok, why = Inv.OpenStash(1, 'rm_bank_box_1')
Check('verwaltet: normales oeffnen gesperrt', not ok and why == 'managed_stash')
ok = Inv.OpenStash(1, 'bank_box_1', { managed = true })
Check('verwaltet: eigene ressource oeffnet', ok == true)
ok, why = Inv.OpenStash(3, 'rm_bank_box_1', { managed = true })
Check('verwaltet: abstand trotzdem geprueft', not ok and why == 'too_far')
GetInvokingResource = function() return 'rm_evil' end
ok, why = Inv.OpenStash(2, 'rm_bank_box_1', { managed = true })
Check('verwaltet: fremde ressource abgewiesen', not ok and why == 'no_permission')
ok, why = Inv.OpenStash(2, 'rm_public', { managed = true })
Check('verwaltet-flag auf normalem lager abgewiesen', not ok and why == 'not_managed')
GetInvokingResource = realInvoker
Check('client-oeffnung verwaltetes lager blockiert', clientOpen(1, 'stash', 'rm_bank_box_1') == false)

print('== inventory: Spielerinventare')
AdvanceTimer(20000)
ok, why = Inv.OpenPlayerInventory(2, 1)
Check('durchsuchen ohne capability', not ok and why == 'no_capability')
ok, why = Inv.OpenPlayerInventory(1, 3)
Check('durchsuchen zu weit', not ok and why == 'too_far')
ok, why = Inv.OpenPlayerInventory(1, 1)
Check('selbst durchsuchen', not ok and why == 'self')
ok, why = Inv.OpenPlayerInventory(1, 2, { level = 3 })
Check('stufe ueber recht', not ok and why == 'level_exceeds_limit')
ok = Inv.OpenPlayerInventory(1, 2)
Check('durchsuchen mit law.search', ok == true and lastCall('forceOpen')[2] == 1)
ok, why = Inv.OpenPlayerInventory(2, 1, { policy = 'robbery' })
Check('raub ohne zustand', not ok and why == 'target_not_robbable')
states[1].canSteal = true
ok = Inv.OpenPlayerInventory(2, 1, { policy = 'robbery' })
Check('raub mit canSteal', ok == true)
states[1].canSteal = nil
health[1] = 0
ok = Inv.OpenPlayerInventory(2, 1, { policy = 'robbery' })
Check('raub bei bewusstlosem ziel', ok == true)
health[1] = nil
Check('client-durchsuchung mit capability', clientOpen(1, 'player', 2) == true)
Check('client-durchsuchung ohne recht', clientOpen(2, 'player', 1) == false)
Check('client-durchsuchung auditiert', lastAudit('player_search_blocked') ~= nil)
states[1].canSteal = true
Check('client-raub bei canSteal', clientOpen(2, 'player', 1) == true)
states[1].canSteal = nil
Check('eigenes inventar nie blockiert', clientOpen(2, 'player', 2) == true)
ok = Inv.InspectPlayerInventory(1, 2)
Check('abtasten', ok == true and lastCall('InspectInventory')[3] == 2)
ok, why = Inv.InspectPlayerInventory(2, 1)
Check('abtasten ohne recht', not ok)

print('== inventory: Uebergaben, Beschlagnahme')
local before = #audits
runHooks('swapItems', { source = 1, fromInventory = 1, toInventory = 1, fromType = 'player', toType = 'player', fromSlot = { name = 'bread' }, count = 1 })
Check('verschieben im eigenen inventar ohne audit', #audits == before)
runHooks('swapItems', { source = 1, fromInventory = 1, toInventory = 2, fromType = 'player', toType = 'player', fromSlot = { name = 'bread' }, count = 2, action = 'give' })
Check('uebergabe spieler->spieler auditiert', lastAudit('transfer') and lastAudit('transfer').data.item == 'bread' and lastAudit('transfer').data.count == 2)
runHooks('swapItems', { source = 1, fromInventory = 1, toInventory = 'rm_public', fromType = 'player', toType = 'stash', fromSlot = { name = 'bread' }, count = 1 })
Check('einlagern in rm_-lager auditiert', lastAudit('transfer').data.to == 'rm_public')
Check('beschlagnahme', Inv.ConfiscateInventory(2, 'Haft') == true and lastCall('Confiscate')[2] == 2)
Check('rueckgabe', Inv.ReturnInventory(2) == true)
Check('beschlagnahme unbekannt', Inv.ConfiscateInventory(42) == false)
Check('leeren mit keep', Inv.ClearInventory(2, { 'bread' }) == true and lastCall('Clear')[3][1] == 'bread')
Check('leeren keep ungueltig', Inv.ClearInventory(2, { 'x y' }) == false)

print('== inventory: Satteltaschen & Ladeflaechen')
local ents = { [501] = true }
function NetworkGetEntityFromNetworkId(n) return ents[n] and n or 0 end
function DoesEntityExist(e) return ents[e] == true end
function fake:SetEntityInventoryId(netId, id) call('SetEntityInventoryId', netId, id) return true end
GetInvokingResource = function() return 'rm_stables' end
Check('entity-id: kennung', Inv.EntityInventoryId('saddlebag', 'rmh_12') == 'glovermh_12' and Inv.EntityInventoryId('wagon', 'rmw_3') == 'trunkrmw_3')
Check('entity-id: unbekannte art', Inv.EntityInventoryId('kutsche', 'x') == nil)
Check('entity-id: sonderzeichen', Inv.EntityInventoryId('saddlebag', 'a;b') == nil)
ok, why = Inv.SetEntityInventory(999, 'saddlebag', 'rmh_12', { owner = 'C1' })
Check('entity: unbekannte netz-id', not ok and why == 'invalid_entity')
ok, why = Inv.SetEntityInventory(501, 'saddlebag', 'rmh_12', {})
Check('entity: ohne zugriffsregel', not ok and why == 'no_access_rule')
ok, why = Inv.SetEntityInventory(501, 'saddlebag', 'rmh_12', { owner = 'C1', allowed = { 'C2' }, lawCap = 'law.search' })
Check('entity: gebunden', ok == true and why == 'glovermh_12' and lastCall('SetEntityInventoryId')[3] == 'rmh_12')
caps[3] = nil
Check('entity: besitzer oeffnet', clientOpen(1, 'glovebox', 'glovermh_12') == true)
Check('entity: freigegebener oeffnet', clientOpen(2, 'glovebox', 'glovermh_12') == true)
Check('entity: fremder blockiert', clientOpen(3, 'glovebox', 'glovermh_12') == false and lastAudit('entity_inventory_blocked') ~= nil)
caps[3] = { ['law.search'] = 2 }
Check('entity: gesetz mit durchsuchungsrecht', clientOpen(3, 'glovebox', 'glovermh_12') == true and lastAudit('entity_inventory_law') ~= nil)
caps[3] = { ['law.search'] = 1 }
Check('entity: gesetz mit zu niedriger stufe', clientOpen(3, 'glovebox', 'glovermh_12') == false)
caps[3] = nil
Check('entity: npc-satteltasche frei', clientOpen(3, 'glovebox', 'glovenet77') == true)
Check('entity: andere inventarart unberuehrt', clientOpen(3, 'stash', 'glovermh_12') == true)
ok = Inv.SetEntityGuard('saddlebag', 'rmh_12', { owner = 'C3' })
Check('entity: besitzerwechsel', ok == true and clientOpen(3, 'glovebox', 'glovermh_12') == true and clientOpen(1, 'glovebox', 'glovermh_12') == false)
ok = Inv.SetEntityInventory(501, 'wagon', 'rmw_3', { job = 'sheriff' })
caps[2] = { ['job.storage'] = true, job = 'sheriff' }
Check('entity: wagen fuer job', ok == true and clientOpen(2, 'trunk', 'trunkrmw_3') == true and clientOpen(1, 'trunk', 'trunkrmw_3') == false)
caps[2] = nil
Check('entity: regel entfernen', Inv.SetEntityGuard('wagon', 'rmw_3', false) == true and clientOpen(1, 'trunk', 'trunkrmw_3') == true)
GetInvokingResource = realInvoker
