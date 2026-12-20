if not lib then return end

local Utils = {}

-----------------------------------------------------------------------------------------------
-- RedM key handling
-- RedM does not support RegisterKeyMapping, so ox_lib's lib.addKeybind is unavailable.
-- Keys are polled as controls instead. Names below map to RDR3 control hashes.
-----------------------------------------------------------------------------------------------

Utils.Keys = {
    ['A'] = 0x7065027D, ['B'] = 0x4CC0E2FE, ['C'] = 0x9959A6F0, ['D'] = 0xB4E465B4,
    ['E'] = 0xCEFD9220, ['F'] = 0xB2F377E8, ['G'] = 0x760A9C6F, ['H'] = 0x24978A28,
    ['I'] = 0xC1989F95, ['J'] = 0xF3830D8E, ['L'] = 0x80F28E95, ['M'] = 0xE31C6A41,
    ['N'] = 0x4BC9DABB, ['O'] = 0xF1301666, ['P'] = 0xD82E0BD2, ['Q'] = 0xDE794E3E,
    ['R'] = 0xE30CD707, ['S'] = 0xD27782E3, ['U'] = 0xD8F73058, ['V'] = 0x7F8D09B8,
    ['W'] = 0x8FD015D8, ['X'] = 0x8CC9CD42, ['Z'] = 0x26E9DC00,
    ['1'] = 0xE6F612E4, ['2'] = 0x1CE6D9EB, ['3'] = 0x4F49CC4C, ['4'] = 0x8F9F9E58,
    ['5'] = 0xAB62E997, ['6'] = 0xA1FDE2A6, ['7'] = 0xB03A913B, ['8'] = 0x42385422,
    ['TAB'] = 0xB238FE0B, ['ENTER'] = 0xC7B5340A, ['BACKSPACE'] = 0x156F7119,
    ['SPACE'] = 0xD9D0E1C0, ['LSHIFT'] = 0x8FFC75D6, ['LCTRL'] = 0xDB096B85,
    ['LALT'] = 0x8AAA0AD4, ['PAGEUP'] = 0x446258B6, ['PAGEDOWN'] = 0x3C3DD371,
    ['F1'] = 0xA8E3F467, ['F4'] = 0x1F6D95E5, ['F6'] = 0x3C0A40F2,
}

-- Frequently used controls
Utils.Controls = {
    attack = 0x07CE1E61,          -- INPUT_ATTACK (LMB)
    aim = 0xF84FA74F,             -- INPUT_AIM (RMB)
    melee = 0xB2F377E8,           -- INPUT_MELEE_ATTACK
    enter = 0xCEFD9220,           -- INPUT_ENTER
    weaponWheel = 0xAC4BD4F1,     -- INPUT_OPEN_WHEEL_MENU
    reload = 0xE30CD707,          -- INPUT_RELOAD
    moveLR = 0x4D8FB4C1,          -- INPUT_MOVE_LR
    moveUD = 0xFDA83190,          -- INPUT_MOVE_UD
    lookLR = 0xA987235F,          -- INPUT_LOOK_LR
    lookUD = 0xD2047988,          -- INPUT_LOOK_UD
    pushToTalk = 0x4BC9DABB,      -- INPUT_PUSH_TO_TALK (N)
}

---@param key string | number
---@return number?
function Utils.ResolveKey(key)
    if type(key) == 'number' then return key end
    if type(key) ~= 'string' then return end

    local upper = key:upper()

    if Utils.Keys[upper] then return Utils.Keys[upper] end

    return tonumber(key)
end

-- resolve configured keys once
client.interactkey = Utils.ResolveKey(client.keys[4] or 'E') or Utils.Keys.E

---@param hash number
---@return string
function Utils.KeyLabel(hash)
    for name, value in pairs(Utils.Keys) do
        if value == hash then return name end
    end

    return ('0x%X'):format(hash)
end

local keybinds = {}
local keyThread

