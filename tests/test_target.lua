-- Tests: ox_target (RedM) shared/logic.lua (Zonen-Geometrie, Optionen, Gruppen, Items)
dofile('resources/[ox]/ox_target/shared/logic.lua')
local L = TargetLogic

print('== target: Zonen')
local sphere = L.MakeZone('sphere', { coords = { x = 10, y = 10, z = 5 }, radius = 2 })
Check('kugel innen', L.ZoneContains(sphere, { x = 11, y = 10, z = 5 }))
Check('kugel rand', L.ZoneContains(sphere, { x = 12, y = 10, z = 5 }))
Check('kugel aussen', not L.ZoneContains(sphere, { x = 12.1, y = 10, z = 5 }))
Check('kugel ohne coords', L.MakeZone('sphere', {}) == nil)

local box = L.MakeZone('box', { coords = { 0, 0, 0 }, size = { 4, 2, 2 }, rotation = 0 })
Check('box innen', L.ZoneContains(box, { x = 1.9, y = 0.9, z = 0.9 }))
Check('box aussen x', not L.ZoneContains(box, { x = 2.1, y = 0, z = 0 }))
Check('box aussen z', not L.ZoneContains(box, { x = 0, y = 0, z = 1.1 }))

local rbox = L.MakeZone('box', { coords = { x = 0, y = 0, z = 0 }, size = { x = 4, y = 2, z = 2 }, rotation = 90 })
Check('box 90 grad gedreht innen', L.ZoneContains(rbox, { x = 0, y = 1.9, z = 0 }))
Check('box 90 grad gedreht aussen', not L.ZoneContains(rbox, { x = 1.9, y = 0, z = 0 }))
local r45 = L.MakeZone('box', { coords = { x = 0, y = 0, z = 0 }, size = { x = 4, y = 0.5, z = 2 }, rotation = 45 })
Check('box 45 grad diagonal innen', L.ZoneContains(r45, { x = 1.2, y = 1.2, z = 0 }))
Check('box 45 grad gegendiagonal aussen', not L.ZoneContains(r45, { x = 1.2, y = -1.2, z = 0 }))

local poly = L.MakeZone('poly', { points = { { 0, 0, 10 }, { 10, 0, 10 }, { 10, 10, 10 }, { 0, 10, 10 } }, thickness = 4 })
Check('poly innen', L.ZoneContains(poly, { x = 5, y = 5, z = 11 }))
Check('poly zu hoch', not L.ZoneContains(poly, { x = 5, y = 5, z = 12.5 }))
Check('poly aussen', not L.ZoneContains(poly, { x = 11, y = 5, z = 10 }))
local lpoly = L.MakeZone('poly', { points = { { 0, 0, 0 }, { 10, 0, 0 }, { 10, 2, 0 }, { 2, 2, 0 }, { 2, 10, 0 }, { 0, 10, 0 } } })
Check('L-poly Schenkel innen', L.ZoneContains(lpoly, { x = 1, y = 8, z = 0 }))
Check('L-poly Aussparung aussen', not L.ZoneContains(lpoly, { x = 6, y = 6, z = 0 }))
Check('poly zu wenig punkte', L.MakeZone('poly', { points = { { 0, 0, 0 }, { 1, 1, 0 } } }) == nil)
Check('unbekannter typ', L.MakeZone('cone', { coords = { 0, 0, 0 } }) == nil)
Check('poly zentrum', math.abs(poly.coords.x - 5) < 1e-9 and math.abs(poly.coords.y - 5) < 1e-9)

