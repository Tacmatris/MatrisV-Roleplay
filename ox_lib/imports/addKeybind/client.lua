--[[
    https://github.com/overextended/ox_lib

    This file is licensed under LGPL-3.0 or higher <https://www.gnu.org/licenses/lgpl-3.0.en.html>

    Copyright © 2025 Linden <https://github.com/thelindat>
]]

if cache.game == 'redm' then
    -----------------------------------------------------------------------------------------
    -- RedM: RegisterKeyMapping is not available, so keybinds are polled as game controls.
    -- `defaultKey` accepts a key name from the table below or a raw RDR3 control hash.
    -----------------------------------------------------------------------------------------

    local redmKeys = {
        A = 0x7065027D, B = 0x4CC0E2FE, C = 0x9959A6F0, D = 0xB4E465B4, E = 0xCEFD9220,
        F = 0xB2F377E8, G = 0x760A9C6F, H = 0x24978A28, I = 0xC1989F95, J = 0xF3830D8E,
        L = 0x80F28E95, M = 0xE31C6A41, N = 0x4BC9DABB, O = 0xF1301666, P = 0xD82E0BD2,
        Q = 0xDE794E3E, R = 0xE30CD707, S = 0xD27782E3, U = 0xD8F73058, V = 0x7F8D09B8,
        W = 0x8FD015D8, X = 0x8CC9CD42, Z = 0x26E9DC00,
        ['1'] = 0xE6F612E4, ['2'] = 0x1CE6D9EB, ['3'] = 0x4F49CC4C, ['4'] = 0x8F9F9E58,
        ['5'] = 0xAB62E997, ['6'] = 0xA1FDE2A6, ['7'] = 0xB03A913B, ['8'] = 0x42385422,
        TAB = 0xB238FE0B, RETURN = 0xC7B5340A, ENTER = 0xC7B5340A, BACK = 0x156F7119,
        BACKSPACE = 0x156F7119, SPACE = 0xD9D0E1C0, LSHIFT = 0x8FFC75D6, LCONTROL = 0xDB096B85,
        LCTRL = 0xDB096B85, LMENU = 0x8AAA0AD4, LALT = 0x8AAA0AD4, PAGEUP = 0x446258B6,
        PAGEDOWN = 0x3C3DD371, F1 = 0xA8E3F467, F4 = 0x1F6D95E5, F6 = 0x3C0A40F2,
    }

    ---@param key? string | number
    ---@return number?
    local function resolveKey(key)
        if type(key) == 'number' then return key end
        if type(key) ~= 'string' or key == '' then return end

        return redmKeys[key:upper()] or tonumber(key)
    end

    local keybinds = {}
    local IsPauseMenuActive = IsPauseMenuActive
    local IsControlJustPressed = IsControlJustPressed
    local IsControlJustReleased = IsControlJustReleased
    local IsDisabledControlJustPressed = IsDisabledControlJustPressed
    local IsDisabledControlJustReleased = IsDisabledControlJustReleased

    local keybind_mt = {
        disabled = false,
        isPressed = false,
        defaultKey = '',
        defaultMapper = 'keyboard',
    }

    function keybind_mt:__index(index)
        return index == 'currentKey' and self:getCurrentKey() or keybind_mt[index]
    end

    function keybind_mt:getCurrentKey()
        return type(self.defaultKey) == 'string' and self.defaultKey:upper() or ('0x%X'):format(self.hash or 0)
    end

    function keybind_mt:isControlPressed()
        return self.isPressed
    end

    function keybind_mt:disable(toggle)
        self.disabled = toggle
        self.isPressed = false
    end

    local function pressed(hash)
        return IsControlJustPressed(0, hash) or IsDisabledControlJustPressed(0, hash)
    end

    local function released(hash)
        return IsControlJustReleased(0, hash) or IsDisabledControlJustReleased(0, hash)
    end

    CreateThread(function()
        while true do
            local sleep = 500

            if next(keybinds) then
                sleep = 0
                local paused = IsPauseMenuActive()

                for _, data in pairs(keybinds) do
                    if not data.disabled and (not paused or data.allowInPauseMenu) then
                        for i = 1, #data.hashes do
                            local hash = data.hashes[i]

                            if not data.isPressed and pressed(hash) then
                                data.isPressed = true
                                if data.onPressed then CreateThread(function() data:onPressed() end) end
                            elseif data.isPressed and released(hash) then
                                data.isPressed = false
                                if data.onReleased then CreateThread(function() data:onReleased() end) end
                            end
                        end
                    end
                end
            end

            Wait(sleep)
        end
    end)

    ---@param data KeybindProps
    ---@return CKeybind
    function lib.addKeybind(data)
        ---@cast data CKeybind
        data.hash = resolveKey(data.defaultKey)
        data.hashes = {}
        data.hashes[#data.hashes + 1] = data.hash
        data.hashes[#data.hashes + 1] = resolveKey(data.secondaryKey)
        keybinds[data.name] = setmetatable(data, keybind_mt)

        if not data.hash then
            lib.print.warn(("keybind '%s' has no valid RedM key ('%s')"):format(data.name, tostring(data.defaultKey)))
        end

        -- keep the commands so binds can still be triggered from chat / F8
        RegisterCommand('+' .. data.name, function()
            if data.disabled then return end
            data.isPressed = true
            if data.onPressed then data:onPressed() end
        end)

        RegisterCommand('-' .. data.name, function()
            if data.disabled then return end
            data.isPressed = false
            if data.onReleased then data:onReleased() end
        end)

        SetTimeout(500, function()
            TriggerEvent('chat:removeSuggestion', ('/+%s'):format(data.name))
            TriggerEvent('chat:removeSuggestion', ('/-%s'):format(data.name))
        end)

        return data
    end

    return lib.addKeybind
end

---@class KeybindProps
---@field name string
---@field description string
---@field defaultMapper? string (see: https://docs.fivem.net/docs/game-references/input-mapper-parameter-ids/)
---@field defaultKey? string
---@field disabled? boolean
---@field disable? fun(self: CKeybind, toggle: boolean)
---@field onPressed? fun(self: CKeybind)
---@field onReleased? fun(self: CKeybind)
---@field [string] any

---@class CKeybind : KeybindProps
---@field currentKey string
---@field disabled boolean
---@field isPressed boolean
---@field hash number
---@field getCurrentKey fun(): string
---@field isControlPressed fun(): boolean

local keybinds = {}

local IsPauseMenuActive = IsPauseMenuActive
local GetControlInstructionalButton = GetControlInstructionalButton

local keybind_mt = {
    disabled = false,
    isPressed = false,
    defaultKey = '',
    defaultMapper = 'keyboard',
}

function keybind_mt:__index(index)
    return index == 'currentKey' and self:getCurrentKey() or keybind_mt[index]
end

function keybind_mt:getCurrentKey()
    return GetControlInstructionalButton(0, self.hash, true):sub(3)
end

function keybind_mt:isControlPressed()
    return self.isPressed
end

function keybind_mt:disable(toggle)
    self.disabled = toggle
    self.isPressed = false
end

---@param data KeybindProps
---@return CKeybind
function lib.addKeybind(data)
    ---@cast data CKeybind
    data.hash = joaat('+' .. data.name) | 0x80000000
    keybinds[data.name] = setmetatable(data, keybind_mt)

    RegisterCommand('+' .. data.name, function()
        if data.disabled or (IsPauseMenuActive() and not data.allowInPauseMenu) then return end
        data.isPressed = true
        if data.onPressed then data:onPressed() end
    end)

    RegisterCommand('-' .. data.name, function()
        if data.disabled or (IsPauseMenuActive() and not data.allowInPauseMenu) then return end
        data.isPressed = false
        if data.onReleased then data:onReleased() end
    end)

    RegisterKeyMapping('+' .. data.name, data.description, data.defaultMapper, data.defaultKey)

    if data.secondaryKey then
        RegisterKeyMapping('~!+' .. data.name, data.description, data.secondaryMapper or data.defaultMapper, data.secondaryKey)
    end

    SetTimeout(500, function()
        TriggerEvent('chat:removeSuggestion', ('/+%s'):format(data.name))
        TriggerEvent('chat:removeSuggestion', ('/-%s'):format(data.name))
    end)

    return data
end

return lib.addKeybind
