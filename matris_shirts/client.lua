if not Config.TestCommand then return end

local COMPONENT_TOP = 11

local COLLECTION = 'matris_shirts'
local MODEL = `mp_m_freemode_01`

-- true, wenn die Resource gestartet wurde, waehrend der Spieler schon verbunden war.
-- GTA liest Kleidungs-Kollektionen nur beim Laden des Ped-Modells ein.
local startedLive = NetworkIsSessionStarted()

-- Direkt nach der Kollektion fragen (rechnet ueber den Hash). GetPedCollectionName taugt dafuer
-- nicht: Es liefert einen leeren Text, wenn GTA den Namen zum Hash nicht kennt.
local function isLoaded(ped)
    return GetNumberOfPedCollectionDrawableVariations(ped, COMPONENT_TOP, COLLECTION) > 0
end

local function notify(msg)
    TriggerEvent('chat:addMessage', { args = { '^5Hemden', msg } })
    print(msg)
end

RegisterCommand(Config.CommandName, function(_, args)
    local ped = PlayerPedId()
    if GetEntityModel(ped) ~= MODEL then
        return notify('Nur fuer den maennlichen MP-Charakter (mp_m_freemode_01).')
    end

    if not isLoaded(ped) then
        if startedLive then
            return notify('Die Resource wurde gestartet, waehrend du online warst. Bitte einmal komplett neu verbinden.')
        end
        return notify(('Kleidung wurde nicht geladen. Bitte /%sinfo eingeben und die F8-Ausgabe schicken.'):format(Config.CommandName))
    end

    local drawable = tonumber(args[1]) or 0
    local texture = tonumber(args[2]) or 0
    local model = Config.Models[drawable]
    if not model or not IsPedCollectionComponentVariationValid(ped, COMPONENT_TOP, COLLECTION, drawable, texture) then
        return notify(('Ungueltig. Nutzung: /%s [0-3] [0-25]'):format(Config.CommandName))
    end

    SetPedComponentVariation(ped, 3, model.torso, 0, 0)
    SetPedComponentVariation(ped, 8, model.undershirt, 0, 0)
    SetPedCollectionComponentVariation(ped, COMPONENT_TOP, COLLECTION, drawable, texture, 0)

    local design = model.designs == 'new' and Config.Designs[texture] or ('Original %d'):format(texture)
    local globalId = GetPedDrawableGlobalIndexFromCollection(ped, COMPONENT_TOP, COLLECTION, drawable)
    notify(('%s | %s | Oberteil-ID %d, Textur %d'):format(model.label, design, globalId, texture))
end, false)

-- Diagnose fuer die F8-Konsole
RegisterCommand(Config.CommandName .. 'info', function()
    local ped = PlayerPedId()
    local count = GetPedCollectionsCount(ped)
    local names, unnamed = {}, 0
    for i = 0, count - 1 do
        local name = GetPedCollectionName(ped, i)
        if name and name ~= '' then
            names[#names + 1] = name
        else
            unnamed = unnamed + 1 -- 1 ist normal: das Grundspiel hat keinen Namen
        end
    end

    print('---- matris_shirts Diagnose ----')
    print(('Version: %s | Spiel-Build: %d'):format(GetResourceMetadata(GetCurrentResourceName(), 'version', 0), GetGameBuildNumber()))
    print(('Ped ist mp_m_freemode_01: %s'):format(GetEntityModel(ped) == MODEL))
    print(('Waehrend der Verbindung gestartet: %s'):format(startedLive))
    print(('Hemden in der Kollektion: %d (erwartet: 4)'):format(GetNumberOfPedCollectionDrawableVariations(ped, COMPONENT_TOP, COLLECTION)))
    print(('Oberteile insgesamt: %d'):format(GetNumberOfPedDrawableVariations(ped, COMPONENT_TOP)))
    print(('Kollektionen: %d, davon ohne Namen: %d'):format(count, unnamed))
    print(('Namen: %s'):format(table.concat(names, ', ')))
    print(('illenium-appearance: %s %s'):format(GetResourceState('illenium-appearance'), GetResourceMetadata('illenium-appearance', 'version', 0) or ''))
    print('--------------------------------')
    notify('Diagnose steht in der F8-Konsole.')
end, false)

TriggerEvent('chat:addSuggestion', '/' .. Config.CommandName, 'Hawaii-/Miami-Hemd anziehen', {
    { name = 'Modell', help = '0/1 = neue Designs (offen/zu), 2/3 = Originale (offen/zu)' },
    { name = 'Design', help = '0-25' }
})
