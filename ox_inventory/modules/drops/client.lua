if not lib then return end

---Props auf dem Boden. Jeder Client laesst sie selbst fallen (echte GTA-Physik, nicht vernetzt),
---der Werfer meldet die Endposition und alle anderen richten ihr Prop danach aus.
---Bewusst ohne Marker, Blip oder Text: Es ist nur das Prop zu sehen.
local Drops = {}

local Shared = require 'modules.drops.shared'
local Utils = require 'modules.utils.client'

local cfg = Shared.cfg

---@class WorldDrop
---@field data table Daten vom Server
---@field point? CPoint
---@field entity? number
---@field zone? number
---@field moving? boolean

---@type table<string, WorldDrop>
local drops = {}

local currentInstance
local busy = false
local hooks

---Prop, das der Spieler gerade in der Hand haelt oder losgelassen hat, bis der Server den Wurf bestaetigt
---@type { entity: number, model: number, bone?: number, position?: vector3, velocity?: vector3 }?
local held

---Mit /dropdebug (nur Admins) schreibt jeder Schritt eines Wurfs eine Zeile in die F8-Konsole.
local debugging = false

local function log(text, ...)
	if debugging then print(('[Wurf] ' .. text):format(...)) end
end

RegisterNetEvent('ox_inventory:dropDebug', function()
	if source == '' then return end

	debugging = not debugging
	lib.notify({ type = 'inform', description = debugging and 'Wurf-Diagnose an: Item wegwerfen, dann F8 öffnen.' or 'Wurf-Diagnose aus.' })
end)

local NO_PROP = 'Das kannst du nicht auf den Boden legen. Wirf es in einen Mülleimer.'

-- ---------------------------------------------------------------------------
-- Models
-- ---------------------------------------------------------------------------
local modelCache = {}

local function isUsable(model)
	return model and model ~= 0 and IsModelInCdimage(model) and IsModelValid(model)
end

---Das erste eingetragene Prop, das dieser Client wirklich kennt.
---@param name string
---@return number | false
function Drops.getModel(name)
	local cached = modelCache[name]

	if cached ~= nil then return cached end

	local model = false
	local candidates = Shared.candidates(name)

	if candidates then
		for i = 1, #candidates do
			local hash = Shared.hash(candidates[i])

			if isUsable(hash) then
				model = hash
				break
			end
		end
	end

	if not model and Shared.isWeapon(name) then
		local hash = GetWeapontypeModel(joaat(name))

		model = isUsable(hash) and hash or Shared.hash(cfg.weaponFallback)
	end

	modelCache[name] = model
	return model
end

---@param data table
local function modelFor(data)
	local model = data.model and Shared.hash(data.model) or data.item and Drops.getModel(data.item)

	if isUsable(model) then return model end

	model = cfg.bagModel and Shared.hash(cfg.bagModel) or client.dropmodel

	return isUsable(model) and model or `prop_med_bag_01b`
end

-- ---------------------------------------------------------------------------
-- Boden und Lage
-- ---------------------------------------------------------------------------
---@param from vector3
---@param to vector3
---@param flags number
---@param ignore number?
---@return boolean hit, vector3 coords, vector3 normal, number entity
local function raycast(from, to, flags, ignore)
	local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags, ignore or 0, 4)
	local _, hit, coords, normal, entity = GetShapeTestResult(handle)

	hit = hit == true or hit == 1

	-- Ein Treffer neben der Strecke ist Unsinn (kommt mit fxv2_oal auf manchen Builds vor)
	if hit and #(coords - from) + #(to - coords) > #(to - from) + 0.5 then hit = false end

	return hit, coords, normal, entity
end

---Boden unterhalb eines Punktes (Welt und feste Objekte).
---@param coords vector3
---@param ignore number?
---@param depth number?
---@return vector3?
local function groundBelow(coords, ignore, depth)
	local hit, ground = raycast(coords, coords - vec3(0.0, 0.0, depth or 100.0), 1 | 16, ignore)

	if hit then return ground end

	local found, z = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z, false)

	if found and z <= coords.z then return vec3(coords.x, coords.y, z) end
end

---Ersatz, wenn unter einem Prop kein Boden mehr ist (Map noch nicht geladen oder durchgefallen).
---@param coords vector3
---@param origin vector3 Startpunkt des Wurfs
---@param floor number Bodenhoehe am Startpunkt
---@param ignore number?
---@return vector3
local function rescueGround(coords, origin, floor, ignore)
	return groundBelow(vec3(coords.x, coords.y, origin.z + 0.5), ignore, 60.0) or vec3(coords.x, coords.y, floor)
end

