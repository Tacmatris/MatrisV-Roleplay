-- Client-Hilfsfunktionen
Utils = {}

function Utils.on(name, fn) RegisterNetEvent(Shared.ev(name), fn) end
function Utils.emit(name, ...) TriggerServerEvent(Shared.ev(name), ...) end
function Utils.call(name, ...) return lib.callback.await(Shared.ev(name), false, ...) end

function Utils.notify(msg, ntype, duration)
    lib.notify({ title = _L('title'), description = msg, type = ntype or 'inform', duration = duration })
end

---------------------------------------------------------------------
-- Modelle, Animationen, Entities
---------------------------------------------------------------------
local FALLBACK = `prop_mp_cone_01`

function Utils.loadModel(model)
    if type(model) == 'string' then model = joaat(model) end
    if not IsModelInCdimage(model) then
        if Config.Debug then print(('[%s] Modell fehlt: %s – Fallback'):format(RES, model)) end
        model = FALLBACK
    end
    lib.requestModel(model, 10000)
    return model
end

function Utils.loadAnim(dict)
    if not dict or not DoesAnimDictExist(dict) then
        if Config.Debug then print(('[%s] Animations-Dict fehlt: %s'):format(RES, dict)) end
        return nil
    end
    lib.requestAnimDict(dict, 10000)
    return dict
end

function Utils.spawnObject(model, coords, heading, opts)
    opts = opts or {}
    model = Utils.loadModel(model)
    local obj = CreateObjectNoOffset(model, coords.x, coords.y, coords.z, opts.networked or false, false, false)
    SetEntityHeading(obj, heading or 0.0)
    if opts.ground then PlaceObjectOnGroundProperly(obj) end
    if opts.freeze ~= false then FreezeEntityPosition(obj, true) end
    if opts.noCollision then SetEntityCollision(obj, false, false) end
    SetModelAsNoLongerNeeded(model)
    return obj
end

function Utils.deleteEntity(ent)
    if ent and DoesEntityExist(ent) then
        SetEntityAsMissionEntity(ent, true, true)
        DeleteEntity(ent)
    end
end

function Utils.spawnPed(model, coords, scenario)
    model = Utils.loadModel(model)
    local ped = CreatePed(4, model, coords.x, coords.y, coords.z - 1.0, coords.w or 0.0, false, false)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    if scenario then TaskStartScenarioInPlace(ped, scenario, 0, true) end
    SetModelAsNoLongerNeeded(model)
    return ped
end

function Utils.playAnim(ped, dict, clip, flag, duration, blendIn)
    if not Utils.loadAnim(dict) then return end
    TaskPlayAnim(ped, dict, clip, blendIn or 8.0, -8.0, duration or -1, flag or 1, 0.0, false, false, false)
end

function Utils.attachProp(ped, model, bone, pos, rot)
    model = Utils.loadModel(model)
    local c = GetEntityCoords(ped)
    local obj = CreateObject(model, c.x, c.y, c.z + 0.2, true, true, false)
    AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, bone), pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(model)
    return obj
end

---------------------------------------------------------------------
-- NPC-Punkte: Ped wird nur in der Nähe gespawnt (0.00 ms im Idle)
---------------------------------------------------------------------
--- @param coords vector4, model hash, options target-options, blip {sprite,color,label}
function Utils.pedPoint(coords, model, options, scenario, blip)
    local ped
    if blip then Utils.blip(coords, blip.sprite, blip.color, blip.label, blip.scale) end
    return lib.points.new({
        coords = coords.xyz,
        distance = 60.0,
        onEnter = function()
            ped = Utils.spawnPed(model, coords, scenario or 'WORLD_HUMAN_STAND_IMPATIENT')
            Target.addEntity(ped, options)
        end,
        onExit = function()
            if ped then Target.removeEntity(ped, options) Utils.deleteEntity(ped) ped = nil end
        end,
    })
end

--- Prop-Punkt: lokales Prop + Target in der Nähe
function Utils.propPoint(model, coords, heading, options, distance, onSpawn, onDespawn)
    local obj
    local point = lib.points.new({
        coords = vector3(coords.x, coords.y, coords.z),
        distance = distance or 60.0,
        onEnter = function(self)
            obj = Utils.spawnObject(model, coords, heading)
            self.entity = obj
            if options then Target.addEntity(obj, options) end
            if onSpawn then onSpawn(obj, self) end
        end,
        onExit = function(self)
            if onDespawn then onDespawn(obj, self) end
            if obj then
                if options then Target.removeEntity(obj, options) end
                Utils.deleteEntity(obj)
            end
            obj, self.entity = nil, nil
        end,
    })
    return point
end

function Utils.blip(coords, sprite, color, label, scale)
    local b = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(b, sprite or 1)
    SetBlipColour(b, color or 0)
    SetBlipScale(b, scale or 0.75)
    SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label or _L('title'))
    EndTextCommandSetBlipName(b)
    return b
