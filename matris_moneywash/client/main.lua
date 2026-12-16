--[[
    ================================================================
      matris_moneywash – Client
    ================================================================
    Der Client ist reine Darstellung:
      * Target-Zonen, Props, NPCs, Menüs, Skillchecks, Progressbar, Effekte
      * Er schickt nur Anfragen an den Server und zeigt dessen Antworten an.
      * Sämtliche Beträge, Timer, Chancen und Items werden serverseitig berechnet.
]]

local RESOURCE = GetCurrentResourceName()

-- ================================================================
--  Framework / Target erkennen
-- ================================================================
local function IsStarted(res) return GetResourceState(res) == 'started' end

local FW = Config.Framework
if FW == 'auto' then
    if IsStarted('qbx_core') then FW = 'qbox'
    elseif IsStarted('es_extended') then FW = 'esx'
    else FW = 'qb' end
end

local ESX, QBCore
if FW == 'esx' then
    ESX = exports['es_extended']:getSharedObject()
elseif FW == 'qb' then
    QBCore = exports['qb-core']:GetCoreObject()
end

local TARGET = Config.Target
if TARGET == 'auto' then TARGET = IsStarted('ox_target') and 'ox' or 'qb' end

local INV = Config.Inventory
if INV == 'auto' then
    if IsStarted('ox_inventory') then INV = 'ox'
    elseif FW == 'esx' then INV = 'esx'
    else INV = 'qb' end
end

-- ================================================================
--  Hilfsfunktionen
-- ================================================================
local function FormatMoney(amount)
    local formatted = tostring(math.floor(tonumber(amount) or 0))
    local k
    repeat formatted, k = formatted:gsub('^(-?%d+)(%d%d%d)', '%1.%2') until k == 0
    return formatted .. ' $'
end

local function Notify(msg, typ, duration)
    lib.notify({ title = 'Geldwäsche', description = msg, type = typ or 'inform', duration = duration or 6000 })
end

local function GetPlayerData()
    if FW == 'esx' then return ESX.GetPlayerData() or {} end
    if FW == 'qb' then return QBCore.Functions.GetPlayerData() or {} end
    return exports.qbx_core:GetPlayerData() or {}
end

--- Job & Gang (nur für die Anzeige von Target-Optionen – der Server prüft erneut)
local function GetJobInfo()
    local pd = GetPlayerData()
    local job, gang = pd.job or {}, pd.gang
    local info = {}
    if FW == 'esx' then
        info.job = { name = job.name, grade = tonumber(job.grade) or 0, onduty = job.onDuty ~= false }
    else
        info.job = { name = job.name, grade = job.grade and tonumber(job.grade.level) or 0, onduty = job.onduty == true }
        if gang then info.gang = { name = gang.name, grade = gang.grade and tonumber(gang.grade.level) or 0 } end
    end
    return info
end

local PoliceLookup = {}
for _, j in ipairs(Config.PoliceJobs) do PoliceLookup[j] = true end

local function IsPolice()
    local job = GetJobInfo().job
    if not job.name or not PoliceLookup[job.name] then return false end
    return not Config.PoliceRequireDuty or job.onduty
end

local function HasJobOrGang(list)
    if not list then return true end
    local info = GetJobInfo()
    if info.job.name and list[info.job.name] and info.job.grade >= list[info.job.name] then return true end
    if info.gang and info.gang.name and list[info.gang.name] and info.gang.grade >= list[info.gang.name] then return true end
    return false
end

--- Lokale Item-Anzahl (nur Optik: Kisten-Trageanimation)
local function LocalItemCount(item)
    if INV == 'ox' then
        return exports.ox_inventory:Search('count', item) or 0
    end
    local pd = GetPlayerData()
    local total = 0
    local items = (FW == 'esx') and pd.inventory or pd.items
    for _, it in pairs(items or {}) do
        if it and it.name == item then total = total + (it.count or it.amount or 0) end
    end
    return total
end

local function LoadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelInCdimage(hash) then
        if Config.Debug then print(('[matris_moneywash] Ungültiges Modell: %s'):format(model)) end
        return nil
    end
    lib.requestModel(hash, 10000)
    return hash
end

-- ================================================================
--  Target-Abstraktion (ox_target / qb-target)
-- ================================================================
local Zones = {}

