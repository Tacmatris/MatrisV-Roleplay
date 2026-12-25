local BLITZ_DAUER = 350 -- ms
local SPUR_PUNKTE = 6
local KVP_TON = 'matris_silvester_ton'

local geladen = {}  -- asset -> true
local raketen = {}  -- steigen gerade auf oder starten gleich
local blitze = {}
local testLaeuft = false

local lautstaerke = Config.Lautstaerke
local gespeichert = GetResourceKvpString(KVP_TON)
if gespeichert then lautstaerke = tonumber(gespeichert) or lautstaerke end

---------------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------------

local function ladeAssets()
    for _, effekt in ipairs(Config.Effekte) do
        local asset = effekt.asset
        if geladen[asset] == nil then
            RequestNamedPtfxAsset(asset)
            local ende = GetGameTimer() + 10000
            while not HasNamedPtfxAssetLoaded(asset) and GetGameTimer() < ende do
                Wait(50)
            end
            geladen[asset] = HasNamedPtfxAssetLoaded(asset) and true or false
            if not geladen[asset] then
                print(('[matris_silvester] Partikel-Asset "%s" konnte nicht geladen werden.'):format(asset))
            end
        end
    end
end

-- Höchster Punkt der Map an dieser Stelle (GetHeightmapTopZForPosition). Funktioniert auch
-- für Gebiete, die beim Spieler noch nicht geladen sind, und ist bei allen gleich.
local function hoechsterPunkt(x, y)
    local z = Citizen.InvokeNative(0x29C24BFBED8AB8FB, x, y, Citizen.ResultAsFloat())
    return math.max(z or 0.0, 0.0)
end

local function status()
    local s = GlobalState.matris_silvester
    if not s then return false, 0.0 end
    return s.an, s.proSekunde + 0.0
end

local function spieleTon(art, x, y, z)
    if lautstaerke <= 0.0 or IsPauseMenuActive() then return end
    local kamera = GetFinalRenderedCamCoord()
    local dx, dy, dz = x - kamera.x, y - kamera.y, z - kamera.z
    local flach = math.sqrt(dx * dx + dy * dy)
    local blick = math.rad(GetFinalRenderedCamRot(2).z)
    local seite = 0.0
    if flach > 1.0 then
        seite = (dx * math.cos(blick) + dy * math.sin(blick)) / flach
    end
    SendNUIMessage({
        ton = art,
        distanz = math.sqrt(flach * flach + dz * dz),
        seite = seite,
        lautstaerke = lautstaerke,
        drinnen = GetInteriorFromEntity(PlayerPedId()) ~= 0,
    })
end

local function zuendeEffekt(effekt, farbe, x, y, z, groesse)
    if not geladen[effekt.asset] then return end
    UseParticleFxAsset(effekt.asset)
    if effekt.farbe then
        SetParticleFxNonLoopedColour(farbe[1] / 255, farbe[2] / 255, farbe[3] / 255)
    end
    StartParticleFxNonLoopedAtCoord(effekt.name, x, y, z, 0.0, 0.0, 0.0, groesse, false, false, false)
end