end

---------------------------------------------------------------------
-- Zahlungsart & Eingaben
---------------------------------------------------------------------
function Utils.choosePayment(price, title)
    local input = lib.inputDialog(title or _L('payment_title'), {
        { type = 'select', label = _L('payment_method', Shared.formatMoney(price)), required = true, default = Config.DefaultPayment,
          options = { { value = 'cash', label = _L('acc_cash') }, { value = 'bank', label = _L('acc_bank') } } },
    })
    return input and input[1] or nil
end

function Utils.confirm(header, content)
    return lib.alertDialog({ header = header, content = content, centered = true, cancel = true,
        labels = { confirm = _L('yes'), cancel = _L('no') } }) == 'confirm'
end

---------------------------------------------------------------------
-- Raycast & Platzierungsvorschau (mit Boden-Snap)
---------------------------------------------------------------------
local function rotToDir(rot)
    local z, x = math.rad(rot.z), math.rad(rot.x)
    local n = math.abs(math.cos(x))
    return vector3(-math.sin(z) * n, math.cos(z) * n, math.sin(x))
end
Utils.rotToDir = rotToDir

function Utils.raycast(dist, flags, ignore)
    local camPos, camRot = GetGameplayCamCoord(), GetGameplayCamRot(2)
    local dest = camPos + rotToDir(camRot) * (dist or 10.0)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(camPos.x, camPos.y, camPos.z, dest.x, dest.y, dest.z, flags or 1, ignore or cache.ped, 4)
    local status, hit, coords, _, entity = GetShapeTestResult(ray)
    while status == 1 do
        Wait(0)
        status, hit, coords, _, entity = GetShapeTestResult(ray)
    end
    return hit == 1, coords, entity
end

--- Boden unter einem Punkt suchen (nur Welt/Gelände, ignoriert das eigene Objekt)
--- @return vector3|nil groundPos, vector3|nil normal
function Utils.groundAt(pos, ignore)
    local from, to = pos + vector3(0.0, 0.0, 1.5), pos - vector3(0.0, 0.0, 4.0)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 1 | 16, ignore or cache.ped, 7)
    local status, hit, coords, normal = GetShapeTestResult(ray)
    while status == 1 do Wait(0) status, hit, coords, normal = GetShapeTestResult(ray) end
    if hit ~= 1 then return nil end
    return coords, normal
end

--- Objekt sauber auf den Boden legen: Unterkante des Modells auf die Oberfläche, an Hangneigung angepasst.
--- @return vector3 coords, number pitch, number roll
function Utils.snapToGround(ent, pos, heading)
    local ground, normal = Utils.groundAt(pos, ent)
    local minDim = GetModelDimensions(GetEntityModel(ent))
    local pitch, roll = 0.0, 0.0
    if ground then
        pos = vector3(pos.x, pos.y, ground.z)
        if Config.Placement.AlignToSlope and normal and normal.z > 0.5 then
            local h = math.rad(heading)
            local fwd, right = vector3(-math.sin(h), math.cos(h), 0.0), vector3(math.cos(h), math.sin(h), 0.0)
            local maxTilt = Config.Placement.MaxTilt or 20.0
            pitch = Shared.clamp(-math.deg(math.atan(fwd.x * normal.x + fwd.y * normal.y, normal.z)), -maxTilt, maxTilt)
            roll  = Shared.clamp(math.deg(math.atan(right.x * normal.x + right.y * normal.y, normal.z)), -maxTilt, maxTilt)
        end
    end
    local final = vector3(pos.x, pos.y, pos.z - minDim.z + (Config.Placement.GroundOffset or 0.0))
    SetEntityCoordsNoOffset(ent, final.x, final.y, final.z, false, false, false)
    SetEntityRotation(ent, pitch, roll, heading, 2, false)
    return final, pitch, roll
end