---Tiefster Punkt des Props in der Welt, unabhaengig von seiner Drehung.
---@param entity number
local function lowestPoint(entity)
	local min, max = GetModelDimensions(GetEntityModel(entity))
	local lowest = math.huge

	for i = 0, 7 do
		local corner = GetOffsetFromEntityInWorldCoords(entity,
			i & 1 == 0 and min.x or max.x,
			i & 2 == 0 and min.y or max.y,
			i & 4 == 0 and min.z or max.z)

		if corner.z < lowest then lowest = corner.z end
	end

	return lowest
end

---Legt ein Prop auf seine flachste Seite, z.B. eine Flasche auf die Seite.
---@param entity number
---@param ground vector3
local function layFlat(entity, ground)
	local min, max = GetModelDimensions(GetEntityModel(entity))
	local size = max - min
	local heading = GetEntityRotation(entity, 2).z
	local pitch, roll = 0.0, 0.0

	if size.y < size.z and size.y <= size.x then
		pitch = 90.0
	elseif size.x < size.z and size.x < size.y then
		roll = 90.0
	end

	SetEntityRotation(entity, pitch, roll, heading, 2, true)
	SetEntityCoordsNoOffset(entity, ground.x, ground.y, ground.z, false, false, false)

	local offset = ground.z - lowestPoint(entity)

	SetEntityCoordsNoOffset(entity, ground.x, ground.y, ground.z + offset + 0.005, false, false, false)
end

---@param entity number
local function freeze(entity)
	FreezeEntityPosition(entity, true)
	-- Ohne Kollision, damit herumliegende Items keine Autos ausbremsen
	SetEntityCollision(entity, false, false)
end

-- ---------------------------------------------------------------------------
-- Fallen lassen
-- ---------------------------------------------------------------------------
---@param entity number
---@param origin vector3
---@return boolean
local function fellThroughWorld(entity, origin)
	local coords = GetEntityCoords(entity)

	return coords.z < origin.z - 3.0 and not groundBelow(coords + vec3(0.0, 0.0, 0.2), entity, 1000.0)
end