local function explodiere(rakete, jetzt)
    local farbe = Config.Farben[rakete.farbe]
    local x, y, z = rakete.x + rakete.driftX, rakete.y + rakete.driftY, rakete.boden + rakete.hoehe
    zuendeEffekt(Config.Effekte[rakete.effekt], farbe, x, y, z, rakete.groesse)
    spieleTon('knall', x, y, z)
    if Config.Lichtblitz then
        blitze[#blitze + 1] = { x = x, y = y, z = z, farbe = farbe, start = jetzt }
    end
end

---------------------------------------------------------------------------
-- Zeichnen
---------------------------------------------------------------------------

local function zeichneSpur(rakete, fortschritt)
    local farbe = Config.Farben[rakete.farbe]
    for i = 0, SPUR_PUNKTE - 1 do
        local t = fortschritt - i * 0.018
        if t <= 0.0 then break end
        local h = 1.0 - (1.0 - t) * (1.0 - t) -- wird nach oben hin langsamer
        local d = 0.7 * (1.0 - i / SPUR_PUNKTE)
        DrawMarker(28,
            rakete.x + rakete.driftX * t, rakete.y + rakete.driftY * t, rakete.boden + rakete.hoehe * h,
            0.0, 0.0, 0.0, 0.0, 0.0, 0.0, d, d, d,
            farbe[1], farbe[2], farbe[3], math.floor(230 * (1.0 - i / SPUR_PUNKTE)),
            false, false, 2, false, nil, nil, false)
    end
end

local function aktualisiereRaketen(jetzt)
    for i = #raketen, 1, -1 do
        local rakete = raketen[i]
        local alter = jetzt - rakete.start
        if alter >= Config.Flugzeit then
            table.remove(raketen, i)
            -- Nach einem Ruckler (Laden, Alt-Tab) nicht alles auf einmal zünden.
            if alter < Config.Flugzeit + 1000 then explodiere(rakete, jetzt) end
        elseif alter >= 0 then
            if not rakete.gestartet then
                rakete.gestartet = true
                spieleTon('pfeifen', rakete.x, rakete.y, rakete.boden)
            end
            if Config.Leuchtspur then zeichneSpur(rakete, alter / Config.Flugzeit) end
        end
    end
end

local function aktualisiereBlitze(jetzt)
    for i = #blitze, 1, -1 do
        local b = blitze[i]
        local rest = 1.0 - (jetzt - b.start) / BLITZ_DAUER
        if rest <= 0.0 or rest > 1.0 then
            table.remove(blitze, i)
        else
            DrawLightWithRange(b.x, b.y, b.z, b.farbe[1], b.farbe[2], b.farbe[3], 200.0, 6.0 * rest)
        end
    end
end

---------------------------------------------------------------------------
-- Hauptschleife
---------------------------------------------------------------------------

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(250) end
    ladeAssets()

    local letzterTakt
    local an, proSekunde = status()
    while true do
        if an or #raketen > 0 or #blitze > 0 then
            local jetzt = GetNetworkTime()
            local takt = jetzt // Plan.TAKT
            if takt ~= letzterTakt then
                letzterTakt = takt
                an, proSekunde = status()
                if an and not testLaeuft then
                    local kamera = GetFinalRenderedCamCoord()
                    -- Einen Takt voraus planen, damit jede Rakete pünktlich startet.
                    for _, rakete in ipairs(Plan.Raketen(takt + 1, kamera.x, kamera.y, proSekunde)) do
                        rakete.boden = hoechsterPunkt(rakete.x, rakete.y)
                        raketen[#raketen + 1] = rakete
                    end
                end
            end
            aktualisiereRaketen(jetzt)
            aktualisiereBlitze(jetzt)
            Wait(0)
        else
            Wait(500)
            an, proSekunde = status()
        end
    end
end)

---------------------------------------------------------------------------
-- Befehle
---------------------------------------------------------------------------

local function chat(text)
    TriggerEvent('chat:addMessage', { color = { 255, 200, 90 }, args = { 'Feuerwerk', text } })
end

RegisterCommand(Config.TonBefehl, function(_, args)
    local wert = tonumber(args[1])
    if not wert or wert < 0 or wert > 100 then
        chat(('Benutzung: /%s 0-100 (aktuell %d)'):format(Config.TonBefehl, math.floor(lautstaerke * 100 + 0.5)))
        return
    end
    lautstaerke = wert / 100
    SetResourceKvp(KVP_TON, tostring(lautstaerke))
    chat(('Lautstärke: %d %%'):format(math.floor(wert + 0.5)))
end, false)

RegisterNetEvent('matris_silvester:test', function()
    if testLaeuft then return end
    testLaeuft = true
    for i, effekt in ipairs(Config.Effekte) do
        local ort = GetOffsetFromEntityInWorldCoords(PlayerPedId(), 0.0, 70.0, 50.0)
        chat(('%d/%d: %s / %s%s'):format(i, #Config.Effekte, effekt.asset, effekt.name,
            geladen[effekt.asset] and '' or ' (Asset nicht geladen!)'))
        zuendeEffekt(effekt, Config.Farben[1], ort.x, ort.y, ort.z, Config.GroesseMin)
        spieleTon('knall', ort.x, ort.y, ort.z)
        Wait(4000)
    end
    testLaeuft = false
    chat('Test beendet.')
end)

TriggerEvent('chat:addSuggestion', '/' .. Config.TonBefehl, 'Lautstärke des Feuerwerks nur für dich', {
    { name = '0-100', help = '0 = stumm' },
})

AddEventHandler('onResourceStop', function(ressource)
    if ressource ~= GetCurrentResourceName() then return end
    for asset, ok in pairs(geladen) do
        if ok then RemoveNamedPtfxAsset(asset) end
    end
    TriggerEvent('chat:removeSuggestion', '/' .. Config.TonBefehl)
end)
