-- Passfotos: werden einmal beim Ausstellen vom Inhaber gemacht und pro Karte
-- gespeichert (Resource-KVP). Eine geklaute Karte zeigt also weiter das
-- Gesicht des echten Inhabers.
Photo = {}

local busy = {}
local MAX_SIZE = 150000 -- Zeichen Base64 (~110 KB), reicht für 128x128 WebP/PNG locker

function Photo.Enabled()
    return Config.Photo.Enabled
end

function Photo.NewId()
    return ('%x%x%04x'):format(os.time(), GetGameTimer(), math.random(0, 0xffff))
end

function Photo.Get(id)
    if not id then return nil end
    return GetResourceKvpString('photo:' .. id)
end

local function valid(img)
    return type(img) == 'string'
        and #img < MAX_SIZE
        and (img:find('^data:image/webp;base64,') or img:find('^data:image/png;base64,') or img:find('^data:image/jpeg;base64,'))
        and not img:find('[^%w%+/=:;,%-]')
end

--- Macht beim Spieler `src` ein Passfoto und speichert es unter `id`.
--- Blockiert kurz (max. ~10 s) – nur aus Threads/Event-Handlern aufrufen.
function Photo.TakeImage(src)
    if not Photo.Enabled() or busy[src] then return nil end
    busy[src] = true
    local ok, img = pcall(lib.callback.await, 'ms_license:takePhoto', src)
    busy[src] = nil
    return (ok and valid(img)) and img or nil
end

function Photo.Store(id, img)
    if id and img then SetResourceKvp('photo:' .. id, img) end
end

function Photo.Capture(src, id)
    if not id then return false end
    local img = Photo.TakeImage(src)
    if not img then return false end
    Photo.Store(id, img)
    return true
end

--- Wie Capture, aber im Hintergrund.
function Photo.CaptureAsync(src, id)
    if not Photo.Enabled() or not id then return end
    CreateThread(function() Photo.Capture(src, id) end)
end

AddEventHandler('playerDropped', function() busy[source] = nil end)
