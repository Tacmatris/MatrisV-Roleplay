-- Native GTA-Nachricht mit Fraktionsbild

local textures = {} -- [Bilddatei] = { txd, txn }

CreateThread(function()
    local resource = GetCurrentResourceName()
    -- Eigener Name pro Start, damit die Bilder auch nach einem restart neu geladen werden
    local txdName = ('%s_%s'):format(resource, GetGameTimer())
    local txd = CreateRuntimeTxd(txdName)

    for _, vault in pairs(Vaults) do
        local image = vault.image
        if image:find('%.png$') and not textures[image] then
            local path = 'images/' .. image
            if LoadResourceFile(resource, path) then
                local txn = image:gsub('%.png$', '')
                CreateRuntimeTextureFromImage(txd, txn, path)
                textures[image] = { txdName, txn }
            else
                print(('^3[ms_frakkonto] Bild %s fehlt, es wird %s benutzt^0'):format(path, Config.FallbackImage))
            end
        end
    end
end)

local function getTexture(image)
    if textures[image] then return textures[image][1], textures[image][2] end

    -- Bild aus GTA selbst, z.B. CHAR_BANK_MAZE
    local char = image:find('%.png$') and Config.FallbackImage or image
    RequestStreamedTextureDict(char, false)
    local timeout = GetGameTimer() + 2000
    while not HasStreamedTextureDictLoaded(char) and GetGameTimer() < timeout do Wait(0) end
    return char, char
end

RegisterNetEvent('ms_frakkonto:announce', function(vaultKey, action, name, amount)
    local vault, message = Vaults[vaultKey], Config.Messages[action]
    if not vault or not message then return end

    local text = message.text:gsub('{(%w+)}', {
        name = name,
        amount = FormatMoney(amount),
        kasse = vault.word
    })
    local txd, txn = getTexture(vault.image)

    AddTextEntry('ms_frakkonto_msg', text)
    BeginTextCommandThefeedPost('ms_frakkonto_msg')
    -- 9 = Dollar-Symbol
    EndTextCommandThefeedPostMessagetext(txd, txn, false, 9, vault.name, message.subtitle)
    EndTextCommandThefeedPostTicker(false, true)
end)

-- Hinweis, warum sich der Creator nicht öffnet
RegisterNetEvent('ms_frakkonto:hint', function(text)
    print(('^3[ms_frakkonto] %s^0'):format(text))
    AddTextEntry('ms_frakkonto_hint', '~r~Kassen-Creator~s~~n~' .. text)
    BeginTextCommandThefeedPost('ms_frakkonto_hint')
    EndTextCommandThefeedPostTicker(false, true)
end)
