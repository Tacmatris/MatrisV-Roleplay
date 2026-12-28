local cfg = Config.Shield
local DICT, CLIP = 'combat@gestures@gang@pistol_1h@beckon', '0'
local shields = {}   -- [Server-ID] = { object, ped, item }
local active = false
local session = 0      -- zählt mit, damit nach schnellem Wechsel keine alte Schleife weiterläuft
local allowed = {}
for _, group in ipairs(cfg.weaponGroups) do allowed[joaat(group) & 0xFFFFFFFF] = true end

-- ---------------------------------------------------------------------------
-- Schilde aller Spieler in der Nähe anzeigen
-- ---------------------------------------------------------------------------
local function detach(id)
    local shield = shields[id]
    if not shield then return end
    shields[id] = nil
    if DoesEntityExist(shield.object) then DeleteEntity(shield.object) end
end

local function attach(id, ped, item)
    local def = cfg.items[item]
    if not def then return end
    local model = Police.model(def.model)
    if not model or not DoesEntityExist(ped) then return end
    local c = GetEntityCoords(ped)
    local object = CreateObjectNoOffset(model, c.x, c.y, c.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    -- Mit Kollision, damit der Schild auf dem Client des Schützen Kugeln abfängt
    AttachEntityToEntity(object, ped, GetEntityBoneIndexByName(ped, 'IK_L_Hand'),
        def.offset.x, def.offset.y, def.offset.z, def.rot.x, def.rot.y, def.rot.z, false, false, true, false, 0, true)
    shields[id] = { object = object, ped = ped, item = item }
end

CreateThread(function()
    while true do
        Wait(400)
        local seen = {}
        for _, player in ipairs(GetActivePlayers()) do
            local id = GetPlayerServerId(player)
            local item = Player(id).state.ms_police_shield
            local ped = GetPlayerPed(player)
            if item and ped ~= 0 then
                seen[id] = true
                local shield = shields[id]
                if not shield or shield.ped ~= ped or shield.item ~= item or not DoesEntityExist(shield.object) then
                    detach(id)
                    attach(id, ped, item)
                end
            end
        end
        for id in pairs(shields) do
            if not seen[id] then detach(id) end
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Eigener Schild
-- ---------------------------------------------------------------------------
local function lower()
    if active then TriggerServerEvent('ms_police:shield:lower') end
end

local function checkWeapon(weapon)
    if not active or not weapon or allowed[GetWeapontypeGroup(weapon.hash) & 0xFFFFFFFF] then return end
    TriggerEvent('ox_inventory:disarm')
    Police.notify('error', 'Mit dem Schild kannst du nur einhändige Waffen führen.')
end

local function raise(item)
    active = item
    session = session + 1
    local own = session
    local function up() return active and session == own end
    lib.requestAnimDict(DICT, 10000)
    if not up() then return end
    SetWeaponAnimationOverride(cache.ped, joaat('Gang1H'))
    checkWeapon(exports.ox_inventory:getCurrentWeapon())

    CreateThread(function()
        while up() do
            DisableControlAction(0, 22, true)                         -- springen
            DisableControlAction(0, 44, true)                         -- Deckung
            if not cfg.allowSprint then DisableControlAction(0, 21, true) end
            Wait(0)
        end
    end)

    CreateThread(function()
        while up() do
            local ped = cache.ped
            if IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedSwimming(ped) or cache.vehicle then
                lower()
                Wait(1000)
            elseif not lib.progressActive() and not IsEntityPlayingAnim(ped, DICT, CLIP, 3) then
                TaskPlayAnim(ped, DICT, CLIP, 8.0, -8.0, -1, 50, 0.0, false, false, false)
            end
            Wait(300)
        end
        if session ~= own then return end
        StopAnimTask(cache.ped, DICT, CLIP, 3.0)
        SetWeaponAnimationOverride(cache.ped, joaat('Default'))
        RemoveAnimDict(DICT)
    end)
end

AddStateBagChangeHandler('ms_police_shield', ('player:%s'):format(cache.serverId), function(_, _, value)
    if value and not active then
        raise(value)
    elseif not value then
        active = false
    end
end)

AddEventHandler('ox_inventory:currentWeapon', checkWeapon)

-- Schild abgegeben, abgenommen oder fallen gelassen
AddEventHandler('ox_inventory:itemCount', function(name, count)
    if name == active and count < 1 then lower() end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for id in pairs(shields) do detach(id) end
    if active then
        StopAnimTask(cache.ped, DICT, CLIP, 3.0)
        SetWeaponAnimationOverride(cache.ped, joaat('Default'))
    end
end)
