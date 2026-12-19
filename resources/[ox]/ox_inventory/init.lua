local function addDeferral(err)
    err = err:gsub("%^%d", "")

    AddEventHandler('playerConnecting', function(_, _, deferrals)
        deferrals.defer()
        deferrals.done(err)
    end)
end

-- Do not modify this file at all. This isn't a "config" file. You want to change
-- resource settings? Use convars like you were told in the documentation.
-- You did read the docs, right? Probably not, if you're here.
-- https://overextended.dev/ox_inventory#config

shared = {
    resource = GetCurrentResourceName(),
    framework = GetConvar('inventory:framework', 'vorp'),
    playerslots = GetConvarInt('inventory:slots', 40),
    playerweight = GetConvarInt('inventory:weight', 35000),
    target = GetConvarBool('inventory:target', false),
    police = json.decode(GetConvar('inventory:police', '["sheriff", "marshal", "police", "pinkerton"]')),
    networkdumpsters = GetConvarBool('inventory:networkdumpsters', false),
    -- RedM: wagons use the "trunk" inventory type, horses use the "glovebox" type (saddlebags)
    wagonstorage = GetConvarBool('inventory:wagonstorage', true),
    saddlebags = GetConvarBool('inventory:saddlebags', true),
}

shared.dropslots = GetConvarInt('inventory:dropslots', shared.playerslots)
shared.dropweight = GetConvarInt('inventory:dropweight', shared.playerweight)

