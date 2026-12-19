--[[
    rm_core_bridge :: server/core.lua
    Globale Bridge-Tabellen + Export-Registrierung.
]]

Bridge = {
    Ready = false,
    Adapter = nil,
    AdapterName = 'none',
    Players = {},       -- [src] = { source, cid, identifier, license, firstname, lastname, name, loadedAt, sessionStart }
    CidToSrc = {},      -- [cid] = src
    CharMeta = {},      -- [cid] = { key = value }
    StateShadow = {},   -- [src] = { key = value } (Server-autoritative State-Bag-Werte)
}

Adapters = {}

-- Lokale API-Tabelle: wird von lib/server.lua (RM.Bridge) innerhalb dieser Ressource direkt genutzt
BridgeAPI = {}

function Bridge.Export(name, fn)
    BridgeAPI[name] = fn
    exports(name, fn)
end

function Bridge.InvokingResource()
    return GetInvokingResource() or RM.Resource
end

function Bridge.GetLicense(src)
    local lic = GetPlayerIdentifierByType and GetPlayerIdentifierByType(src, 'license')
    if lic and lic ~= '' then return lic end
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        if id:sub(1, 8) == 'license:' then return id end
    end
    return nil
end

--- Setzt einen server-autoritativen, replizierten State-Bag-Wert (wird gegen Client-Manipulation ueberwacht).
function Bridge.SetPlayerState(src, key, value)
    if type(key) ~= 'string' or key:sub(1, 3) ~= 'rm_' then return false end
    if not GetPlayerName(src) then return false end
    local shadow = Bridge.StateShadow[src]
    if not shadow then shadow = {} Bridge.StateShadow[src] = shadow end
    local enc = RM.CanonicalJSON(value)
    if shadow[key] and shadow[key].enc == enc then return true end -- nur bei Aenderung syncen
    shadow[key] = { value = value, enc = enc }
    Player(src).state:set(key, value, true)
    return true
end