---@param options table { {label, icon, action, canInteract}, ... }
local function AddZone(name, coords, size, heading, options)
    size = size or vector3(1.0, 1.0, 1.2)
    local center = vector3(coords.x, coords.y, coords.z + size.z / 2)
    if TARGET == 'ox' then
        local opts = {}
        for i, o in ipairs(options) do
            opts[i] = {
                name = ('%s:%d'):format(name, i),
                label = o.label,
                icon = o.icon,
                distance = o.distance or 2.0,
                canInteract = o.canInteract and function() return o.canInteract() end or nil,
                onSelect = function() o.action() end,
            }
        end
        Zones[#Zones + 1] = { ox = exports.ox_target:addBoxZone({
            coords = center, size = size, rotation = heading or 0.0, debug = Config.Debug, options = opts,
        }) }
    else
        local opts = {}
        for i, o in ipairs(options) do
            opts[i] = {
                label = o.label,
                icon = o.icon,
                action = function() o.action() end,
                canInteract = o.canInteract and function() return o.canInteract() end or nil,
            }
        end
        exports['qb-target']:AddBoxZone(name, center, size.x, size.y, {
            name = name, heading = heading or 0.0, debugPoly = Config.Debug,
            minZ = center.z - size.z / 2, maxZ = center.z + size.z / 2,
        }, { options = opts, distance = 2.0 })
        Zones[#Zones + 1] = { qb = name }
    end
end

local function AddGlobalPlayerOption(option)
    if TARGET == 'ox' then
        exports.ox_target:addGlobalPlayer({ {
            name = 'mw_inspect', label = option.label, icon = option.icon, distance = 2.5,
            canInteract = function() return option.canInteract() end,
            onSelect = function(data) option.action(data.entity) end,
        } })
    else
        exports['qb-target']:AddGlobalPlayer({
            options = { {
                label = option.label, icon = option.icon,
                canInteract = function() return option.canInteract() end,
                action = function(entity) option.action(entity) end,
            } },
            distance = 2.5,
        })
    end
end

-- ================================================================
--  Props & NPCs
-- ================================================================
local SpawnedEntities = {}

local function SpawnProp(model, coords, heading)
    if not model then return end
    local hash = LoadModel(model)
    if not hash then return end
    local obj = CreateObject(hash, coords.x, coords.y, coords.z, false, false, false)
    SetEntityHeading(obj, heading or 0.0)
    PlaceObjectOnGroundProperly(obj)
    FreezeEntityPosition(obj, true)
    SetEntityInvincible(obj, true)
    SetModelAsNoLongerNeeded(hash)
    SpawnedEntities[#SpawnedEntities + 1] = obj
end

local function SpawnPed(cfg)
    if not cfg then return end
    local hash = LoadModel(cfg.model)
    if not hash then return end
    local c = cfg.coords
    local ped = CreatePed(4, hash, c.x, c.y, c.z, c.w, false, true)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    if cfg.scenario then TaskStartScenarioInPlace(ped, cfg.scenario, 0, true) end
    SetModelAsNoLongerNeeded(hash)
    SpawnedEntities[#SpawnedEntities + 1] = ped
end

-- ================================================================
--  Besitzer-Tag & Maschinenstatus (GlobalState)
-- ================================================================
local MyTag = nil

local function RefreshTag()
    MyTag = lib.callback.await('matris_moneywash:getTag', false)
end

local function MState(key)
    return GlobalState[('mw:%s'):format(key)] or {}
end

local function IsBusyState(key)
    local s = MState(key).s
    return s == 'washing' or s == 'washed'
end

-- ================================================================
--  Generischer Aktions-Ablauf: Server-Begin -> Skillcheck -> Progress -> Server-Finish
-- ================================================================
local Busy = false

local function RunAction(action, args)
    if Busy then return Notify('Du bist bereits beschäftigt.', 'error') end
    if IsPedInAnyVehicle(cache.ped, false) and action ~= 'unpack' then
        return Notify('Steig erst aus dem Fahrzeug aus.', 'error')
    end
    Busy = true

    local res = lib.callback.await('matris_moneywash:begin', false, action, args or {})
    if not res or not res.ok then
        Busy = false
        return Notify(res and res.msg or 'Aktion nicht möglich.', 'error')
    end

    if res.coords and not IsPedInAnyVehicle(cache.ped, false) then
        TaskTurnPedToFaceCoord(cache.ped, res.coords.x, res.coords.y, res.coords.z, 800)
        Wait(800)
    end

    -- Skillchecks: jede Runde einzeln, damit der Server die Anzahl der Fehlversuche erhält
    local fails = 0
    if res.skill then
        for _, difficulty in ipairs(res.skill) do
            local ok = lib.skillCheck(difficulty, { 'w', 'a', 's', 'd' })
            if not ok then fails = fails + 1 end
            Wait(150)
        end
    end

    local completed = lib.progressBar({
        duration = res.duration,
        label = res.label,
        useWhileDead = false,
        canCancel = true,
        disable = { move = true, car = true, combat = true, sprint = true },
        anim = res.anim,
    })

    if not completed then
        lib.callback.await('matris_moneywash:cancel', false)
        Busy = false
        return Notify('Abgebrochen.', 'error')
    end

    local result = lib.callback.await('matris_moneywash:finish', false, action, { fails = fails })
    Busy = false
    if result then Notify(result.msg or (result.ok and 'Erledigt.' or 'Fehlgeschlagen.'), result.type or (result.ok and 'success' or 'error'), 8000) end
    return result and result.ok
end

-- ================================================================
--  Menüs
-- ================================================================
local function ShowMachineStatus(key)
    local st = lib.callback.await('matris_moneywash:machineStatus', false, key)
    if not st or not st.ok then return Notify(st and st.msg or 'Keine Daten.', 'error') end

    local stateText = ({ idle = 'Frei', washing = 'Waschgang läuft', washed = 'Fertig' })[st.state] or st.state
    local options = {
        { title = 'Status', description = stateText, icon = 'circle-info', readOnly = true },
        { title = 'Zustand', description = ('%d%%'):format(st.durability), icon = 'wrench', progress = st.durability,
          colorScheme = st.durability > 50 and 'green' or (st.durability > 20 and 'yellow' or 'red'), readOnly = true },
        { title = 'Waschmittel', description = ('%d Ladung(en)'):format(st.detergent), icon = 'soap', readOnly = true },
    }
    if st.state ~= 'idle' then
        options[#options + 1] = {
            title = st.remainingText, icon = st.ready and 'check' or 'hourglass-half',
            progress = st.progress, colorScheme = st.ready and 'green' or 'blue', readOnly = true,
            description = st.isOwner and ('Deine Ladung: %s'):format(FormatMoney(st.amount)) or 'Fremde Ladung',
        }
        if st.isOwner and st.ready then
            options[#options + 1] = { title = 'Nasses Geld entnehmen', icon = 'hand-holding-dollar', onSelect = function() RunAction('collect', { key = key }) end }
        end
    end
    lib.registerContext({ id = 'mw_machine_status', title = ('Waschmaschine – %s'):format(st.location), options = options })
    lib.showContext('mw_machine_status')
end

local function SelectValueItem(itemKey, title, emptyMsg, cb)
    local list = lib.callback.await('matris_moneywash:getValueItems', false, itemKey)
    if not list or #list == 0 then return Notify(emptyMsg, 'error') end
    if #list == 1 then return cb(list[1]) end
    local options = {}
    for _, e in ipairs(list) do
        options[#options + 1] = {
            title = FormatMoney(e.value) .. ((e.count or 1) > 1 and (' (x%d)'):format(e.count) or ''),
            description = e.location and ('Herkunft: %s'):format(e.location) or nil,
            icon = 'money-bill-wave',
            onSelect = function() cb(e) end,
        }
    end
    lib.registerContext({ id = 'mw_select_' .. itemKey, title = title, options = options })
    lib.showContext('mw_select_' .. itemKey)
end

local function OpenSortDialog(loc, idx)
    local dirty = lib.callback.await('matris_moneywash:getDirtyAmount', false) or 0
    if dirty < loc.minLoad then
        return Notify(('Du brauchst mindestens %s Schwarzgeld.'):format(FormatMoney(loc.minLoad)), 'error')
    end
    local maxValue = math.min(dirty, loc.maxLoad)
    local input = lib.inputDialog(('Schwarzgeld sortieren – %s'):format(loc.label), {
        {
            type = 'number', label = 'Betrag', icon = 'money-bill',
            description = ('Verfügbar: %s | Sicher bis %s – darüber droht eine Farbpatrone!'):format(FormatMoney(dirty), FormatMoney(loc.safeLoad)),
            default = math.min(maxValue, loc.safeLoad), min = loc.minLoad, max = maxValue, required = true,
        },
    })
    if not input or not input[1] then return end
    RunAction('sort', { loc = loc.id, idx = idx, amount = math.floor(input[1]) })
end

local function OpenLoadMenu(key, loc)
    if loc.public then
        local hasAny = false
        for _, item in ipairs(Config.Clothes.items) do
            if LocalItemCount(item) >= Config.Clothes.amount then hasAny = true break end
        end
        if not hasAny then
            Notify('Du hast keine echte Wäsche dabei – Passanten könnten misstrauisch werden.', 'warning', 7000)
        end
    end
    SelectValueItem('prepared', 'Vorbereitetes Geld einlegen', 'Du hast kein vorbereitetes Geld. Sortiere es zuerst am Packtisch.', function(entry)
        if entry.value > loc.safeLoad then
            local confirm = lib.alertDialog({
                header = 'Überladung!',
                content = ('Die sichere Ladung liegt bei **%s**. Du willst **%s** einlegen.\n\nEs drohen mehr Ausschuss und versteckte Farbpatronen. Trotzdem fortfahren?')
                    :format(FormatMoney(loc.safeLoad), FormatMoney(entry.value)),
                centered = true, cancel = true,
            })
            if confirm ~= 'confirm' then return end
        end
        RunAction('load', { key = key, slot = entry.slot })
    end)
end

local function OpenDryMenu(loc, idx)
    SelectValueItem('wet', 'Nasses Geld trocknen', 'Du hast kein nasses Geld dabei.', function(entry)
        RunAction('dry', { loc = loc.id, idx = idx, slot = entry.slot })
    end)
end

local function OpenBusinessStatus(biz)
    local st = lib.callback.await('matris_moneywash:bizStatus', false, biz.id)
    if not st then return Notify('Keine Berechtigung.', 'error') end
    local options = {
        { title = 'Heute noch möglich', description = FormatMoney(st.dailyLeft), icon = 'cash-register', readOnly = true },
        { title = 'Dein Schwarzgeld', description = FormatMoney(st.dirty), icon = 'sack-dollar', readOnly = true },
    }
    if #st.entries == 0 then
        options[#options + 1] = { title = 'Keine offenen Vorgänge', icon = 'circle-check', readOnly = true }
    end
    for _, e in ipairs(st.entries) do
        options[#options + 1] = {
            title = ('%s → %s sauber'):format(FormatMoney(e.amount), FormatMoney(e.clean)),
            description = ('%s | %s'):format(e.mode == 'society' and 'Firmenkonto' or 'Bar-Abholung', e.remaining > 0 and ('noch ' .. e.remainingText) or 'fertig'),
            icon = e.remaining > 0 and 'hourglass-half' or 'check',
            readOnly = true,
        }
    end
    lib.registerContext({ id = 'mw_biz_status', title = biz.label .. ' – Buchhaltung', options = options })
    lib.showContext('mw_biz_status')
end

local function OpenDepositDialog(biz)
    local dirty = lib.callback.await('matris_moneywash:getDirtyAmount', false) or 0
    if dirty < biz.minAmount then
        return Notify(('Du brauchst mindestens %s Schwarzgeld.'):format(FormatMoney(biz.minAmount)), 'error')
    end
    local maxValue = math.min(dirty, biz.maxAmount)
    local input = lib.inputDialog(('%s – Kasse abrechnen'):format(biz.label), {
        {
            type = 'number', label = 'Betrag', icon = 'money-bill',
            description = ('Gebühr: %d%% | Dauer: %d Min. | Auszahlung: %s'):format(biz.feePct, biz.processMinutes,
                biz.payoutMode == 'society' and 'Firmenkonto' or 'Bar (Kiste)'),
            default = maxValue, min = biz.minAmount, max = maxValue, required = true,
        },
    })
    if not input or not input[1] then return end
    RunAction('deposit', { biz = biz.id, amount = math.floor(input[1]) })
end

local function ShowInspectReport(r)
    local lines = {
        ('**Person:** %s'):format(r.name),
        ('**Geruch nach Waschmittel / feuchtes Geld:** %s'):format(r.smell and 'JA' or 'nein'),
        ('**Farbspuren an den Händen:** %s'):format(r.dye and 'JA' or 'nein'),
        '',
        ('Geldbündel: %s (davon frisch: %s)'):format(FormatMoney(r.bundles), FormatMoney(r.freshBundles)),
        ('Geldbündel-Kisten: %s'):format(FormatMoney(r.crates)),
        ('Nasses Geld: %s'):format(FormatMoney(r.wet)),
        ('Sortiertes Schwarzgeld: %s'):format(FormatMoney(r.prepared)),
        ('Farbmarkiertes Geld: %s'):format(FormatMoney(r.dyed)),
        '',
        ('**Belege / Rechnungen (%d):**'):format(#r.receipts),
    }
    for _, rc in ipairs(r.receipts) do
        lines[#lines + 1] = ('- %s: %s'):format(rc.label, (rc.description or ''):gsub('\n', ' | '))
    end
    lib.alertDialog({ header = 'Kontrolle auf Geldwäsche', content = table.concat(lines, '  \n'), centered = true, size = 'lg' })
end

-- ================================================================
--  Aufbau: Standorte, Business-Kassen, Chemiker, Informant, Transporter
-- ================================================================
local function SetupLocations()
    for _, loc in ipairs(Config.Locations) do
        -- Waschmaschinen
        for i, w in ipairs(loc.washers or {}) do
            local key = ('%s:washer:%d'):format(loc.id, i)
            SpawnProp(w.prop, w.coords, w.heading)
            AddZone('mw_' .. key, w.coords, w.size, w.heading, {
                { label = 'Status prüfen', icon = 'fa-solid fa-magnifying-glass', action = function() ShowMachineStatus(key) end },
                { label = 'Geld einlegen', icon = 'fa-solid fa-money-bill-transfer',
                  canInteract = function() return MState(key).s == 'idle' and not IsPolice() end,
                  action = function() OpenLoadMenu(key, loc) end },
                { label = 'Nasses Geld entnehmen', icon = 'fa-solid fa-hand-holding-dollar',
                  canInteract = function() local st = MState(key) return st.s == 'washed' and MyTag ~= nil and st.o == MyTag end,
                  action = function() RunAction('collect', { key = key }) end },
                { label = 'Maschine aufbrechen', icon = 'fa-solid fa-unlock',
                  canInteract = function() local st = MState(key) return IsBusyState(key) and st.o ~= MyTag and not IsPolice() end,
                  action = function() RunAction('lockpick', { key = key }) end },
                { label = 'Inhalt beschlagnahmen', icon = 'fa-solid fa-handcuffs',
                  canInteract = function() return IsBusyState(key) and IsPolice() end,
                  action = function() RunAction('seize', { key = key }) end },
                { label = 'Waschmittel nachfüllen', icon = 'fa-solid fa-soap',
                  canInteract = function() return (MState(key).det or 0) < 50 and not IsPolice() end,
                  action = function() RunAction('refill', { key = key }) end },
                { label = 'Maschine reparieren', icon = 'fa-solid fa-screwdriver-wrench',
                  canInteract = function() return (MState(key).dur or 100) < 100 and not IsPolice() end,
                  action = function() RunAction('repair', { key = key }) end },
            })
        end
        -- Trockner
        for i, d in ipairs(loc.dryers or {}) do
            SpawnProp(d.prop, d.coords, d.heading)
            AddZone(('mw_%s:dryer:%d'):format(loc.id, i), d.coords, d.size, d.heading, {
                { label = 'Geld trocknen & bündeln', icon = 'fa-solid fa-wind',
                  canInteract = function() return not IsPolice() end,
                  action = function() OpenDryMenu(loc, i) end },
            })
        end
        -- Packtische
        for i, t in ipairs(loc.tables or {}) do
            SpawnProp(t.prop, t.coords, t.heading)
            AddZone(('mw_%s:table:%d'):format(loc.id, i), t.coords, t.size, t.heading, {
                { label = 'Schwarzgeld sortieren', icon = 'fa-solid fa-layer-group',
                  canInteract = function() return not IsPolice() end,
                  action = function() OpenSortDialog(loc, i) end },
            })
        end
        -- Deko-NPCs
        for _, p in ipairs(loc.peds or {}) do SpawnPed(p) end
    end
end

local function SetupBusinesses()
    for _, biz in ipairs(Config.Businesses) do
        SpawnProp(biz.prop, biz.coords, biz.heading)
        AddZone('mw_biz_' .. biz.id, biz.coords, biz.size, biz.heading, {
            { label = 'Schwarzgeld abrechnen', icon = 'fa-solid fa-cash-register',
              canInteract = function() return HasJobOrGang(biz.jobs) end,
              action = function() OpenDepositDialog(biz) end },
            { label = 'Offene Vorgänge', icon = 'fa-solid fa-file-invoice-dollar',
              canInteract = function() return HasJobOrGang(biz.jobs) end,
              action = function() OpenBusinessStatus(biz) end },
            { label = 'Einnahmen abholen', icon = 'fa-solid fa-box',
              canInteract = function() return HasJobOrGang(biz.jobs) end,
              action = function() RunAction('bizcollect', { biz = biz.id }) end },
        })
    end
end

local function SetupChemist()
    if not Config.Chemist.enabled then return end
    for i, bench in ipairs(Config.Chemist.benches) do
        SpawnProp(bench.prop, bench.coords, bench.heading)
        AddZone('mw_chem_' .. i, bench.coords, bench.size, bench.heading, {
            { label = 'Papierschnipsel restaurieren', icon = 'fa-solid fa-flask',
              canInteract = function() return HasJobOrGang(Config.Chemist.jobs) end,
              action = function()
                  SelectValueItem('scraps', 'Papierschnipsel', 'Du hast keine Papierschnipsel.', function(e)
                      RunAction('chemist', { bench = i, mode = 'scraps', slot = e.slot })
                  end)
              end },
            { label = 'Farbmarkierung neutralisieren', icon = 'fa-solid fa-vial',
              canInteract = function() return HasJobOrGang(Config.Chemist.jobs) end,
              action = function()
                  SelectValueItem('dyed', 'Farbmarkiertes Geld', 'Du hast kein markiertes Geld.', function(e)
                      RunAction('chemist', { bench = i, mode = 'dyed', slot = e.slot })
                  end)
              end },
            { label = 'Lösungsmittel mischen', icon = 'fa-solid fa-mortar-pestle',
              canInteract = function() return HasJobOrGang(Config.Chemist.jobs) end,
              action = function() RunAction('craft', { bench = i }) end },
        })
    end
end

local function SetupInformant()
    local cfg = Config.Informant
    if not cfg.enabled then return end
    SpawnPed(cfg.ped)
    local c = cfg.ped.coords
    AddZone('mw_informant', vector3(c.x, c.y, c.z), vector3(1.0, 1.0, 2.0), c.w, {
        { label = ('Schmiergeld zahlen (%s)'):format(FormatMoney(cfg.price)), icon = 'fa-solid fa-user-secret',
          canInteract = function() return not IsPolice() end,
          action = function()
              local st = lib.callback.await('matris_moneywash:informantStatus', false)
              local extra = (st and st.active) and ('\n\nDeine Vorwarnung läuft noch **%s**. Die Zahlung verlängert sie.'):format(st.remainingText) or ''
              local confirm = lib.alertDialog({
                  header = 'Korrupter Beamter',
                  content = ('"Für **%s** sag ich dir Bescheid, sobald meine Kollegen wegen eurer Stromrechnung ausrücken. %d Stunden lang."%s')
                      :format(FormatMoney(cfg.price), cfg.durationHours, extra),
                  centered = true, cancel = true,
              })
              if confirm ~= 'confirm' then return end
              local ok, msg = lib.callback.await('matris_moneywash:payInformant', false)
              Notify(msg or 'Fehler', ok and 'success' or 'error', 8000)
          end },
    })
end

local function SetupVanDealer()
    local cfg = Config.ArmoredVan
    if not cfg.enabled then return end
    SpawnPed(cfg.dealer.ped)
    local c = cfg.dealer.ped.coords
    AddZone('mw_van_dealer', vector3(c.x, c.y, c.z), vector3(1.0, 1.0, 2.0), c.w, {
        { label = ('Geldtransporter anfordern (%s)'):format(FormatMoney(cfg.price)), icon = 'fa-solid fa-truck',
          action = function()
              local confirm = lib.alertDialog({
                  header = 'Gepanzerter Geldtransporter',
                  content = ('Miete: **%s** | Verfügbar ab **%d Ruf** | Rückgabe nach **%d Minuten**.\n\nIm eigenen Transporter kannst du Geldkisten sicher auspacken.')
                      :format(FormatMoney(cfg.price), cfg.minReputation, cfg.despawnMinutes),
                  centered = true, cancel = true,
              })
              if confirm ~= 'confirm' then return end
              local ok, msg = lib.callback.await('matris_moneywash:requestVan', false)
              Notify(msg or 'Fehler', ok and 'success' or 'error', 8000)
          end },
    })
end

local function SetupPoliceInspect()
    AddGlobalPlayerOption({
        label = 'Auf Geldwäsche kontrollieren',
        icon = 'fa-solid fa-magnifying-glass-dollar',
        canInteract = function() return IsPolice() end,
        action = function(entity)
            local targetId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))
            if not targetId or targetId <= 0 then return end
            local ok = lib.progressBar({
                duration = 5000, label = 'Kontrolliere Person...', canCancel = true,
                disable = { move = true, car = true, combat = true },
                anim = { dict = 'anim@gangops@facility@servers@bodysearch@', clip = 'player_search', flag = 49 },
            })
            if not ok then return end
            local report = lib.callback.await('matris_moneywash:inspect', false, targetId)
            if not report or not report.ok then return Notify(report and report.msg or 'Fehler', 'error') end
            ShowInspectReport(report)
        end,
    })
end

-- ================================================================
--  Server-Events: Items benutzen, Belege, Handy, Polizei-Alarm
-- ================================================================
RegisterNetEvent('matris_moneywash:client:useCrate', function()
    RunAction('unpack', {})
end)

RegisterNetEvent('matris_moneywash:client:useReceipt', function()
    local list = lib.callback.await('matris_moneywash:getReceipts', false)
    if not list or #list == 0 then return Notify('Du hast keine Rechnungen dabei.', 'error') end
    local options = {}
    for _, r in ipairs(list) do
        options[#options + 1] = {
            title = r.label, description = r.description, icon = 'file-invoice',
            onSelect = function() TriggerServerEvent('matris_moneywash:server:showReceipt', r.slot) end,
        }
    end
    lib.registerContext({ id = 'mw_receipts', title = 'Rechnung vorzeigen', options = options })
    lib.showContext('mw_receipts')
end)

RegisterNetEvent('matris_moneywash:client:viewReceipt', function(data)
    lib.alertDialog({
        header = data.label,
        content = ('%s\n\n*Vorgezeigt von %s*'):format((data.description or ''):gsub('\n', '  \n'), data.from or '?'),
        centered = true,
    })
end)

RegisterNetEvent('matris_moneywash:client:phoneMessage', function(sender, message)
    PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
    lib.notify({ title = ('SMS von %s'):format(sender), description = message, type = 'warning', icon = 'mobile-screen', duration = 15000, position = 'top-right' })
end)

-- Polizei-Alarm (builtin Dispatch)
local ActiveAlert = nil
local AlertBlips = {}

local function ClearAlertBlips()
    for _, b in ipairs(AlertBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    AlertBlips = {}
end

RegisterNetEvent('matris_moneywash:client:policeAlert', function(data)
    if not IsPolice() then return end
    ActiveAlert = data
    ClearAlertBlips()
    local radius = AddBlipForRadius(data.coords.x, data.coords.y, data.coords.z, data.radius)
    SetBlipColour(radius, Config.Dispatch.blipColour)
    SetBlipAlpha(radius, 90)
    local blip = AddBlipForCoord(data.coords.x, data.coords.y, data.coords.z)
    SetBlipSprite(blip, Config.Dispatch.blipSprite)
    SetBlipColour(blip, Config.Dispatch.blipColour)
    SetBlipScale(blip, 0.9)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(data.title)
    EndTextCommandSetBlipName(blip)
    AlertBlips = { radius, blip }
    PlaySoundFrontend(-1, 'Event_Start_Text', 'GTAO_FM_Events_Soundset', true)
    lib.notify({
        title = ('Dispatch: %s'):format(data.title),
        description = ('%s\n[%s] Einsatz annehmen'):format(data.message, Config.Dispatch.acceptKey),
        type = 'warning', icon = 'tower-broadcast', duration = 15000, position = 'top-right',
    })
    local id = data.id
    SetTimeout(data.seconds * 1000, function()
        if ActiveAlert and ActiveAlert.id == id then
            ActiveAlert = nil
            ClearAlertBlips()
        end
    end)
end)

RegisterNetEvent('matris_moneywash:client:alertAccepted', function(id, byMe)
    if ActiveAlert and ActiveAlert.id == id then
        if byMe then SetNewWaypoint(ActiveAlert.coords.x, ActiveAlert.coords.y) end
        ActiveAlert = nil
        if not byMe then ClearAlertBlips() end
    end
end)

RegisterCommand(Config.Dispatch.acceptCommand, function()
    if not ActiveAlert then return end
    TriggerServerEvent('matris_moneywash:server:acceptAlert', ActiveAlert.id)
end, false)
RegisterKeyMapping(Config.Dispatch.acceptCommand, 'Geldwäsche-Einsatz annehmen', 'keyboard', Config.Dispatch.acceptKey)

-- Transporter: Panzerung & Schlüssel
RegisterNetEvent('matris_moneywash:client:vanSpawned', function(netId, plate)
    local found, veh = pcall(lib.waitFor, function()
        if NetworkDoesNetworkIdExist(netId) then
            local v = NetToVeh(netId)
            if DoesEntityExist(v) then return v end
        end
    end, 'Transporter nicht gefunden', 10000)
    if not found or not veh then return end
    if NetworkGetEntityOwner(veh) == cache.playerId then
        SetVehicleModKit(veh, 0)
        SetVehicleMod(veh, 16, GetNumVehicleMods(veh, 16) - 1, false) -- maximale Panzerung
        SetVehicleTyresCanBurst(veh, false)
        SetVehicleStrong(veh, true)
        SetEntityMaxHealth(veh, 2000)
        SetVehicleBodyHealth(veh, 2000.0)
        SetVehicleEngineHealth(veh, 1500.0)
        SetVehicleDoorsLocked(veh, 1)
    end
    pcall(Config.GiveVehicleKeys, veh, plate)
    local blip = AddBlipForEntity(veh)
    SetBlipSprite(blip, 67)
    SetBlipColour(blip, 2)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('Geldtransporter')
    EndTextCommandSetBlipName(blip)
end)

-- ================================================================
--  Effekte: Stromausfall, Farbpatrone, Debuffs
-- ================================================================
RegisterNetEvent('matris_moneywash:client:powerFlicker', function(coords, radius, seconds)
    local myCoords = GetEntityCoords(cache.ped)
    if #(myCoords - coords) > radius then return end
    CreateThread(function()
        PlaySoundFrontend(-1, 'Power_Down', 'DLC_HEIST_HACKING_SNAKE_SOUNDS', true)
        local endTime = GetGameTimer() + seconds * 1000
        local state = false
        while GetGameTimer() < endTime do
            state = not state
            SetArtificialLightsState(state)
            Wait(math.random(80, 400))
        end
        SetArtificialLightsState(false)
    end)
end)

RegisterNetEvent('matris_moneywash:client:dyeExplosion', function(coords)
    if #(GetEntityCoords(cache.ped) - coords) > 40.0 then return end
    CreateThread(function()
        lib.requestNamedPtfxAsset('scr_ornate_heist', 5000)
        UseParticleFxAsset('scr_ornate_heist')
        StartParticleFxNonLoopedAtCoord('scr_heist_ornate_banknotes', coords.x, coords.y, coords.z + 1.0, 0.0, 0.0, 0.0, 1.5, false, false, false)
        lib.requestNamedPtfxAsset('core', 5000)
        UseParticleFxAsset('core')
        SetParticleFxNonLoopedColour(1.0, 0.0, 0.0)
        StartParticleFxNonLoopedAtCoord('exp_grd_grenade_smoke', coords.x, coords.y, coords.z + 0.5, 0.0, 0.0, 0.0, 0.6, false, false, false)
        PlaySoundFromCoord(-1, 'Bomb_Disarmed', coords.x, coords.y, coords.z, 'GTAO_Speed_Convoy_Soundset', false, 30, false)
    end)
end)

local DyeActive = false
local function StartDyeDebuff()
    if DyeActive then return end
    DyeActive = true
    Notify('Du bist voller roter Farbe! Jeder Beamte erkennt das sofort.', 'error', 10000)
    lib.requestAnimSet('move_m@injured', 5000)
    CreateThread(function()
        ShakeGameplayCam('DRUNK_SHAKE', 0.25)
        AnimpostfxPlay('DrugsMichaelAliensFightIn', 3000, false)
        while DyeActive do
            SetPedMovementClipset(cache.ped, 'move_m@injured', 0.5)
            if not IsPedBloodDamaged(cache.ped) then ApplyPedDamagePack(cache.ped, 'BigHitByVehicle', 0.0, 1.0) end
            Wait(2000)
        end
        StopGameplayCamShaking(true)
        ResetPedMovementClipset(cache.ped, 0.5)
        ClearPedBloodDamage(cache.ped)
    end)
end

AddStateBagChangeHandler('mw_dye', nil, function(bagName, _, value)
    if bagName ~= ('player:%s'):format(cache.serverId) then return end
    if value then StartDyeDebuff() else
        if DyeActive then Notify('Die Farbe ist endlich abgewaschen.', 'inform') end
        DyeActive = false
    end
end)

AddStateBagChangeHandler('mw_smell', nil, function(bagName, _, value)
    if bagName ~= ('player:%s'):format(cache.serverId) then return end
    if value then
        Notify('Deine Hände und das Geld riechen stark nach Waschmittel...', 'warning', 7000)
    else
        Notify('Der Waschmittelgeruch ist verflogen.', 'inform')
    end
end)

-- ================================================================
--  Geldbündel-Kiste tragen (Transportrisiko)
-- ================================================================
local CarryProp = nil

local function StopCarry()
    if CarryProp and DoesEntityExist(CarryProp) then DeleteEntity(CarryProp) end
    CarryProp = nil
    local a = Config.CarryCrate.anim
    if IsEntityPlayingAnim(cache.ped, a.dict, a.clip, 3) then StopAnimTask(cache.ped, a.dict, a.clip, 1.0) end
end

local function StartCarry()
    local cfg = Config.CarryCrate
    if not CarryProp then
        local hash = LoadModel(cfg.prop)
        if hash then
            local c = GetEntityCoords(cache.ped)
            CarryProp = CreateObject(hash, c.x, c.y, c.z, true, true, false)
            AttachEntityToEntity(CarryProp, cache.ped, GetPedBoneIndex(cache.ped, cfg.bone),
                cfg.offset.x, cfg.offset.y, cfg.offset.z, cfg.rotation.x, cfg.rotation.y, cfg.rotation.z,
                true, true, false, true, 1, true)
            SetModelAsNoLongerNeeded(hash)
        end
    end
    if not IsEntityPlayingAnim(cache.ped, cfg.anim.dict, cfg.anim.clip, 3) then
        lib.requestAnimDict(cfg.anim.dict, 5000)
        TaskPlayAnim(cache.ped, cfg.anim.dict, cfg.anim.clip, 5.0, 5.0, -1, cfg.anim.flag, 0, false, false, false)
    end
end

CreateThread(function()
    if not Config.CarryCrate.enabled then return end
    while true do
        local sleep = 750
        local carrying = LocalItemCount(Config.Items.crate) > 0
        if carrying and not Busy and not IsPedInAnyVehicle(cache.ped, false) and not IsEntityDead(cache.ped) then
            StartCarry()
            sleep = 0
            -- Schwere Kiste: kein Sprinten, Springen, Schlagen oder Zielen
            local untilTime = GetGameTimer() + 500
            while GetGameTimer() < untilTime do
                if Config.CarryCrate.disableSprint then DisableControlAction(0, 21, true) end
                DisableControlAction(0, 22, true)
                DisableControlAction(0, 24, true)
                DisableControlAction(0, 25, true)
                DisableControlAction(0, 140, true)
                DisableControlAction(0, 141, true)
                DisableControlAction(0, 142, true)
                Wait(0)
            end
        elseif CarryProp then
            StopCarry()
        end
        Wait(sleep)
    end
end)

-- ================================================================
--  Start / Stop
-- ================================================================
local function Init()
    SetupLocations()
    SetupBusinesses()
    SetupChemist()
    SetupInformant()
    SetupVanDealer()
    SetupPoliceInspect()
end

CreateThread(function()
    Init()
    -- Besitzer-Tag holen, sobald ein Charakter geladen ist
    while not MyTag do
        RefreshTag()
        if not MyTag then Wait(5000) end
    end
end)

RegisterNetEvent('esx:playerLoaded', function() RefreshTag() end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() RefreshTag() end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RESOURCE then return end
    for _, z in ipairs(Zones) do
        if z.ox then exports.ox_target:removeZone(z.ox) end
        if z.qb then exports['qb-target']:RemoveZone(z.qb) end
    end
    if TARGET == 'ox' then
        exports.ox_target:removeGlobalPlayer('mw_inspect')
    else
        exports['qb-target']:RemoveGlobalPlayer('Auf Geldwäsche kontrollieren')
    end
    for _, e in ipairs(SpawnedEntities) do
        if DoesEntityExist(e) then DeleteEntity(e) end
    end
    StopCarry()
    ClearAlertBlips()
    SetArtificialLightsState(false)
    if DyeActive then
        DyeActive = false
        StopGameplayCamShaking(true)
        ResetPedMovementClipset(cache.ped, 0.5)
    end
end)
