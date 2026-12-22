--[[
    rm_smuggler_tunnels :: shared/logic.lua
    Reine Funktionen (ohne Natives), getestet in tests/test_teil5.lua.
]]
TunnelLogic = {}
local L = TunnelLogic

function L.Int(v)
    v = tonumber(v)
    if not v or v ~= v then return 0 end
    return math.floor(v)
end

local function dist(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end
L.Dist = dist

--- Welcher Eingang liegt in Reichweite? Rueckgabe: 'a'|'b', Gegenseite-Koordinaten | nil
function L.EntranceAt(pos, t, radius)
    if not pos then return nil end
    if dist(pos, t.a) <= radius then return 'a', t.b end
    if dist(pos, t.b) <= radius then return 'b', t.a end
    return nil
end

--- Nutzbar? (Status + Zustand)
function L.Usable(row)
    return (row.status == 'hidden' or row.status == 'discovered') and L.Int(row.condition) > 0
end

--- Zustand nach Durchgang; Rueckgabe: neuer Zustand, neuer Status
function L.Wear(condition, wear, status)
    local c = math.max(0, L.Int(condition) - wear)
    if c == 0 then return 0, 'collapsed' end
    return c, status
end

--- Darf instand gesetzt werden? Rueckgabe: true | false, grund
function L.CanRepair(row, job, now, blockHours)
    if row.owner_job ~= '' and row.owner_job ~= job then return false, 'not_your_tunnel' end
    if row.status == 'sealed' and now < L.Int(row.sealed_at) + blockHours * 3600 then return false, 'sealed_recently' end
    if (row.status == 'hidden' or row.status == 'discovered') and L.Int(row.condition) >= 100 and row.owner_job == job then return false, 'nothing_to_repair' end
    return true
end

--- Fundwahrscheinlichkeit der Tunnelsuche
function L.SearchChance(distance, radius, uses24h, cfg)
    if distance > radius then return 0 end
    local near = (1 - distance / radius) * cfg.DistanceFactor
    return math.min(cfg.MaxChance, cfg.BaseChance + near + L.Int(uses24h) * cfg.HeatFactor)
end

--- Schluessel gueltig? meta = Metadaten des Gegenstands, row = Tunnel
function L.KeyValid(meta, tunnelId, row)
    return type(meta) == 'table' and meta.tunnel == tunnelId and L.Int(meta.gen) == L.Int(row.key_gen) and L.Int(row.key_gen) > 0
end

--- Schmuggelfahrt: Verkaufbar? Rueckgabe: true | false, grund
function L.CanSell(run, now, minMinutes, expireMinutes)
    if not run then return false, 'no_run' end
    if now < L.Int(run.started_at) + minMinutes * 60 then return false, 'too_fast' end
    if now > L.Int(run.started_at) + expireMinutes * 60 then return false, 'run_expired' end
    return true
end