---Registers a polled key (RedM replacement for lib.addKeybind).
---@param data { name: string, description?: string, defaultKey: string | number, onPressed: fun(self: table), disabled?: boolean }
---@return table
function Utils.AddKeybind(data)
    data.hash = Utils.ResolveKey(data.defaultKey)
    data.getCurrentKey = function(self) return self.hash end
    data.disable = function(self, toggle) self.disabled = toggle end
    keybinds[#keybinds + 1] = data

    -- allow binding through chat / F8 as well
    RegisterCommand(data.name, function()
        if not data.disabled and data.onPressed then data:onPressed() end
    end, false)

    if not keyThread then
        keyThread = true

        CreateThread(function()
            local IsControlJustReleased = IsControlJustReleased
            local IsDisabledControlJustReleased = IsDisabledControlJustReleased
            local IsPauseMenuActive = IsPauseMenuActive

            while true do
                Wait(0)

                if not IsPauseMenuActive() then
                    for i = 1, #keybinds do
                        local bind = keybinds[i]

                        if bind.hash and not bind.disabled and (IsControlJustReleased(0, bind.hash) or (bind.allowDisabled and IsDisabledControlJustReleased(0, bind.hash))) then
                            CreateThread(function() bind:onPressed() end)
                        end
                    end
                end
            end
        end)
    end

    return data
end

-----------------------------------------------------------------------------------------------
-- Animations
-----------------------------------------------------------------------------------------------

function Utils.PlayAnim(wait, dict, name, blendIn, blendOut, duration, flag, rate, lockX, lockY, lockZ)
    if not dict or not DoesAnimDictExist(dict) then return end

    lib.requestAnimDict(dict)
    -- RDR3: TaskPlayAnim(ped, dict, anim, speed, speedMultiplier, duration, flags, playbackRate, p8, ikFlags, p10, taskFilter, p12)
    TaskPlayAnim(cache.ped, dict, name, blendIn or 8.0, blendOut or -8.0, duration or -1, flag or 0, rate or 0.0, false, 0, false, '', false)
    RemoveAnimDict(dict)

    if wait > 0 then Wait(wait) end
end

function Utils.PlayAnimAdvanced(wait, dict, name, posX, posY, posZ, rotX, rotY, rotZ, blendIn, blendOut, duration, flag, time)
    if not dict or not DoesAnimDictExist(dict) then return end

    lib.requestAnimDict(dict)
    TaskPlayAnimAdvanced(cache.ped, dict, name, posX, posY, posZ, rotX, rotY, rotZ, blendIn, blendOut, duration, flag, time, 0, 0)
    RemoveAnimDict(dict)

    if wait > 0 then Wait(wait) end
end

-----------------------------------------------------------------------------------------------
-- World helpers
-----------------------------------------------------------------------------------------------

---@param flag number
---@param destination? vector3
---@param size? number
---@return number | false
---@return number?
function Utils.Raycast(flag, destination, size)
    local playerCoords = GetEntityCoords(cache.ped)
    destination = destination or GetOffsetFromEntityInWorldCoords(cache.ped, 0.0, 2.2, -0.25)
    local rayHandle = StartShapeTestCapsule(playerCoords.x, playerCoords.y, playerCoords.z + 0.5, destination.x,
        destination.y, destination.z, size or 2.2, flag or 30, cache.ped, 4)

    while true do
        Wait(0)
        local result, _, _, _, entityHit = GetShapeTestResult(rayHandle)

        if result ~= 1 then
            local entityType
            if entityHit then entityType = GetEntityType(entityHit) end
            if entityHit and entityType ~= 0 then
                return entityHit, entityType
            end
            return false
        end
    end
end

function Utils.GetClosestPlayer()
    local players = GetActivePlayers()
    local playerCoords = GetEntityCoords(cache.ped)
    local targetDistance, targetId, targetPed

    for i = 1, #players do
        local player = players[i]

        if player ~= cache.playerId then
            local ped = GetPlayerPed(player)
            local distance = #(playerCoords - GetEntityCoords(ped))

            if distance < (targetDistance or 2) then
                targetDistance = distance
                targetId = player
                targetPed = ped
            end
        end
    end

    return targetId, targetPed
end

---@param model number
---@return boolean
function Utils.IsHorseModel(model)
    local value = Citizen.InvokeNative(0x772A1969F649E902, model) -- IS_THIS_MODEL_A_HORSE
    return value == 1 or value == true
end

---@param ped number
---@return number | false
function Utils.GetMount(ped)
    if IsPedOnMount(ped) then
        local mount = GetMount(ped)
        if mount and mount ~= 0 then return mount end
    end

    return false
end

---@param ped number
---@return boolean
function Utils.IsPedHogtied(ped)
    local value = Citizen.InvokeNative(0x3AA24CCC0D451379, ped) -- IS_PED_HOGTIED
    return value == 1 or value == true
end

---@param ped number
---@return boolean
function Utils.IsPedCuffed(ped)
    local value = Citizen.InvokeNative(0x74E559B3BC910685, ped) -- IS_PED_CUFFED
    return value == 1 or value == true
end

---@param ped number
---@return number weaponHash
function Utils.GetHeldWeapon(ped)
    local _, weaponHash = GetCurrentPedWeapon(ped, true, 0, true)
    return weaponHash or `WEAPON_UNARMED`
end

---@param weaponHash number
---@return boolean
function Utils.IsMeleeWeapon(weaponHash)
    local value = Citizen.InvokeNative(0x959383DCD42040DA, weaponHash) -- IS_WEAPON_MELEE_WEAPON
    return value == 1 or value == true
end

---@param weaponHash number
---@return boolean
function Utils.IsThrowableWeapon(weaponHash)
    local value = Citizen.InvokeNative(0x30E7C16B12DA8211, weaponHash) -- IS_WEAPON_THROWABLE
    return value == 1 or value == true
end

-----------------------------------------------------------------------------------------------
-- Notifications
-----------------------------------------------------------------------------------------------

-- Replace ox_inventory notify with ox_lib (backwards compatibility)
function Utils.Notify(data)
    data.description = data.text
    data.text = nil
    lib.notify(data)
end

RegisterNetEvent('ox_inventory:notify', Utils.Notify)
exports('notify', Utils.Notify)

local notifySuppressed = false

---@param value boolean
local function setNotifySuppressed(value)
    notifySuppressed = value
end

RegisterNetEvent('ox_inventory:suppressItemNotifications', setNotifySuppressed)
exports('suppressItemNotifications', setNotifySuppressed)

function Utils.ItemNotify(data)
    if notifySuppressed or not client.itemnotify then
        return
    end

    SendNUIMessage({ action = 'itemNotify', data = data })
end

RegisterNetEvent('ox_inventory:itemNotify', Utils.ItemNotify)

---@deprecated
function Utils.DeleteObject(obj)
    SetEntityAsMissionEntity(obj, false, true)
    DeleteObject(obj)
end

function Utils.DeleteEntity(entity)
    if DoesEntityExist(entity) then
        SetEntityAsMissionEntity(entity, false, true)
        DeleteEntity(entity)
    end
end

-----------------------------------------------------------------------------------------------
-- Weapon wheel
-----------------------------------------------------------------------------------------------

local weaponWheelOverride = false

---Enables the weapon wheel, but disables the use of inventory weapons.
---Mostly used for "minigames" or scripts that hand out their own weapons.
---@param state? boolean
---@param override? boolean
function Utils.WeaponWheel(state, override)
    if not override and weaponWheelOverride and state == false then
        return
    end
    if client.disableweapons then state = true end
    if state == nil then state = EnableWeaponWheel end

    if override then
        weaponWheelOverride = state or false
    end

    EnableWeaponWheel = state
end

exports('weaponWheel', function(state)
    Utils.WeaponWheel(state, true)
end)

-----------------------------------------------------------------------------------------------
-- Blips, markers and prompts (RDR3 natives)
-----------------------------------------------------------------------------------------------

---@param settings { id: number | string, name?: string, colour?: number | string, scale?: number }
---@param coords vector3
---@return number
function Utils.CreateBlip(settings, coords)
    -- BLIP_ADD_FOR_COORDS with the default "BLIP_STYLE_SHOP" style
    local blip = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, coords.x, coords.y, coords.z)
    local sprite = type(settings.id) == 'string' and joaat(settings.id) or settings.id

    if sprite then
        SetBlipSprite(blip, sprite, true)
    end

    if settings.scale then
        SetBlipScale(blip, settings.scale + 0.0)
    end

    if settings.colour then
        local colour = type(settings.colour) == 'string' and joaat(settings.colour) or settings.colour
        Citizen.InvokeNative(0x662D364ABF16DE2F, blip, colour) -- BLIP_ADD_MODIFIER
    end

    if settings.name then
        Citizen.InvokeNative(0x9CB1A1623062F402, blip, settings.name) -- _SET_BLIP_NAME_FROM_PLAYER_STRING
    end

    return blip
