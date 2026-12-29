local cfg = Config.Shield
local DICT, CLIP = cfg.anim.dict, cfg.anim.clip
local FLAG = 2 + 16 + 32   -- Haltung am Ende behalten, nur Oberkörper, neben Laufen, Zielen und Schießen
local NO_ARM_IK = 2         -- das Spiel darf die Arme nicht aus der Haltung ziehen
local ONE_HANDED, NORMAL = joaat('Gang1H'), joaat('Default')
local shields = {}   -- [Server-ID] = { object, ped, item, weapon }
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
    if DoesEntityExist(shield.ped) then
        SetWeaponAnimationOverride(shield.ped, NORMAL)
        SetPedCanArmIk(shield.ped, true)
    end
end

-- Pistole nur mit der rechten Hand führen, links ist der Schild. Gilt auf jedem Client,
-- damit auch die anderen es so sehen, und nach jedem Waffenwechsel neu.
local function oneHanded(shield)
    local weapon = GetSelectedPedWeapon(shield.ped)
    if shield.weapon == weapon then return end
    shield.weapon = weapon
    SetWeaponAnimationOverride(shield.ped, ONE_HANDED)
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
                if shields[id] then oneHanded(shields[id]) end
            end
        end
        for id in pairs(shields) do
            if not seen[id] then detach(id) end
        end
    end
end)

-- Beim Zielen zieht das Spiel die linke Hand an die Pistole. Mit Schild soll sie am Schild bleiben.
CreateThread(function()
    while true do
        for _, shield in pairs(shields) do SetPedCanArmIk(shield.ped, false) end
        Wait(next(shields) and 0 or 400)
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

-- Der eigene Schild darf beim Zielen und Schießen nicht im Weg sein, sonst trifft man ihn selbst.
-- Treffer berechnet der Client des Schützen: Gegen andere Spieler schützt der Schild also weiter.
local function clearShot()
    local shield = shields[cache.serverId]
    if not shield then return end
    local open = IsControlPressed(0, 24) or IsControlPressed(0, 25) or IsPlayerFreeAiming(PlayerId())
    if (shield.open or false) == open then return end
    shield.open = open
    SetEntityCollision(shield.object, not open, true)
end

local function raise(item)
    active = item
    session = session + 1
    local own = session
    local function up() return active and session == own end
    lib.requestAnimDict(DICT, 10000)
    if not up() then return end
    checkWeapon(exports.ox_inventory:getCurrentWeapon())

    CreateThread(function()
        while up() do
            DisableControlAction(0, 22, true)                         -- springen
            DisableControlAction(0, 44, true)                         -- Deckung
            if not cfg.allowSprint then DisableControlAction(0, 21, true) end
            clearShot()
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
                TaskPlayAnim(ped, DICT, CLIP, 8.0, -8.0, -1, FLAG, 0.0, false, NO_ARM_IK, false)
            end
            Wait(300)
        end
        if session ~= own then return end
        StopAnimTask(cache.ped, DICT, CLIP, 3.0)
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
    if active then StopAnimTask(cache.ped, DICT, CLIP, 3.0) end
end)