do
    if type(shared.police) == 'string' then
        shared.police = { shared.police }
    end

    local police = table.create(0, shared.police and #shared.police or 0)

    for i = 1, #shared.police do
        police[shared.police[i]] = 0
    end

    shared.police = police
end

if IsDuplicityVersion() then
    server = {
        loghookrejection = GetConvarBool('inventory:loghookrejection', true),
        bulkstashsave = GetConvarBool('inventory:bulkstashsave', true),
        loglevel = GetConvarInt('inventory:loglevel', 1),
        randomprices = GetConvarBool('inventory:randomprices', false),
        randomloot = GetConvarBool('inventory:randomloot', true),
        evidencegrade = GetConvarInt('inventory:evidencegrade', 2),
        trimplate = GetConvarBool('inventory:trimplate', true),
        vehicleloot = json.decode(GetConvar('inventory:vehicleloot', [[
			[
				["consumable_canned_beans", 1, 2],
				["consumable_coffee", 1, 1],
				["consumable_bread", 1, 1, 60],
				["provision_rope", 1, 1, 30],
				["money", 25, 400],
				["money", 500, 2000, 5],
				["consumable_bandage", 1, 1, 40]
			]
		]])),
        dumpsterloot = json.decode(GetConvar('inventory:dumpsterloot', [[
			[
				["provision_empty_bottle", 1, 2],
				["provision_scrap_metal", 1, 2, 40],
				["money", 5, 60],
				["consumable_stale_bread", 1, 1]
			]
		]])),
        validhosts = json.decode(GetConvar('inventory:validhosts', [[
			{
                "r2.fivemanage.com": true,
                "i.fmfile.com": true
            }
		]])),
    }

    local accounts = json.decode(GetConvar('inventory:accounts', '["money", "gold"]'))
    server.accounts = table.create(0, #accounts)

    for i = 1, #accounts do
        server.accounts[accounts[i]] = 0
    end
else
    PlayerData = {}
    client = {
        player = lib.player:new(-1),
        autoreload = GetConvarBool('inventory:autoreload', false),
        screenblur = GetConvarBool('inventory:screenblur', true),
        screenfilter = GetConvar('inventory:screenfilter', 'OJDominoBlur'),
        -- RedM has no key mapping (RegisterKeyMapping); keys are polled controls.
        -- Accepts key names (see modules/utils/client.lua -> Utils.Keys) or control hashes.
        -- [ open inventory, open secondary (wagon/saddlebag/stash), toggle hotbar, interact, reload ]
        keys = json.decode(GetConvar('inventory:keys', '')) or { 'I', 'B', 'U', 'E', 'R' },
        enablekeys = json.decode(GetConvar('inventory:enablekeys', '[]')),
        aimedfiring = GetConvarBool('inventory:aimedfiring', false),
        giveplayerlist = GetConvarBool('inventory:giveplayerlist', false),
        weaponanims = GetConvarBool('inventory:weaponanims', false),
        itemnotify = GetConvarBool('inventory:itemnotify', true),
        weaponnotify = GetConvarBool('inventory:weaponnotify', true),
        imagepath = GetConvar('inventory:imagepath', 'nui://ox_inventory/web/images'),
        dropprops = GetConvarBool('inventory:dropprops', true),
        dropmodel = joaat(GetConvar('inventory:dropmodel', 'p_cottonbox01x')),
        weaponmismatch = GetConvarBool('inventory:weaponmismatch', true),
        ignoreweapons = json.decode(GetConvar('inventory:ignoreweapons', '[]')),
        suppresspickups = GetConvarBool('inventory:suppresspickups', true),
        disableweapons = GetConvarBool('inventory:disableweapons', false),
        disableweaponwheel = GetConvarBool('inventory:disableweaponwheel', true),
        disablesetupnotification = GetConvarBool('inventory:disablesetupnotification', false),
        enablestealcommand = GetConvarBool('inventory:enablestealcommand', true),
        gloveboxseatrestriction = GetConvarInt('inventory:gloveboxseatrestriction', 0) == 1
    }

    local ignoreweapons = table.create(0, (client.ignoreweapons and #client.ignoreweapons or 0) + 3)

    for i = 1, #client.ignoreweapons do
        local weapon = client.ignoreweapons[i]
        ignoreweapons[tonumber(weapon) or joaat(weapon)] = true
    end

    ignoreweapons[`WEAPON_UNARMED`] = true
    ignoreweapons[`WEAPON_FISHINGROD`] = true
    ignoreweapons[`WEAPON_MELEE_TORCH`] = true
    ignoreweapons[`WEAPON_MELEE_TORCH_CROWD`] = true
    ignoreweapons[`WEAPON_MELEE_LANTERN_ELECTRIC`] = true
    ignoreweapons[`WEAPON_KIT_CAMERA`] = true
    ignoreweapons[`WEAPON_KIT_CAMERA_ADVANCED`] = true
    ignoreweapons[`OBJECT`] = true

    client.ignoreweapons = ignoreweapons

    -- RedM markers use model hashes instead of GTA marker ids (0x94FDAE17 = cylinder)
    local fallbackmarker = {
        type = 0x94FDAE17,
        colour = { 150, 120, 80 },
        scale = { 0.6, 0.6, 0.2 }
    }

    client.shopmarker = json.decode(GetConvar('inventory:shopmarker', [[
        {
            "type": "0x94FDAE17",
            "colour": [196, 160, 90],
            "scale": [0.7, 0.7, 0.15]
        }
    ]])) or fallbackmarker

    client.evidencemarker = json.decode(GetConvar('inventory:evidencemarker', [[
        {
            "type": "0x94FDAE17",
            "colour": [110, 80, 50],
            "scale": [0.5, 0.5, 0.15]
        }
    ]])) or fallbackmarker

    client.craftingmarker = json.decode(GetConvar('inventory:craftingmarker', [[
        {
            "type": "0x94FDAE17",
            "colour": [150, 110, 40],
            "scale": [0.5, 0.5, 0.15]
        }
    ]])) or fallbackmarker

    client.dropmarker = json.decode(GetConvar('inventory:dropmarker', [[
        {
            "type": "0x94FDAE17",
            "colour": [140, 50, 30],
            "scale": [0.4, 0.4, 0.12]
        }
    ]])) or fallbackmarker

    -- marker type may be passed as a string ("0x94FDAE17") through convars
    for _, marker in pairs({ client.shopmarker, client.evidencemarker, client.craftingmarker, client.dropmarker }) do
        if type(marker.type) == 'string' then marker.type = tonumber(marker.type) or joaat(marker.type) end
    end
end

function shared.print(...) print(string.strjoin(' ', ...)) end

function shared.info(...) lib.print.info(string.strjoin(' ', ...)) end

---Throws a formatted type error.
---```lua
---error("expected %s to have type '%s' (received %s)")
---```
---@param variable string
---@param expected string
---@param received string
function TypeError(variable, expected, received)
    error(("expected %s to have type '%s' (received %s)"):format(variable, expected, received))
end

-- People like ignoring errors for some reason
local function spamError(err)
    shared.ready = false

    CreateThread(function()
        while true do
            Wait(10000)
            CreateThread(function()
                error(err, 0)
            end)
        end
    end)

    addDeferral(err)
    error(err, 0)
end

---@param name string
---@return table
---@deprecated
function data(name)
    if shared.server and shared.ready == nil then return {} end
    local file = ('data/%s.lua'):format(name)
    local datafile = LoadResourceFile(shared.resource, file)
    local path = ('@@%s/%s'):format(shared.resource, file)

    if not datafile then
        warn(('no datafile found at path %s'):format(path:gsub('@@', '')))
        return {}
    end

    local func, err = load(datafile, path)

    if not func or err then
        shared.ready = false
        ---@diagnostic disable-next-line: return-type-mismatch
        return spamError(err)
    end

    return func()
end

if not lib then
    return spamError('ox_inventory requires the ox_lib resource, refer to the documentation.')
end

local success, msg = lib.checkDependency('oxmysql', '2.7.3')

if success then
    success, msg = lib.checkDependency('ox_lib', '3.36.4')
end

if not success then
    return spamError(msg)
end

if not LoadResourceFile(shared.resource, 'web/build/index.html') then
    return spamError(
        'UI has not been built. Run "bun install && bun run build" (or npm) inside ox_inventory/web, see README.md')
end

-- No we're not going to support qtarget any longer.
if shared.target and GetResourceState('ox_target') ~= 'started' then
    shared.target = false
    warn('ox_target is not loaded - it should start before ox_inventory')
end

if lib.context == 'server' then
    shared.ready = false
    return require 'server'
end

require 'client'
