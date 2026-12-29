-- Brücke zum Framework. Nur diese Datei kennt ESX, QBCore und Qbox.
-- Der Server kennt den Job und schreibt ihn in den State Bag "ms_firejob" des Spielers. Der Client liest nur diesen, damit es
-- eine einzige Quelle gibt und der Client nichts über das Framework wissen muss.
Bridge = {}

if not IsDuplicityVersion() then
    -- ------------------------------------------------------------------ Client
    local EMPTY = {}
    function Bridge.role() return LocalPlayer.state.ms_firejob or EMPTY end
    function Bridge.isFire() return Bridge.role().fire == true end
    function Bridge.isMedic() return Bridge.role().medic == true end
    function Bridge.isForensic() return Bridge.role().forensic == true end
    function Bridge.grade() return Bridge.role().grade or 0 end
    return
end

-- ---------------------------------------------------------------------- Server
local function running(name)
    local state = GetResourceState(name)
    return state == 'started' or state == 'starting'
end

local function detect()
    if Config.Framework ~= 'auto' then return Config.Framework end
    if running('qbx_core') then return 'qbx' end
    if running('es_extended') then return 'esx' end
    if running('qb-core') then return 'qb' end
    return 'standalone'
end

Bridge.framework = detect()
local fw = Bridge.framework
local ESX = fw == 'esx' and exports.es_extended:getSharedObject() or nil
local QB = fw == 'qb' and exports['qb-core']:GetCoreObject() or nil

local adapters = {}

adapters.esx = {
    player = function(source)
        local x = ESX.GetPlayerFromId(source)
        if not x or not x.job then return nil end
        return {
            identifier = x.identifier, name = x.getName(),
            job = { name = x.job.name, label = x.job.label, grade = tonumber(x.job.grade) or 0, duty = x.job.onDuty ~= false },
        }
    end,
    money = function(source, account, amount, reason)
        local x = ESX.GetPlayerFromId(source)
        if x then x.addAccountMoney(account == 'cash' and 'money' or 'bank', amount, reason) end
    end,
    usable = function(item, cb)
        ESX.RegisterUsableItem(item, function(source, _, data) cb(source, type(data) == 'table' and data.slot or nil) end)
    end,
    -- Chef-Rang oder höchster Rang des Jobs
    boss = function(source)
        local job = ESX.GetPlayerFromId(source).job
        if Util.has(Config.Fleet.bossGrades, job.grade_name) then return true end
        local own, highest = (ESX.GetJobs() or {})[job.name], nil
        for _, row in pairs(own and own.grades or {}) do highest = math.max(highest or 0, tonumber(row.grade) or 0) end
        return highest ~= nil and (tonumber(job.grade) or 0) >= highest
    end,
    events = { 'esx:setJob', 'esx:playerLoaded' },
}

local function qbPlayer(source)
    if fw == 'qbx' then return exports.qbx_core:GetPlayer(source) end
    return QB.Functions.GetPlayer(source)
end

adapters.qb = {
    player = function(source)
        local p = qbPlayer(source)
        local d = p and p.PlayerData
        if not d or not d.job then return nil end
        return {
            identifier = d.citizenid, name = ('%s %s'):format(d.charinfo.firstname, d.charinfo.lastname),
            job = { name = d.job.name, label = d.job.label, grade = d.job.grade and tonumber(d.job.grade.level) or 0, duty = d.job.onduty ~= false },
        }
    end,
    money = function(source, account, amount, reason)
        local p = qbPlayer(source)
        if p then p.Functions.AddMoney(account, amount, reason) end
    end,
    usable = function(item, cb)
        local register = fw == 'qbx' and function(...) exports.qbx_core:CreateUseableItem(...) end or QB.Functions.CreateUseableItem
        register(item, function(source, data) cb(source, type(data) == 'table' and data.slot or nil) end)
    end,
    boss = function(source) return qbPlayer(source).PlayerData.job.isboss == true end,
    events = { 'QBCore:Server:OnJobUpdate', 'QBCore:Server:SetDuty' },
}
adapters.qbx = adapters.qb

