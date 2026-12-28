-- FMG Things in the Dark: MIMIC RISK TEST, the void that goes with its true form (RM-27; owner, 2026-12-27). TEST CODE, remove before
-- an upload.
-- The shreds round its body and the black pool under it are part of the body itself (tools/make-mimic-probe-body.js, its own shader). This
-- file adds what stays in the world: the ground it crossed, black for a while and closing again, and black shreds rising round its feet.
if isServer() then return end
require "ISUI/ISUIElement"

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.VOID = { REACH = 1.7, DARK = 0.42, RISE = 250, CLOSE = 3500, WISPS = 9, CYCLE = 1800,      -- tiles, darkness of one patch, ms, ms, smoke, ms
    REST = 90000, GO = 15000 }                 -- its shadow on the ground after its death: stays, then fades, ms (owner, 2026-12-27: a minute or two)
local patches, seen, place, view, lastMs = {}, 0, nil, nil, 0
local rests, wasDying = {}, false            -- the shadows of its deaths: { x, y, z, at, patches }

-- The ground: one torn black patch, two tiles across, per square it was on, all together a trail. The game stands such a picture on the
-- point it is put at, so it goes one square further to the front; with a wall in between it would show on the wall's other side.
local function front(sq)
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local e, s, se = getCell():getGridSquare(x + 1, y, z), getCell():getGridSquare(x, y + 1, z), getCell():getGridSquare(x + 1, y + 1, z)
    if not (e and s and se and sq:getFloor()) then return nil end
    for _, p in ipairs({ { sq, e }, { sq, s }, { e, se }, { s, se } }) do
        if p[1]:isWallTo(p[2]) or p[1]:isWindowTo(p[2]) or p[1]:isDoorTo(p[2]) then return nil end
    end
    return se
