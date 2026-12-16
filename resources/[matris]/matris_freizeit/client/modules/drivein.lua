if not Config.EnableDriveIn then return end
-- AUTOKINO (Client): DUI-Leinwand (Rendertarget), Filmton über Radio-Frequenz im Fahrzeug, Snacks
local cfg = Config.DriveIn
local screen, dui, rtId
local movieIdx, movieStart = 0, 0
local tuned, audioPlaying = false, false
local TXD, TXN = 'fz_cinema_txd', 'fz_cinema_tex'
local txdHandle, texCounter = nil, 0

local function movieUrl()
    local m = cfg.Movies[movieIdx]
    if not m then return ('nui://%s/web/cinema.html'):format(RES) end
    local offset = math.max(0, math.floor((GetGameTimer() - movieStart) / 1000))
    local encoded = m.url:gsub('[^%w%-_%.~]', function(c) return ('%%%02X'):format(c:byte()) end)
    return ('nui://%s/web/cinema.html?src=%s&t=%d'):format(RES, encoded, offset)
end

local function updateAudio()
    local inArea = screen ~= nil
    local want = inArea and tuned and cache.vehicle and movieIdx > 0
    if want then
        local m = cfg.Movies[movieIdx]
        Utils.nui('cinemaAudio', { url = m.url, t = (GetGameTimer() - movieStart) / 1000, volume = 0.8 })
        audioPlaying = true
    elseif audioPlaying then
        Utils.nui('cinemaAudio', false)
        audioPlaying = false
    end
end

local function setMovie(idx, elapsed)
    movieIdx, movieStart = idx, GetGameTimer() - (elapsed or 0) * 1000
    if dui then SetDuiUrl(dui, movieUrl()) end
    updateAudio()
    if screen and idx > 0 then Utils.notify(_L('drivein_now_playing', cfg.Movies[idx].title), 'inform') end
end

local function createScreen()
    screen = Utils.spawnObject(cfg.ScreenModel, cfg.Screen.xyz, cfg.Screen.w)
    local idx, elapsed = Utils.call('drivein:state')
    movieIdx, movieStart = idx or 0, GetGameTimer() - (elapsed or 0) * 1000
    dui = CreateDui(movieUrl(), cfg.DuiSize[1], cfg.DuiSize[2])
    txdHandle = txdHandle or CreateRuntimeTxd(TXD)
    texCounter = texCounter + 1
    TXN = ('fz_cinema_tex_%d'):format(texCounter)
    CreateRuntimeTextureFromDuiHandle(txdHandle, TXN, GetDuiHandle(dui))
    if not IsNamedRendertargetRegistered(cfg.RenderTarget) then RegisterNamedRendertarget(cfg.RenderTarget, false) end
    if not IsNamedRendertargetLinked(cfg.ScreenModel) then LinkNamedRendertarget(cfg.ScreenModel) end
    rtId = GetNamedRendertargetRenderId(cfg.RenderTarget)
    if cache.vehicle then lib.showTextUI(_L('drivein_help', cfg.Frequency), { icon = 'radio' }) end
end

local function destroyScreen()
    if dui then DestroyDui(dui) dui = nil end
    if IsNamedRendertargetRegistered(cfg.RenderTarget) then ReleaseNamedRendertarget(cfg.RenderTarget) end
    Utils.deleteEntity(screen)
    screen, rtId = nil, nil
    tuned = false
    updateAudio()
    lib.hideTextUI()
end

lib.points.new({
    coords = cfg.AreaCenter, distance = cfg.AreaRadius,
    onEnter = createScreen,
    onExit = destroyScreen,
    nearby = function()
        if not rtId then return end
        SetTextRenderId(rtId)
        SetScriptGfxDrawOrder(4)
        SetScriptGfxDrawBehindPausemenu(true)
        DrawSprite(TXD, TXN, 0.5, 0.5, 1.0, 1.0, 0.0, 255, 255, 255, 255)
        SetTextRenderId(GetDefaultScriptRendertargetRenderId())
    end,
})

Utils.on('client:driveInMovie', setMovie)

lib.onCache('vehicle', function(veh)
    if not screen then return end
    SetTimeout(0, function()
        if not veh then tuned = false lib.hideTextUI() else lib.showTextUI(_L('drivein_help', cfg.Frequency), { icon = 'radio' }) end
        updateAudio()
    end)
end)

RegisterCommand('autokino', function()
    if not screen or not cache.vehicle then return Utils.notify(_L('drivein_need_vehicle'), 'error') end
    local input = lib.inputDialog(_L('drivein_radio'), { { type = 'number', label = _L('drivein_frequency'), precision = 1, step = 0.1, min = 87.5, max = 108.0, default = 87.5, required = true } })
    if not input then return end
    tuned = math.abs((input[1] or 0) - cfg.Frequency) < 0.05
    Utils.notify(tuned and _L('drivein_tuned') or _L('drivein_noise'), tuned and 'success' or 'error')
    updateAudio()
end, false)

---------------------------------------------------------------------
-- Snacks
---------------------------------------------------------------------
Utils.pedPoint(cfg.SnackPed, cfg.PedModel, {
    { name = 'fz_drivein_snacks', label = _L('drivein_snacks'), icon = 'burger', onSelect = function()
        local opts = {}
        for i, s in ipairs(cfg.Snacks) do
            opts[i] = { title = s.label, description = Shared.formatMoney(s.price), icon = 'cart-shopping', onSelect = function()
                local input = lib.inputDialog(s.label, {
                    { type = 'number', label = _L('amount'), min = 1, max = 10, default = 1, required = true },
                    { type = 'select', label = _L('payment'), default = Config.DefaultPayment, options = { { value = 'cash', label = _L('acc_cash') }, { value = 'bank', label = _L('acc_bank') } } },
                })
                if not input then return end
                local ok, err = Utils.call('drivein:buy', i, math.floor(input[1]), input[2])
                if ok then Utils.notify(_L('bought'), 'success') elseif err then Utils.notify(err, 'error') end
            end }
        end
        lib.registerContext({ id = 'fz_drivein', title = _L('drivein_snacks'), options = opts })
        lib.showContext('fz_drivein')
    end },
}, 'WORLD_HUMAN_STAND_IMPATIENT', { sprite = 135, color = 46, label = _L('drivein_title') })

Utils.on('client:eatSnack', function(idx)
    local s = cfg.Snacks[idx]
    local drink = s.thirst > s.hunger
    lib.progressBar({ duration = 4000, label = _L('drivein_eating', s.label), useWhileDead = false, canCancel = false, disable = { combat = true },
        anim = drink and { dict = 'mp_player_intdrink', clip = 'loop_bottle', flag = 49 } or { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger', flag = 49 },
        prop = { model = s.prop, bone = 18905, pos = vec3(0.12, 0.028, 0.001), rot = vec3(10.0, 175.0, 0.0) } })
end)

AddEventHandler('onResourceStop', function(res) if res == RES and screen then destroyScreen() end end)
