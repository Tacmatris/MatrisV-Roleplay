-- Wo ist?: Tablet orten, Ton abspielen, aus der Ferne sperren oder löschen
-- state: ok, locked (gesperrt), wiped (gelöscht), off (Ortung mit dem Hacker-Tool abgeschaltet)
Tracking = {}
local HACK = Config.HackItem == nil and 'tablet_hack' or Config.HackItem

local function row(serial) return MySQL.single.await('SELECT * FROM matrisv_tablet_tracking WHERE serial = ?', { serial }) end
function Tracking.state(serial) local r = row(serial) return r and r.state or 'ok' end

local function save(serial, x, y, state)
    MySQL.query.await([[INSERT INTO matrisv_tablet_tracking (serial, x, y, seen, state) VALUES (?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE x = VALUES(x), y = VALUES(y), seen = VALUES(seen), state = VALUES(state)]], { serial, x, y, Util.now(), state })
end

-- Wer das Tablet öffnet, hinterlässt seinen Standort
function Tracking.opened(source, serial, isOwner)
    local state = Tracking.state(serial)
    if isOwner then state = 'ok' end -- in der Hand des Besitzers ist wieder alles frei
    if state == 'off' then return end
    local x, y = Lib.pos(source)
    save(serial, x, y, state)
end

-- Spieler, der das Tablet gerade trägt. Mit ox_inventory zählt das Item, sonst der Besitzer.
local function holder(serial, owner)
    if Config.Item and GetResourceState('ox_inventory') == 'started' then
        for _, x in pairs(Lib.players()) do
            for _, s in pairs(exports.ox_inventory:GetSlotsWithItem(x.source, Config.Item) or {}) do
                if s.metadata and s.metadata.serial == serial then return x end
            end
        end
        return nil
    end
    return Lib.online(owner)
end

Router.provide('devices', function(owner, ctx)
    local d = Device.forOwner(owner)
    local r, x = row(d.serial), holder(d.serial, owner)
    local state = r and r.state or 'ok'
    local out = { id = d.serial, name = 'Mein Tablet', serial = d.serial, battery = d.battery, status = state, x = r and r.x or 0, y = r and r.y or 0, seen = r and r.seen or Util.now(), on = false }
    if x and state ~= 'off' and d.battery > 0 then
        out.x, out.y = Lib.pos(x.source)
        out.on, out.seen, out.here = true, Util.now(), x.source == ctx.source or nil
        save(d.serial, out.x, out.y, state)
    end
    return { out }
end)

local function act(ctx)
    local d = Device.forOwner(ctx.owner)
    if Util.limited(ctx.source, 'track', 6, 30) then return nil, 'Warte einen Moment.' end
    if Tracking.state(d.serial) == 'off' then return nil, 'Das Tablet antwortet nicht. Die Ortung wurde manipuliert.' end
    return d, holder(d.serial, ctx.owner)
end

Router.register('device:ping', { ownerOnly = true }, function(ctx)
    local d, x = act(ctx)
    if not d then return Util.fail(x) end
    if not x then return Util.fail('Das Tablet ist gerade nicht erreichbar.') end
    TriggerClientEvent('matrisv_tablet:ping', x.source)
end)

for action, state in pairs({ lock = 'locked', wipe = 'wiped' }) do
    Router.register('device:' .. action, { ownerOnly = true }, function(ctx)
        local d, x = act(ctx)
        if not d then return Util.fail(x) end
        local r = row(d.serial)
        save(d.serial, r and r.x or 0, r and r.y or 0, state)
        -- Wer es gerade offen hat, fliegt raus
        for source, ses in pairs(Device.sessions) do
            if ses.serial == d.serial and source ~= ctx.source then ses.unlocked = false TriggerClientEvent('matrisv_tablet:close', source) end
        end
        return { data = Router.collect(ctx, { devices = true }) }
    end)
end

if HACK then
    ESX.RegisterUsableItem(HACK, function(source)
        local x = ESX.GetPlayerFromId(source)
        if not x or GetResourceState('ox_inventory') ~= 'started' then return end
        local own = Device.forOwner(x.identifier).serial
        for _, s in pairs(exports.ox_inventory:GetSlotsWithItem(source, Config.Item) or {}) do
            local serial = s.metadata and s.metadata.serial
            if serial and serial ~= own and Tracking.state(serial) ~= 'off' then
                local r = row(serial)
                save(serial, r and r.x or 0, r and r.y or 0, 'off')
                x.removeInventoryItem(HACK, 1)
                return x.showNotification(('Die Ortung von %s ist abgeschaltet.'):format(serial))
            end
        end
        x.showNotification('Du hast kein fremdes Tablet dabei, das noch geortet wird.')
    end)
end
