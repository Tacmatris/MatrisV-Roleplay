if not lib then return end

---Props auf dem Boden. Jeder Client laesst sie selbst fallen (eigene Physik, siehe modules/dropphysics),
---der Werfer meldet die Endposition und alle anderen richten ihr Prop danach aus.
---Bewusst ohne Marker, Blip oder Text: Es ist nur das Prop zu sehen.
local Drops = {}

local Shared = require 'modules.drops.shared'
local Utils = require 'modules.utils.client'
local Physics = require 'modules.dropphysics.shared'
local Throwing = require 'modules.throwing.shared'

local cfg = Shared.cfg

---@class WorldDrop
---@field data table Daten vom Server
---@field point? CPoint
---@field entity? number
---@field zone? number
---@field moving? boolean
---@field prop? number Eintrag aus data/itemprops.lua, den dieser Client gerade zeigt
---@field substitute? boolean Das richtige Prop liess sich nicht laden, zu sehen ist ein Ersatz
---@field localRest? { coords: vector3, rotation: vector3 } Endlage auf diesem Client, bis der Server eine fuer alle festlegt
---@field reportAt? number

---@type table<string, WorldDrop>
local drops = {}

local currentInstance
local busy = false
local hooks

---Prop, das der Spieler gerade in der Hand haelt oder losgelassen hat, bis der Server den Wurf bestaetigt
---@type { entity: number, model: number, material: table, bone?: number, body?: DropBody }?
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
---Props, die sich gerade nicht laden lassen (Zeitpunkt des letzten Versuchs)
---@type table<number, number>
local failedModels = {}

local MODEL_RETRY = 60000

local function isUsable(model)
	return model and model ~= 0 and IsModelInCdimage(model) and IsModelValid(model)
end

---Ladenregal-Props ("v_ret_...") sind oft eine ganze Warenreihe. In die Hand und auf den Boden gehoert nur ein einzelnes Teil.
---@param name string | number
---@param hash number
local function isBulk(name, hash)
	if type(name) ~= 'string' or name:sub(1, 6) ~= 'v_ret_' then return false end

	local min, max = GetModelDimensions(hash)
	local size = max - min

	return math.max(size.x, size.y, size.z) > 0.45
end

---Das erste eingetragene Prop, das dieser Client wirklich kennt.
---@param name string
---@param prop number? Eintrag, den der Server fuer alle Spieler festgelegt hat
---@return number | false model, number? index Eintrag in data/itemprops.lua
function Drops.getModel(name, prop)
	local candidates = Shared.candidates(name)

	if candidates then
		if prop and candidates[prop] and isUsable(Shared.hash(candidates[prop])) then
			return Shared.hash(candidates[prop]), prop
		end

		local fallback, fallbackIndex

		for i = 1, #candidates do
			local hash = Shared.hash(candidates[i])

			if isUsable(hash) then
				if not isBulk(candidates[i], hash) then return hash, i end

				if not fallback then fallback, fallbackIndex = hash, i end
			end
		end

		if fallback then return fallback, fallbackIndex end
	end

	if Shared.isWeapon(name) then
		local hash = GetWeapontypeModel(joaat(name))

		return isUsable(hash) and hash or Shared.hash(cfg.weaponFallback)
	end

	return false
end

---Das Prop, das alle Spieler fuer diesen Drop sehen sollen.
---@param data table
---@return number model, number? index
local function modelFor(data)
	local model, index = data.model and Shared.hash(data.model), nil

	if not model and data.item then model, index = Drops.getModel(data.item, data.prop) end

	if isUsable(model) then return model, index end

	-- Geworfenes Item ohne eigenes Prop
	if data.item then
		model = Shared.hash(Throwing.cfg.fallbackProp)

		if isUsable(model) then return model end
	end

	model = cfg.bagModel and Shared.hash(cfg.bagModel) or client.dropmodel

	return isUsable(model) and model or `prop_med_bag_01b`
end

---@param model number
---@return boolean
local function loadModel(model)
	if HasModelLoaded(model) then return true end

	local failed = failedModels[model]

	if failed and GetGameTimer() - failed < MODEL_RETRY then return false end

	local success = pcall(lib.requestModel, model, 5000) and HasModelLoaded(model)

	failedModels[model] = not success and GetGameTimer() or nil

	return success
end

---Laedt das Prop eines Drops. Klappt das nicht, kommt vorerst der naechste Eintrag aus data/itemprops.lua dran.
---Der Ersatz bleibt nur so lange, bis sich das richtige Prop laden laesst (siehe repair).
---@param data table
---@return number model, number? index, boolean substitute
local function loadModelFor(data)
	local first, index = modelFor(data)

	if loadModel(first) then return first, index, false end

	local candidates = data.item and not data.model and Shared.candidates(data.item)

	for i = 1, candidates and #candidates or 0 do
		local model = Shared.hash(candidates[i])

		if model ~= first and isUsable(model) and loadModel(model) then return model, i, true end
	end

	return first, index, false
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

---@param model number
---@return vector3 centre Mitte des Models (relativ zu seinem Nullpunkt), vector3 half halbe Kantenlaengen
local function modelBox(model)
	local min, max = GetModelDimensions(model)

	return (min + max) / 2, (max - min) / 2
end

