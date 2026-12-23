--[[
    tools/selfcheck_data.lua
    Erzeugt rm_core_bridge/server/selfcheck_data.lua aus dem Paket selbst:
      - Reihenfolge der rm_-Ressourcen aus docs/server.cfg.example
      - harte Abhaengigkeiten aus den fxmanifest-Dateien
      - weiche Abhaengigkeiten aus den Aufrufen anderer Module (SafeExport, exports, IsStarted, WaitForResource)
      - Bereitschafts-Export (IsReady) und Migrationsdateien (RunMigrations)
      - Items aus ox_inventory/data/items.lua, die das Modul namentlich nennt, und Items mit server.export
      - Abgabearten (TaxKind und feste Arten in ApplyTax/CalcTax/GetTaxRateBp)
    Aufruf (aus dem Repo-Root):  lua5.4 tools/gen_selfcheck_data.lua
    Der Test tests/test_teil10.lua erzeugt den Text erneut und vergleicht ihn mit der Datei.
]]

local M = {}

local RM_DIR = 'resources/[rm]'
local ITEMS = 'resources/[ox]/ox_inventory/data/items.lua'
local CFG = 'docs/server.cfg.example'
M.OUTPUT = RM_DIR .. '/rm_core_bridge/server/selfcheck_data.lua'

local function readAll(path)
    local f = io.open(path, 'r')
    if not f then return nil end
    local s = f:read('a')
    f:close()
    return s
end
M.readAll = readAll

