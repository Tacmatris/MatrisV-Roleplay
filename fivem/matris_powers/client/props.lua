-- =====================================================================
--  Props für die Telekinese
--
--  Map-Props (Mülltonnen, Kegel, Bänke ...) gibt es bei jedem Spieler nur
--  lokal. Würde man das Original bewegen, sähe es sonst niemand. Deshalb wird
--  es bei allen ausgeblendet und durch ein synchronisiertes Ebenbild ersetzt.
--  Der Server räumt das Ebenbild nach PropLifetime weg, dann steht das
--  Original wieder an seinem Platz.
-- =====================================================================

Props = {}

local STATE_KEY = 'matris_powers_props'
local hidden = {}     -- [Schlüssel] = { pos, model }
local pending = {}    -- [Schlüssel] = wartet noch auf die Bestätigung des Servers
local clones = {}     -- [Entity] = Schlüssel, von uns erzeugte Ebenbilder

local blacklist = {}
for _, name in ipairs(Config.Telekinesis.PropBlacklist) do blacklist[GetHashKey(name)] = true end

-- ---------------------------------------------------------------------
--  Originale aus- und einblenden
-- ---------------------------------------------------------------------

local function keyOf(pos, model)
    return ('%d:%.1f:%.1f:%.1f'):format(model, pos.x, pos.y, pos.z)
end

local function hide(key, pos, model)
    if hidden[key] then return end
    hidden[key] = { pos = pos, model = model }
    -- "ExcludingScriptObjects": das Ebenbild selbst bleibt sichtbar
    CreateModelHideExcludingScriptObjects(pos.x, pos.y, pos.z, 0.5, model, true)
end

local function unhide(key)
    local entry = hidden[key]
    if not entry then return end
    hidden[key] = nil
    RemoveModelHide(entry.pos.x, entry.pos.y, entry.pos.z, 0.5, entry.model, false)
end

-- Liste des Servers übernehmen, gilt auch für später Joinende
local function applyState(list)
    local wanted = {}
    for _, prop in pairs(list or {}) do
        local key = keyOf(prop.pos, prop.model)
        wanted[key] = true
        pending[key] = nil
        hide(key, prop.pos, prop.model)
    end
    for key in pairs(hidden) do
        if not wanted[key] and not pending[key] then unhide(key) end
    end
end

AddStateBagChangeHandler(STATE_KEY, 'global', function(_, _, value) applyState(value) end)
CreateThread(function() applyState(GlobalState[STATE_KEY]) end)

-- ---------------------------------------------------------------------
--  Auswahl
-- ---------------------------------------------------------------------

function Props.CanGrab(entity)
    if not Config.Telekinesis.Props or not IsEntityAnObject(entity) then return false end
    if IsEntityAttached(entity) or IsObjectAPickup(entity) then return false end -- in Händen, an Fahrzeugen, Pickups

    -- Von anderen Scripts festgesetzte Props (Möbel, Shops, Werkbänke) in Ruhe lassen
    if IsEntityPositionFrozen(entity) and (NetworkGetEntityIsNetworked(entity) or IsEntityAMissionEntity(entity)) then
        return false
    end

    local model = GetEntityModel(entity)
    if blacklist[model] then return false end
    local min, max = GetModelDimensions(model)
    return math.max(max.x - min.x, max.y - min.y, max.z - min.z) <= Config.Telekinesis.MaxPropSize
end

-- Zielhilfe für kleine Props: das nächste direkt neben dem Zielpunkt
function Props.Near(point)
    local best, bestDistance = nil, 1.2
    for _, object in ipairs(GetGamePool('CObject')) do
        local distance = #(GetEntityCoords(object) - point)
        if distance < bestDistance and Props.CanGrab(object) then
            best, bestDistance = object, distance
        end
    end
    return best
end

-- ---------------------------------------------------------------------
--  Greifen und Loslassen
-- ---------------------------------------------------------------------

local function notifyServer(action, entity, pos)
    TriggerServerEvent(EVENT .. 'server:prop', action, NetworkGetNetworkIdFromEntity(entity), pos)
end

-- Liefert das Entity, das bewegt werden soll, oder nil
function Props.Take(entity)
    if NetworkGetEntityIsNetworked(entity) then
        notifyServer('hold', entity) -- falls es ein Ebenbild ist: nicht wegräumen, solange es gehalten wird
        return entity
    end

    local model, pos, rot = GetEntityModel(entity), GetEntityCoords(entity), GetEntityRotation(entity, 2)
    if not pcall(lib.requestModel, model, 2000) then return nil end

    local key = keyOf(pos, model)
    pending[key] = true
    hide(key, pos, model)
    Wait(0)
    if DoesEntityExist(entity) then -- schon verschobene Props erfasst das Ausblenden nicht
        SetEntityAsMissionEntity(entity, true, true)
        DeleteEntity(entity)
    end

    local clone = CreateObjectNoOffset(model, pos.x, pos.y, pos.z, true, true, false)
    SetModelAsNoLongerNeeded(model)
    if clone == 0 or not DoesEntityExist(clone) then
        pending[key] = nil
        unhide(key)
        return nil
    end
    SetEntityRotation(clone, rot.x, rot.y, rot.z, 2, true)
    clones[clone] = key
    notifyServer('create', clone, pos)

    -- Lehnt der Server ab, wird alles rückgängig gemacht
    SetTimeout(5000, function()
        if not pending[key] then return end
        pending[key] = nil
        unhide(key)
        if DoesEntityExist(clone) then DeleteEntity(clone) end
    end)
    return clone
end

-- Physik aufwecken, sonst reagieren stehende Props nicht
function Props.Wake(entity)
    FreezeEntityPosition(entity, false)
    SetEntityDynamic(entity, true)
    ActivatePhysics(entity)
end

-- fixed = true: das Prop hat keine Physik, Original sofort zurückstellen
function Props.Release(entity, fixed)
    if not DoesEntityExist(entity) or not NetworkGetEntityIsNetworked(entity) then return end
    notifyServer(fixed and clones[entity] and 'cancel' or 'release', entity)
    clones[entity] = nil
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for key in pairs(hidden) do unhide(key) end
end)