end

---@param blip number
function Utils.RemoveBlip(blip)
    if blip and DoesBlipExist(blip) then
        RemoveBlip(blip)
    end
end

---Draws an RDR3 marker.
---@param marker { type: number, colour: number[], scale: number[] }
---@param coords vector3
function Utils.DrawMarker(marker, coords)
    Citizen.InvokeNative(0x2A32FAA57B937173, marker.type, coords.x, coords.y, coords.z - 0.98, 0.0, 0.0, 0.0, 0.0, 0.0,
        0.0, marker.scale[1] + 0.0, marker.scale[2] + 0.0, marker.scale[3] + 0.0, marker.colour[1], marker.colour[2],
        marker.colour[3], 160, false, false, 2, false, nil, nil, false) -- DRAW_MARKER
end

---Takes OxTargetBoxZone or legacy zone data (PolyZone) and creates a zone.
---@param data OxTargetBoxZone | { length: number, minZ: number, maxZ: number, loc: vector3, heading: number, width: number, distance: number }
---@param options? OxTargetOption[]
---@return number
function Utils.CreateBoxZone(data, options)
    if data.length then
        local height = math.abs(data.maxZ - data.minZ)
        local z = data.loc.z + math.abs(data.minZ - data.maxZ) / 2
        data.coords = vec3(data.loc.x, data.loc.y, z)
        data.size = vec3(data.width, data.length, height)
        data.rotation = data.heading
        data.loc = nil
        data.heading = nil
        data.length = nil
        data.width = nil
        data.maxZ = nil
        data.minZ = nil
    end

    if not data.options and options then
        local distance = data.distance or 2.0

        for _, v in pairs(options) do
            if not v.distance then
                v.distance = distance
            end
        end

        data.options = options
    end

    return exports.ox_target:addBoxZone(data)
