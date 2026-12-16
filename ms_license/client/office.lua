-- Bürgeramt: ox_target (Zone oder NPC) und Menü
local L = Config.Locale
local O = Config.Office

local function result(ok, res)
    if ok then
        if type(res) == 'number' then
            lib.notify({ type = 'success', description = L.photo_done:format(res) })
        end
    elseif res then
        lib.notify({ type = 'error', description = L[res] or tostring(res) })
    end
end

local function openOffice()
    local data = lib.callback.await('ms_license:office:getOptions', false)
    if not data then return lib.notify({ type = 'error', description = L.too_far }) end

    local options = {}
    if Config.Photo.Enabled then
        options[#options + 1] = {
            title = L.office_photo,
            description = L.office_photo_d:format(data.photoPrice or 0),
            icon = 'camera',
            onSelect = function()
                result(lib.callback.await('ms_license:office:photo', false))
            end,
        }
    end

    for _, lic in ipairs(data.licenses) do
        if lic.dojOnly then
            options[#options + 1] = {
                title = lic.label, description = L.office_doj, icon = 'gavel', disabled = true,
            }
        else
            options[#options + 1] = {
                title = L.office_apply:format(lic.label),
                description = lic.has and L.office_has or L.office_price:format(lic.price),
                icon = 'id-card',
                disabled = lic.has,
                onSelect = function()
                    result(lib.callback.await('ms_license:office:apply', false, lic.type))
                end,
            }
        end
    end

    lib.registerContext({ id = 'ms_license_office', title = O.Title, options = options })
    lib.showContext('ms_license_office')
end

-- ox_target: Zone bzw. Sachbearbeiter-NPC (kein Blip, kein Marker)
local T = O.Target
local peds = {}

local function targetOptions(name)
    return {
        {
            name = name,
            icon = T.icon,
            label = T.label,
            distance = T.distance,
            onSelect = openOffice,
        },
    }
end

for i, loc in ipairs(O.Locations) do
    local name = ('ms_license_office_%d'):format(i)
    if loc.ped then
        lib.points.new({
            coords = loc.coords,
            distance = 40.0,
            onEnter = function()
                if peds[i] then return end
                local model = lib.requestModel(loc.ped.model)
                local ped = CreatePed(4, model, loc.coords.x, loc.coords.y, loc.coords.z - 1.0, loc.ped.heading or 0.0, false, true)
                SetModelAsNoLongerNeeded(model)
                FreezeEntityPosition(ped, true)
                SetEntityInvincible(ped, true)
                SetBlockingOfNonTemporaryEvents(ped, true)
                TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
                exports.ox_target:addLocalEntity(ped, targetOptions(name))
                peds[i] = ped
            end,
            onExit = function()
                if not peds[i] then return end
                exports.ox_target:removeLocalEntity(peds[i], name)
                DeletePed(peds[i])
                peds[i] = nil
            end,
        })
    else
        exports.ox_target:addSphereZone({
            coords = loc.coords,
            radius = T.radius,
            debug = false,
            options = targetOptions(name),
        })
    end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, ped in pairs(peds) do DeletePed(ped) end
end)
