--[[
    TAB-RADIALMENÜ (RDR2-Stil) – zählt als Inventar
    ---------------------------------------------------------------------------
    * TAB halten (oder drücken, siehe Convar inventory:wheelmode) öffnet das Rad.
    * Maus bewegen = Item markieren, Klick bzw. TAB loslassen = Item benutzen / Waffe ziehen.
    * Mausrad = Seite wechseln, Q / E (oder Pfeil links/rechts) = Kategorie wechseln.
    * F2 bleibt das normale Raster-Inventar.

    Das Rad selbst wird in web/build/assets/ox-wheel.js / ox-wheel.css gezeichnet.
    Convars (server.cfg):
        setr inventory:wheelkey "TAB"      -- Standardtaste (Spieler können sie im FiveM-Menü ändern)
        setr inventory:wheelmode "hold"    -- "hold" = halten, "toggle" = an/aus
]]

local Items = require 'modules.items.client'
local WeaponLimit = require 'modules.weaponlimit.shared'

local CATEGORIES = {
    { id = 'weapons', label = 'Waffen',        icon = 'weapon' },
    { id = 'ammo',    label = 'Munition',      icon = 'ammo' },
    { id = 'use',     label = 'Verbrauch',     icon = 'use' },
    { id = 'other',   label = 'Sonstiges',     icon = 'other' },
}

-- Diese Items sind nicht "benutzbar" und werden nur angezeigt
local PASSIVE = { money = true, black_money = true, cash = true }

local function stripUrl(image)
    return (image:gsub('^url%((.*)%)$', '%1'))
end

local function imageFor(name, metadata)
    if metadata and metadata.imageurl then return metadata.imageurl end

    local item = Items[name]
    local image = item and item.client and item.client.image

    if type(image) == 'string' then return stripUrl(image) end

    return ('%s/%s.png'):format(client.imagepath, name)
end

local function categoryOf(item)
    if not item then return 'other' end
    if item.weapon then return 'weapons' end
    if item.ammo or item.component or item.tint then return 'ammo' end

    local c = item.client

    if c and (c.status or c.usetime or c.anim or c.prop) then return 'use' end
    if item.effect then return 'use' end

    return 'other'
end

