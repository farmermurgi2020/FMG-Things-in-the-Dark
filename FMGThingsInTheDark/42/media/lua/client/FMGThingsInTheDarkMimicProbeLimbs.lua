-- FMG Things in the Dark: THE MIMIC, what is drawn on its body and has to follow it (owner, 2027-01-01, test VM1 and its note): the flames that come off its
-- shoulders, arms and legs, in the game's own view and in Project Viewpoint. Lua can't ask where a bone is, so the places come from a table made from its
-- clips (FMGThingsInTheDarkMimicProbeFace.lua) and from which clips play right now. Its eyes and teeth shine by themselves: in the game's own view through
-- our shader, in Viewpoint only with our add-on (ThingsintheDark-Addon; owner, 2027-01-02: nothing laid over the face).
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local SCALE, UP = 1.5, 2.4494896          -- tiles for 1 of the model; one floor in tiles
-- COUNT: flames in each view; LIFE: ms, shortest and longest; LAG: ms the tip is behind; LONG: tiles, shortest and longest; DARK; FACE: tiles round the middle of
-- the head without any; FAR: tiles the tip may be off; KINDS, SHOTS, RATE: the simulated fires of tools/mimic_flames.py, pictures of each, pictures a second
P.FLAMES = { COUNT = 16, LIFE = { 900, 2000 }, LAG = 170, LONG = { 0.5, 1.05 }, DARK = 0.76, FACE = 0.24, FAR = 1.3, KINDS = 4, SHOTS = 36, RATE = 27 }
P.LIMBS = { LAYERS = 3, TRACKS = 8, REST = "FMGTitDMimicProbe_Idle" }

-- ---- the table -------------------------------------------------------------------------------------------------------------------
-- One step of a clip as plain numbers: head place 1-3, turn 4-7, then three for each anchor. Read once, when it is needed.
local function step(clip, k)
    clip.read = clip.read or {}
    local row = clip.read[k]
    if row then return row end
    local F = P.FACE
    local many = 7 + 3 * #F.ANCHORS
    row = {}
    local from, text, range = k * many * 2, clip[3], 2 * F.MOST / (F.LEVELS * F.LEVELS - 1)
    for i = 1, many do
        local a, b = string.byte(text, from + i * 2 - 1), string.byte(text, from + i * 2)
        a, b = a > 92 and a - 36 or a - 35, b > 92 and b - 36 or b - 35
        row[i] = (a * F.LEVELS + b) * range - F.MOST
    end
    clip.read[k] = row
    return row
end
local function turnAt(i) return i >= 4 and i <= 7 end
-- Adds so much (w) of a step to the sum. A turn and its opposite number mean the same: taken the near way round.
local function add(sum, row, w)
    local s = sum[4] * row[4] + sum[5] * row[5] + sum[6] * row[6] + sum[7] * row[7]
    local v = s < 0 and -w or w
    for i = 4, 7 do sum[i] = sum[i] + row[i] * v end
    for i = 1, #row do if not turnAt(i) then sum[i] = sum[i] + row[i] * w end end
end
-- The clips that play on it, mixed the way the game mixes them. nil: none of them is known.
local unknown = {}
function P.clipMix(zed)
    local F, sum, all = P.FACE, {}, 0
    for i = 1, 7 + 3 * #F.ANCHORS do sum[i] = 0 end
    if zed and zed.dbgGetAnimTrackName then
        for layer = 0, P.LIMBS.LAYERS - 1 do
            for i = 0, P.LIMBS.TRACKS - 1 do
                local name = zed:dbgGetAnimTrackName(layer, i)
                if name == nil or name == "" then break end
                local clip, w = F.CLIPS[name], zed:dbgGetAnimTrackWeight(layer, i)
                if clip == nil then
                    if not unknown[name] then unknown[name] = true P.log("its face: no places for the clip " .. tostring(name)) end
                elseif w > 0.001 then
                    local at = math.max(0, math.min(1, zed:dbgGetAnimTrackTime(layer, i) / clip[1])) * clip[2]
                    local k = math.min(clip[2] - 1, math.floor(at))
                    add(sum, step(clip, k), w * (1 - at + k))
                    add(sum, step(clip, k + 1), w * (at - k))
                    all = all + w
                end
            end
        end
    end
    if all < 0.001 then return nil end
    for i = 1, #sum do if not turnAt(i) then sum[i] = sum[i] / all end end
    return sum
end

