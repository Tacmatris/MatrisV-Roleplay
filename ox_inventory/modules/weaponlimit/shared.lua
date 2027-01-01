--[[
    Waffen-Limit: Klassifizierung & Regeln (Client + Server, rein lesend)
    Einstellungen: data/weaponlimit.lua
]]

local cfg = data 'weaponlimit'
local ItemList = require 'modules.items.shared'

local WeaponLimit = { cfg = cfg }

local function toSet(list)
    local set = {}
    for i = 1, #(list or {}) do set[list[i]] = true end
    return set
end

local taser, pistol, exempt = toSet(cfg.taser), toSet(cfg.pistol), toSet(cfg.exempt)
local overrides = cfg.overrides or {}
local pistolPatterns = cfg.patterns and cfg.patterns.pistol or {}
local cache = {}

---Klasse einer Waffe: 'taser' | 'pistol' | 'long' | 'other', oder false (zählt nicht / keine Waffe)
---@param name string
---@return string | false
function WeaponLimit.classify(name)
    local class = cache[name]
    if class ~= nil then return class end

    local item = ItemList[name]

    if not item or not item.weapon or exempt[name] then
        class = false
    elseif overrides[name] then
        class = overrides[name]
    elseif taser[name] then
        class = 'taser'
    elseif pistol[name] then
        class = 'pistol'
    else
        class = nil

        for i = 1, #pistolPatterns do
            if name:find(pistolPatterns[i]) then
                class = 'pistol'
                break
            end
        end

        if not class then
            class = (item.throwable or not item.ammoname) and 'other' or 'long'
        end
    end

    cache[name] = class
    return class
end

---Leeres Zähl-Objekt
function WeaponLimit.newCounts()
    return { total = 0, taser = 0, pistol = 0, long = 0, other = 0 }
end

---Zählt die Waffen in einer Item-Liste (Slots -> Item)
---@param items table<number, { name: string }>
---@param excludeSlot? number Slot, der nicht mitgezählt wird (Item verlässt gerade das Inventar)
function WeaponLimit.count(items, excludeSlot)
    local counts = WeaponLimit.newCounts()

    for slot, v in pairs(items) do
        if slot ~= excludeSlot then
            local class = WeaponLimit.classify(v.name)

            if class then
                counts.total += 1
                counts[class] += 1
            end
        end
    end

    return counts
end

---Passt `amount` weitere Waffen der Klasse `class` noch hinein?
---@return boolean ok, string? reason Schlüssel für cfg.messages
function WeaponLimit.allows(counts, class, holster, amount)
    amount = amount or 1

    if holster then
        local max = cfg.holster[class] or 0
        if counts[class] + amount <= max then return true end
        return false, max == 0 and 'none' or class
    end

    if counts.total + amount <= cfg.default.total then return true end
    return false, 'total'
end

---Text für die Benachrichtigung
function WeaponLimit.message(reason, holster)
    local m = cfg.messages
    local text

    if reason == 'total' then text = m.total:format(cfg.default.total)
    elseif reason == 'none' then text = m.none
    else text = (m[reason] or m.total):format(cfg.holster[reason] or cfg.default.total) end

    if not holster and m.hint then text = text .. ' ' .. m.hint end

    return text
end

return WeaponLimit