---@param entity number
---@return vector3
local function centreOf(entity)
	local centre = modelBox(GetEntityModel(entity))

	return GetOffsetFromEntityInWorldCoords(entity, centre.x, centre.y, centre.z)
end

---@param entity number
---@param material table
---@param position vector3 Mitte des Props
---@param velocity vector3
---@param spin vector3?
---@return DropBody
local function createBody(entity, material, position, velocity, spin)
	local _, half = modelBox(GetEntityModel(entity))
	local rotation = GetEntityRotation(entity, 2)

	spin = spin or vec3(0.0, 0.0, 0.0)

	return Physics.new({ half.x, half.y, half.z }, material,
		position.x, position.y, position.z,
		rotation.x, rotation.y, rotation.z,
		velocity.x, velocity.y, velocity.z,
		spin.x, spin.y, spin.z)
end

---Setzt das Prop dorthin, wo es laut Physik gerade ist.
---@param entity number
---@param body DropBody
local function placeBody(entity, body)
	-- Das Model dreht sich um seinen Nullpunkt, die Physik um seine Mitte
	local centre = modelBox(GetEntityModel(entity))
	local x, y, z = Physics.rotate(body, centre.x, centre.y, centre.z)
	local rx, ry, rz = Physics.toEuler(body.qw, body.qx, body.qy, body.qz)

	SetEntityRotation(entity, rx, ry, rz, 2, true)
	SetEntityCoordsNoOffset(entity, body.x - x, body.y - y, body.z - z, false, false, false)
end

---Ein Bild weiterrechnen.
---@param entity number
---@param body DropBody
---@param flags number
---@return boolean resting
local function stepBody(entity, body, flags)
	-- Der Luftwiderstand aus data/throwing.lua gilt nur im Flug, danach rollt es wie immer
	if body.airDrag then
		if body.impact > 0 then
			body.drag, body.airDrag = body.groundDrag, nil
		else
			body.drag = body.airDrag
		end
	end

	local resting = Physics.step(body, GetFrameTime(), function(x1, y1, z1, x2, y2, z2)
		local hit, coords, normal = raycast(vec3(x1, y1, z1), vec3(x2, y2, z2), flags, entity)

		if not hit then return false end

		return true, coords.x, coords.y, coords.z, normal.x, normal.y, normal.z
	end)

	placeBody(entity, body)

	return resting
end