-- ---- from the model into the world ------------------------------------------------------------------------------------------------
-- A turn as three rows; a point of the model is turned about `about` (the bone in the model) and put where the bone is.
local function rows(s, j)
    local w, x, y, z = s[j], s[j + 1], s[j + 2], s[j + 3]
    local l = math.sqrt(w * w + x * x + y * y + z * z)
    if l < 0.0001 then return 1, 0, 0, 0, 1, 0, 0, 0, 1 end
    w, x, y, z = w / l, x / l, y / l, z / l
    return 1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y), 2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x), 2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y)
end
-- In the world: a flat list, x, y and height in floors, first of the middle of its head, then of each anchor.
-- px, py, pz: where it stands; fx, fy: the way it faces.
function P.limbPoints(s, px, py, pz, fx, fy)
    local out, n = {}, 0
    local function put(x, y, z)
        out[n + 1] = px + SCALE * (-z * fx + x * fy)
        out[n + 2] = py + SCALE * (-z * fy - x * fx)
        out[n + 3] = pz + SCALE * y / UP
        n = n + 3
    end
    local a, b, c, d, e, f, g, h, i = rows(s, 4)
    local hx, hy, hz = 0, 0.045, -0.03
    put(hx * a + hy * d + hz * g + s[1], hx * b + hy * e + hz * h + s[2], hx * c + hy * f + hz * i + s[3])
    for k = 1, #P.FACE.ANCHORS do put(s[5 + 3 * k], s[6 + 3 * k], s[7 + 3 * k]) end
    return out
end

-- Once a tick, for each body to be seen: v.points, and those of the tick before.
function P.limbTick(v, zed, now)
    local s = P.clipMix(zed) or v.mix or step(P.FACE.CLIPS[P.LIMBS.REST], 0)
    v.mix = s
    local a = zed.getAnimAngleRadians and zed:getAnimAngleRadians() or 0
    v.before, v.beforeAt = v.points, v.pointsAt
    v.points, v.pointsAt = P.limbPoints(s, v.place.x, v.place.y, v.place.h, math.cos(a), math.sin(a)), now
end
-- In single player Viewpoint runs the world 30 times a second and glides between two of these steps: so do the points. Elsewhere the last ones.
function P.limbsNow(v, now)
    local c, b = v.points, v.before
    if c == nil then return nil end
    if b == nil or #b ~= #c or isClient() or not T.View3D.on() then return c end
    local gap = v.pointsAt - v.beforeAt
    if gap <= 0 or gap > 100 or T.dist(b[1], b[2], c[1], c[2]) > 2 then return c end
    local k = math.max(0, math.min(1, (now - v.pointsAt) / gap))
    if k >= 1 then return c end
    local out = {}
    for i = 1, #c do out[i] = b[i] + (c[i] - b[i]) * k end
    return out
end

-- ---- the flames ---------------------------------------------------------------------------------------------------------------------
-- Only for Viewpoint without our add-on. Everywhere else one blaze burns behind its body, in the body's own shader (owner, 2027-01-02).
-- Like fire, chaotic in every direction and in curves (owner, 2027-01-02, test VF1): each picture is a moment of a small simulated fire that swirls and curls
-- over. Every flame is born on a limb, points somewhere of its own, turns while it burns, and is another one the next time. Its foot stays on the
-- limb; its tip comes after, so it streams behind whatever the limb does, on a wall too.
local pics = nil
local function picture(kind, shot)
    if pics == nil then
        pics = {}
        for k = 0, P.FLAMES.KINDS - 1 do
            pics[k] = {}
            for s = 0, P.FLAMES.SHOTS - 1 do pics[k][s] = string.format("%sflame_%d_%02d.png", P.VOIDS, k, s) end
        end
    end
    return getTexture(pics[kind][shot])
