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

local function openRedeemDialog()
    local input = lib.inputDialog(L.redeem_title, {
        { type = 'input', label = L.redeem_label, placeholder = 'tbx-xxxxxxxxxxxx-xxxxxx', required = true, max = Config.CodeMaxLength },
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
