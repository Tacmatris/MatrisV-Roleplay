--[[
    rm_core_bridge :: Adapter "vorp" (vorp_core)
    VORP speichert Geld als Dollar-Float -> Umrechnung in Cent.
    Jobs bleiben Single-Source-of-Truth in rm_job_creator; optional Spiegelung in VORP (Config in rm_job_creator).
]]

local Core

local function getChar(src)
    if not Core then return nil end
    local user = Core.getUser(src)
    if not user then return nil end
    local char = user.getUsedCharacter
    if type(char) == 'function' then char = char() end
    -- vorp_core liefert vor der Charakterwahl eine LEERE Tabelle (UsedCharacter -> {}), nicht nil.
    -- Ohne diese Pruefung gaelte ein Spieler im Auswahlbildschirm als geladen (cid "nil").
    if type(char) ~= 'table' or char.charIdentifier == nil then return nil end
    return char
end

local currencyIndex = { cash = 0, gold = 1 }

-- Zuletzt vom Job-Creator gespiegelter Job je Spieler; mirroring = gerade laufender eigener Aufruf
local mirrored, mirroring = {}, {}

local function toCents(v)
    return math.floor((tonumber(v) or 0) * 100 + 0.5)
end

-- vorp_core meldet jeden Jobwechsel VOR dem Setzen (character.lua: TriggerEvent, dann self.job = value).
-- Fremde Wechsel werden deshalb erst im naechsten Tick zurueckgesetzt.
local function guardJob(src, kind, value)
    src = tonumber(src)
    local m = src and mirrored[src]
    if not m or mirroring[src] or not (Config.Vorp and Config.Vorp.RevertForeignJobChanges) then return end
    if kind == 'job' and value == m.job then return end
    if kind == 'grade' and tonumber(value) == tonumber(m.grade) then return end
    Bridge.Audit(src, 'security', 'framework_job_overridden', {
        kind = kind, value = tostring(value), expected = tostring(kind == 'job' and m.job or m.grade),
    }, 2)
    SetTimeout(0, function()
        local cur = mirrored[src]
        if cur and Adapters.vorp then Adapters.vorp.setFrameworkJob(src, cur.job, cur.grade, cur.label) end
    end)
end

local function onSelected(src, character)
    if type(character) ~= 'table' or character.charIdentifier == nil then character = getChar(src) end
    if not character then return end
    Bridge.OnCharacterLoaded(src, {
        cid = tostring(character.charIdentifier),
        identifier = character.identifier or Bridge.GetLicense(src),
        firstname = character.firstname or 'Unbekannt',
        lastname = character.lastname or '',
    })
end

Adapters.vorp = {
    name = 'vorp',
    detect = function() return GetResourceState('vorp_core') == 'started' end,

    init = function()
        Core = exports.vorp_core:GetCore()
        AddEventHandler('vorp:SelectedCharacter', function(src, character)
            onSelected(src, character)
        end)
        AddEventHandler('vorp:playerJobChange', function(src, newJob) guardJob(src, 'job', newJob) end)
        AddEventHandler('vorp:playerJobGradeChange', function(src, newGrade) guardJob(src, 'grade', newGrade) end)
    end,

    getMoney = function(src, currency)
        local c = getChar(src)
        if not c then return 0 end
        if currency == 'gold' then return toCents(c.gold) end
        return toCents(c.money)
    end,

    addMoney = function(src, cents, currency)
        local c = getChar(src)
        local idx = currencyIndex[currency]
        if not c or not idx then return false end
        c.addCurrency(idx, cents / 100)
        return true, Adapters.vorp.getMoney(src, currency)
    end,

    removeMoney = function(src, cents, currency)
        local c = getChar(src)
        local idx = currencyIndex[currency]
        if not c or not idx then return false end
        if Adapters.vorp.getMoney(src, currency) < cents then return false end
        c.removeCurrency(idx, cents / 100)
        return true, Adapters.vorp.getMoney(src, currency)
    end,

    -- Kein direktes UPDATE auf characters: vorp_core laedt beim Betreten des Servers alle Charaktere
    -- eines Spielers in den Speicher (LoadCharacters) und speichert den gewaehlten spaeter aus diesem
    -- Speicher (SaveCharacterInDb). Ein Betrag, der in der Zwischenzeit direkt in die Tabelle geschrieben
    -- wird, ginge verloren. money.lua merkt Offline-Gutschriften deshalb vor (rm_money_pending) und bucht
    -- sie bei der Charakterwahl ueber addCurrency.
    queueOffline = true,

    characterExists = function(cid)
        local n = tonumber(cid)
        if not n then return false end
        return MySQL.scalar.await('SELECT 1 FROM characters WHERE charidentifier = ? LIMIT 1', { n }) ~= nil
    end,

    setFrameworkJob = function(src, job, grade, label)
        local c = getChar(src)
        if not c then return end
        mirrored[src] = { job = job, grade = grade, label = label }
        mirroring[src] = true
        pcall(function()
            c.setJob(job)
            if c.setJobGrade then c.setJobGrade(grade) end
            if c.setJobLabel and label then c.setJobLabel(label) end
        end)
        mirroring[src] = nil
    end,

    notify = function(src, msg, _, duration)
        if Core and Core.NotifyRightTip then
            Core.NotifyRightTip(src, msg, duration or 4000)
            return true
        end
        return false
    end,

    onDrop = function(src)
        mirrored[src], mirroring[src] = nil, nil
    end,

    loadAll = function()
        for _, id in ipairs(GetPlayers()) do
            local src = tonumber(id)
            if not Bridge.Players[src] and getChar(src) then
                CreateThread(function() onSelected(src) end)
            end
        end
    end,
}
