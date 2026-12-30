-- Prueft beim Start, ob alle Modelle und Texturen vollstaendig auf dem Server liegen.
local RESOURCE = GetCurrentResourceName()
local bad, total = {}, 0

for name, size in pairs(StreamFiles) do
    total = total + 1
    local data = LoadResourceFile(RESOURCE, 'stream/' .. name)
    if not data then
        bad[#bad + 1] = name .. ' (fehlt)'
    elseif #data ~= size then
        bad[#bad + 1] = ('%s (%d statt %d Byte)'):format(name, #data, size)
    end
end
table.sort(bad)

if #bad == 0 then
    print(('^2[%s] Alle %d Kleidungsdateien vollstaendig.^0'):format(RESOURCE, total))
else
    print(('^1[%s] %d von %d Kleidungsdateien fehlen oder sind beschaedigt! Bitte den kompletten Ordner neu hochladen.^0'):format(RESOURCE, #bad, total))
    for i = 1, math.min(#bad, 10) do print('  ' .. bad[i]) end
end