end
local function dice(f) f.seed = (f.seed * 16807) % 2147483647 return f.seed / 2147483647 end
-- A new flame in the place of the one that went out. 0 the head, 1 its back, then the limbs.
function P.flameBorn(f, i, now)
    local V = P.FLAMES
    local first = f.seed == nil
    f.seed = f.seed or 7919 * (i + 1) + math.floor(now) % 100000 + 1
    dice(f)
    f.life = V.LIFE[1] + (V.LIFE[2] - V.LIFE[1]) * dice(f)
    f.born = first and now - f.life * dice(f) or now
    f.limb = math.floor(dice(f) * (#P.FACE.ANCHORS + 1))
    f.long = V.LONG[1] + (V.LONG[2] - V.LONG[1]) * dice(f) ^ 1.5
    f.turn = f.limb == 0 and dice(f) * 1.4 - 0.7 or 0.1 + 1.9 * dice(f)          -- away from straight up; to which side: outwards
    f.swing = (dice(f) - 0.5) * 2.4          -- so far it turns while it burns
    f.side, f.flip = dice(f) < 0.5 and 1 or -1, dice(f) < 0.5 and 1 or -1
    f.off = dice(f) - 0.5
    f.kind, f.from, f.rate = math.floor(dice(f) * V.KINDS), math.floor(dice(f) * V.SHOTS), 0.8 + 0.5 * dice(f)
    f.x = nil
end
-- rx, ry: to the right on the screen. Returns where its foot and its tip are; `f` keeps the tip between two frames.
function P.flameAt(f, u, p, rx, ry, ms)
    local V, k = P.FLAMES, f.limb
    local x, y, h = p[1 + 3 * k], p[2 + 3 * k], p[3 + 3 * k]
    local side = f.side
    if k > 1 then
        local mine = (x - p[4]) * rx + (y - p[5]) * ry          -- how far to the right of its back
        if math.abs(mine) > 0.05 then side = mine > 0 and 1 or -1 end
    end
    local off = k == 0 and 0.2 * f.off or side * (k == 1 and 0.12 or 0.02) + 0.1 * f.off
    x, y, h = x + rx * off, y + ry * off, h + ((k == 0 and 0.16 or 0) + 0.1 * u) / UP
    local turn = (k == 0 and 1 or side) * (f.turn + f.swing * (u - 0.5))
    local long = f.long * (0.55 + 0.45 * math.min(1, 2.5 * u))
    local across = math.sin(turn) * long
    local tx, ty, th = x + rx * across, y + ry * across, h + math.cos(turn) * long / UP
    if f.x == nil then f.x, f.y, f.h = tx, ty, th end
    local part = 1 - math.exp(-ms / V.LAG)
    f.x, f.y, f.h = f.x + (tx - f.x) * part, f.y + (ty - f.y) * part, f.h + (th - f.h) * part
    local dx, dy, dh = f.x - x, f.y - y, (f.h - h) * UP
    local far = math.sqrt(dx * dx + dy * dy + dh * dh)
    if far > V.FAR then f.x, f.y, f.h = x + dx / far * V.FAR, y + dy / far * V.FAR, h + dh / far * V.FAR / UP end
    return x, y, h, f.x, f.y, f.h, long
end
function P.drawFlames(ui, v, seen, now)
    local V, E, p = P.FLAMES, T.View3D, P.limbsNow(v, now)
    if p == nil then return end
    local rx, ry = 0.7071, -0.7071          -- to the right in the game's own view
    if E.on() then
        local cam = E.now()
        if cam == nil then return end
        rx, ry = cam.rx, cam.ry
        seen = seen * E.clear(v.place, v.place.x, v.place.y, v.place.h)
    end
    if seen <= 0 then return end
    local ms = math.max(0, math.min(100, now - (v.flamesAt or now)))
    v.flamesAt, v.flames = now, v.flames or {}
    local hx, hy, ht = E.spot(p[1], p[2], p[3])
    for i = 0, V.COUNT - 1 do
        local f = v.flames[i] or {}
        v.flames[i] = f
        if f.born == nil or now >= f.born + f.life or now < f.born then P.flameBorn(f, i, now) end
        local u = math.min(1, (now - f.born) / f.life)
        local x, y, h, tx, ty, th, size = P.flameAt(f, u, p, rx, ry, ms)
        local ax, ay, tile = E.spot(x, y, h)
        local bx, by = E.spot(tx, ty, th)
        local a = V.DARK * seen * math.min(1, 1.6 * math.sin(u * math.pi))
        if ax and bx and a > 0.01 then
            local dot = tile / E.TILE          -- pixels for one tile
            local dx, dy = bx - ax, by - ay
            local long = math.sqrt(dx * dx + dy * dy)
            if long > 1 then
                dx, dy = dx / long, dy / long
                if hx then          -- none over its face: the nearest point of the flame to the middle of the head
                    local along = math.max(0, math.min(long, (hx - ax) * dx + (hy - ay) * dy))
                    local nx, ny = ax + dx * along - hx, ay + dy * along - hy
                    a = a * math.max(0, math.min(1, math.sqrt(nx * nx + ny * ny) / (ht / E.TILE) / V.FACE - 1))
                end
                local tex = a > 0.01 and picture(f.kind, math.floor(f.from + (now - f.born) / 1000 * V.RATE * f.rate) % V.SHOTS)
                if tex then
                    -- the picture: 128 wide, 160 high, the foot at 0.85 of it
                    local w, back = size * dot * 0.47 * f.flip, long * 0.1765
                    local fx, fy = ax - dx * back, ay - dy * back
                    local sx, sy = -dy * w, dx * w
                    ui:drawTextureAllPoint(tex, bx - sx, by - sy, bx + sx, by + sy, fx + sx, fy + sy, fx - sx, fy - sy, 1, 1, 1, a)
                end
            end
        end
    end
end