print('== target: Optionen')
local single = L.NormalizeOptions({ label = 'A', onSelect = function() end }, 'resA')
Check('einzelne option wird liste', #single == 1 and single[1].resource == 'resA')
local multi = L.NormalizeOptions({ { label = 'A', name = 'a' }, { label = 'B', name = 'b' }, { foo = 1 }, 'x' }, 'resB')
Check('liste filtert ungueltige', #multi == 2)
Check('keine options', #L.NormalizeOptions(nil, 'r') == 0)
Check('menue-option ohne label erlaubt', #L.NormalizeOptions({ { openMenu = 'sub' } }, 'r') == 1)

local list = {
    { name = 'a', resource = 'r1' }, { name = 'b', resource = 'r1' },
    { name = 'c', resource = 'r2' }, { resource = 'r2' },
}
L.RemoveByName(list, 'b')
Check('remove per name', #list == 3 and list[2].name == 'c')
L.RemoveByName(list, { 'a', 'zz' })
Check('remove per namensliste', #list == 2 and list[1].name == 'c')
L.RemoveByName(list, nil, 'r2')
Check('remove alle einer ressource', #list == 0)
local list2 = { { resource = 'x' }, { resource = 'y' }, { resource = 'x' } }
L.RemoveByResource(list2, 'x')
Check('ressourcen-cleanup', #list2 == 1 and list2[1].resource == 'y')

print('== target: Gruppen')
local mine = { sheriff = 2, doctor = 0 }
Check('gruppe nil', L.HasGroup(nil, mine))
Check('gruppe string', L.HasGroup('sheriff', mine))
Check('gruppe string fehlt', not L.HasGroup('marshal', mine))
Check('gruppe liste', L.HasGroup({ 'marshal', 'doctor' }, mine))
Check('gruppe liste fehlt', not L.HasGroup({ 'marshal', 'pinkerton' }, mine))
Check('gruppe rang ok', L.HasGroup({ sheriff = 2 }, mine))
Check('gruppe rang zu niedrig', not L.HasGroup({ sheriff = 3 }, mine))
Check('gruppe rang 0', L.HasGroup({ doctor = 0 }, mine))
Check('gruppe ohne eigene', not L.HasGroup('sheriff', {}))
Check('gruppe falscher typ', not L.HasGroup(5, mine))

print('== target: Items')
local inv = { rope = 2, lockpick = 1, water = 0 }
local count = function(n) return inv[n] or 0 end
Check('items nil', L.HasItems(nil, false, count))
Check('item string', L.HasItems('rope', false, count))
Check('item string fehlt', not L.HasItems('water', false, count))
Check('items liste alle', L.HasItems({ 'rope', 'lockpick' }, false, count))
Check('items liste eins fehlt', not L.HasItems({ 'rope', 'water' }, false, count))
Check('items liste any', L.HasItems({ 'water', 'lockpick' }, true, count))
Check('items liste any keins', not L.HasItems({ 'water', 'gold' }, true, count))
Check('items mengen ok', L.HasItems({ rope = 2 }, false, count))
Check('items mengen zu wenig', not L.HasItems({ rope = 3 }, false, count))
Check('items mengen any', L.HasItems({ rope = 5, lockpick = 1 }, true, count))
Check('items ohne zaehler', not L.HasItems('rope', false, nil))

print('== target: Menues und Auswahl-Daten')
local opts = { { label = 'A' }, { label = 'B', openMenu = 'sub' }, { label = 'C', menuName = 'sub' } }
Check('root-menue', #L.FilterMenu(opts, nil) == 2)
Check('untermenue', #L.FilterMenu(opts, 'sub') == 1 and L.FilterMenu(opts, 'sub')[1].label == 'C')
local fref = setmetatable({ __cfx_functionReference = 'abc' }, { __call = function() end })
local sd = L.SelectionData({ label = 'X', name = 'x', onSelect = function() end, canInteract = fref, resource = 'r' },
    { entity = 42, coords = { x = 1, y = 2, z = 3 }, distance = 1.5 })
Check('auswahl ohne funktionen', sd.onSelect == nil and sd.canInteract == nil and sd.resource == nil)
Check('auswahl mit kontext', sd.entity == 42 and sd.distance == 1.5 and sd.name == 'x')
