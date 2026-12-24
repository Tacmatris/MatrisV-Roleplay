MCam = {}

local U = {}
MCam.util = U

local rad, deg, sin, cos, exp = math.rad, math.deg, math.sin, math.cos, math.exp

function U.clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

function U.lerp(a, b, t) return a + (b - a) * t end

function U.smoothstep(t)
    t = U.clamp(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)
end

-- Bildratenunabhängige Annäherung
function U.damp(a, b, rate, dt) return b + (a - b) * exp(-rate * dt) end

function U.wrap(a) return (a + 180.0) % 360.0 - 180.0 end

function U.dampAngle(a, b, rate, dt)
    return U.wrap(a + U.wrap(b - a) * (1.0 - exp(-rate * dt)))
end

function U.forward(pitch, yaw)
    local p, y = rad(pitch), rad(yaw)
    return vector3(-sin(y) * cos(p), cos(y) * cos(p), sin(p))
end

function U.right(yaw)
    local y = rad(yaw)
    return vector3(cos(y), sin(y), 0.0)
end

function U.dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end

-- Pitch und Yaw, um von a nach b zu schauen
function U.lookAt(a, b)
    local d = b - a
    local flat = math.sqrt(d.x * d.x + d.y * d.y)
    return deg(math.atan(d.z, flat)), deg(math.atan(-d.x, d.y))
end

-- Gedämpfte Feder für Stöße: kick() gibt Geschwindigkeit, der Wert schwingt zurück auf 0
local Spring = {}
Spring.__index = Spring

function U.spring(stiffness, damping, limit)
    return setmetatable({ x = 0.0, v = 0.0, k = stiffness, c = damping, limit = limit }, Spring)
end

function Spring:kick(v) self.v = self.v + v end

function Spring:reset() self.x, self.v = 0.0, 0.0 end

function Spring:step(dt)
    local steps = math.max(1, math.ceil(dt / 0.008))
    local h = dt / steps
    for _ = 1, steps do
        self.v = self.v + (-self.k * self.x - self.c * self.v) * h
        self.x = self.x + self.v * h
    end
    if self.x > self.limit then
        self.x, self.v = self.limit, math.min(self.v, 0.0)
    elseif self.x < -self.limit then
        self.x, self.v = -self.limit, math.max(self.v, 0.0)
    end
    return self.x
end

-- Weiches Rauschen zwischen -1 und 1
function U.noise(t, seed)
    return (sin(t * 1.0 + seed) + sin(t * 2.17 + seed * 1.7) * 0.6 + sin(t * 4.31 + seed * 2.9) * 0.3) / 1.9
end

local function isHit(h) return h == true or h == 1 end

local function capsule(from, to, radius, flags, ignore)
    local handle = StartShapeTestCapsule(from.x, from.y, from.z, to.x, to.y, to.z, radius, flags, ignore, 7)
    local _, hit, pos, _, entity = GetShapeTestResult(handle)
    return isHit(hit), pos, entity
end

local function isMinorProp(entity, ped)
    if not entity or entity == 0 or not DoesEntityExist(entity) or GetEntityType(entity) ~= 3 then return false end
    if IsEntityAttachedToEntity(entity, ped) then return true end
    local lo, hi = GetModelDimensions(GetEntityModel(entity))
    local size = hi - lo
    return math.max(size.x, size.y, size.z) < Config.OnFoot.smallProp
end

-- Anteil der Strecke (0..1), den die Kamera frei zurücklegen kann
function U.sweep(from, to, radius, flags, ignore, ped)
    local dir = to - from
    local len = #dir
    if len < 0.01 then return 1.0 end
    local hit, pos, entity = capsule(from, to, radius, flags, ignore)
    if hit and (flags & 16) ~= 0 and isMinorProp(entity, ped) then
        hit, pos = capsule(from, to, radius, flags & ~16, ignore)
    end
    if not hit then return 1.0 end
    return U.clamp((U.dot(pos - from, dir) / len - radius) / len, 0.0, 1.0)
end

-- Sichtlinie: liefert Trefferpunkt oder nil
function U.ray(from, to, flags, ignore)
    local handle = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, flags, ignore, 7)
    local _, hit, pos = GetShapeTestResult(handle)
    return isHit(hit) and pos or nil
end
