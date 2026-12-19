--[[
    rm_core_bridge :: server/audit.lua
    Zentrales Audit-Log (gepuffert). Schwere: 0 = Info, 1 = Auffaellig, 2 = Sicherheitsrelevant, 3 = Kritisch
]]

local AuditWriter

local function ensureWriter()
    if not AuditWriter then
        AuditWriter = RM.CreateBatchWriter('rm_audit_log',
            { 'cid', 'identifier', 'resource', 'category', 'action', 'data', 'severity' },
            Config.Audit.FlushIntervalMs, 250)
    end
    return AuditWriter
end

function Bridge.Audit(src, category, action, data, severity)
    severity = RM.V.Int(severity, 0, 3) or 0
    local cid, identifier = '', ''
    src = tonumber(src)
    if src and src > 0 then
        local p = Bridge.Players[src]
        if p then cid, identifier = p.cid, p.identifier
        else identifier = Bridge.GetLicense(src) or '' end
    end
    local resource = Bridge.InvokingResource()
    category = tostring(category or 'general'):sub(1, 32)
    action = tostring(action or 'unknown'):sub(1, 64)
    local encoded = data ~= nil and RM.JsonEncode(data) or ''
    ensureWriter().Push({ cid, identifier, resource, category, action, encoded, severity })
    if severity >= Config.Audit.ConsoleSeverity then
        RM.Log('AUDIT', '[%s/%s] src=%s cid=%s res=%s %s', category, action, tostring(src), cid, resource, encoded)
    end
end

Bridge.Export('Audit', function(src, category, action, data, severity)
    Bridge.Audit(src, category, action, data, severity)
end)

CreateThread(function()
    ensureWriter()
end)
