-- =====================================================================
--  Zustand, Menü, Hotbar, Tasten und Eigenschutz
--
--  Ohne aktive Kraft läuft hier KEIN Thread (0.00 ms). Tasten sind echte
--  Keybinds und kein IsControlPressed in einer Schleife.
-- =====================================================================

local powerById = {}
for _, power in ipairs(Config.Powers) do powerById[power.id] = power end

local slots = {}           -- aktive Hotbar-Kräfte in Reihenfolge
local selected = nil       -- ID der gewählten Kraft
local pressedPower = nil   -- Kraft, deren Taste gerade gehalten wird
local reopenMenu = nil     -- nach dem Umschalten wieder dieses Menü zeigen

-- ---------------------------------------------------------------------
--  Status-Anzeige unten rechts
-- ---------------------------------------------------------------------

local hudText = nil

-- ox_lib kennt keine Position "unten rechts". Deshalb rechts mittig,
-- und von dort per CSS an den unteren Rand geschoben.
local HUD_OPTIONS = {
    position = 'right-center',
    icon = 'bolt',
    iconColor = '#ffd43b',
    style = { transform = 'translateY(calc(50vh - 50% - 16px))', whiteSpace = 'nowrap', fontSize = '15px' },
}

local function buildHudText()
    local keys = Config.Keys

    if Core.gripDistance then
        return ('[%s loslassen] Schleudern  |  [Linksklick] Schleudern  |  [Rechtsklick] Absetzen  |  [Mausrad] Abstand'):format(keys.Primary.label)
    end

    local parts = {}
    if selected then
        parts[#parts + 1] = ('**[%s] %s**'):format(keys.Primary.label, powerById[selected].label)
        if #slots > 1 then parts[#parts + 1] = ('[%s] Kraft wechseln'):format(keys.Next.label) end
    end
    for _, power in ipairs(Config.Powers) do
        if power.hint and Core.active[power.id] then
            parts[#parts + 1] = ('[%s%s] %s'):format(keys[power.hint.key].label, power.hint.suffix or '', power.hint.text)
        end
    end
    if #parts == 0 then -- nur passive Kräfte wie Schild oder Super-Speed
        for _, power in ipairs(Config.Powers) do
            if Core.active[power.id] then parts[#parts + 1] = power.label end
        end
        return 'Aktiv: ' .. table.concat(parts, ', ')
    end
    return table.concat(parts, '  |  ')
end

local function hideHud()
    if not hudText then return end
    local open, text = lib.isTextUIOpen()
    if open and text == hudText then lib.hideTextUI() end -- fremde Anzeigen nicht schließen
    hudText = nil
end

function Core.RefreshHud()
    if not Core.any then
        hideHud()
        return
    end
    hudText = buildHudText()
    lib.showTextUI(hudText, HUD_OPTIONS)
end

-- ---------------------------------------------------------------------
--  Hotbar
-- ---------------------------------------------------------------------

local function releasePower()
    if not pressedPower then return end
    local ability = Abilities[pressedPower]
    pressedPower = nil
    if ability.release then ability.release() end
end

local function selectPower(id)
    if not id or id == selected then return end
    releasePower()
    selected = id
    Core.RefreshHud()
    PlaySoundFrontend(-1, 'NAV_UP_DOWN', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
end

local function cyclePower(step)
    if #slots < 2 or not Util.CanUse() then return end
    local index = 1
    for i, id in ipairs(slots) do
        if id == selected then index = i end
    end
    selectPower(slots[(index - 1 + step) % #slots + 1])
end

local function rebuildSlots()
    slots = {}
    local stillActive = false
    for _, power in ipairs(Config.Powers) do
        if power.slot and Core.active[power.id] then
            slots[#slots + 1] = power.id
            if power.id == selected then stillActive = true end
        end
    end
    if not stillActive then
        releasePower()
        selected = slots[1]
    end
end

-- ---------------------------------------------------------------------
--  Tasten. Registriert werden sie erst, wenn der Server den Zugriff
--  bestätigt hat. Andere Spieler sehen sie nicht in ihren Einstellungen.
-- ---------------------------------------------------------------------

local keysReady = false

local function addKey(name, description, key, onPressed, onReleased)
    lib.addKeybind({
        name = 'matris_powers_' .. name,
        description = 'Superkräfte: ' .. description,
        defaultMapper = key.mapper or 'keyboard',
        defaultKey = key.key,
        onPressed = function()
            if Core.any then onPressed() end
        end,
        onReleased = onReleased,
    })
end

local function registerKeys()
    if keysReady then return end
    keysReady = true
    local keys = Config.Keys

    addKey('primary', 'Kraft einsetzen', keys.Primary, function()
        if not selected or not Util.CanUse() then return end
        releasePower()
        pressedPower = selected
        Abilities[selected].press()
    end, releasePower)

    addKey('next', 'Nächste Kraft', keys.Next, function() cyclePower(1) end)
    addKey('punch', 'Puls-Schlag', keys.Punch, function()
        if Core.active.punch then Abilities.punch.press() end
    end)
    addKey('kick', 'Puls-Tritt', keys.Kick, function()
        if Core.active.kick then Abilities.kick.press() end
    end)
    addKey('jump', 'Fliegen / Super-Sprung', keys.Jump, Abilities.OnJumpKey)

    if Config.MouseWheelSwitch then
        -- Während der Telekinese verstellt das Mausrad den Abstand
        local function wheel(step)
            if Core.gripDistance then
                Core.gripDistance(-step * 1.5)
            elseif not Core.gripping then
                cyclePower(step)
            end
        end
        addKey('wheelup', 'Vorherige Kraft', { key = 'IOM_WHEEL_UP', mapper = 'MOUSE_WHEEL' }, function() wheel(-1) end)
        addKey('wheeldown', 'Nächste Kraft (Mausrad)', { key = 'IOM_WHEEL_DOWN', mapper = 'MOUSE_WHEEL' }, function() wheel(1) end)
    end

    for i = 1, Config.NumberKeys do
        addKey('slot' .. i, 'Kraft ' .. i, { key = tostring(i) }, function()
            if Util.CanUse() then selectPower(slots[i]) end
        end)
    end
end

-- Waffenrad & Co. sperren, solange Hotbar-Kräfte aktiv sind
local blockThread = false

local function startBlockThread()
    if blockThread or not (#slots > 0 or Core.active.kick) then return end
    blockThread = true
    CreateThread(function()
        while #slots > 0 or Core.active.kick do
            if IsPedInAnyVehicle(cache.ped, true) then
                Wait(300)
            else
                if #slots > 0 then
                    for _, control in ipairs(Config.BlockedControls) do DisableControlAction(0, control, true) end
                end
                if Core.active.kick then
                    DisableControlAction(0, 44, true)  -- Deckung (liegt auch auf Q)
                    DisableControlAction(0, 141, true) -- schwerer Nahkampf (liegt auch auf Q)
                end
                Wait(0)
            end
        end
        blockThread = false
    end)
end

-- ---------------------------------------------------------------------
--  Eigenschutz: kein Schaden durch eigene Explosionen, Feuer und Stürze
-- ---------------------------------------------------------------------

local guardThread = false

local function setProtected(ped, state)
    SetEntityInvincible(ped, state)
    SetPlayerInvincible(PlayerId(), state)
    SetPedCanRagdoll(ped, not state)
    if state and IsEntityOnFire(ped) then StopEntityFire(ped) end
end

local function startGuardThread()
    if guardThread then return end
    guardThread = true
    CreateThread(function()
        local safeUntil = 0
        while true do
            if Core.any then
                safeUntil = GetGameTimer() + Config.SafeFallSeconds * 1000
                -- Falls ein anderes Script unsere Anzeige geschlossen hat
                if hudText and not lib.isTextUIOpen() then lib.showTextUI(hudText, HUD_OPTIONS) end
            elseif not IsEntityInAir(cache.ped) or GetGameTimer() > safeUntil then
                break -- alles aus und wieder am Boden
            end
            setProtected(cache.ped, true) -- jede Runde neu, das Ped kann wechseln
            Wait(Core.any and 500 or 50)
        end
        setProtected(cache.ped, false)
        guardThread = false
    end)
end

-- ---------------------------------------------------------------------
--  Menü
-- ---------------------------------------------------------------------

local MENU = 'matris_powers_menu'

local function buildMenus()
    local root = {
        id = MENU,
        title = 'Superkräfte',
        options = {},
    }

    for _, category in ipairs(Config.Categories) do
        local categoryMenu = MENU .. '_' .. category.id
        local options, count, total = {}, 0, 0

        for _, power in ipairs(Config.Powers) do
            if power.category == category.id then
                local isOn = Core.active[power.id] == true
                total = total + 1
                if isOn then count = count + 1 end
                options[#options + 1] = {
                    title = ('%s: %s'):format(power.label, isOn and 'AN' or 'AUS'),
                    description = power.desc,
                    icon = power.icon,
                    iconColor = isOn and '#51cf66' or '#868e96',
                    onSelect = function()
                        reopenMenu = categoryMenu
                        TriggerServerEvent(EVENT .. 'server:toggle', power.id, not isOn)
                    end,
                }
            end
        end

        lib.registerContext({ id = categoryMenu, title = category.label, menu = MENU, options = options })
        root.options[#root.options + 1] = {
            title = category.label,
            description = ('%d von %d aktiv'):format(count, total),
            icon = category.icon,
            menu = categoryMenu,
        }
    end

    root.options[#root.options + 1] = {
        title = 'Alle ausschalten',
        description = 'Alle Kräfte sofort deaktivieren',
        icon = 'power-off',
        iconColor = '#ff6b6b',
        disabled = not Core.any,
        onSelect = function()
            reopenMenu = nil
            TriggerServerEvent(EVENT .. 'server:disableAll')
        end,
    }
    lib.registerContext(root)
end

-- ---------------------------------------------------------------------
--  Zustand vom Server übernehmen
-- ---------------------------------------------------------------------

local function applyState(newActive)
    local old = Core.active
    Core.active = newActive
    Core.any = next(newActive) ~= nil

    for id, ability in pairs(Abilities) do
        if type(ability) == 'table' then
            if newActive[id] and not old[id] and ability.enable then ability.enable() end
            if old[id] and not newActive[id] and ability.disable then ability.disable() end
        end
    end

    rebuildSlots()
    if Core.any then
        startGuardThread()
        startBlockThread()
    end
    Core.RefreshHud()
end

-- Nur der Server kann den Zustand setzen, und er tut es nur nach geprüfter Discord-ID
RegisterNetEvent(EVENT .. 'client:state', function(newActive)
    if GetInvokingResource() then return end
    applyState(newActive)
    buildMenus()
    if reopenMenu then
        lib.showContext(reopenMenu)
        reopenMenu = nil
    end
end)

RegisterNetEvent(EVENT .. 'client:openMenu', function(newActive)
    if GetInvokingResource() then return end
    registerKeys()
    applyState(newActive)
    buildMenus()
    lib.showContext(MENU)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    hideHud()
    Cam.Clear()
    if guardThread then setProtected(cache.ped, false) end
    if Core.flying or Core.gripping then ClearPedTasks(cache.ped) end
end)