end
local function ground(patches, x, y, z, ms, want, close)
    local V = P.VOID
    if want > 0 then
        for sx = math.floor(x - V.REACH), math.floor(x + V.REACH) do
            for sy = math.floor(y - V.REACH), math.floor(y + V.REACH) do
                local d = T.dist(sx + 0.5, sy + 0.5, x, y)
                local key = sx .. "," .. sy .. "," .. z
                if d < V.REACH and patches[key] == nil then
                    local sq = getCell():getGridSquare(sx, sy, z)
                    local at = sq and front(sq)
                    local m = at and getIsoMarkers():addIsoMarker(P.VOIDS .. "ground_" .. math.abs(sx * 7 + sy * 13) % 4 .. ".png", at, 1, 1, 1, 0)
                    if m then patches[key] = { m = m, x = sx + 0.5, y = sy + 0.5, z = z, a = 0 } end
                end
            end
        end
    end
    local over = {}
    for key, p in pairs(patches) do
        local goal = p.z == z and want * math.max(0, math.min(1, 1.6 * (1 - T.dist(p.x, p.y, x, y) / V.REACH))) or 0
        if p.a < goal then p.a = math.min(goal, p.a + ms / V.RISE) else p.a = math.max(goal, p.a - ms / (close or V.CLOSE)) end
        p.m:setAlpha(p.a * V.DARK)
        if p.a <= 0 then over[#over + 1] = key end
    end
    for _, key in ipairs(over) do
        getIsoMarkers():removeIsoMarker(patches[key].m)
        patches[key] = nil
    end
end

-- The smoke: only behind and beside it, this is drawn over the whole world and must not hide its face.
local ghosts = {}                    -- what ran from the first door: { way, z, t, x, y, patches, smoked }
local View = ISUIElement:derive("FMGTitDMimicVoid")
function View:render()
    if T.cfg("MimicFlames") == false then return end          -- the flames beside it (sandbox; owner, 2026-12-27)
    if place and seen > 0 then self:wisps(place, seen) end
    for _, g in ipairs(ghosts) do if not g.over then self:wisps(g, g.strength) end end
end
function View:wisps(place, seen)
    local V, now, tile = P.VOID, T.now(), 128 / getCore():getZoom(0)
    for i = 0, V.WISPS - 1 do
        local u = (now / V.CYCLE + i / V.WISPS * 3.7) % 1
        local turn = (i + 0.5) / V.WISPS * math.pi * 1.5 + math.pi * 0.5          -- from its left over the far side to its right, as seen on the screen
        local r = 0.9 + 0.3 * u
        local wx, wy = place.x + math.cos(turn) * r, place.y + math.sin(turn) * r
        local x, y = isoToScreenX(0, wx, wy, place.z), isoToScreenY(0, wx, wy, place.z)
        local tex = getTexture(P.VOIDS .. "shred_" .. i % 8 .. ".png")
        local size = (0.35 + 0.2 * u) * tile
        local a = 0.55 * seen * math.sin(u * math.pi)
        if tex and a > 0 then self:drawTextureScaled(tex, x - size / 2, y - size * (0.9 + 1.1 * u), size, size * (1 + u), a, 1, 1, 1) end
    end
end

-- Its flames die with it; the black ground stays a while. The one on its body would be cut off square by the game (test MD3).
local function restTick(now, ms)
    local x, y, z = P.dyingAt()
    if x and not wasDying then rests[#rests + 1] = { x = x, y = y, z = math.floor(z), at = now, patches = {} } P.log("its shadow stays") end
    wasDying = x ~= nil
    for i = #rests, 1, -1 do
        local r, me = rests[i], getSpecificPlayer(0)
        local want = math.max(0, math.min(1, 1 - (now - r.at - P.VOID.REST) / P.VOID.GO))
        if me == nil or T.dist(me:getX(), me:getY(), r.x, r.y) > 60 then want = 0 end          -- far away: that ground is not loaded any more
        ground(r.patches, r.x, r.y, r.z, ms, want, 1000)
        local left = false
        for _ in pairs(r.patches) do left = true end
        if want == 0 and not left then table.remove(rests, i) P.log("its shadow is gone") end
    end
end

-- The first door is opened: nobody there, only its shadow on the ground and a trail of smoke that run off, away from who opened, up to 30
-- tiles or into a corner, and there fade away slowly (owner, 2026-12-28, test HA2; was 8 tiles and gone at once).
-- way = { { x, y }, ... } from the server: the first 8 tiles. Each game looks for the rest as it gets there, 8 tiles at a time.
-- BURST: size of the puff at the door; DIM: how solid the puffs are at their thickest, 1 = the smoke that hides a change of body.
P.GHOST = { SPEED = 5, SMOKE = 0.9, SIZE = 0.5, BURST = 0.4, DIM = 0.4, FAR = 30, LEG = 8, FADE = 5000 }    -- tiles a second, a puff every so many tiles, sizes, tiles, ms
local function wayLen(way) local n = 0 for i = 1, #way - 1 do n = n + T.dist(way[i].x, way[i].y, way[i + 1].x, way[i + 1].y) end return n end
function P.ghostRun(way, z, fx, fy)
    if type(way) ~= "table" or way[1] == nil then return end
    ghosts[#ghosts + 1] = { way = way, z = z, t = T.now(), x = way[1].x, y = way[1].y, fx = fx or way[1].x, fy = fy or way[1].y, len = wayLen(way), strength = 1,
        patches = {}, smoked = 0, puffAt = 0 }
    P.log("something runs off")
end
-- The next part of its way: farther from the door than it is there, else it has come to a corner.
local function goFarther(g)
    local G, first, last = P.GHOST, g.way[1], g.way[#g.way]
    local left = G.FAR - T.dist(first.x, first.y, last.x, last.y)
    if left < 1 or g.len > 2 * G.FAR then g.last = true return end
    local more = P.awayWay(getCell(), last.x, last.y, g.z, g.fx, g.fy, math.min(G.LEG, left))
    local to = more[#more]
    if T.dist(to.x, to.y, g.fx, g.fy) < T.dist(last.x, last.y, g.fx, g.fy) + 1 then g.last = true return end
    for i = 2, #more do g.way[#g.way + 1] = more[i] end
    g.len = g.len + wayLen(more)
end
-- Where it is after so many tiles; nil at the end.
function P.ghostAt(way, along)
    for i = 1, #way - 1 do
        local a, b = way[i], way[i + 1]
        local d = T.dist(a.x, a.y, b.x, b.y)
        if along <= d then return a.x + (b.x - a.x) * along / d, a.y + (b.y - a.y) * along / d end
        along = along - d
    end
    return nil
end
local function ghostTick(now, ms)
    local G = P.GHOST
    for i = #ghosts, 1, -1 do
        local g = ghosts[i]
        local along = (now - g.t) / 1000 * G.SPEED
        if not g.last and along > g.len - 2 then goFarther(g) end
        local x, y = nil, nil
        if g.endAt == nil then x, y = P.ghostAt(g.way, along) end
        if x then
            g.x, g.y = x, y
            P.voice("true_flee", x, y, g.z, now, false, "ghost")
            if along - g.smoked >= G.SMOKE then g.smoked = along P.smoke(x, y, g.z, 0, G.SIZE, G.DIM) end
        else
            if g.endAt == nil then g.endAt = now P.log(string.format("it fades away, %.0f tiles from the door", T.dist(g.x, g.y, g.way[1].x, g.way[1].y))) end
            g.strength = math.max(0, 1 - (now - g.endAt) / G.FADE)
            if g.strength > 0.15 and now - g.puffAt > 700 then g.puffAt = now P.smoke(g.x, g.y, g.z, 0, G.SIZE, G.DIM * g.strength) end
            g.over = g.strength <= 0
        end
        ground(g.patches, g.x, g.y, g.z, ms, g.strength)
        local left = false
        for _ in pairs(g.patches) do left = true end
        if g.over and not left then table.remove(ghosts, i) P.log("its trail is gone") end
    end
end
function P.ghostCount() return #ghosts, ghosts[1] end

function P.voidTick(now)
    local ms = math.max(0, math.min(200, now - lastMs))
    lastMs = now
    restTick(now, ms)
    ghostTick(now, ms)
    local zed, x, y, z = P.trueBody()
    if zed then place = { x = x, y = y, z = math.floor(z) } end
    local running = false
    for _, g in ipairs(ghosts) do if not g.over then running = true end end
    if place == nil and not running and view then view:removeFromUIManager() view = nil end
    if running and view == nil then
        view = ISUIElement.new(View, 0, 0, 1, 1)
        view:initialise() view:addToUIManager() view:backMost()
    end
    if place == nil then return end
    -- only as visible as it is itself: behind a wall nothing gives it away
    local want = zed and math.max(0, math.min(1, zed:getAlpha(0) or 1)) or 0
    if seen < want then seen = math.min(want, seen + ms / 400) else seen = math.max(want, seen - ms / 700) end
    ground(patches, place.x, place.y, place.z, ms, zed and seen or 0)
    if seen > 0 and view == nil then
        view = ISUIElement.new(View, 0, 0, 1, 1)         -- one pixel, so it never takes a click; it draws outside itself
        view:initialise() view:addToUIManager() view:backMost()
        P.log("the void is with it")
    elseif seen <= 0 and view and not running then
        view:removeFromUIManager()
        view = nil
    end
    if zed == nil and seen <= 0 then
        for _ in pairs(patches) do return end
        place = nil
        P.log("the void has closed")
    end
end

function P.restPatches() local n, most = 0, 0 for _, r in ipairs(rests) do for _, p in pairs(r.patches) do n, most = n + 1, math.max(most, p.a) end end return n, most end
function P.voidPatches() local n, most = 0, 0 for _, p in pairs(patches) do n, most = n + 1, math.max(most, p.a) end return n, most end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(P.voidTick, T.now())
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)
