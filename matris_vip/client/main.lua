--[[
    matris_vip – Client
    Nur Anzeige. Der Client kann seinen VIP-Status weder setzen noch
    verlängern; der Server liest den State-Bag nie zurück.
]]

--- Eigener VIP-Status zur Anzeige (z. B. für HUD oder Menüs).
---@return { tier: string, label: string, color: string, expiresAt: number }|nil
exports('GetMyVip', function()
    return LocalPlayer.state.matris_vip or nil
end)

--- Farbschema für Menüs (aus config.lua).
exports('GetTheme', function()
    return Config.Theme
end)