local function listLua(res)
    local out = {}
    for f in io.popen(('find "%s/%s" -name "*.lua" | sort'):format(RM_DIR, res)):lines() do out[#out + 1] = f end
    return out
end

local function sortedKeys(t)
    local k = {}
    for key in pairs(t) do k[#k + 1] = key end
    table.sort(k)
    return k
end

--- Reihenfolge der ensure-Zeilen (nur rm_*)
function M.order()
    local list, seen = {}, {}
    for line in (readAll(CFG) or ''):gmatch('[^\n]+') do
        local name = line:match('^%s*ensure%s+([%w_%-]+)')
        if name and name:sub(1, 3) == 'rm_' and not seen[name] then
            seen[name] = true
            list[#list + 1] = name
        end
    end
    return list
end

--- Alle Items aus items.lua: name -> export ('rm_x.fn' oder false)
function M.items()
    local s = readAll(ITEMS) or ''
    local items = {}
    local pos = 1
    while true do
        local a, b, name = s:find("\n%s*%['([%w_]+)'%]%s*=%s*{", pos)
        if not a then break end
        local nextA = s:find("\n%s*%['[%w_]+'%]%s*=%s*{", b + 1) or #s
        local body = s:sub(b, nextA)
        items[name] = body:match("export%s*=%s*'(rm_[%w_]+%.[%w_]+)'") or false
        pos = b + 1
    end
    return items
end

local function manifestDeps(res)
    local t = readAll(('%s/%s/fxmanifest.lua'):format(RM_DIR, res)) or ''
    local block = t:match('dependencies%s*{(.-)}')
    local deps = {}
    if block then for d in block:gmatch("'([^']+)'") do deps[#deps + 1] = d end end
    return deps
end

local SOFT_PATTERNS = {
    "SafeExport%(%s*'(rm_[%w_]+)'",
    "exports%[%s*'(rm_[%w_]+)'%s*%]",
    "exports%.(rm_[%w_]+)",
    "IsStarted%(%s*'(rm_[%w_]+)'",
    "WaitForResource%(%s*'(rm_[%w_]+)'",
    "GetResourceState%(%s*'(rm_[%w_]+)'",
}

local TAX_PATTERNS = {
    "TaxKind%s*=%s*'([%w_]+)'",
    "'ApplyTax'%s*,%s*[^,]+,%s*[^,]+,%s*'([%w_]+)'",
    "'CalcTax'%s*,%s*[^,]+,%s*[^,]+,%s*'([%w_]+)'",
    "'GetTaxRateBp'%s*,%s*[^,]+,%s*[^,]+,%s*'([%w_]+)'",
}

function M.scan()
    local order = M.order()
    local allItems = M.items()
    local known = {}
    for _, r in ipairs(order) do known[r] = true end
    local out = {}
    for _, res in ipairs(order) do
        local entry = { name = res, needs = manifestDeps(res), soft = {}, ready = false, migrations = {}, items = {}, uses = {}, taxes = {} }
        local hard = { [res] = true, rm_core_bridge = true, rm_job_creator = true }
        for _, d in ipairs(entry.needs) do hard[d] = true end
        local soft, items, taxes = {}, {}, {}
        for _, file in ipairs(listLua(res)) do
            -- Der Selbsttest selbst nennt alle Module und Items; er zaehlt nicht als Bezug der Bridge
            if file:find('/rm_core_bridge/server/selfcheck', 1, true) then goto continue end
            local code = readAll(file) or ''
            local isServer = file:find('/server/', 1, true) ~= nil
            if isServer or file:find('/shared/', 1, true) or file:match('/config%.lua$') then
                for _, p in ipairs(SOFT_PATTERNS) do
                    for dep in code:gmatch(p) do
                        if known[dep] and not hard[dep] then soft[dep] = true end
                    end
                end
            end
            if isServer then
                if code:find("exports%(%s*'IsReady'") or code:find("Export%(%s*'IsReady'") then entry.ready = true end
                local mig = code:match('RM%.RunMigrations%(%s*(%b{})%s*%)')
                if mig and #entry.migrations == 0 then
                    for f in mig:gmatch("'([^']+)'") do entry.migrations[#entry.migrations + 1] = f end
                end
            end
            for _, p in ipairs(TAX_PATTERNS) do
                for k in code:gmatch(p) do taxes[k] = true end
            end
            for lit in code:gmatch("'([%w_]+)'") do
                if allItems[lit] ~= nil and lit ~= 'money' and lit ~= 'gold' then items[lit] = true end
            end
            for lit in code:gmatch('"([%w_]+)"') do
                if allItems[lit] ~= nil and lit ~= 'money' and lit ~= 'gold' then items[lit] = true end
            end
            ::continue::
        end
        -- Items, deren server.export auf dieses Modul zeigt
        for name, exp in pairs(allItems) do
            if exp and exp:match('^([%w_]+)%.') == res then
                entry.uses[name] = exp:match('%.([%w_]+)$')
                items[name] = true
            end
        end
        entry.soft = sortedKeys(soft)
        entry.items = sortedKeys(items)
        entry.taxes = sortedKeys(taxes)
        out[#out + 1] = entry
    end
    return out
end

local function strList(t, indent, perLine)
    if #t == 0 then return '{}' end
    local q = {}
    for _, v in ipairs(t) do q[#q + 1] = ("'%s'"):format(v) end
    if #q <= perLine then return '{ ' .. table.concat(q, ', ') .. ' }' end
    local lines = {}
    for i = 1, #q, perLine do
        lines[#lines + 1] = indent .. '    ' .. table.concat(q, ', ', i, math.min(i + perLine - 1, #q)) .. ','
    end
    return '{\n' .. table.concat(lines, '\n') .. '\n' .. indent .. '}'
end

function M.render()
    local res = M.scan()
    local b = {}
    b[#b + 1] = '-- rm_core_bridge :: server/selfcheck_data.lua'
    b[#b + 1] = '-- AUTOMATISCH ERZEUGT mit: lua5.4 tools/gen_selfcheck_data.lua (aus dem Repo-Root). Nicht von Hand bearbeiten.'
    b[#b + 1] = '-- Paketwissen fuer den Selbsttest (/rmcheck): Startreihenfolge, Abhaengigkeiten, Migrationen, Items, Abgaben.'
    b[#b + 1] = ''
    b[#b + 1] = 'SelfCheckData = {}'
    b[#b + 1] = ''
    b[#b + 1] = 'SelfCheckData.Resources = {'
    for _, e in ipairs(res) do
        b[#b + 1] = ('    {')
        b[#b + 1] = ("        name = '%s', ready = %s,"):format(e.name, tostring(e.ready))
        b[#b + 1] = ('        needs = %s,'):format(strList(e.needs, '        ', 6))
        b[#b + 1] = ('        soft = %s,'):format(strList(e.soft, '        ', 6))
        b[#b + 1] = ('        migrations = %s,'):format(strList(e.migrations, '        ', 4))
        b[#b + 1] = ('        taxes = %s,'):format(strList(e.taxes, '        ', 6))
        b[#b + 1] = ('        items = %s,'):format(strList(e.items, '        ', 5))
        local uses = sortedKeys(e.uses)
        if #uses == 0 then
            b[#b + 1] = '        uses = {},'
        else
            b[#b + 1] = '        uses = {'
            for _, k in ipairs(uses) do b[#b + 1] = ("            %s = '%s',"):format(k, e.uses[k]) end
            b[#b + 1] = '        },'
        end
        b[#b + 1] = '    },'
    end
    b[#b + 1] = '}'
    b[#b + 1] = ''
    return table.concat(b, '\n')
end

return M
