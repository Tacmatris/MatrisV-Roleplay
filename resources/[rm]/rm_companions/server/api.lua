--[[
    rm_companions :: server/api.lua
    Exporte fuer andere Module (rm_vet_breeding, rm_law, ...). Alle Werte kommen aus der Datenbank bzw. dem
    Server-Register der ausgefuehrten Hunde - nie aus dem Client-State.
]]

local V, C, L = Companions, Config, CompanionLogic

exports('IsReady', function() return V.Ready == true end)

--- Hund nach ID (oeffentliche Sicht) | nil
exports('GetCompanion', function(id)
    if not V.Ready then return nil end
    local d = V.GetDog(id)
    return d and V.Public(d) or nil
end)

--- Ausgefuehrter Hund zu einer Netz-ID (nur Server-Register) | nil
exports('GetCompanionByNet', function(netId)
    if not V.Ready then return nil end
    netId = math.tointeger(tonumber(netId))
    if not netId then return nil end
    for id, o in pairs(V.Out) do
        if o.netId == netId then
            local d = V.GetDog(id)
            return d and V.Public(d) or nil
        end
    end
    return nil
end)

exports('GetCompanionsOf', function(cid)
    if not V.Ready or not V.ValidCid(cid) then return {} end
    local out, now = {}, os.time()
    for _, d in ipairs(V.DogsOf(cid)) do out[#out + 1] = V.Public(d, now) end
    return out
end)

exports('CountCompanions', function(cid)
    if not V.Ready or not V.ValidCid(cid) then return 0 end
    return V.CountDogs(cid)
end)

--- Leiden hinzufuegen (nicht 'knocked_out' - das entsteht nur durch den Server-Zustand)
exports('AddAilment', function(id, ailment)
    if not V.Ready or type(ailment) ~= 'string' or ailment == 'knocked_out' then return false end
    id = math.tointeger(tonumber(id))
    return id and V.AddAilment(id, ailment) or false
end)

--- Leiden entfernen (Behandlung). knocked_out: draussen -> Wiederbeleben; im Zwinger verletzt -> wieder gesund.
--- Rueckgabe: true | false, Grund
exports('RemoveAilment', function(id, ailment, bySrc)
    if not V.Ready then return false, 'not_ready' end
    id = math.tointeger(tonumber(id))
    if not id or type(ailment) ~= 'string' then return false, 'invalid_input' end
    return RM.WithLock('companions:d:' .. id, function()
        local d = V.GetDog(id)
        if not d then return false, 'no_animal' end
        if not L.HasAilment(d.ailments, ailment) then return false, 'no_ailment' end
        if ailment == 'knocked_out' then
            local o = V.Out[id]
            if o and o.downed then
                return V.ReviveDog(id, bySrc, 'vet')
            end
            local rest = {}
            for _, a in ipairs(d.ailments) do if a ~= 'knocked_out' then rest[#rest + 1] = a end end
            if d.status == 'injured' then
                local n = MySQL.update.await("UPDATE rm_companions SET status = 'kennel', injured_at = 0, ailments = ? WHERE id = ? AND status = 'injured'",
                    { json.encode(rest), id })
                if (n or 0) ~= 1 then return false, 'treat_failed' end
                return true
            end
            V.SetAilments(id, rest)
            return true
        end
        local rest = {}
        for _, a in ipairs(d.ailments) do if a ~= ailment then rest[#rest + 1] = a end end
        V.SetAilments(id, rest)
        return true
    end)
end)

--- Ist die Entitaet ein Spuerhund? Rueckgabe: Job | nil
exports('IsK9', function(netId)
    netId = math.tointeger(tonumber(netId))
    local k = netId and V.K9[netId]
    return k and k.job or nil
end)
