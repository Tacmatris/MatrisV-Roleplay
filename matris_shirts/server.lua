-- Prueft beim Start, ob alle Modelle und Texturen vollstaendig auf dem Server liegen.
local RESOURCE = GetCurrentResourceName()
local path = GetResourcePath(RESOURCE)

local function sizeOf(name)
    local file = io.open(('%s/%s'):format(path, name), 'rb')
    if not file then return end
    local size = file:seek('end')
    file:close()
    return size
end

local bad, total = {}, 0
for name, size in pairs(StreamFiles) do
    total = total + 1
    local actual = sizeOf('stream/' .. name)
    if actual ~= size then
        bad[#bad + 1] = ('%s (%s)'):format(name, actual and ('%d statt %d Byte'):format(actual, size) or 'fehlt')
    end
end
table.sort(bad)

-- -1 = Pruefung auf diesem Server nicht moeglich
local result = sizeOf('fxmanifest.lua') and #bad or -1
GlobalState['matris_shirts:fehlend'] = result

if result == -1 then
    print('^3[matris_shirts] Dateipruefung auf diesem Server nicht moeglich.^0')
elseif result == 0 then
    print(('^2[matris_shirts] Alle %d Kleidungsdateien vollstaendig.^0'):format(total))
else
    print(('^1[matris_shirts] %d von %d Kleidungsdateien fehlen oder sind beschaedigt! Bitte den kompletten Ordner neu hochladen.^0'):format(#bad, total))
    for i = 1, math.min(#bad, 10) do print('  ' .. bad[i]) end
end
