-- FMG Things in the Dark: THE MIMIC, what is drawn on its body and has to follow it (owner, 2027-01-01, test VM1 and its note): the flames that come off its
-- shoulders, arms and legs, in the game's own view and in Project Viewpoint, and there also the light of its eyes and teeth, because that view draws
-- bodies with its own shader and nothing on them can shine by itself. Lua can't ask where a bone is, so the places come from a table made from its clips
-- (FMGThingsInTheDarkMimicProbeFace.lua) and from which clips play right now.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local SCALE, UP = 1.5, 2.4494896          -- tiles for 1 of the model; one floor in tiles
-- COUNT: flames in each view; CYCLE: ms from one birth to the next; LAG: ms the tip is behind; LONG, WIDE: tiles at birth and what it grows; DARK; FACE: tiles round the head without any
P.FLAMES = { COUNT = 15, CYCLE = 1500, LAG = 170, LONG = { 0.4, 0.45 }, WIDE = { 0.24, 0.16 }, DARK = 0.5, FACE = 0.2, FAR = 1.1 }
P.GLOWS = "media/textures/fmg_titd_mimicprobe_glow/glow_"
P.LIMBS = { LAYERS = 3, TRACKS = 8, REST = "FMGTitDMimicProbe_Idle" }

-- ---- the table -------------------------------------------------------------------------------------------------------------------
-- One step of a clip as plain numbers: head place 1-3, turn 4-7, jaw place 8-10, turn 11-14, then three for each anchor. Read once, when it is needed.
local function step(clip, k)
    clip.read = clip.read or {}
    local row = clip.read[k]
    if row then return row end
    local F = P.FACE
    local many = 14 + 3 * #F.ANCHORS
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
local function turnAt(i) return i >= 4 and i <= 7 or i >= 11 and i <= 14 end
-- Adds so much (w) of a step to the sum. A turn and its opposite number mean the same: taken the near way round.
local function add(sum, row, w)
    for j = 4, 11, 7 do
        local s = sum[j] * row[j] + sum[j + 1] * row[j + 1] + sum[j + 2] * row[j + 2] + sum[j + 3] * row[j + 3]
        local v = s < 0 and -w or w
        for i = j, j + 3 do sum[i] = sum[i] + row[i] * v end
    end
    for i = 1, #row do if not turnAt(i) then sum[i] = sum[i] + row[i] * w end end
end
-- The clips that play on it, mixed the way the game mixes them. nil: none of them is known.
local unknown = {}
function P.clipMix(zed)
    local F, sum, all = P.FACE, {}, 0
    for i = 1, 14 + 3 * #F.ANCHORS do sum[i] = 0 end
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
-- Everything that is drawn, in the world: a flat list, x, y and height in floors for each point. face: with the corners of what shines, and the way those face.
-- px, py, pz: where it stands; fx, fy: the way it faces.
function P.limbPoints(s, px, py, pz, fx, fy, face)
    local F, out, n = P.FACE, {}, 0
    local function put(x, y, z)
        out[n + 1] = px + SCALE * (-z * fx + x * fy)
        out[n + 2] = py + SCALE * (-z * fy - x * fx)
        out[n + 3] = pz + SCALE * y / UP
        n = n + 3
    end
    local a, b, c, d, e, f, g, h, i = rows(s, 4)
    -- first the middle of the head, then the anchors
    local hx, hy, hz = 0, 0.045, -0.03
    put(hx * a + hy * d + hz * g + s[1], hx * b + hy * e + hz * h + s[2], hx * c + hy * f + hz * i + s[3])
    for k = 1, #F.ANCHORS do put(s[12 + 3 * k], s[13 + 3 * k], s[14 + 3 * k]) end
    if not face then return out end
    local ja, jb, jc, jd, je, jf, jg, jh, ji = rows(s, 11)
    for _, p in ipairs(F.SHINE) do
        local o, at = F.HEAD, 1
        if p[2] then a, b, c, d, e, f, g, h, i, o, at = ja, jb, jc, jd, je, jf, jg, jh, ji, F.JAW, 8 end          -- the jaw's come after the head's
        for q = 1, 5 do          -- four corners, then a point straight in front of the middle
            local x, y, z
            if q < 5 then x, y, z = p[3][q][1], p[3][q][2], p[3][q][3] else
                x, y, z = (p[3][1][1] + p[3][3][1]) / 2 + p[4][1] * 0.1, (p[3][1][2] + p[3][3][2]) / 2 + p[4][2] * 0.1, (p[3][1][3] + p[3][3][3]) / 2 + p[4][3] * 0.1
            end
            x, y, z = x - o[1], y - o[2], z - o[3]
            put(x * a + y * d + z * g + s[at], x * b + y * e + z * h + s[at + 1], x * c + y * f + z * i + s[at + 2])
        end
    end
    return out
end

