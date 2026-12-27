-- Abstand zur Insel, ab dem auf das Insel-Wasser umgeschaltet wird. Der zweite Wert
-- ist groesser, damit es an der Grenze nicht hin und her springt.
local WATER_ON, WATER_OFF = 2200.0, 2800.0
-- Standard-Wasserbereich von GTA V
local VANILLA_WATER = { -4000, -4000, 4500, 8000 }

local islandWater = false

local function distanceToIsland(pos)
    local b = Liberty.bounds
    local dx = math.max(b[1] - pos.x, 0.0, pos.x - b[3])
    local dy = math.max(b[2] - pos.y, 0.0, pos.y - b[4])
    return math.sqrt(dx * dx + dy * dy)
end

local function setIslandWater(enabled)
    if enabled then
        if not LoadWaterFromPath(GetCurrentResourceName(), 'water_liberty.xml') then
            print('^1[liberty-island] water_liberty.xml konnte nicht geladen werden^7')
            ResetWater()
            return
        end
        SetWaterAreaClipRect(table.unpack(Liberty.water))
    else
        ResetWater()
        SetWaterAreaClipRect(table.unpack(VANILLA_WATER))
    end
    islandWater = enabled
end

-- Ohne diese Erweiterung zerstoert GTA Flugzeuge und Boote, die die Karte verlassen.
CreateThread(function()
    while true do
        ExtendWorldBoundaryForPlayer(-16000.0, -16000.0, -1000.0)
        ExtendWorldBoundaryForPlayer(16000.0, 16000.0, 3000.0)
        Wait(0)
    end
end)

CreateThread(function()
    while true do
        local distance = distanceToIsland(GetEntityCoords(PlayerPedId()))
        if not islandWater and distance < WATER_ON then
            setIslandWater(true)
        elseif islandWater and distance > WATER_OFF then
            setIslandWater(false)
        end
        Wait(1000)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and islandWater then
        setIslandWater(false)
    end
end)

-- /liberty: Teleport zum Testen, siehe server.lua
RegisterNetEvent('liberty-island:teleport', function()
    local target = Liberty.offset + vector3(-111.49, 826.17, 14.78)
    local ped = PlayerPedId()
    DoScreenFadeOut(500)
    while not IsScreenFadedOut() do Wait(0) end
    FreezeEntityPosition(ped, true)
    SetEntityCoordsNoOffset(ped, target.x, target.y, target.z + 1.0, false, false, false)
    local timeout = GetGameTimer() + 20000
    repeat
        RequestCollisionAtCoord(target.x, target.y, target.z)
        Wait(100)
    until HasCollisionLoadedAroundEntity(ped) or GetGameTimer() > timeout
    FreezeEntityPosition(ped, false)
    DoScreenFadeIn(500)
end)
