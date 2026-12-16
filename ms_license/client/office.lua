-- Bürgeramt: Blip, Marker und Menü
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

local textShown = false
local function hideText()
    if textShown then
        lib.hideTextUI()
        textShown = false
    end
end

for _, loc in ipairs(O.Locations) do
    if O.Blip.enabled then
        local blip = AddBlipForCoord(loc.coords.x, loc.coords.y, loc.coords.z)
        SetBlipSprite(blip, O.Blip.sprite)
        SetBlipColour(blip, O.Blip.color)
        SetBlipScale(blip, O.Blip.scale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(O.Blip.label)
        EndTextCommandSetBlipName(blip)
    end

    lib.points.new({
        coords = loc.coords,
        distance = 15.0,
        onExit = hideText,
        nearby = function(self)
            local m, c = O.Marker, loc.coords
            DrawMarker(m.type, c.x, c.y, c.z, 0.0, 0.0, 0.0, 0.0, 180.0, 0.0,
                m.size.x, m.size.y, m.size.z, m.color[1], m.color[2], m.color[3], m.color[4],
                true, true, 2, false, nil, nil, false)

            if self.currentDistance <= O.InteractDistance then
                if not textShown then
                    lib.showTextUI(L.office_open)
                    textShown = true
                end
                if IsControlJustReleased(0, O.Key) then
                    hideText()
                    openOffice()
                end
            else
                hideText()
            end
        end,
    })
end