-- Once a tick, for each body to be seen: v.points, and those of the tick before.
function P.limbTick(v, zed, now)
    local s = P.clipMix(zed) or v.mix or step(P.FACE.CLIPS[P.LIMBS.REST], 0)
    v.mix = s
    local a = zed.getAnimAngleRadians and zed:getAnimAngleRadians() or 0
    v.before, v.beforeAt = v.points, v.pointsAt
    v.points, v.pointsAt = P.limbPoints(s, v.place.x, v.place.y, v.place.h, math.cos(a), math.sin(a), T.View3D.on()), now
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
-- Each is born on a limb and stays on it while it grows, rises and fades. Its tip comes after: it streams behind whatever the limb does, and on a wall too.
-- rx, ry: to the right on the screen. Returns where its foot and its tip are; `f` keeps the tip between two frames.
function P.flameAt(f, i, u, p, rx, ry, ms)
    local A = #P.FACE.ANCHORS
    local k = (i * 4) % (A + 1)          -- 0 the head, 1 its back, then the limbs
    local x, y, h = p[1 + 3 * k], p[2 + 3 * k], p[3 + 3 * k]
    local mine = (x - p[4]) * rx + (y - p[5]) * ry          -- how far to the right of its back
    local side = i % 2 == 0 and 1 or -1
    if k > 1 and math.abs(mine) > 0.05 then side = mine > 0 and 1 or -1 end
    local V = P.FLAMES
    local long, off = V.LONG[1] + V.LONG[2] * u, (k <= 1 and 0.14 or 0.03) + 0.14 * u
    x, y, h = x + side * rx * off, y + side * ry * off, h + ((k == 0 and 0.12 or 0) + 0.16 * u) / UP
    local lean = 0.35 + 0.15 * ((i * 3) % 4)
    local tx, ty, th = x + side * rx * lean * long, y + side * ry * lean * long, h + long * 0.85 / UP
    if f.x == nil or f.u > u then f.x, f.y, f.h = tx, ty, th end          -- a new one
    f.u = u
    local part = 1 - math.exp(-ms / V.LAG)
    f.x, f.y, f.h = f.x + (tx - f.x) * part, f.y + (ty - f.y) * part, f.h + (th - f.h) * part
    local dx, dy, dh = f.x - x, f.y - y, (f.h - h) * UP
    local far = math.sqrt(dx * dx + dy * dy + dh * dh)
    if far > V.FAR then f.x, f.y, f.h = x + dx / far * V.FAR, y + dy / far * V.FAR, h + dh / far * V.FAR / UP end
    return x, y, h, f.x, f.y, f.h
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
        local u = (now / V.CYCLE + i / V.COUNT * 3.7) % 1
        v.flames[i] = v.flames[i] or {}
        local x, y, h, tx, ty, th = P.flameAt(v.flames[i], i, u, p, rx, ry, ms)
        local ax, ay, tile = E.spot(x, y, h)
        local bx, by = E.spot(tx, ty, th)
        local tex = getTexture(P.VOIDS .. "shred_" .. i % 8 .. ".png")
        local a = V.DARK * seen * math.sin(u * math.pi)
        if ax and bx and tex and a > 0.01 then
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
                local w = (V.WIDE[1] + V.WIDE[2] * u) * dot / 2
                local back = long * 0.25          -- the picture is empty at its foot
                local fx, fy = ax - dx * back, ay - dy * back
                local sx, sy = -dy * w, dx * w
                if a > 0.01 then ui:drawTextureAllPoint(tex, bx - sx, by - sy, bx + sx, by + sy, fx + sx, fy + sy, fx - sx, fy - sy, 1, 1, 1, a) end
            end
        end
    end
end

-- ---- its eyes and teeth, in Viewpoint only --------------------------------------------------------------------------------------------
-- Is somebody standing in front of that place of the screen? In third person that is the player.
local function inFront(c, sx, sy, deep)
    local me = getSpecificPlayer(0)
    if me == nil then return false end
    local x, y, s, near = T.View3D.project(c, me:getX(), me:getY(), me:getZ())
    return x ~= nil and near < deep and near > 0.8 and math.abs(sx - x) < 0.22 * s and sy < y and sy > y - 1.25 * s
end
function P.drawShine(ui, v, seen, now)
    local E, F = T.View3D, P.FACE
    if not E.on() or v.zed == nil then return end
    local c, p = E.now(), P.limbsNow(v, now)
    local n = 3 + 3 * #F.ANCHORS
    if c == nil or p == nil or #p < n + 15 * #F.SHINE then return end
    seen = seen * E.clear(v.place, v.place.x, v.place.y, v.place.h)
    if seen <= 0.01 then return end
    local rise = E.rise(v.place.x, v.place.y)
    for _, q in ipairs(F.SHINE) do
        -- does it face the camera? q[5]: a point in front of its middle
        local mx, my, mz = (p[n + 1] + p[n + 7]) / 2, (p[n + 2] + p[n + 8]) / 2, (p[n + 3] + p[n + 9]) / 2
        local vx, vy, vz = c.x - mx, c.y - my, (c.z - mz - rise) * UP
        local wx, wy, wz = p[n + 13] - mx, p[n + 14] - my, (p[n + 15] - mz) * UP
        local faces = (vx * wx + vy * wy + vz * wz) / (math.sqrt(vx * vx + vy * vy + vz * vz) * math.sqrt(wx * wx + wy * wy + wz * wz) + 0.00001)
        local a = seen * math.max(0, math.min(1, (faces - 0.08) / 0.25))
        if a > 0.01 then
            local x1, y1, _, deep = E.project(c, p[n + 1], p[n + 2], p[n + 3] + rise)
            local x2, y2 = E.project(c, p[n + 4], p[n + 5], p[n + 6] + rise)
            local x3, y3 = E.project(c, p[n + 7], p[n + 8], p[n + 9] + rise)
            local x4, y4 = E.project(c, p[n + 10], p[n + 11], p[n + 12] + rise)
            local tex = getTexture(P.GLOWS .. q[1] .. ".png")
            if x1 and x2 and x3 and x4 and tex and not inFront(c, (x1 + x3) / 2, (y1 + y3) / 2, deep) then
                ui:drawTextureAllPoint(tex, x1, y1, x2, y2, x3, y3, x4, y4, 1, 1, 1, a)
            end
        end
        n = n + 15
    end
end
