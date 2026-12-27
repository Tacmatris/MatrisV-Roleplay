--[[
    Anticheat-Kompatibilität: Electron Anticheat

    Die Einreise teleportiert, macht den Ped unsichtbar, nutzt Kameras weit weg vom Spieler, spawnt Fahrzeuge
    und NPCs und gibt einen Fallschirm. Damit Electron dafür niemanden bannt, setzt der Server die Module aus
    Config.AntiCheat.Electron.Modules für jeden Spieler in der Einreise aus, bis GraceSeconds nach dem Ende.

    Electron-Exports (laut Doku nur serverseitig und immer auf "ElectronAC"):
        exports["ElectronAC"]:tempWhitelistPlayer(source, module)
        exports["ElectronAC"]:tempUnWhitelistPlayer(source, module)

    Jeder Grund für eine Ausnahme ist ein Lease (Einreise-Sitzung, Fallschirm-Item). Ein Modul bleibt
    ausgesetzt, solange mindestens ein Lease es braucht. Leases vergibt nur der Server, nie der Client.
]]

AntiCheat = {}

local electron = Config.AntiCheat and Config.AntiCheat.Electron or {}
local RESOURCE <const> = electron.Resource or 'ElectronAC'
local TICK <const> = 5000

local Leases = {} -- [src] = { [key] = { modules = { [name] = true }, expires = ms|nil } }
local Active = {} -- [src] = { [module] = true }, bei Electron gerade ausgesetzt
local warned = {}

local function isEnabled()
    return electron.Enabled ~= false
end

local function electronRunning()
    return isEnabled() and GetResourceState(RESOURCE) == 'started'
end

local function toSet(list)
    local set = {}
    if type(list) == 'table' then
        for _, name in ipairs(list) do
            if type(name) == 'string' and name ~= '' then set[name] = true end
        end
    end
    return set
end

local function callElectron(fn, src, module)
    local ok, result = pcall(function()
        return exports[RESOURCE][fn](nil, src, module)
    end)
    if not ok then
        if not warned[fn] then
            warned[fn] = true
            Utils.Warn(('Electron-Export %s(%s, "%s") fehlgeschlagen: %s'):format(fn, src, module, tostring(result)))
        end
        return false
    end
    Utils.Debug('Electron', fn, src, module, result)
    return true
end

-- Gleicht die bei Electron ausgesetzten Module mit den aktuellen Leases ab
local function sync(src)
    local wanted = {}
    local leases = Leases[src]
    if leases then
        for _, lease in pairs(leases) do
            for module in pairs(lease.modules) do wanted[module] = true end
        end
        if not next(leases) then Leases[src] = nil end
    end

    local active = Active[src] or {}
    local running = electronRunning()
    for module in pairs(active) do
        if not wanted[module] then
            if running then callElectron('tempUnWhitelistPlayer', src, module) end
            active[module] = nil
        end
    end
    if running then
        for module in pairs(wanted) do
            if not active[module] and callElectron('tempWhitelistPlayer', src, module) then
                active[module] = true
            end
        end
    end
    Active[src] = next(active) and active or nil
end

---@param seconds number|nil nil = bis Release/Clear
function AntiCheat.Grant(src, key, modules, seconds)
    src = tonumber(src)
    if not src or not isEnabled() then return end
    local set = toSet(modules)
    if not next(set) then return end
    Leases[src] = Leases[src] or {}
    Leases[src][key] = { modules = set, expires = seconds and (GetGameTimer() + seconds * 1000) or nil }
    sync(src)
end

---@param delaySeconds number|nil Nachlaufzeit, danach wird das Lease entfernt
function AntiCheat.Release(src, key, delaySeconds)
    src = tonumber(src)
    local lease = src and Leases[src] and Leases[src][key]
    if not lease then return end
    if delaySeconds and delaySeconds > 0 then
        lease.expires = GetGameTimer() + delaySeconds * 1000
        return
    end
    Leases[src][key] = nil
    sync(src)
end

-- Spieler verlässt den Server: alles sofort zurücksetzen (die Server-ID wird später neu vergeben)
function AntiCheat.Clear(src)
    src = tonumber(src)
    if not src then return end
    Leases[src] = nil
    sync(src)
end

function AntiCheat.SessionStarted(src)
    AntiCheat.Grant(src, 'session', electron.Modules)
end

function AntiCheat.SessionEnded(src)
    AntiCheat.Release(src, 'session', electron.GraceSeconds or 120)
end

-- Abgelaufene Leases entfernen, fehlgeschlagene Aufrufe erneut versuchen
CreateThread(function()
    while true do
        Wait(TICK)
        local now = GetGameTimer()
        for src, leases in pairs(Leases) do
            for key, lease in pairs(leases) do
                if lease.expires and now >= lease.expires then leases[key] = nil end
            end
            sync(src)
        end
        for src in pairs(Active) do
            if not Leases[src] then sync(src) end
        end
    end
end)

---------------------------------------------------------------------------
-- Fallschirm-Item außerhalb der Einreise (ox_inventory-Hook, rein serverseitig)
---------------------------------------------------------------------------

local function registerItemHook()
    local items = electron.Items
    if not isEnabled() or type(items) ~= 'table' or not next(items) then return end
    if GetResourceState('ox_inventory') ~= 'started' then return end

    local filter = {}
    for name in pairs(items) do filter[name] = true end
    local ok, err = pcall(function()
        exports.ox_inventory:registerHook('usingItem', function(payload)
            local item = payload and payload.item
            local modules = item and items[item.name]
            if modules then
                AntiCheat.Grant(payload.source, 'item:' .. item.name, modules, electron.ItemSeconds or 20)
            end
        end, { itemFilter = filter })
    end)
    if not ok then
        Utils.Warn(('ox_inventory-Hook "usingItem" nicht verfügbar (%s). Das Fallschirm-Item wird außerhalb der '
            .. 'Einreise nicht bei Electron freigegeben.'):format(tostring(err)))
    end
end

CreateThread(function()
    local deadline = GetGameTimer() + 60000
    while GetResourceState('ox_inventory') ~= 'started' and GetGameTimer() < deadline do Wait(1000) end
    registerItemHook()
end)

AddEventHandler('onResourceStart', function(resource)
    if resource == 'ox_inventory' then
        SetTimeout(2000, registerItemHook) -- Hooks gehen beim Neustart von ox_inventory verloren
    elseif resource == RESOURCE then
        Active = {} -- Electron vergisst beim Neustart alle temporären Ausnahmen
        SetTimeout(2000, function()
            for src in pairs(Leases) do sync(src) end
        end)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for src in pairs(Active) do
        Leases[src] = nil
        sync(src)
    end
end)

CreateThread(function()
    Wait(3000)
    if isEnabled() and GetResourceState(RESOURCE) == 'started' then
        print(('^2[custom_einreise]^7 Electron Anticheat erkannt: %d Module werden während der Einreise ausgesetzt.')
            :format(#(electron.Modules or {})))
    end
end)