--- @return vector3|nil coords, number heading, vector2|nil rot (pitch, roll)
function Utils.placement(model, label)
    model = Utils.loadModel(model)
    local ghost = CreateObjectNoOffset(model, cache.coords.x, cache.coords.y, cache.coords.z, false, false, false)
    SetEntityAlpha(ghost, 160, false)
    SetEntityCollision(ghost, false, false)
    FreezeEntityPosition(ghost, true)
    local heading = GetEntityHeading(cache.ped)
    local result, rot
    local final, pitch, roll
    lib.showTextUI(_L('place_help', label or ''), { position = 'left-center', icon = 'hand-pointer' })
    while true do
        Wait(0)
        DisableControlAction(0, 24, true)  -- Angriff
        DisableControlAction(0, 25, true)  -- Zielen
        DisableControlAction(0, 14, true)  -- Mausrad
        DisableControlAction(0, 15, true)
        DisableControlAction(0, 140, true)
        if IsDisabledControlPressed(0, 14) or IsControlPressed(0, 174) then heading = heading - 2.5 end
        if IsDisabledControlPressed(0, 15) or IsControlPressed(0, 175) then heading = heading + 2.5 end
        local hit, coords = Utils.raycast(Config.Placement.MaxDistance + 2.0, 1 | 16, ghost)
        local valid = hit and #(coords - GetEntityCoords(cache.ped)) <= Config.Placement.MaxDistance
        if hit then
            final, pitch, roll = Utils.snapToGround(ghost, coords, heading)
        else
            SetEntityHeading(ghost, heading)
        end
        SetEntityDrawOutline(ghost, true)
        SetEntityDrawOutlineColor(valid and 40 or 220, valid and 200 or 40, 60, 200)
        if IsControlJustPressed(0, 38) and valid and final then
            result, rot = final, vector2(pitch, roll)
            break
        elseif IsControlJustPressed(0, 177) or IsControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 25) then
            break
        end
    end
    lib.hideTextUI()
    SetEntityDrawOutline(ghost, false)
    DeleteEntity(ghost)
    SetModelAsNoLongerNeeded(model)
    return result, heading % 360.0, rot
end

---------------------------------------------------------------------
-- NUI / HUD
---------------------------------------------------------------------
function Utils.nui(action, data) SendNUIMessage({ action = action, data = data }) end

--- Generisches HUD: { title, lines = {{label, value}}, bars = {{label, value (0-100), color}} }
function Utils.hud(data) Utils.nui('hud', data) end
function Utils.hudHide() Utils.nui('hud', false) end

--- Tabelle (Scoreboard/Scorekarte): { title, columns = {...}, rows = {{...}}, highlight = index }
function Utils.board(data) Utils.nui('board', data) end
function Utils.boardHide() Utils.nui('board', false) end

local focused = false
function Utils.focus(state, cursor)
    focused = state
    SetNuiFocus(state, cursor ~= false and state)
    SetNuiFocusKeepInput(false)
end
function Utils.isFocused() return focused end

--- Countdown/Startampel (blockierend)
function Utils.countdown(seconds, lights)
    Utils.nui('countdown', { seconds = seconds, lights = lights })
    for _ = seconds, 1, -1 do
        PlaySoundFrontend(-1, '3_2_1', 'HUD_MINI_GAME_SOUNDSET', true)
        Wait(1000)
    end
    PlaySoundFrontend(-1, 'GO', 'HUD_MINI_GAME_SOUNDSET', true)
end

function Utils.drawText3D(coords, text, scale)
    local onScreen, x, y = World3dToScreen2d(coords.x, coords.y, coords.z)
    if not onScreen then return end
    SetTextScale(scale or 0.35, scale or 0.35)
    SetTextFont(4)
    SetTextCentre(true)
    SetTextOutline()
    SetTextColour(255, 255, 255, 215)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x, y)
end

---------------------------------------------------------------------
-- Kamera
---------------------------------------------------------------------
function Utils.createCam(pos, pointAt, fov)
    local cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, fov or 50.0, false, 0)
    if pointAt then PointCamAtCoord(cam, pointAt.x, pointAt.y, pointAt.z) end
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 500, true, true)
    return cam
end

function Utils.destroyCam(cam)
    if cam then
        RenderScriptCams(false, true, 500, true, true)
        DestroyCam(cam, false)
    end
end

--- Teleport mit Bildschirm-Fade (nur für Aktivitäts-Starts/-Enden)
function Utils.fadeTeleport(coords, heading)
    DoScreenFadeOut(300)
    while not IsScreenFadedOut() do Wait(0) end
    SetEntityCoords(cache.ped, coords.x, coords.y, coords.z, false, false, false, false)
    if heading then SetEntityHeading(cache.ped, heading) end
    Wait(200)
    DoScreenFadeIn(300)
end

--- Kontext-Menü mit Highscores
function Utils.showHighscores(game, title, lowerIsBetter, formatter)
    local rows = Utils.call('highscores', game, lowerIsBetter) or {}
    local opts = {}
    for i, r in ipairs(rows) do
        opts[#opts + 1] = { title = ('%d. %s'):format(i, r.name), description = formatter and formatter(r.score) or tostring(r.score), icon = i <= 3 and 'trophy' or 'medal', readOnly = true }
    end
    if #opts == 0 then opts[1] = { title = _L('no_highscores'), readOnly = true } end
    lib.registerContext({ id = 'fz_hs', title = title or _L('highscores'), options = opts })
    lib.showContext('fz_hs')
end

--- Auf netzwerkweites Entity warten (nil bei Timeout)
function Utils.waitForNet(netId, timeout)
    local ok, ent = pcall(lib.waitFor, function()
        if NetworkDoesNetworkIdExist(netId) then
            local e = NetToEnt(netId)
            if DoesEntityExist(e) then return e end
        end
    end, nil, timeout or 5000)
    return ok and ent or nil
end
