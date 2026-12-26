-- FMG Things in the Dark: MIMIC RISK TEST (RM-28), shared part of the fight up close. TEST CODE, remove before an upload.
-- Which moves belong together, where the Mimic is during a leap or a throw, which animation shows, and ways round obstacles.
local T = FMGThingsInTheDark
local P = T.MimicProbe

P.CHANGE_TILES = 2.2                  -- melee range: closer than this the copy changes
P.LEAP_TILES = 2.9                    -- it leaps from here
P.THROW_TILES = 3                     -- a kick sends it up to this far from you (owner, 2026-12-26)
P.KICKS = 3                           -- after this many it runs away (owner, 2026-12-26)
P.HEAD = "FMGTitDMimicProbeHead"      -- the hidden head with a mouth that opens, worn only while it climbs in

function P.moveMs(key) local c = T.MimicProbeClips[key] return c and c.ms * (c.share or 1) or 0 end

-- What you hold decides the moves (owner, 2026-12-26): 2h, 1hblunt, 1hblade or bare.
function P.grip(player)
    local a = player:getPrimaryHandItem()
    if a == nil then return "bare" end
    if a == player:getSecondaryHandItem() then return "2h" end
    if instanceof(a, "HandWeapon") and a:getScriptItem() and a:getScriptItem():containsWeaponCategory(WeaponCategory.SMALL_BLADE) then return "1hblade" end
    return "1hblunt"
end

-- The names of all moves of one struggle. hand = the Mimic's choking hand: lefthand, righthand or bothhands.
function P.moves(grip, hand)
    local m = (grip == "2h" and "weapon2h_" or "choke_") .. hand
    local vs = grip == "2h" and "2h" or grip .. "_vs_" .. hand
    return { land = "mv_land_" .. m, hold = "mv_" .. m, off = "mv_thrownoff_" .. m, lose = "mv_lose_" .. m,
        pland = "pv_knockeddown_" .. vs, phold = "pv_" .. (grip == "2h" and "2h_hold" or vs), poff = "pv_kickoff_" .. vs, plose = "pv_lose_" .. vs }
end

