-- Infokarte oben links auf der Karte, wie bei Missionen in GTA Online.
-- Sie nutzt die originale Karte des Spiels und füllt nur Titel, Text und Bild.

local COLUMN <const> = 1
local ROW_TEXT <const> = 5
-- Eigener Name pro Start: Nach einem Neustart der Ressource lässt sich ein alter
-- Name nicht noch einmal verwenden.
local TXD <const>, TXN <const> = ('ms_blip_card_%d'):format(GetGameTimer()), 'photo'

local dui
local picture = ''

local function pushText(key, value)
    AddTextEntry(key, value)
    BeginTextCommandScaleformString(key)
    EndTextCommandScaleformString()
end

local function call(method, push)
    if BeginScaleformMovieMethodOnFrontend(method) then
        ScaleformMovieMethodAddParamInt(COLUMN)
        if push then push() end
        EndScaleformMovieMethod()
    end
end

-- Ein einziger Browser zeigt das Bild des jeweils ausgewählten Blips.
local function setPicture(source)
    if source == '' then return false end

    if not dui then
        local page = ('nui://%s/html/card.html'):format(GetCurrentResourceName())
        dui = CreateDui(page, 512, 256)
        CreateRuntimeTextureFromDuiHandle(CreateRuntimeTxd(TXD), TXN, GetDuiHandle(dui))
        -- Die Seite braucht beim ersten Mal einen Moment, bis sie Nachrichten annimmt.
        CreateThread(function()
            while dui and not IsDuiAvailable(dui) do Wait(50) end
            Wait(500)
            if dui then SendDuiMessage(dui, json.encode({ src = picture })) end
        end)
    end

    picture = source
    if IsDuiAvailable(dui) then SendDuiMessage(dui, json.encode({ src = source })) end
    return true
end

local function showCard(data)
    local hasPicture = setPicture(data.image or '')

    TakeControlOfFrontend()
    call('SET_DATA_SLOT_EMPTY')

    call('SET_COLUMN_TITLE', function()
        pushText('MSBLIP_EMPTY', '')
        pushText('MSBLIP_TITLE', data.label)
        ScaleformMovieMethodAddParamInt(0)                 -- kein "Von Rockstar bestätigt"
        ScaleformMovieMethodAddParamTextureNameString(hasPicture and TXD or '')
        ScaleformMovieMethodAddParamTextureNameString(hasPicture and TXN or '')
        ScaleformMovieMethodAddParamInt(0)
        ScaleformMovieMethodAddParamInt(0)
        ScaleformMovieMethodAddParamBool(false)            -- keine RP
        ScaleformMovieMethodAddParamBool(false)            -- kein Geld
    end)

    if data.description ~= '' then
        call('SET_DATA_SLOT', function()
            ScaleformMovieMethodAddParamInt(0)             -- Zeile
            ScaleformMovieMethodAddParamInt(65)
            ScaleformMovieMethodAddParamInt(3)
            ScaleformMovieMethodAddParamInt(ROW_TEXT)
            ScaleformMovieMethodAddParamInt(0)
            ScaleformMovieMethodAddParamInt(0)
            pushText('MSBLIP_TEXT', (data.description:gsub('\n', '~n~')))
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

CreateThread(function()
    local selected, visible

    while true do
        if not IsPauseMenuActive() then
            selected, visible = nil, false
            Wait(200)
        else
            if IsFrontendReadyForControl() then
                if IsHoveringOverMissionCreatorBlip() then
                    local blip = GetNewSelectedMissionCreatorBlip()
                    if blip ~= selected and DoesBlipExist(blip) then
                        selected = blip
                        local data = Blips.byHandle[blip]
                        if data then
                            showCard(data)
                            visible = true
                        elseif visible then
                            hideCard()
                            visible = false
                        end
                    end
                elseif selected then
                    selected = nil
                    if visible then
                        hideCard()
                        visible = false
                    end
                end
            end
            Wait(0)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and dui then
        DestroyDui(dui)
        dui = nil
    end
end)
