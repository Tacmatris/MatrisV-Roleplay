-- Infokarte oben links auf der Karte, wie bei Missionen in GTA Online.
-- Sie nutzt die originale Karte des Spiels und füllt nur Titel, Text und Bild.

local COLUMN <const> = 1
local ROW_TEXT <const> = 5
-- Eigener Name pro Start: Nach einem Neustart der Ressource lässt sich ein alter
-- Name nicht noch einmal verwenden.
local TXD <const>, TXN <const> = ('ms_blip_card_%d'):format(GetGameTimer()), 'photo'

-- Bild ----------------------------------------------------------------------------------
-- Ein einziger unsichtbarer Browser zeigt das Bild des gerade ausgewählten Blips.

local dui
local picture = ''

local function sendPicture()
    if dui and IsDuiAvailable(dui) then SendDuiMessage(dui, json.encode({ src = picture })) end
end

local function openBrowser()
    dui = CreateDui(('nui://%s/html/card.html'):format(GetCurrentResourceName()), 512, 256)
    CreateRuntimeTextureFromDuiHandle(CreateRuntimeTxd(TXD), TXN, GetDuiHandle(dui))
    -- Die Seite nimmt erst nach einem Moment Nachrichten an, daher noch einmal senden.
    CreateThread(function()
        while dui and not IsDuiAvailable(dui) do Wait(50) end
        for _ = 1, 3 do
            Wait(500)
            sendPicture()
        end
    end)
end

local function setPicture(address)
    if address == '' then return false end
    picture = address
    if not dui then openBrowser() end
    sendPicture()
    return true
end

-- Karte ---------------------------------------------------------------------------------

local function call(method, push)
    if BeginScaleformMovieMethodOnFrontend(method) then
        ScaleformMovieMethodAddParamInt(COLUMN)
        if push then push() end
        EndScaleformMovieMethod()
    end
end

local function pushText(key, value)
    AddTextEntry(key, value)
    BeginTextCommandScaleformString(key)
    EndTextCommandScaleformString()
end

local function pushInts(...)
    for _, value in ipairs({ ... }) do ScaleformMovieMethodAddParamInt(value) end
end

local function showCard(data)
    local hasPicture = setPicture(data.image or '')
    local description = data.description or ''

    TakeControlOfFrontend()
    call('SET_DATA_SLOT_EMPTY')

    call('SET_COLUMN_TITLE', function()
        pushText('MSBLIP_EMPTY', '')
        pushText('MSBLIP_TITLE', data.label)
        pushInts(0)                                        -- kein "Von Rockstar bestätigt"
        ScaleformMovieMethodAddParamTextureNameString(hasPicture and TXD or '')
        ScaleformMovieMethodAddParamTextureNameString(hasPicture and TXN or '')
        pushInts(0, 0)
        ScaleformMovieMethodAddParamBool(false)            -- keine RP
        ScaleformMovieMethodAddParamBool(false)            -- kein Geld
    end)

    if description ~= '' then
        call('SET_DATA_SLOT', function()
            pushInts(0, 65, 3, ROW_TEXT, 0, 0)
            pushText('MSBLIP_TEXT', (description:gsub('\n', '~n~')))
            pushText('MSBLIP_EMPTY', '')
        end)
    end

    call('DISPLAY_DATA_SLOT')
    call('SHOW_COLUMN', function() ScaleformMovieMethodAddParamBool(true) end)
    ReleaseControlOfFrontend()
end

local function hideCard()
    TakeControlOfFrontend()
    call('SHOW_COLUMN', function() ScaleformMovieMethodAddParamBool(false) end)
    ReleaseControlOfFrontend()
end

-- Auswahl ---------------------------------------------------------------------------------

CreateThread(function()
    local selected, shown      -- Blip unter dem Mauszeiger, Daten der sichtbaren Karte

    while true do
        if not IsPauseMenuActive() then
            selected, shown = nil, nil
            Wait(200)
        else
            if IsFrontendReadyForControl() then
                if IsHoveringOverMissionCreatorBlip() then
                    local blip = GetNewSelectedMissionCreatorBlip()
                    if DoesBlipExist(blip) then selected = blip end
                else
                    selected = nil
                end

                local data = selected and Blips.byHandle[selected] or nil
                if data ~= shown then
                    if data then showCard(data) else hideCard() end
                    shown = data
                end
            end
            Wait(0)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() or not dui then return end
    DestroyDui(dui)
    dui = nil
end)
