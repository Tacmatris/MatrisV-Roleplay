if not Config.TestCommand then return end

local COMPONENT_TOP = 11
local COLLECTION = 'mp_m_heist4'
local MODEL = `mp_m_freemode_01`

local function notify(msg)
    TriggerEvent('chat:addMessage', { args = { '^5Hemden', msg } })
    print(msg)
end

RegisterCommand(Config.CommandName, function(_, args)
    local ped = PlayerPedId()
    if GetEntityModel(ped) ~= MODEL then
        return notify('Nur fuer den maennlichen MP-Charakter (mp_m_freemode_01).')
    end

    local model = Config.Models[tonumber(args[1]) or 0]
    local texture = tonumber(args[2]) or 0
    if not model or not Config.Designs[texture] then
        return notify(('Nutzung: /%s [0 offen | 1 geschlossen] [0-25]'):format(Config.CommandName))
    end

    local globalId = GetPedDrawableGlobalIndexFromCollection(ped, COMPONENT_TOP, COLLECTION, model.drawable)
    if globalId < 0 then
        return notify('Cayo-Perico-Kleidung fehlt. Der Server braucht mindestens sv_enforceGameBuild 2189.')
    end
    if texture >= GetNumberOfPedTextureVariations(ped, COMPONENT_TOP, globalId) then
        return notify(('Dieses Hemd hat nur die Designs 0-%d.'):format(GetNumberOfPedTextureVariations(ped, COMPONENT_TOP, globalId) - 1))
    end

    SetPedComponentVariation(ped, 3, model.torso, 0, 0)
    SetPedComponentVariation(ped, 8, model.undershirt, 0, 0)
    SetPedComponentVariation(ped, COMPONENT_TOP, globalId, texture, 0)
    notify(('%s | %s | Oberteil-ID %d, Textur %d'):format(model.label, Config.Designs[texture], globalId, texture))
end, false)

-- Woher stammt das getragene Oberteil?
RegisterCommand(Config.CommandName .. 'info', function()
    local ped = PlayerPedId()
    local drawable, texture = GetPedDrawableVariation(ped, COMPONENT_TOP), GetPedTextureVariation(ped, COMPONENT_TOP)
    local collection = GetPedCollectionNameFromDrawable(ped, COMPONENT_TOP, drawable)
    local index = GetPedCollectionLocalIndexFromDrawable(ped, COMPONENT_TOP, drawable)

    notify(('Oberteil-ID %d, Textur %d | Koerper %d | Unterhemd %d'):format(
        drawable, texture, GetPedDrawableVariation(ped, 3), GetPedDrawableVariation(ped, 8)))
    if not collection or collection == '' then
        return notify(('Paket: Grundspiel oder ohne Namen | Datei: jbib_%03d_u.ydd'):format(index))
    end
    notify(('Paket: %s | Datei: %s_%s^jbib_%03d_u.ydd'):format(collection,
        GetEntityModel(ped) == MODEL and 'mp_m_freemode_01' or 'mp_f_freemode_01', collection, index))
end, false)

TriggerEvent('chat:addSuggestion', '/' .. Config.CommandName, 'Hawaii-/Miami-Hemd anziehen', {
    { name = 'Schnitt', help = '0 = offen, 1 = geschlossen' },
    { name = 'Design', help = '0-25' }
})
TriggerEvent('chat:addSuggestion', '/' .. Config.CommandName .. 'info', 'Zeigt, aus welcher Datei dein Oberteil stammt')