---@param ctx table  Funktionen aus client.lua (useSlot, canOpen, …)
return function(ctx)
    local plyState = LocalPlayer.state
    local open = false
    local focusLocked = false
    local releaseTimer

    ---------------------------------------------------------------------------
    -- Daten für das UI
    ---------------------------------------------------------------------------
    local function buildPayload()
        local list, used, weight = {}, 0, 0
        local weapon = ctx.getWeapon()
        local backpack

        for slot, v in pairs(PlayerData.inventory or {}) do
            local item = Items[v.name]
            local md = v.metadata or {}

            used += 1
            weight += v.weight or 0

            local durability = md.durability

            if type(durability) ~= 'number' or durability > 100 then durability = nil end

            local equipped = (weapon and weapon.slot == slot) or md.equipped == true

            if md.equipped == true and v.name:find('^backpack') then backpack = v.label end

            list[#list + 1] = {
                slot = slot,
                name = v.name,
                label = md.label or v.label or v.name,
                count = v.count or 1,
                weight = v.weight or 0,
                cat = categoryOf(item),
                durability = durability,
                ammo = item and item.weapon and md.ammo or nil,
                equipped = equipped or nil,
                passive = PASSIVE[v.name] or nil,
                description = md.description or v.description or (item and item.description),
                image = imageFor(v.name, md),
            }
        end

        table.sort(list, function(a, b) return a.slot < b.slot end)

        -- Waffen-Übersicht (Limit)
        local holster = plyState.wx_holster == true
        local counts = WeaponLimit.count(PlayerData.inventory or {})
        local limits = WeaponLimit.cfg
        local loadout

        if holster then
            loadout = ('Holster · Taser %s/%s · Pistole %s/%s · Lang %s/%s'):format(
                counts.taser, limits.holster.taser or 0, counts.pistol, limits.holster.pistol or 0,
                counts.long, limits.holster.long or 0)
        else
            loadout = ('Ohne Holster · Waffen %s/%s'):format(counts.total, limits.default.total)
        end

        return {
            items = list,
            categories = CATEGORIES,
            stats = {
                slots = used,
                maxSlots = PlayerData.slots or shared.playerslots,
                weight = weight,
                maxWeight = PlayerData.maxWeight or shared.playerweight,
                backpack = backpack,
                loadout = loadout,
                holster = holster,
            },
            mode = client.wheelmode,
            selectOnRelease = true,
        }
    end

    ---------------------------------------------------------------------------
    -- Öffnen / Schließen
    ---------------------------------------------------------------------------
    local function setFocus(state)
        SetNuiFocus(state, state)
        SetNuiFocusKeepInput(state)
        focusLocked = state
    end

    local function close()
        if not open then return end

        open = false
        releaseTimer = nil
        plyState:set('wheelOpen', false, false)
        SendNUIMessage({ action = 'oxWheel', data = { show = false } })
        setFocus(false)
    end

    local MOVEMENT = { 30, 31, 32, 33, 34, 35, 21, 22 }

    local function controlLoop()
        local enable = client.enablekeys or {}

        while open do
            DisableAllControlActions(0)

            for i = 1, #MOVEMENT do EnableControlAction(0, MOVEMENT[i], true) end
            for i = 1, #enable do EnableControlAction(0, enable[i], true) end

            DisablePlayerFiring(cache.playerId, true)
            HideHudAndRadarThisFrame()

            -- Rad schließen, wenn etwas anderes das Inventar übernimmt
            if ctx.isInventoryOpen() or PlayerData.dead or IsPedFatallyInjured(cache.ped) or IsPauseMenuActive() then
                close()
                break
            end

            Wait(0)
        end
    end

    local function openWheel()
        if open or ctx.isInventoryOpen() or ctx.isBusy() == true then return end
        if lib.progressActive() or IsNuiFocused() then return end
        if not ctx.canOpen() then return end

        open = true
        plyState:set('wheelOpen', true, false)
        setFocus(true)

        local payload = buildPayload()
        payload.show = true

        SendNUIMessage({ action = 'oxWheel', data = payload })

        CreateThread(controlLoop)
    end

    -- TAB losgelassen: das UI entscheidet (markiertes Item benutzen oder nur schließen)
    local function release()
        if not open then return end

        SendNUIMessage({ action = 'oxWheel', data = { release = true } })

        -- Sicherheitsnetz, falls das UI nicht antwortet
        local stamp = GetGameTimer()
        releaseTimer = stamp

        SetTimeout(700, function()
            if open and releaseTimer == stamp then close() end
        end)
    end

    lib.addKeybind({
        name = 'oxwheel',
        description = 'Radialmenü (Inventar)',
        defaultKey = client.wheelkey,
        onPressed = function()
            -- Stil "normal": TAB ist wieder die ox_inventory-Hotbar
            if plyState.invStyle == 'normal' then return ctx.toggleHotbar() end

            if open then
                if client.wheelmode == 'toggle' then close() end
                return
            end

            openWheel()
        end,
        onReleased = function()
            if plyState.invStyle == 'normal' then return end
            if client.wheelmode ~= 'toggle' then release() end
        end,
    })

    ---------------------------------------------------------------------------
    -- NUI-Rückmeldungen
    ---------------------------------------------------------------------------
    RegisterNUICallback('oxWheelClose', function(_, cb)
        cb(1)
        close()
    end)

    RegisterNUICallback('oxWheelUse', function(data, cb)
        cb(1)

        local slot = type(data) == 'table' and tonumber(data.slot)

        close()

        if slot and PlayerData.inventory and PlayerData.inventory[slot] then
            CreateThread(function()
                Wait(50)
                ctx.useSlot(slot)
            end)
        end
    end)

    ---------------------------------------------------------------------------
    -- /inventorystyle [radial | normal]
    ---------------------------------------------------------------------------
    local STYLE_TEXT = {
        radial = 'Radial: TAB halten öffnet das Radialmenü, Tasten 1-5 sind gesperrt.',
        normal = 'Normal: TAB zeigt die Hotbar, Tasten 1-5 benutzen die ersten fünf Slots.',
    }

    local function applyStyle(style)
        SetResourceKvp('ox_inventory:style', style)
        plyState:set('invStyle', style, false)
        -- Tasten 1-5: im normalen Stil frei (ms_sling sperrt sie nur im Radial-Stil)
        plyState:set('invHotkeys', style == 'normal', false)
        if open then close() end
    end

    RegisterCommand('inventorystyle', function(_, args)
        local arg = args[1] and args[1]:lower()

        if arg ~= 'radial' and arg ~= 'normal' then
            return lib.notify({
                type = 'inform',
                title = 'Inventar-Stil',
                description = ('Aktuell: %s\nBenutzung: /inventorystyle radial | normal'):format(plyState.invStyle or 'radial'),
            })
        end

        applyStyle(arg)
        lib.notify({ type = 'success', title = 'Inventar-Stil', description = STYLE_TEXT[arg] })
    end, false)

    SetTimeout(1000, function()
        TriggerEvent('chat:addSuggestion', '/inventorystyle', 'Inventar-Stil wählen', {
            { name = 'stil', help = 'radial = TAB-Radialmenü · normal = TAB-Hotbar + Tasten 1-5' },
        })
    end)

    AddEventHandler('onResourceStop', function(resource)
        if resource == cache.resource and focusLocked then setFocus(false) end
    end)

    exports('openWheel', openWheel)
    exports('closeWheel', close)
end
