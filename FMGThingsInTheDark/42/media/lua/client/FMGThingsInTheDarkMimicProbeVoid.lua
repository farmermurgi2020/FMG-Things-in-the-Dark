-- FMG Things in the Dark: MIMIC RISK TEST, the void that goes with its true form (RM-27; owner, 2026-12-27). TEST CODE, remove before
-- an upload.
-- The shreds round its body and the black pool under it are part of the body itself (tools/make-mimic-probe-body.js, its own shader). This
-- file adds what stays in the world: the ground it crossed, black for a while and closing again, and black shreds rising round its feet.
if isServer() then return end
require "ISUI/ISUIElement"

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.VOID = { REACH = 1.7, DARK = 0.42, RISE = 250, CLOSE = 3500, WISPS = 9, CYCLE = 1800 }      -- tiles, darkness of one patch, ms, ms, smoke, ms
local patches, seen, place, view, lastMs = {}, 0, nil, nil, 0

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
local function ground(x, y, z, ms, want)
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
        if p.a < goal then p.a = math.min(goal, p.a + ms / V.RISE) else p.a = math.max(goal, p.a - ms / V.CLOSE) end
        p.m:setAlpha(p.a * V.DARK)
        if p.a <= 0 then over[#over + 1] = key end
    end
    for _, key in ipairs(over) do
        getIsoMarkers():removeIsoMarker(patches[key].m)
        patches[key] = nil
    end
end

-- The smoke: only behind and beside it, this is drawn over the whole world and must not hide its face.
local View = ISUIElement:derive("FMGTitDMimicVoid")
function View:render()
    if place == nil or seen <= 0 then return end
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

function P.voidTick(now)
    local ms = math.max(0, math.min(200, now - lastMs))
    lastMs = now
    local zed, x, y, z = P.trueBody()
    if zed then place = { x = x, y = y, z = math.floor(z) } end
    if place == nil then return end
    -- only as visible as it is itself: behind a wall nothing gives it away
    local want = zed and math.max(0, math.min(1, zed:getAlpha(0) or 1)) or 0
    if seen < want then seen = math.min(want, seen + ms / 400) else seen = math.max(want, seen - ms / 700) end
    ground(place.x, place.y, place.z, ms, zed and seen or 0)
    if seen > 0 and view == nil then
        view = ISUIElement.new(View, 0, 0, 1, 1)         -- one pixel, so it never takes a click; it draws outside itself
        view:initialise() view:addToUIManager() view:backMost()
        P.log("the void is with it")
    elseif seen <= 0 and view then
        view:removeFromUIManager()
        view = nil
    end
    if zed == nil and seen <= 0 then
        for _ in pairs(patches) do return end
        place = nil
        P.log("the void has closed")
    end
end

function P.voidPatches() local n, most = 0, 0 for _, p in pairs(patches) do n, most = n + 1, math.max(most, p.a) end return n, most end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(P.voidTick, T.now())
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)