-- How far along its way it is, 0 to 1, at the share f of the move (leap, land or off).
function P.travel(name, f)
    local t = T.MimicProbeTravel[name]
    local at = math.max(0, math.min(1, f)) * (#t - 1)
    local i = math.min(#t - 1, math.floor(at) + 1)
    return t[i] + (t[i + 1] - t[i]) * (at - i + 1)
end

-- Which animation shows this frame, and how far along it is (tests MP17, MP8). The steps run on one clock through walking, shots
-- and swings; an action keeps its place when the player stops or starts walking. Every game does this for each body it sees.
local function part(v) return v - math.floor(v) end
function P.animator()
    local legs, stride, clockAt, showing, strike, strikeShows, hands, move, moveAt = 0, nil, 0, nil, nil, nil, nil, nil, 0
    return function(body, key, now)
        local c, slots = (T.MimicProbeClips or {})[key], T.MimicProbeSlots or 6
        local ms, before = math.max(0, math.min(500, now - clockAt)), legs
        clockAt = now
        if stride then legs = part(legs + ms / stride) end
        if c == nil or c.kind ~= "attack" then strike = nil end
        if c == nil or c.kind ~= "move" then move = nil end
        if c == nil or c.kind == "still" then
            stride, showing = nil, key
        elseif c.kind == "move" then
            -- each move has a time of its own, so one that fades out stays on its last frame
            stride, showing = nil, key
            if move ~= key then move, moveAt = key, now end
            body:setVariable(c.var, P.moveAt(c, now - moveAt))
        elseif c.kind == "walk" then
            stride, showing = c.ms, key
        elseif c.kind == "attack" then
            if strike ~= key then
                -- begins at the next of the places in the stride it was made for (at most a ninth of a second on), so no foot jumps
                local slot = math.floor(legs * slots)
                if stride == nil or slot ~= math.floor(before * slots) then
                    strike, strikeShows, showing, legs = key, key .. "_" .. slot, key .. "_" .. slot, slot / slots
                    stride = c.ms
                end
            else showing = strikeShows end
        else
            if hands == nil or hands.of ~= c.of or now - hands.seen > 400 then
                hands = { of = c.of, f = 0 }
                -- begun while walking: skip as far as its own steps need to be where the feet are now, unless that is much of it
                local skip = c.steps and stride and legs / c.steps or 0
                if c.loop or skip <= 0.25 then hands.f = part(skip) end
            else
                hands.f = hands.f + ms / c.ms
                if c.loop then hands.f = part(hands.f) else hands.f = math.min(1, hands.f) end
            end
            hands.seen, showing = now, key
            body:setVariable("fmgTitDMimicHands", hands.f)
            if c.steps then legs, stride = part(hands.f * c.steps), c.ms / c.steps else stride = nil end
        end
        body:setVariable("fmgTitDMimicLegs", legs)
        body:setVariable("fmgTitDMimicAnim", showing or key)
    end
end

-- Where in a move's clip it is after so many milliseconds.
function P.moveAt(c, ms)
    local f = ms / (c.ms * (c.share or 1))
    if c.loop then f = part(f) else f = math.min(1, f) end
    if c.from then return c.from + (c.to - c.from) * f end
    return f
end

-- Ways round obstacles -----------------------------------------------------------------------------
-- A straight walk from one point to another, nothing in the way?
function P.freeWay(cell, x, y, tx, ty, z)
    local n = math.max(1, math.ceil(T.dist(x, y, tx, ty) / 0.4))
    local px, py = x, y
    for i = 1, n do
        local nx, ny = x + (tx - x) * i / n, y + (ty - y) * i / n
        if not P.canStep(cell, px, py, nx, ny, z, true) then return false end
        px, py = nx, ny
    end
    return true
end

local AROUND = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local function flood(cell, x, y, z, most, done)          -- squares in order of distance; done(node) ends it
    local first = { x = math.floor(x), y = math.floor(y) }
    local seen, list, at = { [first.x .. "," .. first.y] = true }, { first }, 1
    while list[at] and at <= most do
        local n = list[at]
        at = at + 1
        if done(n) then return n, list end
        for _, d in ipairs(AROUND) do
            local nx, ny = n.x + d[1], n.y + d[2]
            local key = nx .. "," .. ny
            if not seen[key] and P.canStep(cell, n.x + 0.5, n.y + 0.5, nx + 0.5, ny + 0.5, z, true) then
                seen[key] = true
                list[#list + 1] = { x = nx, y = ny, from = n, d = (n.d or 0) + 1 }
            end
        end
    end
    return nil, list
end

local function wayTo(node)
    local way = {}
    while node and node.from do table.insert(way, 1, { x = node.x + 0.5, y = node.y + 0.5 }) node = node.from end
    return way
end

-- The way to a spot, or to the reachable square closest to it.
function P.route(cell, x, y, tx, ty, z, most)
    local gx, gy = math.floor(tx), math.floor(ty)
    local hit, list = flood(cell, x, y, z, most or 600, function(n) return n.x == gx and n.y == gy end)
    if hit == nil then
        local best = 1e9
        for _, n in ipairs(list) do
            local d = T.dist(n.x, n.y, gx, gy)
            if d < best then hit, best = n, d end
        end
    end
    return wayTo(hit)
end

-- Where to run to: the nearest square the player can't see, else the one farthest from them.
function P.hideaway(cell, x, y, z, px, py)
    local ax, ay = math.floor(px), math.floor(py)
    local far, best = nil, -1
    local hit = flood(cell, x, y, z, 600, function(n)
        local d = T.dist(n.x, n.y, ax, ay)
        if d > best and (n.d or 0) > 0 then far, best = n, d end
        return (n.d or 0) > 1 and d > 3 and not T.clearLine(cell, ax, ay, z, n.x, n.y)
    end)
    return wayTo(hit or far), hit ~= nil
end

-- One step along a way, corners cut where nothing is in between. Returns the new spot and its direction, or nil at the end.
function P.follow(cell, way, x, y, z, step)
    while way[1] and T.dist(x, y, way[1].x, way[1].y) < 0.15 do table.remove(way, 1) end
    if way[1] == nil then return nil end
    for i = math.min(#way, 5), 2, -1 do
        if P.freeWay(cell, x, y, way[i].x, way[i].y, z) then
            for _ = 1, i - 1 do table.remove(way, 1) end
            break
        end
    end
    local dx, dy = way[1].x - x, way[1].y - y
    local len = math.sqrt(dx * dx + dy * dy)
    dx, dy = dx / len, dy / len
    step = math.min(step, len)
    return x + dx * step, y + dy * step, dx, dy
end