---Laesst das Prop fallen, abprallen und ausrollen, bis es liegen bleibt.
---@param entity number
---@param body DropBody
---@param floor number Bodenhoehe am Startpunkt
---@param thrown boolean aus einem Fahrzeug geworfen
---@param isActive fun(): boolean false, sobald das Prop geloescht oder vom Server platziert wurde
---@param far boolean? gezielter Wurf: Dort hinten ist die Map evtl. noch nicht begehbar
---@return boolean
local function simulate(entity, body, floor, thrown, isActive, far)
	SetEntityCollision(entity, false, true)
	FreezeEntityPosition(entity, true)

	local origin = vec3(body.x, body.y, body.z)
	local started = GetGameTimer()
	local checked = started

	while GetGameTimer() - started < 15000 do
		Wait(0)

		if not isActive() then return false end

		-- Zu Fuss prallt es anfangs auch an Autos ab. Liegen bleiben darf es dort nicht, sonst schwebt es nach dem Wegfahren.
		local flags = (far and body.time < 7.0 or not thrown and body.time < 1.5) and 1 | 2 | 16 or 1 | 16

		if stepBody(entity, body, flags) then
			if flags & 2 == 0 then return true end

			local coords = vec3(body.x, body.y, body.z)

			if not raycast(coords + vec3(0.0, 0.0, 0.1), coords - vec3(0.0, 0.0, body.reach + 0.1), 2, entity) then return true end

			body.resting, body.calm, body.time = false, 0, 7.0
		end

		if GetGameTimer() - checked > 200 then
			checked = GetGameTimer()

			if far then
				RequestCollisionAtCoord(body.x, body.y, body.z)
				RequestCollisionAtCoord(body.x + body.vx, body.y + body.vy, body.z)
			end

			if fellThroughWorld(entity, origin) then break end

			-- Im Wasser langsam absinken
			local water, height = GetWaterHeight(body.x, body.y, body.z)
			local wet = water and height and height > body.z

			body.fluid, body.lift = wet and 2.0 or 0, wet and 0.7 or 0
		end
	end

	local position = vec3(body.x, body.y, body.z)

	layFlat(entity, groundBelow(position + vec3(0.0, 0.0, 0.3), entity) or rescueGround(position, origin, floor, entity))

	return true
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
	-- Sonst zerbricht z.B. eine Flasche nach einer Explosion nur auf manchen Clients
	SetEntityInvincible(entity, true)
	SetDisableFragDamage(entity, true)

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

	-- Scherben und Kaputtes laesst sich nicht aufheben
	if data.broken or data.litter and not cfg.litter.pickup then return end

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

	local options = {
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

	-- Duffletasche, Geldsack, Koffer: Jeder darf hineinschauen, ohne sie mitzunehmen
	if data.bag then
		options[2] = {
			name = ('%s_search'):format(dropId),
			label = 'Durchsuchen',
			icon = 'fas fa-magnifying-glass',
			distance = cfg.pickupDistance,
			canInteract = function()
				return not cache.vehicle and not PlayerData.dead and not LocalPlayer.state.invBusy
			end,
			onSelect = function()
				if lib.progressBar({
					duration = 2500,
					label = 'Tasche wird durchsucht',
					canCancel = true,
					disable = { move = true, combat = true, car = true },
					anim = { dict = 'amb@medic@standing@kneel@base', clip = 'base' },
				}) then
					client.openInventory('groundbag', dropId)
				end
			end,
		}
	end

	drop.zone = exports.ox_target:addSphereZone({
		coords = centreOf(drop.entity),
		radius = math.min(math.max(#(max - min) * 0.6, 0.35), 1.3),
		drawSprite = false, -- kein Punkt ueber dem Prop
		debug = false,
		options = options,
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

---Liegt das Prop schon genau so da, wie der Server es vorgibt?
---@param entity number
---@param coords vector3
---@param rotation vector3
---@return boolean
local function isAligned(entity, coords, rotation)
	if #(GetEntityCoords(entity) - coords) > 0.005 then return false end

	local turned = GetEntityRotation(entity, 2)
	local aw, ax, ay, az = Physics.fromEuler(turned.x, turned.y, turned.z)
	local bw, bx, by, bz = Physics.fromEuler(rotation.x, rotation.y, rotation.z)

	-- Unter etwa einem Grad sieht man keinen Unterschied
	return math.abs(aw * bw + ax * bx + ay * by + az * bz) > 0.99996
end

---@param entity number
---@param coords vector3
---@param rotation vector3
local function glideTo(entity, coords, rotation)
	local from, turned = GetEntityCoords(entity), GetEntityRotation(entity, 2)

	-- Kleine Abweichungen sanft ausgleichen, grosse sofort
	if #(from - coords) < 4.0 then
		local aw, ax, ay, az = Physics.fromEuler(turned.x, turned.y, turned.z)
		local bw, bx, by, bz = Physics.fromEuler(rotation.x, rotation.y, rotation.z)

		for i = 1, 14 do
			if not DoesEntityExist(entity) then return end

			local t = i / 15
			local position = from + (coords - from) * t
			local rx, ry, rz = Physics.toEuler(Physics.slerp(aw, ax, ay, az, bw, bx, by, bz, t))

			SetEntityRotation(entity, rx, ry, rz, 2, true)
			SetEntityCoordsNoOffset(entity, position.x, position.y, position.z, false, false, false)
			Wait(0)
		end
	end

	if not DoesEntityExist(entity) then return end

	SetEntityRotation(entity, rotation.x, rotation.y, rotation.z, 2, true)
	SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z, false, false, false)
end

local LEFT_HAND, RIGHT_HAND = 18905, 57005

-- Knochen, an denen GTA selbst Props in die Handflaeche haengt
local GRIP = { [LEFT_HAND] = 60309, [RIGHT_HAND] = 28422 }

---So liegt ein Prop in der Handflaeche (relativ zum Knochen aus GRIP).
---@param model number
---@return number x, number y, number z, number pitch
function Drops.gripOffset(model)
	local centre, half = modelBox(model)
	local x, y, z, pitch, height = -centre.x, -centre.y, -centre.z, 0.0, half.z

	-- Karten, Tueten, Handys: liegen im Model flach, in der Hand haelt man sie aufrecht
	if half.z < half.y * 0.8 then
		pitch, y, z, height = 90.0, centre.z, -centre.y, half.y
	end

	if height > 0.2 then z += 0.08 - height end

	return x, y, z, pitch
end

---Haengt das gehaltene Prop an eine Hand: mit der Mitte in die Handflaeche, Flaches hochkant, Grosses am oberen Rand.
---@param bone number
local function attachHeld(bone)
	if not held or held.bone == bone or not DoesEntityExist(held.entity) then return end

	held.bone = bone

	local index = GetPedBoneIndex(cache.ped, GRIP[bone])
	local x, y, z, pitch = Drops.gripOffset(held.model)

	if index == -1 then index = GetPedBoneIndex(cache.ped, bone) end

	AttachEntityToEntity(held.entity, cache.ped, index, x, y, z, pitch, 0.0, 0.0, true, true, false, true, 1, true)
end

---Zeigt das Item schon vor dem Loslassen in der Hand.
---@param model number
---@param bone number
---@param material table
local function hold(model, bone, material)
	local entity = createProp(model, GetEntityCoords(cache.ped))

	log('Prop in der Hand: %s (Model %s)', entity or 'FEHLER', model)

	if not entity then return end

	SetEntityCollision(entity, false, true)

	held = { entity = entity, model = model, material = material }
	attachHeld(bone)
end

---Mitte und Drehung des Props in der Hand, solange es noch gehalten wird.
---@return vector3? coords, vector3? rotation
local function heldPosition()
	if held and not held.body and DoesEntityExist(held.entity) then
		return centreOf(held.entity), GetEntityRotation(held.entity, 2)
	end
end

---Zufaellige Drehung beim Loslassen (rad/s), passend zum Material.
---@param material table
---@return vector3
local function randomSpin(material)
	local spin = material.spin or 5.0

	return vec3((math.random() * 2 - 1) * spin, (math.random() * 2 - 1) * spin, (math.random() * 2 - 1) * spin * 0.5)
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
	SetEntityRotation(entity, motion.rotation.x, motion.rotation.y, motion.rotation.z, 2, true)

	prop.body = createBody(entity, prop.material, motion.coords, motion.velocity, motion.spin)
	prop.body.airDrag, prop.body.groundDrag = motion.drag, prop.body.drag
	placeBody(entity, prop.body)

	CreateThread(function()
		while true do
			Wait(0)

			-- Sobald der Server den Wurf bestaetigt, rechnet simulate() mit demselben Koerper weiter
			if held ~= prop or not DoesEntityExist(entity) then return end

			stepBody(entity, prop.body, 1 | 16)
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
---@return number? entity, DropBody? body
local function takeHeld(model)
	local prop = held

	if not prop or not prop.body or prop.model ~= model or not DoesEntityExist(prop.entity) then return end

	held = nil

	return prop.entity, prop.body
end

---Meldet dem Server, wo das Prop hier liegen geblieben ist. Er nimmt die Lage des Werfers.
---Gibt es keinen (Tod, CustomDrop, Verbindung weg), zaehlt der erste Spieler in der Naehe.
---@param dropId string
---@param drop WorldDrop
local function reportRest(dropId, drop)
	drop.reportAt = GetGameTimer() + 5000

	TriggerServerEvent('ox_inventory:settleDrop', dropId, drop.localRest.coords, drop.localRest.rotation, drop.prop)
end

---@param dropId string
---@param motion table? nur direkt beim Wurf
local function spawn(dropId, motion)
	local drop = drops[dropId]

	if not drop or drop.entity or drop.loading then return end

	local data = drop.data

	drop.loading = true

	-- Model zuerst laden: Bei Tempo 200 machen ein paar Millisekunden viele Meter aus
	local model, prop, substitute = loadModelFor(data)
	-- Erst danach nachsehen: Waehrend des Ladens kann die Endposition vom Server gekommen sein
	local rest = data.settled and data or drop.localRest

	local origin, velocity = data.coords, vec3(0.0, 0.0, 0.0)

	if motion then
		origin, velocity = Drops.resolveMotion(motion)
	end

	local isOwner = drop.owner == cache.serverId
	local entity, body

	if motion and isOwner and not rest and not motion.replaced then
		entity, body = takeHeld(model)
	end

	if body then origin, velocity = vec3(body.x, body.y, body.z), vec3(body.vx, body.vy, body.vz) end

	entity = entity or createProp(model, rest and rest.coords or origin, rest and rest.rotation or motion and motion.rotation)

	drop.loading = nil

	log('Prop %s in der Welt: %s bei %s, Tempo %.1f, Entfernung %.1f', dropId, entity or 'FEHLER', origin, #velocity, #(GetEntityCoords(cache.ped) - origin))

	if not entity then
		drop.retryAt = GetGameTimer() + 30000
		return
	end

	-- Wurde waehrend des Ladens aufgehoben
	if drops[dropId] ~= drop then return Utils.DeleteEntity(entity) end

	drop.entity, drop.prop, drop.substitute = entity, prop, substitute

	if rest then
		freeze(entity)
		return createZone(dropId, drop)
	end

	local thrown = motion and motion.vehicle ~= nil
	local ground = groundBelow(origin + vec3(0.0, 0.0, 0.3), entity, 30.0)
	local floor = ground and ground.z or origin.z - 1.0

	drop.moving = true

	if not body then
		body = createBody(entity, Shared.material(data), origin, velocity, motion and motion.spin)
		body.airDrag, body.groundDrag = motion and motion.drag, body.drag
	end

	local rule = isOwner and motion and (motion.throw or motion.vehicle) and data.item and Throwing.breaking(data.item)
	local broke = false

	-- Nicht mehr aktiv, sobald der Server die Endposition geschickt hat oder das Prop weg ist
	local function isActive()
		if drop.entity ~= entity or not drop.moving or not DoesEntityExist(entity) then return false end

		-- Zu hart aufgeschlagen: Der Server macht daraus Scherben
		if rule and not broke and body.impact >= rule.speed then
			broke = true
			log('Prop %s zerbricht, Aufprall %.1f', dropId, body.impact)
			TriggerServerEvent('ox_inventory:dropBroke', dropId, vec3(body.x, body.y, body.z))
		end

		return true
	end

	CreateThread(function()
		local landed = simulate(entity, body, floor, thrown, isActive, motion and motion.throw)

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
			reportRest(dropId, drop)
		else
			drop.reportAt = GetGameTimer() + math.random(1000, 3000)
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

---Tauscht ein Prop aus, das anders aussieht als bei den anderen Spielern.
---@param dropId string
---@param drop WorldDrop
local function respawn(dropId, drop)
	local rest = not drop.data.settled and drop.localRest
	local motion

	-- Die Lage gehoert noch zum alten Prop: Das neue faellt an derselben Stelle kurz auf den Boden
	if rest then
		drop.localRest = nil
		motion = { owner = drop.owner, coords = rest.coords + vec3(0.0, 0.0, 0.15), velocity = vec3(0.0, 0.0, 0.0), rotation = rest.rotation, replaced = true }
	end

	despawn(drop)
	spawn(dropId, motion)
end

---Hier liegt nur ein Ersatz. Sobald sich das richtige Prop laden laesst, kommt es an seine Stelle.
---@param dropId string
---@param drop WorldDrop
local function repair(dropId, drop)
	local model = modelFor(drop.data)
	local failed = failedModels[model]

	if failed and GetGameTimer() - failed < MODEL_RETRY then return end

	drop.loading = true

	local success = loadModel(model)

	drop.loading = nil

	if success and drops[dropId] == drop and drop.entity and not drop.moving then respawn(dropId, drop) end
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
			elseif not missing and not drop.moving and not drop.loading then
				if drop.substitute then CreateThread(function() repair(dropId, drop) end) end

				if drop.localRest and not drop.data.settled and now >= (drop.reportAt or 0) then reportRest(dropId, drop) end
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

---Aufprall, den man hoert und sieht.
---@param coords vector3
---@param glass boolean
local function playBreak(coords, glass)
	local distance = #(GetEntityCoords(cache.ped) - coords)

	if distance > 60.0 then return end

	SendNUIMessage({ action = 'oxsSound', name = glass and 'glass' or 'crack', volume = 1.0 - distance / 60.0 })

	if pcall(lib.requestNamedPtfxAsset, 'core', 1000) then
		UseParticleFxAsset('core')
		StartParticleFxNonLoopedAtCoord(glass and 'ent_dst_glass_bulb' or 'ent_dst_elec_crackle', coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 1.0, false, false, false)
		RemoveNamedPtfxAsset('core')
	end
end

RegisterNetEvent('ox_inventory:dropBroken', function(dropId, coords, gone)
	if source == '' then return end

	local drop = drops[dropId]

	if drop and isVisible(drop.data) then
		playBreak(drop.entity and DoesEntityExist(drop.entity) and GetEntityCoords(drop.entity) or coords, gone)
	end

	if gone or not drop then return Drops.remove(dropId) end

	-- Bleibt als kaputter Gegenstand liegen
	drop.data.broken = true
	drop.data.litter = true
	removeZone(drop)
end)

RegisterNetEvent('ox_inventory:dropSettled', function(dropId, coords, rotation, prop)
	local drop = drops[dropId]

	if not drop then return end

	local data = drop.data

	data.coords = coords
	data.rotation = rotation
	data.settled = true
	data.prop = prop or data.prop

	if not isVisible(data) then return end

	local entity = drop.entity

	-- Das Prop liegt evtl. weit weg vom Wurfpunkt: Punkt neu setzen, Prop behalten
	drop.moving = nil
	createPoint(dropId, drop)

	if entity and DoesEntityExist(entity) then
		-- Der Server hat ein anderes Prop festgelegt, als hier liegt
		if data.prop and drop.prop ~= data.prop and not drop.substitute then
			return CreateThread(function() respawn(dropId, drop) end)
		end

		freeze(entity)

		if not isAligned(entity, coords, rotation) then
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
			return Drops.windowMotion(vehicle, ped, motion.side, motion.hand)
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

---@param side number -1 links, 1 rechts
---@return number bone
local function handOfSide(side)
	return side < 0 and LEFT_HAND or RIGHT_HAND
end

---Wie weit ist diese Hand von der Fahrzeugmitte Richtung Fenster draussen?
---@return number reach, vector3 coords
local function handReach(vehicle, ped, side, bone)
	local coords = GetWorldPositionOfEntityBone(ped, GetPedBoneIndex(ped, bone))

	return toVehicle(vehicle, coords).x * side, coords
end

---Fahrzeuge ohne Kabine: Da haelt man nichts aus dem Fenster.
---@param vehicle number
---@return string? kind
local function openVehicle(vehicle)
	local model = GetEntityModel(vehicle)

	if IsThisModelABicycle(model) then return 'bicycle' end
	if IsThisModelAQuadbike(model) then return 'quad' end
	if IsThisModelABike(model) then return 'bike' end
end

local WINDOWS = { 'window_lf', 'window_rf', 'window_lr', 'window_rr', 'window_lm', 'window_rm' }

---Das Fenster direkt neben dem Sitz. Gesucht wird nach der Lage im Fahrzeug, nicht nach der Sitznummer
---(bei Rechtslenkern sitzt der Fahrer am rechten Fenster).
---@param vehicle number
---@param ped number
---@param side number
---@return number? index, vector3? offset Lage relativ zum Fahrzeug
local function nearestWindow(vehicle, ped, side)
	local seat = toVehicle(vehicle, GetEntityCoords(ped))
	local best, index, offset = 1.1, nil, nil

	for i = 1, #WINDOWS do
		local bone = GetEntityBoneIndexByName(vehicle, WINDOWS[i])

		if bone ~= -1 then
			local position = toVehicle(vehicle, GetWorldPositionOfEntityBone(vehicle, bone))
			local distance = math.abs(position.y - seat.y)

			if position.x * side > 0.2 and distance < best then
				best, index, offset = distance, i - 1, position
			end
		end
	end

	return index, offset
end

---Abstand der Scheibe zur Fahrzeugmitte auf dieser Seite.
---@return number? line, number? height nil = kein Fenster (Motorrad)
local function windowLine(vehicle, ped, side)
	if openVehicle(vehicle) then return end

	local _, offset = nearestWindow(vehicle, ped, side)

	if offset then return offset.x * side, offset.z end

	local min, max = GetModelDimensions(GetEntityModel(vehicle))

	return math.min(side < 0 and -min.x or max.x, toVehicle(vehicle, GetEntityCoords(ped)).x * side + 0.75) - 0.15
end

---Wurf aus der Hand, vom eigenen Sitz durch das eigene Fenster.
---@param vehicle number
---@param ped number
---@param side number -1 links, 1 rechts
---@param hand number? Hand, die draussen ist
---@return vector3 coords, vector3 velocity
function Drops.windowMotion(vehicle, ped, side, hand)
	local right = GetOffsetFromEntityInWorldCoords(vehicle, 1.0, 0.0, 0.0) - GetEntityCoords(vehicle)
	local seat = GetEntityCoords(ped)
	local _, coords = handReach(vehicle, ped, side, hand or handOfSide(side))

	-- Ped ohne Handknochen (z.B. Tiere)
	if #(coords - seat) > 1.8 then coords = seat + vec3(0.0, 0.0, 0.35) end

	if ped == cache.ped then coords = heldPosition() or coords end

	-- Ist die Hand (z.B. auf dem Bildschirm eines Mitspielers) noch drinnen, startet das Item trotzdem vor der Scheibe
	local line, height = windowLine(vehicle, ped, side)

	if line then
		local offset = toVehicle(vehicle, coords)

		if offset.x * side < line + 0.05 then
			coords = GetOffsetFromEntityInWorldCoords(vehicle, (line + 0.05) * side, offset.y, math.max(offset.z, height or offset.z))
		end
	end

	return coords, GetEntityVelocity(vehicle) + right * (side * cfg.vehicle.side) + vec3(0.0, 0.0, cfg.vehicle.up)
end

---Links sitzen = links raus, rechts sitzen = rechts raus.
---@param vehicle number
---@param ped number
---@param seat number?
local function windowSide(vehicle, ped, seat)
	local x = toVehicle(vehicle, GetEntityCoords(ped)).x

	-- Motorrad oder Sitz in der Mitte: Fahrer links, Beifahrer rechts
	if math.abs(x) < 0.2 then return (seat or -1) % 2 == 0 and 1 or -1 end

	return x < 0 and -1 or 1
end

---@param vehicle number
---@param side number
---@param seat number?
---@return { dict: string, clip: string }
local function throwAnim(vehicle, side, seat)
	local class = GetVehicleClass(vehicle)
	local kind = openVehicle(vehicle) or class == 12 and 'van' or (class == 10 or class == 20) and 'truck' or 'default'
	local anims = cfg.vehicle.anims
	local row = (seat or -1) >= (openVehicle(vehicle) and 0 or 1) and 'rear' or 'front'
	local index = side < 0 and 1 or 2
	local set = anims[kind] or anims.default
	local anim = (set[row] or row == 'rear' and not openVehicle(vehicle) and anims.default.rear or set.front)[index]

	if not DoesAnimDictExist(anim.dict) then anim = anims.default[row][index] end

	return anim
end

---Welche Hand eine Animation nach draussen streckt, merkt sich der Client nach dem ersten Mal.
---@param anim { dict: string, clip: string }
---@param side number
---@return number bone
local function throwingHand(anim, side)
	local known = GetResourceKvpInt(('dropHand:%s:%s'):format(anim.dict, anim.clip))

	return (known == LEFT_HAND or known == RIGHT_HAND) and known or handOfSide(side)
end

---Wartet beim Ausholen, bis die Hand mit dem Item draussen ist.
---@param vehicle number
---@param side number
---@param anim { dict: string, clip: string }
---@param hand number Hand, die das Item haelt
---@return number hand Hand, die wirklich draussen ist
local function windUp(vehicle, side, anim, hand)
	local ped = cache.ped
	local line = windowLine(vehicle, ped, side)
	local other = hand == LEFT_HAND and RIGHT_HAND or LEFT_HAND
	local first, firstOther = handReach(vehicle, ped, side, hand), handReach(vehicle, ped, side, other)
	local started = GetGameTimer()
	local peak, decided = first, false

	while cache.vehicle == vehicle do
		Wait(0)

		local elapsed = GetGameTimer() - started

		if elapsed >= cfg.vehicle.release then break end

		local reach, reachOther = handReach(vehicle, ped, side, hand), handReach(vehicle, ped, side, other)

		first, firstOther = math.min(first, reach), math.min(firstOther, reachOther)

		-- Draussen ist die Hand, die sich nach aussen bewegt hat und dort weiter ist als die andere.
		-- Genau einmal entscheiden, sonst springt das Prop zwischen den Haenden.
		local isOther = reachOther > reach

		if not decided and (isOther and reachOther - firstOther or reach - first) > 0.12 then
			decided = true

			if isOther then
				hand, other = other, hand
				first, reach, peak = firstOther, reachOther, reachOther
			end

			SetResourceKvpInt(('dropHand:%s:%s'):format(anim.dict, anim.clip), hand)
			attachHeld(hand)
			log('Wurfhand: %s (%s %s)', hand == LEFT_HAND and 'links' or 'rechts', anim.dict, anim.clip)
		end

		peak = math.max(peak, reach)

		if decided and elapsed >= 150 and (line and reach >= line + 0.08 or peak - first > 0.15 and peak - reach > 0.04) then break end
	end

	return hand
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

	local gripped, rotation = heldPosition()

	if gripped then
		coords = gripped
	else
		local _, half = modelBox(model)
		local radius = math.max(half.x, half.y)

		-- Grosse Sachen vor den Koerper statt in ihn hinein
		if radius > 0.25 then coords += forward * radius end
	end

	-- Nicht durch Waende werfen
	local hit, wall = raycast(pedCoords, coords, 1 | 16, ped)

	if hit then coords = wall - forward * 0.15 end

	local ground = groundBelow(coords + vec3(0.0, 0.0, 0.5), ped, 5.0)

	if ground then
		coords = vec3(coords.x, coords.y, math.max(coords.z, ground.z + 0.03))
	end

	local speed = toss and cfg.foot.forward or cfg.foot.forward * 0.5
	local velocity = GetEntityVelocity(ped) * 0.8 + forward * speed + vec3(0.0, 0.0, toss and cfg.foot.up or 0.0)

	return {
		coords = coords,
		velocity = velocity,
		rotation = rotation or vec3(0.0, 0.0, GetEntityHeading(ped)),
	}
end

---@param vehicle number
---@param hand number?
---@return table motion
local function vehicleMotion(vehicle, hand)
	local side = windowSide(vehicle, cache.ped, cache.seat)
	local _, rotation = heldPosition()
	local coords, velocity = Drops.windowMotion(vehicle, cache.ped, side, hand)

	return {
		coords = coords,
		velocity = velocity,
		rotation = rotation or GetEntityRotation(vehicle, 2),
		vehicle = NetworkGetEntityIsNetworked(vehicle) and NetworkGetNetworkIdFromEntity(vehicle) or nil,
		side = side,
		seat = cache.seat,
		hand = hand or handOfSide(side),
		window = nearestWindow(vehicle, cache.ped, side),
	}
end

local openWindows = {}

---Fenster kurz oeffnen (nur wenn es zu und heil ist).
---@param motion { vehicle: number, side: number, seat: number, window?: number }
---@return boolean? rolling true, wenn das Fenster gerade erst aufgeht
function Drops.useWindow(motion)
	if not cfg.vehicle.window or not motion.vehicle or not NetworkDoesNetworkIdExist(motion.vehicle) then return end

	local vehicle = NetworkGetEntityFromNetworkId(motion.vehicle)

	if vehicle == 0 then return end

	local class = GetVehicleClass(vehicle)

	-- Motorraeder, Fahrraeder, Quads und Boote haben keine Fenster
	if class == 8 or class == 13 or class == 14 or openVehicle(vehicle) then return end

	local window = motion.window or (motion.seat or -1) + 1
	local key = ('%s:%s'):format(motion.vehicle, window)

	if window < 0 or window > 5 then return end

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
---@param force boolean? Auch Items ohne eigenes Prop (beim Werfen)
function Drops.drop(slot, count, force)
	if busy or not PlayerData.loaded or PlayerData.dead or PlayerData.cuffed then return end
	if LocalPlayer.state.invBusy or lib.progressActive() then return end

	local item = PlayerData.inventory[slot]

	if not item?.name then return end

	local ped = cache.ped

	if IsPedRagdoll(ped) or IsPedFalling(ped) then return end

	local model, prop = false, nil

	-- Das eingestellte Prop gilt fuer alle, auch wenn es sich hier gerade nicht laden laesst
	if Shared.canDrop(item.name) then model, prop = Drops.getModel(item.name) end

	if not model and force then model = modelFor({ item = item.name }) end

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

		model = loadModelFor({ item = item.name })

		local material = Shared.material({ item = item.name })
		local hand

		if cache.vehicle then
			local vehicle = cache.vehicle
			local side = windowSide(vehicle, ped, cache.seat)
			local anim = throwAnim(vehicle, side, cache.seat)

			hand = throwingHand(anim, side)

			local start = vehicleMotion(vehicle, hand)

			log('%sx %s aus dem Auto, Sitz %s, Seite %s, Fenster %s, Fahrzeug %s', count, item.name, start.seat, side < 0 and 'links' or 'rechts', start.window, start.vehicle)
			hold(model, hand, material)

			if Drops.useWindow(start) then Wait(cfg.vehicle.windowLead) end

			playThrow(anim, cfg.vehicle.duration)

			if cache.vehicle == vehicle then hand = windUp(vehicle, side, anim, hand) end
		else
			hold(model, RIGHT_HAND, material)
			playThrow(cfg.foot.anim, cfg.foot.anim.duration)
			Wait(cfg.foot.anim.release)
		end

		-- Waehrend der Animation kann man ein- oder aussteigen
		local motion = cache.vehicle and vehicleMotion(cache.vehicle, hand) or handMotion(model, nil, true)

		motion.spin = randomSpin(material)
		motion.throw = force or nil

		letGo(motion)

		-- Fenster ab jetzt noch kurz offen lassen
		if motion.vehicle then Drops.useWindow(motion) end

		local success, response = lib.callback.await('ox_inventory:dropItem', false, {
			slot = slot,
			count = count,
			motion = motion,
			prop = prop,
		})

		log('Server: %s %s', success, not success and response or '')

		if success then
			hooks.updateInventory(response.items, response.weight)

			-- Das fliegende Prop erst freigeben, wenn spawn() es uebernommen hat, sonst wuerde es geloescht und neu erstellt
			local deadline = GetGameTimer() + 1000

			while held and GetGameTimer() < deadline do Wait(0) end
		elseif response == 'no_prop' then
			lib.notify({ id = 'no_prop', type = 'error', description = NO_PROP })
		end
	end)

	busy = false
	releaseHeld()

	if not ok then warn(('Item konnte nicht abgelegt werden: %s'):format(err)) end
end

-- ---------------------------------------------------------------------------
-- Werfen
-- ---------------------------------------------------------------------------
---Grosse Sachen haelt der Charakter mit beiden Haenden vor dem Koerper.
local function attachBothHands()
	if not held or not DoesEntityExist(held.entity) then return end

	local centre, half = modelBox(held.model)

	held.bone = nil
	AttachEntityToEntity(held.entity, cache.ped, 0, -centre.x, 0.28 + half.y - centre.y, 0.12 - centre.z, 0.0, 0.0, 0.0, true, true, false, true, 2, true)
end

---Zielen und werfen. Mausrad = Weite, Q/E = wie fest, Linksklick = los, Rechtsklick = abbrechen.
---@param slot number
---@param count number?
function Drops.throw(slot, count)
	if busy or not PlayerData.loaded or PlayerData.dead or PlayerData.cuffed then return end
	if LocalPlayer.state.invBusy or lib.progressActive() then return end

	local item = PlayerData.inventory[slot]

	if not item?.name then return end

	local name = item.name

	count = math.floor(tonumber(count) or 1)

	if count < 1 then count = 1 elseif count > item.count then count = item.count end

	-- Aus dem Auto fliegt es wie bisher durchs Fenster
	if cache.vehicle then return Drops.drop(slot, count, true) end

	if IsPedRagdoll(cache.ped) or IsPedFalling(cache.ped) or IsPedSwimming(cache.ped) then return end

	local grams = item.weight / item.count * count
	local range = Throwing.range(name, grams)

	if LocalPlayer.state.invOpen then client.closeInventory() end

	if range <= 0 then
		lib.notify({ id = 'throw_heavy', type = 'inform', description = 'Das ist zu schwer zum Werfen.' })
		return Drops.drop(slot, count, true)
	end

	busy = true

	local anims = Throwing.cfg.anims
	local both = grams >= Throwing.cfg.twoHands
	local thrown = false

	local ok, err = pcall(function()
		if count == item.count then hooks.disarm(slot) end

		local model, prop = loadModelFor({ item = name })
		local material = Shared.material({ item = name })
		local stance = both and anims.carry or anims.aim

		hold(model, RIGHT_HAND, material)

		if both then attachBothHands() end

		lib.requestAnimDict(stance.dict)

		local Aim = require 'modules.throwing.client'
		local aim = Aim.run({
			label = item.metadata?.label or item.label,
			range = range,
			drag = Throwing.drag(name),
			stance = stance,
			ground = groundBelow,
			hand = function() return heldPosition() or GetEntityCoords(cache.ped) + vec3(0.0, 0.0, 0.5) end,
		})

		if not aim then return ClearPedSecondaryTask(cache.ped) end

		local current = PlayerData.inventory[slot]

		if current?.name ~= name or current.count < count then return ClearPedSecondaryTask(cache.ped) end

		local anim = both and anims.both or aim.hardness < 0.34 and anims.soft or aim.hardness < 0.67 and anims.medium or anims.hard

		playThrow(anim, anim.duration)
		Wait(anim.release)

		local motion = handMotion(model, nil, false)
		local speed, angle = Throwing.solve(aim.distance, aim.hardness, Throwing.drag(name), motion.coords.z - aim.target.z)
		local direction = vec3(aim.target.x - motion.coords.x, aim.target.y - motion.coords.y, 0.0)

		direction = #direction > 0.1 and direction / #direction or GetEntityForwardVector(cache.ped)

		motion.velocity = direction * (math.cos(angle) * speed) + vec3(0.0, 0.0, math.sin(angle) * speed)
		motion.spin = randomSpin(material)
		motion.throw = true
		motion.drag = Throwing.drag(name)

		letGo(motion)

		local success, response = lib.callback.await('ox_inventory:dropItem', false, { slot = slot, count = count, motion = motion, prop = Shared.candidates(name) and prop or nil })

		if success then
			thrown = true
			hooks.updateInventory(response.items, response.weight)

			local deadline = GetGameTimer() + 1000

			while held and GetGameTimer() < deadline do Wait(0) end
		end
	end)

	busy = false
	releaseHeld()

	if not ok then warn(('Item konnte nicht geworfen werden: %s'):format(err)) end

	return thrown
end

---Wo das alte Magazin beim Nachladen herunterfaellt.
---@param name string
---@return table? motion
function Drops.ejectMotion(name)
	if cache.vehicle then return end

	local model = Drops.getModel(name)

	if not model or not loadModel(model) then return end

	return handMotion(model, RIGHT_HAND, false)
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

	motion.spin = randomSpin(Shared.material({ litter = true }))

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
