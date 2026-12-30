if not Config.TestCommand then return end

local COMPONENT_TOP = 11

-- Die globale Drawable-ID haengt von Gamebuild und anderen Kleidungs-Resourcen ab,
-- deshalb wird die Kollektion ueber ihren Namen gesucht.
local function findCollection(ped)
    for i = 0, GetPedCollectionsCount(ped) - 1 do
        local name = GetPedCollectionName(ped, i)
        if name and name:find('matris_shirts', 1, true) then
            return name
        end
    end
end

local function notify(msg)
    TriggerEvent('chat:addMessage', { args = { '^5Hemden', msg } })
    print(msg)
end

RegisterCommand(Config.CommandName, function(_, args)
    local ped = PlayerPedId()
    if GetEntityModel(ped) ~= `mp_m_freemode_01` then
        return notify('Nur fuer den maennlichen MP-Charakter (mp_m_freemode_01).')
    end

    local collection = findCollection(ped)
    if not collection then
        return notify('Kollektion nicht gefunden. Laeuft die Resource? Danach neu verbinden.')
    end

    local drawable = tonumber(args[1]) or 0
    local texture = tonumber(args[2]) or 0
    local model = Config.Models[drawable]
    if not model or not IsPedCollectionComponentVariationValid(ped, COMPONENT_TOP, collection, drawable, texture) then
        return notify(('Ungueltig. Nutzung: /%s [0-3] [0-25]'):format(Config.CommandName))
    end

    SetPedComponentVariation(ped, 3, model.torso, 0, 0)
    SetPedComponentVariation(ped, 8, model.undershirt, 0, 0)
    SetPedCollectionComponentVariation(ped, COMPONENT_TOP, collection, drawable, texture, 0)

    local design = model.designs == 'new' and Config.Designs[texture] or ('Original %d'):format(texture)
    local globalId = GetPedDrawableGlobalIndexFromCollection(ped, COMPONENT_TOP, collection, drawable)
    notify(('%s | %s | Oberteil-ID %d, Textur %d'):format(model.label, design, globalId, texture))
end, false)

TriggerEvent('chat:addSuggestion', '/' .. Config.CommandName, 'Hawaii-/Miami-Hemd anziehen', {
    { name = 'Modell', help = '0/1 = neue Designs (offen/zu), 2/3 = Originale (offen/zu)' },
    { name = 'Design', help = '0-25' }
})