---Eigene Flugbahn mit Aufprall und Ausrollen. Fuer Props, die in GTA keine Physik haben, und fuer alles,
---was aus einem Fahrzeug fliegt: Bei Tempo verliert GTA kleine Props sonst oder sie fallen durch die Map.
---@param entity number
---@param velocity vector3
---@param floor number
---@param flags number
---@param isActive fun(): boolean
---@return boolean
local function ballistic(entity, velocity, floor, flags, isActive)
	SetEntityCollision(entity, false, true)
	FreezeEntityPosition(entity, true)

	local position = GetEntityCoords(entity)
	local rotation = GetEntityRotation(entity, 2)
	local origin = position
	local started = GetGameTimer()
	local checked = started

	while GetGameTimer() - started < 8000 do
		Wait(0)

		if not isActive() then return false end

		local dt = math.min(GetFrameTime(), 0.05)

		velocity -= vec3(0.0, 0.0, 9.81 * dt)

		local step = velocity * dt
		local hit, coords, normal = raycast(position, position + step, flags, entity)

		if hit then
			local impact = velocity.x * normal.x + velocity.y * normal.y + velocity.z * normal.z

			velocity = (velocity - normal * (impact * 1.35)) * 0.6
			position = coords + normal * 0.02

			if normal.z > 0.5 and #velocity < 0.9 then break end
		else
			position += step
			rotation += vec3(260.0, 90.0, 140.0) * dt * math.min(#velocity / 6.0, 1.0)
		end

		SetEntityCoordsNoOffset(entity, position.x, position.y, position.z, false, false, false)
		SetEntityRotation(entity, rotation.x, rotation.y, rotation.z, 2, true)

		if GetGameTimer() - checked > 300 then
			checked = GetGameTimer()

			if fellThroughWorld(entity, origin) then break end
		end
	end

	layFlat(entity, groundBelow(position + vec3(0.0, 0.0, 0.3), entity) or rescueGround(position, origin, floor, entity))

	return true
end

---Wartet, bis das Prop liegen bleibt.
---@param entity number
---@param velocity vector3
---@param floor number Bodenhoehe am Startpunkt
---@param isActive fun(): boolean false, sobald das Prop geloescht oder vom Server platziert wurde
---@return boolean
local function waitForRest(entity, velocity, floor, isActive)
	local origin = GetEntityCoords(entity)
	local started = GetGameTimer()
	local calm, checked = 0, false

	while true do
		Wait(100)

		if not isActive() then return false end

		local elapsed = GetGameTimer() - started
		local coords = GetEntityCoords(entity)

		if not checked and elapsed >= 250 then
			checked = true

			-- Haengt noch in der Luft: Dieses Model hat keine Physik
			if not DoesEntityHavePhysics(entity) or #(coords - origin) < 0.03 and not HasEntityCollidedWithAnything(entity) then
				local ground = groundBelow(coords, entity)

				if ground and lowestPoint(entity) - ground.z > 0.1 then
					return ballistic(entity, velocity, floor, 1 | 2 | 16, isActive)
				end
			end
		end

		if fellThroughWorld(entity, origin) then
			layFlat(entity, rescueGround(coords, origin, floor, entity))
			return true
		end

		if #GetEntityVelocity(entity) < 0.06 then
			calm += 1

			if calm >= 5 then
				-- Auf einem Auto oder Spieler nicht einfrieren, sonst schwebt es nach dem Wegfahren
				local onTop = raycast(coords + vec3(0.0, 0.0, 0.1), coords - vec3(0.0, 0.0, 0.6), 2 | 4 | 8, entity)

				if not onTop then return true end

				calm = 0
			end
		else
			calm = 0
		end

		if elapsed > 15000 then
			-- Rollt immer noch oder treibt im Wasser
			local ground = groundBelow(coords + vec3(0.0, 0.0, 0.2), entity)

			if ground and lowestPoint(entity) - ground.z > 0.1 then
				layFlat(entity, ground)
			end

			return true
		end
	end
end

---@param model number
---@param coords vector3
---@param rotation vector3?
---@return number?
local function createProp(model, coords, rotation)
	local success = pcall(lib.requestModel, model, 5000)

	if not success or not HasModelLoaded(model) then
		warn(('Prop %s konnte nicht geladen werden.'):format(model))
		return
	end

	local entity = CreateObjectNoOffset(model, coords.x, coords.y, coords.z, false, true, true)

	SetModelAsNoLongerNeeded(model)

	if not entity or entity == 0 then
		warn(('Prop %s konnte nicht erstellt werden.'):format(model))
		return
	end

	SetEntityAsMissionEntity(entity, true, true)
	SetEntityVisible(entity, true, false)
	-- Kleine Props blendet GTA sonst schon nach wenigen Metern aus
	SetEntityLodDist(entity, math.floor(cfg.renderDistance) + 30)

	if rotation then
		SetEntityRotation(entity, rotation.x, rotation.y, rotation.z, 2, true)
	end

	return entity
end

-- ---------------------------------------------------------------------------
-- Aufheben (ox_target)
-- ---------------------------------------------------------------------------
local function playPickup()
	Utils.PlayAnim(0, 'pickup_object', 'pickup_low', 5.0, 1.5, 1000, 48, 0.0, false, false, false)
end

---@param dropId string
local function pickup(dropId)
	local drop = drops[dropId]

	if not drop or busy or cache.vehicle or PlayerData.dead or LocalPlayer.state.invBusy then return end

	if drop.data.litter then
		playPickup()
		return TriggerServerEvent('ox_inventory:pickupLitter', dropId)
	end

	if not drop.data.item then
		return client.openInventory('drop', dropId)
	end

	busy = true
	playPickup()

	local success, response = lib.callback.await('ox_inventory:pickupDrop', false, dropId)

	busy = false

	if success == 'open' then
		client.openInventory('drop', dropId)
	elseif response then
		lib.notify({ type = 'error', description = locale(response) })
	end
end

---@param drop WorldDrop
local function removeZone(drop)
	if drop.zone then
		exports.ox_target:removeZone(drop.zone, true)
		drop.zone = nil
	end
end

---@param dropId string
---@param drop WorldDrop
local function createZone(dropId, drop)
	removeZone(drop)

	local data = drop.data

	if data.litter and not cfg.litter.pickup then return end

	local min, max = GetModelDimensions(GetEntityModel(drop.entity))
	local label, icon

	if data.litter then
		label, icon = 'Müll aufheben', 'fas fa-trash'
	elseif data.item then
		label = (data.count or 1) > 1 and ('Aufheben: %sx %s'):format(data.count, data.label or data.item) or ('Aufheben: %s'):format(data.label or data.item)
		icon = 'fas fa-hand'
	else
		label, icon = 'Durchsuchen', 'fas fa-bag-shopping'
	end

	drop.zone = exports.ox_target:addSphereZone({
		coords = GetEntityCoords(drop.entity),
		radius = math.min(math.max(#(max - min) * 0.6, 0.35), 1.3),
		drawSprite = false, -- kein Punkt ueber dem Prop
		debug = false,
		options = {
			{
				name = dropId,
				label = label,
				icon = icon,
				distance = cfg.pickupDistance,
				canInteract = function()
					return not cache.vehicle and not PlayerData.dead
				end,
				onSelect = function()
					pickup(dropId)
				end,
			}
		}
	})
end

-- ---------------------------------------------------------------------------
-- Verwaltung
-- ---------------------------------------------------------------------------
---@param drop WorldDrop
local function despawn(drop)
	removeZone(drop)

	local entity = drop.entity
	drop.entity = nil
	drop.moving = nil

	if entity then Utils.DeleteEntity(entity) end
end

---@param entity number
---@param coords vector3
---@param rotation vector3
local function glideTo(entity, coords, rotation)
	local from = GetEntityCoords(entity)

	-- Kleine Abweichungen sanft ausgleichen, grosse sofort
	if #(from - coords) < 4.0 then
		for i = 1, 10 do
			if not DoesEntityExist(entity) then return end

			local position = from + (coords - from) * (i / 10)
			SetEntityCoordsNoOffset(entity, position.x, position.y, position.z, false, false, false)
			Wait(0)
		end
	end

	if not DoesEntityExist(entity) then return end

	SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z, false, false, false)
	SetEntityRotation(entity, rotation.x, rotation.y, rotation.z, 2, true)
end

local LEFT_HAND, RIGHT_HAND = 18905, 57005

---Haengt das gehaltene Prop an eine Hand (auch waehrend des Ausholens umsteckbar).
---@param bone number
local function attachHeld(bone)
	if not held or held.bone == bone or not DoesEntityExist(held.entity) then return end

	held.bone = bone
	AttachEntityToEntity(held.entity, cache.ped, GetPedBoneIndex(cache.ped, bone), 0.1, 0.03, bone == LEFT_HAND and 0.03 or -0.03, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
end

---Zeigt das Item schon vor dem Loslassen in der Hand.
---@param model number
---@param bone number
local function hold(model, bone)
	local entity = createProp(model, GetEntityCoords(cache.ped))

	log('Prop in der Hand: %s (Model %s)', entity or 'FEHLER', model)

	if not entity then return end

	SetEntityCollision(entity, false, true)

	held = { entity = entity, model = model }
	attachHeld(bone)
end

---Laesst das Prop sofort los. Es fliegt schon, waehrend der Server noch antwortet,
---sonst wuerde es bei hohem Ping an der Hand kleben bleiben.
---@param motion table
local function letGo(motion)
	local prop = held

	if not prop or not DoesEntityExist(prop.entity) then return end

	local entity = prop.entity

	DetachEntity(entity, true, false)
	SetEntityCollision(entity, false, true)
	FreezeEntityPosition(entity, true)

	prop.position, prop.velocity = motion.coords, motion.velocity
	SetEntityCoordsNoOffset(entity, prop.position.x, prop.position.y, prop.position.z, false, false, false)

	CreateThread(function()
		while true do
			Wait(0)

			if held ~= prop or not DoesEntityExist(entity) then return end

			local dt = math.min(GetFrameTime(), 0.05)
			local velocity = prop.velocity - vec3(0.0, 0.0, 9.81 * dt)
			local position = prop.position + velocity * dt

			-- Den Aufprall uebernimmt danach die normale Flugbahn
			if raycast(prop.position, position, 1 | 16, entity) then return end

			prop.position, prop.velocity = position, velocity
			SetEntityCoordsNoOffset(entity, position.x, position.y, position.z, false, false, false)
		end
	end)
end

local function releaseHeld()
	if held then
		Utils.DeleteEntity(held.entity)
		held = nil
	end
end

---Uebernimmt das losgelassene Prop mitten im Flug, damit genau dieses Prop auf dem Boden landet.
---@param model number
---@param coords vector3
---@param velocity vector3
---@return number? entity, vector3 coords, vector3 velocity
local function takeHeld(model, coords, velocity)
	local prop = held

	if not prop or not prop.position or prop.model ~= model or not DoesEntityExist(prop.entity) then return nil, coords, velocity end

	held = nil

	return prop.entity, prop.position, prop.velocity
end

---@param dropId string
---@param motion table? nur direkt beim Wurf
local function spawn(dropId, motion)
	local drop = drops[dropId]

	if not drop or drop.entity or drop.loading then return end

	local data = drop.data

	drop.loading = true

	local rest = data.settled and data or drop.localRest
	local model = modelFor(data)

	-- Model zuerst laden: Bei Tempo 200 machen ein paar Millisekunden viele Meter aus
	pcall(lib.requestModel, model, 5000)

	local origin, velocity = data.coords, vec3(0.0, 0.0, 0.0)

	if motion then
		origin, velocity = Drops.resolveMotion(motion)
	end

	local isOwner = drop.owner == cache.serverId
	local entity

	if motion and isOwner and not rest then
		entity, origin, velocity = takeHeld(model, origin, velocity)
	end

	entity = entity or createProp(model, rest and rest.coords or origin, rest and rest.rotation or motion and motion.rotation)

	drop.loading = nil

	log('Prop %s in der Welt: %s bei %s, Tempo %.1f, Entfernung %.1f', dropId, entity or 'FEHLER', origin, #velocity, #(GetEntityCoords(cache.ped) - origin))

	if not entity then
		drop.retryAt = GetGameTimer() + 30000
		return
	end

	-- Wurde waehrend des Ladens aufgehoben
	if drops[dropId] ~= drop then return Utils.DeleteEntity(entity) end

	drop.entity = entity

	if rest then
		freeze(entity)
		return createZone(dropId, drop)
	end

	local thrown = motion and motion.vehicle ~= nil
	local ground = groundBelow(origin + vec3(0.0, 0.0, 0.3), entity, 30.0)
	local floor = ground and ground.z or origin.z - 1.0

	drop.moving = true

	if not thrown then
		SetEntityDynamic(entity, true)
		SetEntityHasGravity(entity, true)
		SetEntityCollision(entity, true, true)
		FreezeEntityPosition(entity, false)
		ActivatePhysics(entity)

		if motion then
			local ped = GetPlayerPed(GetPlayerFromServerId(motion.owner))

			if ped ~= 0 then SetEntityNoCollisionEntity(entity, ped, false) end

			SetEntityVelocity(entity, velocity.x, velocity.y, velocity.z)
			SetEntityAngularVelocity(entity, math.random(-40, 40) / 10, math.random(-40, 40) / 10, math.random(-20, 20) / 10)
		end
	end

	-- Nicht mehr aktiv, sobald der Server die Endposition geschickt hat oder das Prop weg ist
	local function isActive()
		return drop.entity == entity and drop.moving and DoesEntityExist(entity)
	end

	CreateThread(function()
		local landed

		if thrown then
			landed = ballistic(entity, velocity, floor, 1 | 16, isActive)
		else
			landed = waitForRest(entity, velocity, floor, isActive)
		end

		if not landed then
			log('Prop %s: Flug abgebrochen (noch da: %s)', dropId, DoesEntityExist(entity))

			if drop.entity == entity then drop.moving = nil end
			return
		end

		drop.moving = nil
		freeze(entity)

		local coords, rotation = GetEntityCoords(entity), GetEntityRotation(entity, 2)

		drop.localRest = { coords = coords, rotation = rotation }

		log('Prop %s liegt bei %s, Entfernung %.1f, sichtbar %s', dropId, coords, #(GetEntityCoords(cache.ped) - coords), IsEntityVisible(entity))

		if isOwner then
			TriggerServerEvent('ox_inventory:settleDrop', dropId, coords, rotation)
		end

		createZone(dropId, drop)
	end)
end

---@param drop WorldDrop
local function removePoint(drop)
	if drop.point then
		drop.point:remove()
		drop.point = nil
	end
end

---@param dropId string
---@param drop WorldDrop
local function createPoint(dropId, drop)
	removePoint(drop)

	drop.point = lib.points.new({
		coords = drop.data.coords,
		distance = cfg.renderDistance,
		inv = 'prop', -- wird von der Inventar-Taste ignoriert
		onEnter = function()
			CreateThread(function() spawn(dropId) end)
		end,
		onExit = function(self)
			-- Der Punkt wurde nach der Landung ersetzt: Der alte darf das Prop nicht mehr loeschen
			if drop.point ~= self then return end

			-- Ein Prop im Flug (z.B. aus dem fahrenden Auto) darf erst zu Ende fallen
			if drop.moving then
				CreateThread(function()
					while drop.moving do Wait(200) end

					local coords = GetEntityCoords(cache.ped)

					if drop.entity and #(coords - GetEntityCoords(drop.entity)) > cfg.renderDistance then despawn(drop) end
				end)
			else
				despawn(drop)
			end
		end,
	})
end

---@param data table
local function isVisible(data)
	return not data.instance or data.instance == currentInstance
end

---@param dropId string
---@param data table
---@param motion table?
local function add(dropId, data, motion)
	if drops[dropId] then Drops.remove(dropId) end

	local drop = { data = data, owner = motion and motion.owner }

	drops[dropId] = drop

	if not isVisible(data) then return end

	createPoint(dropId, drop)

	if motion and #(GetEntityCoords(cache.ped) - data.coords) <= cfg.renderDistance then
		CreateThread(function() spawn(dropId, motion) end)
	end
end

---@param dropId string
function Drops.remove(dropId)
	local drop = drops[dropId]

	if not drop then return end

	drops[dropId] = nil
	removePoint(drop)
	despawn(drop)
end

---Holt Props zurueck, die in der Naehe liegen muessten, aber fehlen
---(z.B. von einem anderen Script geloescht oder beim schnellen Wegfahren verloren).
CreateThread(function()
	while true do
		Wait(1000)

		local coords, now = GetEntityCoords(cache.ped), GetGameTimer()

		for dropId, drop in pairs(drops) do
			local missing = not drop.entity or not DoesEntityExist(drop.entity)

			if missing and not drop.loading and now >= (drop.retryAt or 0) and isVisible(drop.data) then
				local position = not drop.data.settled and drop.localRest?.coords or drop.data.coords

				if #(coords - position) <= cfg.renderDistance then
					log('Prop %s fehlt und wird neu erstellt', dropId)
					despawn(drop)
					CreateThread(function() spawn(dropId) end)
				end
			end
		end
	end
end)

function Drops.clear()
	for dropId in pairs(drops) do Drops.remove(dropId) end
end

---@param list table<string, table>
function Drops.load(list)
	Drops.clear()
	currentInstance = LocalPlayer.state.instance

	for dropId, data in pairs(list or {}) do add(dropId, data) end
end

---@param instance any
function Drops.setInstance(instance)
	currentInstance = instance

	for dropId, drop in pairs(drops) do
		if drop.data.instance then
			removePoint(drop)
			despawn(drop)

			if isVisible(drop.data) then createPoint(dropId, drop) end
		end
	end
end

RegisterNetEvent('ox_inventory:createDrop', function(dropId, data, _, _, motion)
	if source == '' then return end

	add(dropId, data, motion)

	if motion and motion.vehicle and motion.owner ~= cache.serverId then Drops.useWindow(motion) end
end)

RegisterNetEvent('ox_inventory:createLitter', function(id, data, _, motion)
	if source == '' then return end

	add(id, data, motion)

	if motion.vehicle and motion.owner ~= cache.serverId then Drops.useWindow(motion) end
end)

RegisterNetEvent('ox_inventory:removeDrop', function(dropId)
	Drops.remove(dropId)
end)

RegisterNetEvent('ox_inventory:dropSettled', function(dropId, coords, rotation)
	local drop = drops[dropId]

	if not drop then return end

	local data = drop.data

	data.coords = coords
	data.rotation = rotation
	data.settled = true

	if not isVisible(data) then return end

	local entity = drop.entity

	-- Das Prop liegt evtl. weit weg vom Wurfpunkt: Punkt neu setzen, Prop behalten
	drop.moving = nil
	createPoint(dropId, drop)

	if entity and DoesEntityExist(entity) then
		freeze(entity)

		if #(GetEntityCoords(entity) - coords) > 0.02 then
			removeZone(drop)
			glideTo(entity, coords, rotation)
		end

		if drop.entity == entity and not drop.zone then createZone(dropId, drop) end

		if #(GetEntityCoords(cache.ped) - coords) > cfg.renderDistance then despawn(drop) end
	end
end)

-- ---------------------------------------------------------------------------
-- Wurf berechnen
-- ---------------------------------------------------------------------------
---Startpunkt und Geschwindigkeit genau in dem Moment, in dem das Prop erscheint.
---@param motion table
---@return vector3 coords, vector3 velocity
function Drops.resolveMotion(motion)
	if motion.vehicle and NetworkDoesNetworkIdExist(motion.vehicle) then
		local vehicle = NetworkGetEntityFromNetworkId(motion.vehicle)
		local player = GetPlayerFromServerId(motion.owner)
		local ped = player ~= -1 and GetPlayerPed(player) or 0

		if vehicle ~= 0 and ped ~= 0 then
			return Drops.windowMotion(vehicle, ped, motion.side)
		end
	end

	return motion.coords, motion.velocity
end

---Position relativ zum Fahrzeug.
---Wichtig: Mit "use_experimental_fxv2_oal" (fxmanifest.lua) nehmen Natives keinen vector3 an,
---Koordinaten muessen immer einzeln als x, y, z uebergeben werden.
---@param vehicle number
---@param coords vector3
---@return vector3
local function toVehicle(vehicle, coords)
	return GetOffsetFromEntityGivenWorldCoords(vehicle, coords.x, coords.y, coords.z)
end

---Die Hand, die gerade weiter aus dem Fenster zeigt.
---@param vehicle number
---@param ped number
---@param side number -1 links, 1 rechts
---@param current number? Hand, die das Item gerade haelt
---@return number bone, number reach Abstand zur Fahrzeugmitte Richtung Fenster, vector3 coords
local function throwingHand(vehicle, ped, side, current)
	current = current or side < 0 and LEFT_HAND or RIGHT_HAND

	local other = current == LEFT_HAND and RIGHT_HAND or LEFT_HAND
	local coords = GetWorldPositionOfEntityBone(ped, GetPedBoneIndex(ped, current))
	local otherCoords = GetWorldPositionOfEntityBone(ped, GetPedBoneIndex(ped, other))
	local reach = toVehicle(vehicle, coords).x * side
	local otherReach = toVehicle(vehicle, otherCoords).x * side

	if otherReach > reach + 0.15 then return other, otherReach, otherCoords end

	return current, reach, coords
end

---Wurf aus der Hand, vom eigenen Sitz durch das eigene Fenster.
---@param vehicle number
---@param ped number
---@param side number -1 links, 1 rechts
---@return vector3 coords, vector3 velocity
function Drops.windowMotion(vehicle, ped, side)
	local right = GetOffsetFromEntityInWorldCoords(vehicle, 1.0, 0.0, 0.0) - GetEntityCoords(vehicle)
	local seat = GetEntityCoords(ped)
	local _, _, coords = throwingHand(vehicle, ped, side)

	-- Ped ohne Handknochen (z.B. Tiere)
	if #(coords - seat) > 1.8 then coords = seat + vec3(0.0, 0.0, 0.35) end

	return coords, GetEntityVelocity(vehicle) * 0.97 + right * (side * cfg.vehicle.side) + vec3(0.0, 0.0, cfg.vehicle.up)
end

---Wartet beim Ausholen, bis die Hand am Fenster ist bzw. am weitesten draussen war.
---@param vehicle number
---@param side number
local function windUp(vehicle, side)
	local min, max = GetModelDimensions(GetEntityModel(vehicle))
	local door = math.min(side < 0 and -min.x or max.x, toVehicle(vehicle, GetEntityCoords(cache.ped)).x * side + 1.2) - 0.1
	local started = GetGameTimer()
	local first, peak

	while cache.vehicle == vehicle do
		local bone, reach = throwingHand(vehicle, cache.ped, side, held and held.bone)
		local elapsed = GetGameTimer() - started

		attachHeld(bone)

		first = first or reach
		peak = math.max(peak or reach, reach)

		if elapsed >= cfg.vehicle.release then return end
		if elapsed >= 200 and peak - first > 0.15 and (reach >= door or peak - reach > 0.04) then return end

		Wait(0)
	end
end

---@param vehicle number
---@param ped number
local function windowSide(vehicle, ped)
	return toVehicle(vehicle, GetEntityCoords(ped)).x < 0 and -1 or 1
end

---@param model number
---@param bone number?
---@param toss boolean?
---@return table motion
local function handMotion(model, bone, toss)
	local ped = cache.ped
	local coords = GetWorldPositionOfEntityBone(ped, GetPedBoneIndex(ped, bone or 57005))
	local pedCoords = GetEntityCoords(ped)
	local forward = GetEntityForwardVector(ped)

	if #(coords - pedCoords) > 2.5 then coords = pedCoords end

	local min, max = GetModelDimensions(model)
	local radius = math.max(max.x - min.x, max.y - min.y) / 2

	-- Grosse Sachen vor den Koerper statt in ihn hinein
	if radius > 0.25 then coords += forward * radius end

	-- Nicht durch Waende werfen
	local hit, wall = raycast(pedCoords, coords, 1 | 16, ped)

	if hit then coords = wall - forward * 0.15 end

	local ground = groundBelow(coords + vec3(0.0, 0.0, 0.5), ped, 5.0)

	if ground then
		coords = vec3(coords.x, coords.y, math.max(coords.z, ground.z - min.z + 0.05))
	end

	local speed = toss and cfg.foot.forward or cfg.foot.forward * 0.5
	local velocity = GetEntityVelocity(ped) * 0.8 + forward * speed + vec3(0.0, 0.0, toss and cfg.foot.up or 0.0)

	return {
		coords = coords,
		velocity = velocity,
		rotation = vec3(0.0, 0.0, GetEntityHeading(ped)),
	}
end

---@param vehicle number
---@return table motion
local function vehicleMotion(vehicle)
	local side = windowSide(vehicle, cache.ped)
	local coords, velocity = Drops.windowMotion(vehicle, cache.ped, side)

	return {
		coords = coords,
		velocity = velocity,
		rotation = GetEntityRotation(vehicle, 2),
		vehicle = NetworkGetEntityIsNetworked(vehicle) and NetworkGetNetworkIdFromEntity(vehicle) or nil,
		side = side,
		seat = cache.seat,
	}
end

local openWindows = {}

---Fenster kurz oeffnen (nur wenn es zu und heil ist).
---@param motion { vehicle: number, side: number, seat: number }
---@return boolean? rolling true, wenn das Fenster gerade erst aufgeht
function Drops.useWindow(motion)
	if not cfg.vehicle.window or not motion.vehicle or not NetworkDoesNetworkIdExist(motion.vehicle) then return end

	local vehicle = NetworkGetEntityFromNetworkId(motion.vehicle)

	if vehicle == 0 then return end

	local class = GetVehicleClass(vehicle)

	-- Motorraeder, Fahrraeder und Boote haben keine Fenster
	if class == 8 or class == 13 or class == 14 then return end

	local window = (motion.seat or -1) + 1
	local key = ('%s:%s'):format(motion.vehicle, window)

	if window < 0 or window > 3 then return end

	if openWindows[key] then
		openWindows[key] = GetGameTimer()
		return
	end

	if not IsVehicleWindowIntact(vehicle, window) then return end

	openWindows[key] = GetGameTimer()
	RollDownWindow(vehicle, window)

	CreateThread(function()
		while GetGameTimer() - openWindows[key] < cfg.vehicle.windowOpenTime do Wait(100) end

		openWindows[key] = nil

		if DoesEntityExist(vehicle) then RollUpWindow(vehicle, window) end
	end)

	return true
end

---@param anim { dict: string, clip: string }
---@param duration number
local function playThrow(anim, duration)
	pcall(Utils.PlayAnim, 0, anim.dict, anim.clip, 8.0, 4.0, duration, 48, 0.0, false, false, false)
end

-- ---------------------------------------------------------------------------
-- Ablegen
-- ---------------------------------------------------------------------------
---@param slot number
---@param count number? leer oder 0 = alles
function Drops.drop(slot, count)
	if busy or not PlayerData.loaded or PlayerData.dead or PlayerData.cuffed then return end
	if LocalPlayer.state.invBusy or lib.progressActive() then return end

	local item = PlayerData.inventory[slot]

	if not item?.name then return end

	local ped = cache.ped

	if IsPedRagdoll(ped) or IsPedFalling(ped) then return end

	local model = Shared.canDrop(item.name) and Drops.getModel(item.name)

	if not model then
		return lib.notify({ id = 'no_prop', type = 'error', description = NO_PROP })
	end

	count = math.floor(tonumber(count) or 0)

	if count < 1 or count > item.count then count = item.count end

	busy = true

	-- Bei einem Fehler darf das Ablegen nicht dauerhaft gesperrt bleiben
	local ok, err = pcall(function()
		-- Im Auto erst das Inventar schliessen, dann sieht man den Wurf
		if cache.vehicle and LocalPlayer.state.invOpen then
			client.closeInventory()

			local current = PlayerData.inventory[slot]

			if current?.name ~= item.name or current.count < count then
				return log('Abbruch: Slot %s hat sich geaendert', slot)
			end
		end

		if count == item.count then hooks.disarm(slot) end

		pcall(lib.requestModel, model, 5000)

		if cache.vehicle then
			local anims = cfg.vehicle.anims

			local start = vehicleMotion(cache.vehicle)

			log('%sx %s aus dem Auto, Sitz %s, Seite %s, Fahrzeug %s', count, item.name, start.seat, start.side, start.vehicle)
			hold(model, start.side < 0 and LEFT_HAND or RIGHT_HAND)

			if Drops.useWindow(start) then Wait(cfg.vehicle.windowLead) end

			playThrow(anims[cache.seat] or (start.side < 0 and anims[1] or anims[2]), cfg.vehicle.duration)

			if cache.vehicle then windUp(cache.vehicle, start.side) end
		else
			hold(model, RIGHT_HAND)
			playThrow(cfg.foot.anim, cfg.foot.anim.duration)
			Wait(cfg.foot.anim.release)
		end

		-- Waehrend der Animation kann man ein- oder aussteigen
		local motion = cache.vehicle and vehicleMotion(cache.vehicle) or handMotion(model, nil, true)

		letGo(motion)

		-- Fenster ab jetzt noch kurz offen lassen
		if motion.vehicle then Drops.useWindow(motion) end

		local success, response = lib.callback.await('ox_inventory:dropItem', false, {
			slot = slot,
			count = count,
			motion = motion,
		})

		log('Server: %s %s', success, not success and response or '')

		if success then
			hooks.updateInventory(response.items, response.weight)
		elseif response == 'no_prop' then
			lib.notify({ id = 'no_prop', type = 'error', description = NO_PROP })
		end
	end)

	busy = false
	releaseHeld()

	if not ok then warn(('Item konnte nicht abgelegt werden: %s'):format(err)) end
end

---Laesst einen leeren Becher fallen. Auch fuer andere Scripts: exports.ox_inventory:dropLitter('prop_cs_paper_cup')
---@param model string | number
---@param bone number? Knochen, an dem der Becher hing
---@return boolean
function Drops.litter(model, bone)
	if not model or not Shared.isLitter(model) then return false end

	if not isUsable(Shared.hash(model)) then
		model = cfg.litter.fallback

		if not model or not Shared.isLitter(model) then return false end
	end

	local motion

	if cache.vehicle then
		motion = vehicleMotion(cache.vehicle)
		Drops.useWindow(motion)
	else
		motion = handMotion(Shared.hash(model), bone or 60309, false)
	end

	TriggerServerEvent('ox_inventory:dropLitter', Shared.hash(model), motion)

	return true
end

exports('dropLitter', Drops.litter)

---Nach dem Benutzen eines Items: War ein Becher in der Hand, faellt er jetzt herunter.
---@param prop table | table[] | nil
function Drops.litterAfterUse(prop)
	if type(prop) ~= 'table' then return end

	local list = prop[1] and prop or { prop }

	for i = 1, #list do
		local entry = list[i]

		if type(entry) == 'table' and entry.model and Drops.litter(entry.model, entry.bone) then return end
	end
end

---@param callbacks { disarm: fun(slot: number), updateInventory: fun(items: table, weight: number) }
function Drops.init(callbacks)
	hooks = callbacks
end

AddEventHandler('onResourceStop', function(resource)
	if resource ~= cache.resource then return end

	if held then DeleteEntity(held.entity) end

	for _, drop in pairs(drops) do
		if drop.entity then DeleteEntity(drop.entity) end
	end
end)

return Drops
