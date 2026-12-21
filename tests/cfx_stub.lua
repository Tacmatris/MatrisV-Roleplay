-- Minimaler CFX-Stub, um reine Logik (Lib, YAML, Konflikt-Checker, Inventar-Kern) mit Standard-Lua 5.4 zu testen.
-- Aufruf aus dem Repo-Root:  lua5.4 tests/run_all.lua

local resourceName = 'rm_test'
function GetCurrentResourceName() return resourceName end
function SetTestResource(n) resourceName = n end
function IsDuplicityVersion() return true end
local timer = 0
function GetGameTimer() timer = timer + 1 return timer end
function AdvanceTimer(ms) timer = timer + ms end
function Wait() end
function CreateThread(fn) end
function SetTimeout(_, fn) end
function AddEventHandler() end
function RegisterNetEvent() end
function TriggerEvent() end
function TriggerClientEvent() end
function GetPlayerName(id) return id and ('Player' .. id) or nil end
function GetResourceState() return 'stopped' end
function GetPlayers() return {} end
function GetInvokingResource() return nil end
function IsPlayerAceAllowed() return false end
function GetPlayerPed() return 0 end
function vector3(x, y, z) return { x = x, y = y, z = z } end
function vector4(x, y, z, w) return { x = x, y = y, z = z, w = w } end
exports = setmetatable({}, { __index = function() return setmetatable({}, { __index = function() return function() return nil end end }) end, __call = function() end })
promise = { new = function() return { resolve = function() end } end }
Citizen = { Await = function() return {} end }

-- Mini-JSON fuer Tests (nur encode, decode ueber load-Trick fuer einfache Faelle)
json = {}
local function enc(v)
    local t = type(v)
    if t == 'table' then
        if #v > 0 or next(v) == nil then
            local p = {}
            for i = 1, #v do p[i] = enc(v[i]) end
            return '[' .. table.concat(p, ',') .. ']'
        end
        local p = {}
        for k, val in pairs(v) do p[#p + 1] = ('%q'):format(tostring(k)) .. ':' .. enc(val) end
        table.sort(p)
        return '{' .. table.concat(p, ',') .. '}'
    elseif t == 'string' then return ('%q'):format(v)
    elseif t == 'number' or t == 'boolean' then return tostring(v)
    end
    return 'null'
end
json.encode = enc
json.decode = function(s)
    local lua = s:gsub('%[', '{'):gsub('%]', '}'):gsub('"([^"]-)":', '["%1"]='):gsub('null', 'nil')
    local f = load('return ' .. lua)
    return f and f() or nil
end

local passed, failed = 0, 0
function Check(name, cond, info)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        print(('  FAIL: %s %s'):format(name, info and ('(' .. tostring(info) .. ')') or ''))
    end
end
function Summary()
    print(('Ergebnis: %d bestanden, %d fehlgeschlagen'):format(passed, failed))
    return failed == 0
end
