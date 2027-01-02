-- FMG Things in the Dark: where an effect belongs on the screen, in the game's own view and in Project Viewpoint's first and third person view
-- (Workshop 3809306528; owner, 2027-01-01). Viewpoint leaves isoToScreenX / Y as they are, so whatever is drawn with them lands in the wrong
-- place there. It tells Lua where its camera is (Viewpoint.Addons.viewState); the sums below are those of its own WorldToScreen.
-- Not followed: its Panini setting (off by default) and the tilt of the head while sitting.
if isServer() then return end

local T = FMGThingsInTheDark
local V = {}
T.View3D = V
local UP = 2.4494896            -- one floor, in tiles
V.NEAR = 0.35                   -- tiles in front of the camera; anything nearer isn't drawn
V.TILE = math.sqrt(2)           -- 128 pixels of the game's own view, in tiles
local cam, camAt, failed = nil, nil, false

-- Is Viewpoint's first or third person view on?
function V.on()
    local loot = Viewpoint and Viewpoint.Loot
    return loot ~= nil and loot.viewOn ~= nil and Viewpoint.Addons ~= nil and Viewpoint.Addons.viewState ~= nil and loot.viewOn() == true
end

-- The camera from Viewpoint's table, ready for the sums. w, h: the screen.
function V.camera(state, w, h)
    local e = state.eye
    local yaw, pitch = math.rad(e.yaw), math.rad(e.pitch)
    local cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
    return { x = e.x, y = e.y, z = e.z, w = w, h = h, far = h / 2 / math.tan(math.rad(state.fov) / 2),
        fx = cy * cp, fy = sy * cp, fz = sp,            -- ahead
        rx = -sy, ry = cy,                              -- to the right
        ux = -cy * sp, uy = -sy * sp, uz = cp }         -- up
end

-- The camera of this frame. Viewpoint only tells it once somebody asked: nil for the first frame, and nothing is drawn then.
function V.now()
    local t = T.now()
    if camAt == t then return cam end
    cam, camAt = nil, t
    local ok, state = pcall(Viewpoint.Addons.viewState)
    if ok and state and state.eye and state.fov and state.mode ~= "ISOMETRIC" then
        cam = V.camera(state, getCore():getScreenWidth(), getCore():getScreenHeight())
    elseif not ok and not failed then
        failed = true
        print("[FMGThingsInTheDark] Viewpoint's camera can't be read: " .. tostring(state))
    end
    return cam
end

-- Hills: Viewpoint can raise the ground, in floors.
function V.rise(x, y)
    local f = Viewpoint and Viewpoint.Addons and Viewpoint.Addons.terrainHeight
    return f and f(x, y) or 0
end

-- Screen x and y, pixels for one tile there, and how far away in tiles; nil behind the camera.
function V.project(c, x, y, z)
    local dx, dy, dz = x - c.x, y - c.y, (z - c.z) * UP
    local deep = dx * c.fx + dy * c.fy + dz * c.fz
    if deep < V.NEAR then return nil end
    local s = c.far / deep
    return c.w / 2 + (dx * c.rx + dy * c.ry) * s, c.h / 2 - (dx * c.ux + dy * c.uy + dz * c.uz) * s, s, deep
end

-- For an upright picture at x, y, z: screen x and y, and how many pixels stand for 128 of the game's own view at zoom 1. nil: not on the screen.
function V.spot(x, y, z)
    if not V.on() then return isoToScreenX(0, x, y, z), isoToScreenY(0, x, y, z), 128 / getCore():getZoom(0) end
    local c = V.now()
    if c == nil then return nil end
    local sx, sy, s, deep = V.project(c, x, y, z + V.rise(x, y))
    if sx == nil then return nil end
    return sx, sy, s * V.TILE, deep
end

-- One of the ground pictures (256 x 128, drawn for the game's own view) flat on the ground, size 1 = two tiles across. Its corners are
-- those the picture has on the ground in that view.
local CORNERS = { { -2, 0 }, { 0, -2 }, { 2, 0 }, { 0, 2 } }
function V.flat(ui, tex, x, y, z, size, a)
    local c = V.now()
    if c == nil or tex == nil or a <= 0 then return false end
    local q, up = {}, V.rise(x, y)
    for _, k in ipairs(CORNERS) do
        local sx, sy = V.project(c, x + k[1] * size, y + k[2] * size, z + up)
        if sx == nil then return false end
        q[#q + 1] = sx q[#q + 1] = sy
    end
    ui:drawTextureAllPoint(tex, q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8], 1, 1, 1, math.min(1, a))
    return true
end

-- These pictures lie over the whole world, so a wall in between has to be looked for: 0 behind one, 1 in the open, soft in between. Kept in `of`,
-- looked up five times a second.
function V.clear(of, x, y, z)
    local c, t = V.now(), T.now()
    if c == nil then return 0 end
    if of.lookAt == nil or t >= of.lookAt then
        of.lookAt = t + 200
        of.open = T.MimicProbe.viewAcross(getCell(), c.x, c.y, c.z - T.MimicProbe.EYES.EYE, x, y, z)
    end
    local want = of.open and 1 or 0
    local ms = of.shownAt and math.min(200, t - of.shownAt) or 1000
    of.shownAt = t
    of.shown = of.shown or want
    if of.shown < want then of.shown = math.min(want, of.shown + ms / 250) else of.shown = math.max(want, of.shown - ms / 250) end
    return of.shown
end

-- How much of a ground picture may show when somebody stands between it and the camera: it would be drawn over their legs.
function V.past(x, y, z, bx, by, bz)
    local c = V.now()
    if c == nil then return 1 end
    local sx, _, _, deep = V.project(c, x, y, z)
    local mx, _, s, near = V.project(c, bx, by, bz)
    if sx == nil or mx == nil or deep < near - 0.3 then return 1 end
    return math.max(0, math.min(1, math.abs(sx - mx) / s - 0.3))
end
