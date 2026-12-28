-- Prüft beim Start, ob ox_inventory alle Items kennt. Fehlt eins, steht es in der Konsole, statt dass still nichts passiert.
CreateThread(function()
    Wait(3000)
    local wanted = {
        Config.Spikes.item, Config.Evidence.bagItem, Config.Evidence.flashlight, Config.Scanner.item, Config.Residue.item,
        Config.Breathalyzer.item, Config.Ram.item, Config.Dog.item, Config.Clamp.item, Config.Flashbang.item, Config.DoorCam.item,
        Config.SpeedCamera.item,
    }
    for _, items in ipairs({ Config.Shield.items, Config.Clean, Config.Props.items }) do
        for item in pairs(items) do wanted[#wanted + 1] = item end
    end

    local missing = {}
    for _, item in ipairs(wanted) do
        if not exports.ox_inventory:Items(item) then missing[#missing + 1] = item end
    end
    table.sort(missing)
    if #missing > 0 then
        print(('^3[ms_police] In ox_inventory/data/items.lua fehlen: %s. Die Zeilen dafür stehen in der README.^0'):format(table.concat(missing, ', ')))
    end
end)