adapters.standalone = {
    player = function(source)
        local name = GetPlayerName(source)
        if not name then return nil end
        local job = { name = 'none', label = 'Zivil', grade = 0, duty = true }
        for _, jobs in ipairs({ Config.FireJobs, Config.MedicalJobs, Config.ForensicJobs }) do
            for candidate in pairs(jobs) do
                if job.name == 'none' and IsPlayerAceAllowed(source, 'ms_firejob.' .. candidate) then
                    job = { name = candidate, label = candidate, grade = 99, duty = true }
                end
            end
        end
        return { identifier = GetPlayerIdentifierByType(source, 'license') or name, name = name, job = job }
    end,
    money = function() end,
    boss = function(source) return IsPlayerAceAllowed(source, 'ms_firejob.boss') end,
    usable = function() end,   -- ohne Framework läuft alles über den Export in der items.lua
    events = {},
}

local adapter = adapters[fw]
if not adapter then error(('[ms_firejob] Unbekanntes Framework "%s" in der config.lua'):format(fw)) end

-- Spieler als { identifier, name, job = { name, label, grade, duty } }, nil solange der Charakter nicht geladen ist
function Bridge.player(source)
    local ok, player = pcall(adapter.player, tonumber(source))
    return ok and player or nil
end

function Bridge.name(source)
    local player = Bridge.player(source)
    return player and player.name or GetPlayerName(source) or 'Unbekannt'
end

-- Hat der Spieler einen dieser Jobs (und ist im Dienst)?
function Bridge.hasJob(source, jobs)
    local player = Bridge.player(source)
    if not player or (Config.RequireDuty and not player.job.duty) then return false end
    return Util.jobAllowed(jobs, player.job)
end

-- Darf Fahrzeuge kaufen und verkaufen und alle Einsatzberichte bearbeiten
function Bridge.isBoss(source)
    local player = Bridge.player(source)
    if not player then return false end
    local min = Config.Fleet.buyers[player.job.name]
    if min then return player.job.grade >= min end
    local ok, boss = pcall(adapter.boss, source)
    return ok and boss == true
end

function Bridge.addMoney(source, account, amount, reason)
    if amount <= 0 then return end
    local ok, err = pcall(adapter.money, source, account, amount, reason)
    if not ok then print(('^1[ms_firejob] Auszahlung an %s fehlgeschlagen: %s^0'):format(source, err)) end
end

function Bridge.registerUsable(item, cb)
    local ok, err = pcall(adapter.usable, item, cb)
    if not ok then print(('^3[ms_firejob] Item %s konnte nicht registriert werden: %s^0'):format(item, err)) end
end

-- ---------------------------------------------------------------------------
-- Rolle in den State Bag schreiben
-- ---------------------------------------------------------------------------
local roles, groups = {}, {}

function Bridge.refresh(source)
    source = tonumber(source)
    if not source or not GetPlayerName(source) then return end
    local player = Bridge.player(source)
    local onDuty = player and (not Config.RequireDuty or player.job.duty)
    local role = {
        fire = onDuty and Util.jobAllowed(Config.FireJobs, player.job) or false,
        medic = onDuty and Util.jobAllowed(Config.MedicalJobs, player.job) or false,
        forensic = onDuty and Util.jobAllowed(Config.ForensicJobs, player.job) or false,
        grade = player and player.job.grade or 0,
        group = groups[source] or Config.Alarm.defaultGroup,
    }
    local old = roles[source]
    if old and old.fire == role.fire and old.medic == role.medic and old.forensic == role.forensic and old.grade == role.grade and old.group == role.group then return end
    roles[source] = role
    Player(source).state:set('ms_firejob', role, true)
    if old and old.medic and not role.medic or old and old.fire and not role.fire then TriggerEvent('ms_firejob:offDuty', source) end
end

function Bridge.setGroup(source, group)
    groups[source] = group
    Bridge.refresh(source)
end

function Bridge.group(source) return groups[source] or Config.Alarm.defaultGroup end

-- Alle Feuerwehrleute im Dienst, mit group nur dieser Löschzug
function Bridge.firefighters(group)
    local list = {}
    for source, role in pairs(roles) do
        if role.fire and (not group or role.group == group) then list[#list + 1] = source end
    end
    return list
end

for _, event in ipairs(adapter.events) do
    AddEventHandler(event, function(first)
        local source = type(first) == 'number' and first or source
        SetTimeout(200, function() Bridge.refresh(source) end)
    end)
end

-- Fängt alles ab, was kein Event meldet (Charakterwechsel, fremde Dienst-Scripts)
CreateThread(function()
    while true do
        for _, source in ipairs(GetPlayers()) do Bridge.refresh(source) end
        Wait(10000)
    end
end)

AddEventHandler('playerDropped', function()
    roles[source], groups[source] = nil, nil
end)
