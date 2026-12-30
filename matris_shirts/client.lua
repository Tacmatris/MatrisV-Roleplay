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

-- FiveM macht aus "ped^datei" nur dann "ped/datei", wenn der Serverschluessel Kleidung streamen darf
-- (Freigabe subdir_file_mapping: Cfx.re Element Club ab Argentum oder hoechstens 10 Slots).
-- Ohne sie findet GTA Modell und Textur nicht und zeigt ein T-Shirt mit Schachbrettmuster.
local function canLoadTexture(separator)
    local dict = ('mp_m_freemode_01_matris_shirts%sjbib_diff_000_a_uni'):format(separator)
    RequestStreamedTextureDict(dict, false)
    local timeout = GetGameTimer() + 5000
    while not HasStreamedTextureDictLoaded(dict) do
        if GetGameTimer() > timeout then return false end
        Wait(50)
    end
    SetStreamedTextureDictAsNoLongerNeeded(dict)
    return true
end

-- Liefert nil, wenn die Dateien nutzbar sind, sonst den Grund.
local filesOk = false
local function fileProblem()
    if filesOk or canLoadTexture('/') then
        filesOk = true
        return
    end
    local missing = GlobalState['matris_shirts:fehlend']
    if type(missing) == 'number' and missing > 0 then
        return ('Auf dem Server fehlen %d Kleidungsdateien. Bitte den kompletten Ordner neu hochladen.'):format(missing)
    end
    if canLoadTexture('^') then
        return 'Der Serverschluessel darf keine Addon-Kleidung streamen (Cfx.re Element Club Argentum noetig, oder zum Testen sv_maxclients 10).'
    end
    return 'Die Texturen lassen sich nicht laden. FiveM-Cache leeren und neu verbinden.'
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

    local problem = fileProblem()
    if problem then return notify(problem) end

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
    print(('Fehlende Dateien auf dem Server: %s'):format(tostring(GlobalState['matris_shirts:fehlend'])))
    print(('Dateien nutzbar: %s'):format(fileProblem() or 'ja'))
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
