-----------------------------------------------------------------------------------------------
-- RedM helpers for ox_doorlock
--
-- RDR3 doors are identified by fixed "door hashes" that come from the game's map data; scripts
-- cannot register custom ones (there is no equivalent of GTA's ADD_DOOR_TO_SYSTEM with a model and
-- coordinates). Doors are therefore locked in one of two ways:
--   * door system: the door has a `doorHash` -> DOOR_SYSTEM_SET_DOOR_STATE (reliable, preferred)
--   * fallback:    no hash known -> the door object is turned to its closed heading and frozen
--
-- Door hashes are detected automatically when a door is created in game, if a door hash list is
-- installed at `data/doorhashes.lua` (not bundled, see README). Entries are read in the format
--   [doorhash] = {doorhash, modelhash, "modelname", x, y, z},
-----------------------------------------------------------------------------------------------

local RedM = {}

local DOOR_UNLOCKED = 0
local DOOR_LOCKED = 1
local DOOR_HOLD_OPEN = 3 -- DOORSTATE_HOLD_OPEN_POSITIVE

local function unsigned(hash)
    return hash and (hash & 0xFFFFFFFF) or nil
end

RedM.unsigned = unsigned

-----------------------------------------------------------------------------------------------
-- Door hash list (optional, user supplied)
-----------------------------------------------------------------------------------------------

local doorList ---@type { hash: number, model: number, coords: vector3 }[]?

local function loadDoorList()
    if doorList then return doorList end

    doorList = {}
    local file = LoadResourceFile(cache.resource, 'data/doorhashes.lua')

    if not file then return doorList end

    local pattern = '%[(%d+)%]%s*=%s*{%s*(%-?%d+)%s*,%s*(%-?%d+)%s*,%s*"[^"]*"%s*,%s*([%-%d%.]+)%s*,%s*([%-%d%.]+)%s*,%s*([%-%d%.]+)%s*}'

    for _, hash, model, x, y, z in file:gmatch(pattern) do
        doorList[#doorList + 1] = {
            hash = unsigned(math.tointeger(tonumber(hash))),
            model = unsigned(math.tointeger(tonumber(model))),
            coords = vec3(tonumber(x), tonumber(y), tonumber(z)),
        }
    end

    lib.print.info(('loaded %s RDR3 door hashes from data/doorhashes.lua'):format(#doorList))

    return doorList
end

---Finds the RDR3 door hash of a door object by its model and position.
---@param model number
---@param coords vector3
---@return number?
function RedM.findDoorHash(model, coords)
    if not model or not coords then return end

    local list = loadDoorList()
    local modelHash = unsigned(model)
    local closest, closestDist = nil, 1.5

    for i = 1, #list do
        local entry = list[i]

        if entry.model == modelHash then
            local dist = #(entry.coords - coords)

            if dist < closestDist then
                closest, closestDist = entry.hash, dist
            end
        end
    end

    return closest
end

function RedM.hasDoorList()
    return #loadDoorList() > 0
end

-----------------------------------------------------------------------------------------------
-- Door state
-----------------------------------------------------------------------------------------------

---@param doorHash number
function RedM.register(doorHash)
    if not IsDoorRegisteredWithSystem(doorHash) then
        AddDoorToSystemNew(doorHash, true, true, false, 0, 0, false)
    end
end

---Applies a lock state to one door leaf.
---@param leaf { doorHash?: number, entity?: number, heading?: number }
---@param state 0 | 1
---@param door table the door (for holdOpen / doorRate)
function RedM.apply(leaf, state, door)
    if leaf.doorHash then
        RedM.register(leaf.doorHash)

        if door.doorRate then
            DoorSystemSetAutomaticRate(leaf.doorHash, door.doorRate + 0.0)
        end

        local doorState = state == DOOR_LOCKED and DOOR_LOCKED or (door.holdOpen and DOOR_HOLD_OPEN or DOOR_UNLOCKED)
        DoorSystemSetDoorState(leaf.doorHash, doorState)
        return
    end

    local entity = leaf.entity

    if not entity or not DoesEntityExist(entity) then return end

    if state == DOOR_LOCKED then
        if leaf.heading then SetEntityHeading(entity, leaf.heading + 0.0) end
        FreezeEntityPosition(entity, true)
    else
        FreezeEntityPosition(entity, false)
    end
end

---Releases a door leaf (when a door lock is deleted).
function RedM.release(leaf)
    if leaf.doorHash then
        RedM.register(leaf.doorHash)
        DoorSystemSetDoorState(leaf.doorHash, DOOR_UNLOCKED)
    elseif leaf.entity and DoesEntityExist(leaf.entity) then
        FreezeEntityPosition(leaf.entity, false)
    end
end

---Waits (up to 3 s) until a locked door has swung shut.
function RedM.waitClosed(leaf)
    if not leaf.doorHash then return end

    local timeout = GetGameTimer() + 3000

    while not IsDoorClosed(leaf.doorHash) and GetGameTimer() < timeout do
        Wait(0)
    end
end

-----------------------------------------------------------------------------------------------
-- Misc
-----------------------------------------------------------------------------------------------

-- Key names -> RDR3 control hashes
RedM.keys = {
    E = 0xCEFD9220, F = 0xB2F377E8, G = 0x760A9C6F, H = 0x24978A28, R = 0xE30CD707,
    Q = 0xDE794E3E, X = 0x8CC9CD42, Z = 0x26E9DC00, ENTER = 0xC7B5340A, SPACE = 0xD9D0E1C0,
}

RedM.controls = {
    attack = 0x07CE1E61, -- INPUT_ATTACK
    aim = 0xF84FA74F,    -- INPUT_AIM
}

---@param key string | number
---@return number
function RedM.resolveKey(key)
    if type(key) == 'number' then return key end
    return RedM.keys[tostring(key):upper()] or RedM.keys.G
end

---Short location text for the editor's door list (RDR3 has no GET_NAME_OF_ZONE).
function RedM.zoneText(coords)
    return ('%.0f, %.0f'):format(coords.x, coords.y)
end

---Draws an RDR3 marker (DRAW_MARKER).
---@param markerType number marker hash, e.g. 0x50638AB9 (sphere) or 0x94FDAE17 (cylinder)
function RedM.drawMarker(markerType, coords, scale, r, g, b, a)
    Citizen.InvokeNative(0x2A32FAA57B937173, markerType, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        scale + 0.0, scale + 0.0, scale + 0.0, r, g, b, a, false, false, 2, false, nil, nil, false)
end

return RedM
