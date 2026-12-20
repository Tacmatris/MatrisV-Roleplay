--[[
    rm_core_bridge :: server/services.lua
    Framework-neutrale Dienste fuer Fachmodule:
      * IsDead / Revive / Heal  (Leben & Tod; Framework-Event oder Bridge-Fallback)
      * Dispatch                (Einsatzmeldung mit temporaerem Karten-Blip an Spieler oder Dienst-Gruppen)
      * GetCityAt               (Koordinate -> Stadtkasse ueber die Zonen des Job-Creators)
    Alle Funktionen sind nur serverseitig aufrufbar (Exports), Clients erhalten ausschliesslich Ergebnisse.
]]

local SCFG = Config.Services

---------------------------------------------------------------------------
-- Leben & Tod
---------------------------------------------------------------------------
function Bridge.IsDead(src)
    src = tonumber(src)
    if not src or not GetPlayerName(src) then return false end
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 and GetEntityHealth(ped) <= 0 then return true end
    local st = Player(src).state
    if st.rm_dead == true then return true end
    for _, k in ipairs(SCFG.DeadStateKeys) do
        if st[k] == true then return true end
    end
    return false
end

--- Wiederbelebt einen Spieler. opts: { reason = 'doctor_revive' }
function Bridge.Revive(src, opts)
    src = tonumber(src)
    if not src or not Bridge.Players[src] then return false, 'not_loaded' end
    opts = type(opts) == 'table' and opts or {}
    local handled = false
    if Bridge.Adapter and Bridge.Adapter.revive then handled = Bridge.Adapter.revive(src) == true end
    if not handled then
        local ev = SCFG.ReviveEvent[Bridge.AdapterName]
        if ev then
            TriggerClientEvent(ev, src)
        else
            TriggerClientEvent('rm_core_bridge:revive', src, { health = SCFG.ReviveHealth })
        end
    end
    Bridge.SetPlayerState(src, 'rm_dead', false)
    Bridge.Audit(src, 'services', 'revive', { by = Bridge.InvokingResource(), reason = RM.V.Text(opts.reason, 64) }, 1)
    TriggerEvent('rm:playerRevived', src, Bridge.InvokingResource())
    return true
end

--- Heilt einen lebenden Spieler. amount = Lebenspunkte (1..1000) oder nil = voll.
function Bridge.Heal(src, amount, opts)
    src = tonumber(src)
    if not src or not Bridge.Players[src] then return false, 'not_loaded' end
    if Bridge.IsDead(src) then return false, 'target_dead' end
    opts = type(opts) == 'table' and opts or {}
    if amount ~= nil then
        amount = RM.V.Int(amount, 1, 1000)
        if not amount then return false, 'invalid_amount' end
    end
    local handled = false
    if Bridge.Adapter and Bridge.Adapter.heal then handled = Bridge.Adapter.heal(src, amount) == true end
    if not handled then
        local ev = SCFG.HealEvent[Bridge.AdapterName]
        if ev and amount == nil then
            TriggerClientEvent(ev, src)
        else
            TriggerClientEvent('rm_core_bridge:heal', src, { amount = amount, core = opts.core == true })
        end
    end
    Bridge.Audit(src, 'services', 'heal', { by = Bridge.InvokingResource(), amount = amount or 'full' }, 0)
    return true
end

---------------------------------------------------------------------------
-- Einsatzmeldungen
---------------------------------------------------------------------------
--- recipients: Liste von Server-IDs ODER Job-/Fraktions-Schluessel (Dienst-Spieler laut rm_job_creator)
--- alert: { title, message, coords, sprite, duration }
--- Rueckgabe: Anzahl Empfaenger
function Bridge.Dispatch(recipients, alert)
    if type(alert) ~= 'table' then return 0 end
    local D = SCFG.Dispatch
    local list, seen = {}, {}
    local function add(id)
        id = tonumber(id)
        if id and not seen[id] and GetPlayerName(id) and #list < D.MaxRecipients then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    if type(recipients) == 'string' then
        for _, p in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, recipients) or {}) do add(p.source) end
    elseif type(recipients) == 'table' then
        for _, r in ipairs(recipients) do
            if type(r) == 'string' and not tonumber(r) then
                for _, p in ipairs(RM.SafeExport('rm_job_creator', 'GetOnDutyPlayers', {}, r) or {}) do add(p.source) end
            else
                add(r)
            end
        end
    end
    if #list == 0 then return 0 end
    local c = alert.coords and RM.V.Vec3(alert.coords)
    local payload = {
        title = RM.V.Text(alert.title, 64) or 'Meldung',
        message = RM.V.Text(alert.message, 240) or '',
        coords = c and { x = c.x, y = c.y, z = c.z } or nil,
        sprite = RM.V.Str(alert.sprite, 64, '^[%w_]+$') or D.DefaultSprite,
        duration = RM.V.Int(alert.duration, 5000, D.MaxDuration) or D.DefaultDuration,
    }
    for _, id in ipairs(list) do TriggerClientEvent('rm_core_bridge:dispatch', id, payload) end
    return #list
end

---------------------------------------------------------------------------
-- Stadt-Zuordnung
---------------------------------------------------------------------------
local cityOrder
local function cities()
    if not cityOrder then
        cityOrder = {}
        for key in pairs(Config.Treasury.Cities) do
            if key ~= 'state' then cityOrder[#cityOrder + 1] = key end
        end
        table.sort(cityOrder)
    end
    return cityOrder
end

--- Liefert den Stadtkassen-Schluessel fuer eine Koordinate (Zonen gleichen Namens im Job-Creator), sonst 'state'.
function Bridge.GetCityAt(coords)
    local c = RM.V.Vec3(coords)
    if not c or not RM.IsStarted('rm_job_creator') then return 'state' end
    for _, key in ipairs(cities()) do
        if Bridge.Treasury[key] and RM.SafeExport('rm_job_creator', 'ZoneContains', false, key, c) then return key end
    end
    return 'state'
end

Bridge.Export('IsDead', Bridge.IsDead)
Bridge.Export('Revive', Bridge.Revive)
Bridge.Export('Heal', Bridge.Heal)
Bridge.Export('Dispatch', Bridge.Dispatch)
Bridge.Export('GetCityAt', Bridge.GetCityAt)
Bridge.Export('GetPlayerCity', function(src) return Bridge.GetCityAt(RM.GetCoords(tonumber(src))) end)
