-- Der Client entscheidet nichts: er schickt nur den eingegebenen Code an den
-- Server und zeigt dessen Antwort an.

local L = Config.Locale

local function notify(res)
    lib.notify({
        title = L.redeem_title,
        description = res and res.message or L.busy,
        type = (res and res.ok) and 'success' or 'error',
    })
end

local function submit(code)
    return lib.callback.await('matris_slots:redeem', false, code)
end

local function statusText(info)
    if not info or not info.max then return nil end
    local s = (L.status):format(info.unlocked, info.max, info.purchased, info.purchasableLeft + info.purchased)
    if info.vipTier then s = s .. ' | VIP ' .. info.vipTier .. ': +' .. info.vipSlots end
    return s
end

local function openRedeemDialog()
    local info = lib.callback.await('matris_slots:getInfo', false)
    local input = lib.inputDialog(L.redeem_title, {
        { type = 'input', label = L.redeem_label, description = statusText(info), placeholder = 'tbx-xxxxxxxxxxxx-xxxxxx', required = true, max = Config.CodeMaxLength },
    })
    if not input or not input[1] then return nil end
    local res = submit(input[1])
    notify(res)
    return res
end

exports('OpenRedeemDialog', openRedeemDialog)

RegisterCommand(Config.PlayerRedeemCommand, function()
    openRedeemDialog()
end, false)

RegisterCommand(Config.PlayerStatusCommand, function()
    local info = lib.callback.await('matris_slots:getInfo', false)
    lib.notify({ title = L.redeem_title, description = statusText(info) or L.busy, type = 'inform', duration = 8000 })
end, false)

-- NUI-Endpunkt fuer das Multicharacter-UI:
-- fetch('https://matris_slots/redeem', { method: 'POST', body: JSON.stringify({ code }) })
-- Antwort: { ok, message, info }
RegisterNUICallback('redeem', function(data, cb)
    local code = type(data) == 'table' and data.code or nil
    cb(submit(code) or { ok = false, message = L.busy })
end)

RegisterNUICallback('getInfo', function(_, cb)
    cb(lib.callback.await('matris_slots:getInfo', false) or {})
end)