end

---@return string
function Utils.InteractPrompt()
    return locale('interact_prompt', Utils.KeyLabel(client.interactkey))
end

local hasTextUi

---@param point CPoint
function Utils.nearbyMarker(point)
    Utils.DrawMarker(point.marker, point.coords)

    if point.isClosest and point.currentDistance < 1.4 then
        if not hasTextUi then
            hasTextUi = point
            lib.showTextUI(point.prompt.message, point.prompt.options)
        end

        if IsControlJustReleased(0, client.interactkey) then
            CreateThread(function()
                if point.inv == 'policeevidence' then
                    client.openInventory('policeevidence')
                elseif point.inv == 'crafting' then
                    client.openInventory('crafting', { id = point.benchid, index = point.index })
                else
                    client.openInventory(point.inv or 'drop', { id = point.invId, type = point.type })
                end
            end)
        end
    elseif hasTextUi == point then
        hasTextUi = nil
        lib.hideTextUI()
    end
end

---Creates a ped (RDR3 signature) and makes sure it is visible.
---@param model number
---@param coords vector3 | vector4
---@param heading? number
---@return number
function Utils.CreatePed(model, coords, heading)
    lib.requestModel(model)

    local entity = CreatePed(model, coords.x, coords.y, coords.z, heading or coords.w or 0.0, false, false, false, false)

    Citizen.InvokeNative(0x283978A15512B2FE, entity, true) -- _SET_RANDOM_OUTFIT_VARIATION
    SetEntityCanBeDamaged(entity, false)
    SetEntityInvincible(entity, true)
    FreezeEntityPosition(entity, true)
    SetBlockingOfNonTemporaryEvents(entity, true)
    SetModelAsNoLongerNeeded(model)

    return entity
end

-----------------------------------------------------------------------------------------------
-- Screen effects (RDR3 animpostfx instead of GTA screenblur)
-----------------------------------------------------------------------------------------------

local activeFilter

function Utils.blurIn()
    local filter = client.screenfilter

    if not filter or filter == '' then return end

    if activeFilter then AnimpostfxStop(activeFilter) end

    activeFilter = filter
    AnimpostfxPlay(filter)
end

function Utils.blurOut()
    if activeFilter then
        AnimpostfxStop(activeFilter)
        activeFilter = nil
    end
end

-----------------------------------------------------------------------------------------------
-- Player names
-----------------------------------------------------------------------------------------------

---@param serverId number
---@return string
local function defaultGetPlayerName(serverId)
    local playerId = GetPlayerFromServerId(serverId)
    local playerName = GetPlayerName(playerId)
    return ('[%d] %s'):format(serverId, playerName)
end

local getPlayerName = defaultGetPlayerName

exports('setGetPlayerNameMethod', function(fn)
    if type(fn) == "function" then
        getPlayerName = fn
    else
        getPlayerName = defaultGetPlayerName
    end
end)

function Utils.getPlayerName(serverId)
    return getPlayerName(serverId)
end

return Utils
