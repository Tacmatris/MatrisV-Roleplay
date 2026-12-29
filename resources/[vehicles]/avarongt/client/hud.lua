-- Digitaltacho: NUI-Overlay und optional dieselbe Seite als DUI im Armaturenbrett.
-- Es wird nur gesendet, was sich geaendert hat; Zeiger glaettet der Browser selbst.
local H = Config.Hud

local dui, txdReady
local last = {}
local visible = false

local function cockpitOn()
    if not H.cockpit.enabled then return end
    local url = ('nui://%s/html/index.html?screen=1'):format(GetCurrentResourceName())
    if dui then
        SetDuiUrl(dui, url)
    else
        dui = CreateDui(url, H.cockpit.width, H.cockpit.height)
    end
    if not txdReady then
        txdReady = true
        CreateRuntimeTextureFromDuiHandle(CreateRuntimeTxd('avarongt_dui'), 'screen', GetDuiHandle(dui))
    end
    AddReplaceTexture(H.cockpit.txd, H.cockpit.txn, 'avarongt_dui', 'screen')
end

local function cockpitOff()
    if not dui then return end
    RemoveReplaceTexture(H.cockpit.txd, H.cockpit.txn)
    SetDuiUrl(dui, 'about:blank') -- Seite schlafen legen, Browser-Instanz behalten
end

local function send(msg)
    SendNUIMessage(msg)
    if dui and IsDuiAvailable(dui) then SendDuiMessage(dui, json.encode(msg)) end
end

local function setVisible(on)
    if on == visible then return end
    visible = on
    last = {}
    send({ type = 'show', value = on })
    -- andere HUD-Ressourcen koennen darauf reagieren und ihren Standardtacho ausblenden
    LocalPlayer.state:set('avarongtHud', on, false)
    TriggerEvent('avarongt:client:hud', on)
end

-- Natives liefern BOOL je nach Herkunft als true/false oder 1/0
local function yes(v) return v == true or v == 1 end

local function gearLabel(veh, speed, engine)
    if not engine then return 'P' end
    local gear = GetVehicleCurrentGear(veh)
    if gear == 0 then return 'R' end
    if speed < 1.0 and GetVehicleCurrentRpm(veh) < 0.25 then return 'N' end
    return tostring(gear)
end

local function read(veh)
    local speed = GetEntitySpeed(veh) * 3.6
    local engine = GetIsVehicleEngineRunning(veh)
    local _, lights, high = GetVehicleLightsState(veh)
    local indicators = GetVehicleIndicatorLights(veh)
    local override, wing, angle = Avaron.getAero()
    local bag = Entity(veh).state
    if not Avaron.isDriver then wing = bag.avarongt_wing or 'rest' end
    return {
        speed  = math.floor(speed + 0.5),
        gear   = gearLabel(veh, speed, engine),
        rpm    = engine and math.floor(GetVehicleCurrentRpm(veh) * 200 + 0.5) / 200 or 0,
        fuel   = math.floor(math.max(0.0, math.min(100.0, H.getFuel(veh))) + 0.5),
        temp   = math.floor(GetVehicleEngineTemperature(veh) + 0.5),
        left   = indicators & 1 ~= 0,   -- Bit 1 = links, Bit 2 = rechts
        right  = indicators & 2 ~= 0,
        lights = yes(lights),
        high   = yes(high),
        brake  = yes(GetVehicleHandbrake(veh)),
        mode   = Avaron.isDriver and Avaron.getMode() or bag.avarongt_mode or Config.DefaultMode,
        aero   = bag.avarongt_wingBroken and 'broken' or wing,
        manual = Avaron.isDriver and override ~= 'auto',
        angle  = math.floor(angle + 0.5),
    }
end

Avaron.on('enter', function(veh)
    if not H.enabled then return end
    CreateThread(function()
        cockpitOn()
        send({ type = 'config', redline = H.redline, maxRpm = H.maxRpm })
        while Avaron.veh == veh and DoesEntityExist(veh) do
            local show = (Avaron.isDriver or H.passenger) and not IsPauseMenuActive()
            setVisible(show)
            if show then
                local diff, changed = {}, false
                for k, v in pairs(read(veh)) do
                    if last[k] ~= v then last[k], diff[k], changed = v, v, true end
                end
                if changed then send({ type = 'data', value = diff }) end
            end
            Wait(show and H.intervalMs or 300)
        end
        setVisible(false)
        cockpitOff()
    end)
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    if H.cockpit.enabled and dui then
        RemoveReplaceTexture(H.cockpit.txd, H.cockpit.txn)
        DestroyDui(dui)
    end
    LocalPlayer.state:set('avarongtHud', false, false)
end)
