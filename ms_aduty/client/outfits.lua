Outfits = {}

-- Reihenfolge gilt auch für /aduty kopieren
local PARTS = {
    { key = 'mask', component = 1 },
    { key = 'arms', component = 3 },
    { key = 'pants', component = 4 },
    { key = 'bag', component = 5 },
    { key = 'shoes', component = 6 },
    { key = 'accessory', component = 7 },
    { key = 'shirt', component = 8 },
    { key = 'vest', component = 9 },
    { key = 'decals', component = 10 },
    { key = 'jacket', component = 11 },
    { key = 'hat', prop = 0 },
    { key = 'glasses', prop = 1 },
    { key = 'ears', prop = 2 },
    { key = 'watch', prop = 6 },
    { key = 'bracelet', prop = 7 },
}

local own      -- eigene Kleidung vor dem ersten Admin-Outfit: {model, clothes}
local worn     -- Nummer des Admin-Outfits

local function getGender(ped)
    local model = GetEntityModel(ped)
    if model == `mp_m_freemode_01` then return 'male' end
    if model == `mp_f_freemode_01` then return 'female' end
end

local function read(ped)
    local clothes = {}
    for _, part in ipairs(PARTS) do
        if part.component then
            clothes[part.key] = {
                GetPedDrawableVariation(ped, part.component),
                GetPedTextureVariation(ped, part.component),
                GetPedPaletteVariation(ped, part.component),
            }
        else
            local drawable = GetPedPropIndex(ped, part.prop)
            clothes[part.key] = { drawable, drawable == -1 and 0 or GetPedPropTextureIndex(ped, part.prop) }
        end
    end
    return clothes
end

-- Gibt es das Teil bei dieser Figur? Sonst würde GTA sie ohne Meldung falsch anziehen.
local function isValid(ped, part, drawable, texture)
    if part.component then
        return drawable >= 0 and drawable < GetNumberOfPedDrawableVariations(ped, part.component)
            and (texture == 0 or texture < GetNumberOfPedTextureVariations(ped, part.component, drawable))
    end
    return drawable == -1 or drawable < GetNumberOfPedPropDrawableVariations(ped, part.prop)
        and (texture == 0 or texture < GetNumberOfPedPropTextureVariations(ped, part.prop, drawable))
end

-- Gibt die Teile zurück, die es nicht gibt
local function wear(ped, clothes)
    local missing = {}
    for _, part in ipairs(PARTS) do
        local item = clothes[part.key]
        if item then
            local drawable, texture = item[1], item[2] or 0
            if not isValid(ped, part, drawable, texture) then
                missing[#missing + 1] = ('%s = {%s, %s}'):format(part.key, drawable, texture)
            elseif part.component then
                SetPedComponentVariation(ped, part.component, drawable, texture, item[3] or 0)
            elseif drawable == -1 then
                ClearPedProp(ped, part.prop)
            else
                SetPedPropIndex(ped, part.prop, drawable, texture, true)
            end
        end
    end
    return missing
end

-- Nummer des getragenen Admin-Outfits. Hat ein anderes Script die Figur inzwischen umgezogen ("Skin neu laden",
-- Kleiderladen), gilt das Outfit als ausgezogen, und die neue Kleidung bleibt.
function Outfits.Worn()
    if not worn then return nil end

    local ped = PlayerPedId()
    local gender = getGender(ped)
    local clothes = gender and Config.Outfits[worn][gender]
    local jacket = clothes and clothes.jacket

    if GetEntityModel(ped) ~= own.model or not clothes
        or jacket and isValid(ped, { component = 11 }, jacket[1], jacket[2] or 0)
        and (GetPedDrawableVariation(ped, 11) ~= jacket[1] or GetPedTextureVariation(ped, 11) ~= (jacket[2] or 0)) then
        Outfits.Forget()
    end
    return worn
end

function Outfits.Forget()
    own, worn = nil, nil
end

function Outfits.Wear(index)
    local ped = PlayerPedId()
    local outfit = Config.Outfits[index]
    local clothes = outfit[getGender(ped) or '']
    if not clothes then return ESX.ShowNotification(Config.Texts.outfit_no_model) end

    if Outfits.Worn() then
        wear(ped, own.clothes) -- sonst bleiben Teile vom vorigen Outfit übrig, die im neuen nicht stehen
    else
        own = { model = GetEntityModel(ped), clothes = read(ped) }
    end

    local missing = wear(ped, clothes)
    worn = index

    if #missing > 0 then
        print(('[ms_aduty] "%s": gibt es auf diesem Server nicht: %s'):format(outfit.label, table.concat(missing, ', ')))
        ESX.ShowNotification(Config.Texts.outfit_missing)
    end
end

function Outfits.Restore()
    if Outfits.Worn() then wear(PlayerPedId(), own.clothes) end
    Outfits.Forget()
end

-- Getragene Kleidung als fertiger Eintrag für Config.Outfits
function Outfits.Export()
    local ped = PlayerPedId()
    local gender = getGender(ped)
    if not gender then return nil end

    local clothes, lines = read(ped), {}
    for i, part in ipairs(PARTS) do
        local item = clothes[part.key]
        lines[i] = ('            %s = {%s, %s},'):format(part.key, item[1], item[2])
    end
    return ('        %s = {\n%s\n        },'):format(gender, table.concat(lines, '\n'))
end
