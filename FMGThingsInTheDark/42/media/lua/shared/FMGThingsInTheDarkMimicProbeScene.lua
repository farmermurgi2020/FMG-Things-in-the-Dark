-- FMG Things in the Dark: THE MIMIC (RM-28), shared part of the fight up close.
-- Which moves belong together, where the Mimic is during a leap or a throw, which animation shows, and ways round obstacles.
local T = FMGThingsInTheDark
local P = T.MimicProbe

P.CHANGE_TILES = 2.2                  -- melee range: closer than this the copy changes
P.LEAP_TILES = 2.9                    -- it leaps from here
P.THROW_TILES = 5                     -- a kick sends it up to this far from you (owner, 2026-12-27; 3 until then)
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
    local legs, stride, clockAt, showing, strike, strikeShows, hands, move, moveAt, pace = 0, nil, 0, nil, nil, nil, nil, nil, 0, 1
    local moveN = nil
    -- skip: a move that begins later in its clip, in ms; rate: how fast it walks, or reloads standing still, 1 = as made; under: the plain
    -- steps under an action on the move; n: the number of a blow, so the same one twice begins again (test BD2); you: where the victim is in the
    -- same step and action (P.beatOf), in the victim's own game only
    return function(body, key, now, skip, rate, under, n, you)
        local clips = T.MimicProbeClips or {}
        local c, slots = clips[key], T.MimicProbeSlots or 6
        local ms, before = math.max(0, math.min(500, now - clockAt)), legs
        clockAt = now
        if stride then legs = part(legs + ms / stride * pace) end
        pace = c and c.kind == "walk" and rate or 1
        -- An action that plays once has legs only as long as its clip: opening a revolver takes 1.2 s there and 3 s in the game, and it slid
        -- along on still legs meanwhile (test MP8). So it walks on plainly once the clip is over, and also until its first step fits the
        -- one the feet are at.
        if c and c.kind == "act" and c.steps and not c.loop and clips[under] and clips[under].kind == "walk" then
            local running = hands ~= nil and hands.of == c.of and now - hands.seen <= 400
            if running and hands.f + ms / c.ms >= 1 then
                hands.f, hands.seen = 1, now
                key, c, rate = under, clips[under], nil
            elseif not running and stride and legs / c.steps > 0.25 then key, c, rate = under, clips[under], nil end
        end
        if c == nil or c.kind ~= "attack" then strike = nil end
        if c == nil or c.kind ~= "move" then move = nil end
        if c == nil or c.kind == "still" then
            stride, showing = nil, key
        elseif c.kind == "move" then
            -- each move has a time of its own, so one that fades out stays on its last frame
            stride, showing = nil, key
            if move ~= key or n ~= moveN then move, moveAt, moveN = key, now - (skip or 0), n end
            body:setVariable(c.var, P.moveAt(c, now - moveAt))
        elseif c.kind == "walk" then
            stride, showing = c.ms, key
            if you and you.legs then legs = you.legs end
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
                hands.f = hands.f + ms / c.ms * (c.steps == nil and rate or 1)
                if c.loop then hands.f = part(hands.f) else hands.f = math.min(1, hands.f) end
            end
            -- Your step exactly, and of the places in the clip with that step the one nearest to your hands: half a step off at most. On the move it then
            -- stays with it (its clip has a whole number of steps, yours needn't), or the hands would jump.
            if you and c.steps and you.legs then
                local near = hands.key == key and hands.f or you.hands or hands.f
                hands.f = part((math.floor(near * c.steps - you.legs + 0.5) + you.legs) / c.steps)
            elseif you and you.hands then hands.f = you.hands end
            hands.seen, hands.key, showing = now, key, key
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

-- What it can break to get past (owner, 2026-12-28): furniture and what players built. Never the walls of the map, trees, generators or an
-- Angel's gravestone and statues.
function P.inTheWay(sq)
    local list = sq:getObjects()
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        local is = o.getProperties and o:getProperties() or nil
        if is and (is:has(IsoFlagType.solid) or is:has(IsoFlagType.solidtrans)) then
            if T.isGrave(o) or T.isPiece(o) or instanceof(o, "IsoTree") or instanceof(o, "IsoGenerator") then return nil end
            if instanceof(o, "IsoThumpable") or is:has("IsMoveAble") or o:getContainer() ~= nil then return o end
        end
    end
    return nil
end
local function builtWall(s, e)
    local north = s:getX() == e:getX()
    local sq = (north and s:getY() > e:getY() or not north and s:getX() > e:getX()) and s or e          -- a wall belongs to the square south or east of it
    local list = sq:getObjects()
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        if instanceof(o, "IsoThumpable") and not o:isDoor() and not o:isBlockAllTheSquare() and o:isNorth() == north then return o end
    end
    return nil
end
function P.isDoor(o) return instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) end

-- What stands between two neighbouring squares: nil = nothing, "low" or "tall" (a fence), "door" (shut) or "window" with the thing
-- itself, "smash" = something it can break, with the thing (the shut door in front of it first), "wall" = no way.
function P.crossing(cell, ax, ay, bx, by, z)
    local s, e = cell:getGridSquare(ax, ay, z), cell:getGridSquare(bx, by, z)
    if s == nil or e == nil or e:isVehicleIntersecting() or (e:HasStairs() and not s:HasStairs()) then return "wall" end
    if not e:isFree(false) then
        local thing = P.inTheWay(e)
        if thing == nil or s:isWallTo(e) or s:isWindowTo(e) or s:getHoppableTo(e) ~= nil then return "wall" end
        return "smash", s:isDoorBlockedTo(e) and s:getDoorTo(e) or thing
    end
    local kind = P.fence(cell, ax, ay, bx, by, z)
    if kind then return kind end
    if s:isDoorBlockedTo(e) then return "door", s:getDoorTo(e) end
    if s:isWindowTo(e) then
        local w = s:getWindowTo(e)
        if w == nil or (w.isInvincible and w:isInvincible()) then return "wall" end
        return "window", w
    end
    if s:isWallTo(e) then
        local built = builtWall(s, e)
        return built and "smash" or "wall", built
    end
    return nil
end

function P.windowFree(w) return (w:IsOpen() or w:isSmashed()) and not w:isBarricaded() end
-- Something to jump or climb over just now? Its kind, a free window included.
function P.over(kind, thing)
    if kind == "low" or kind == "tall" or (kind == "window" and P.windowFree(thing)) then return kind end
    return nil
end

local AROUND = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
-- squares in order of distance, one each time next() is called; nil and over at the end
local function flooding(cell, x, y, z, most, can)
    local first = { x = math.floor(x), y = math.floor(y) }
    local seen, f = { [first.x .. "," .. first.y] = true }, { list = { first }, at = 1 }
    local last
    function f.next()
        local n = last
        if n then
            for _, d in ipairs(AROUND) do
                local nx, ny = n.x + d[1], n.y + d[2]
                local key = nx .. "," .. ny
                if not seen[key] then
                    local free, kind = P.canStep(cell, n.x + 0.5, n.y + 0.5, nx + 0.5, ny + 0.5, z, true), nil
                    if not free and can and (d[1] == 0 or d[2] == 0) then kind = P.crossing(cell, n.x, n.y, nx, ny, z) end
                    if free or (kind and can[kind]) then
                        seen[key] = true
                        f.list[#f.list + 1] = { x = nx, y = ny, from = n, d = (n.d or 0) + 1, cross = kind }
                    end
                end
            end
        end
        last = f.at <= most and f.list[f.at] or nil
        if last == nil then f.over = true return nil end
        f.at = f.at + 1
        return last
    end
    return f
end
local function flood(cell, x, y, z, most, done, can)     -- all at once; done(node) ends it
    local f = flooding(cell, x, y, z, most, can)
    while true do
        local n = f.next()
        if n == nil then return nil, f.list end
        if done(n) then return n, f.list end
    end
end

local function wayTo(node)
    local way = {}
    while node and node.from do table.insert(way, 1, { x = node.x + 0.5, y = node.y + 0.5, cross = node.cross }) node = node.from end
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

-- The quickest way there when it can also go through or over things. can = { door = , window = , low = , tall = }; each costs as many
-- steps as it takes time. Returns the way (a part marked "cross" needs P.crossing first) and whether it leads all the way.
P.PASS_COST = { door = 8, low = 6, tall = 16, window = 18, locked = 40, smash = 40 }        -- locked or boarded up: it has to be beaten in, 4 seconds and more. Not higher, or the search runs out before it tries the door
-- In slices, so that no frame has to do all of it (P.seek): step(n) looks at n more squares, all of them without n, and says whether it is done;
-- then way, whole and looked are there. Without tx, ty: everything it can get to, in s.known (g = twice the tiles); s.cut: there is more.
function P.search(cell, x, y, tx, ty, z, can, most)
    local s = { x = x, y = y, z = z, tx = tx, ty = ty }
    local gx, gy = tx and math.floor(tx), ty and math.floor(ty)
    local function left(ax, ay)
        if gx == nil then return 0 end
        local dx, dy = math.abs(ax - gx), math.abs(ay - gy)
        return 2 * math.max(dx, dy) + math.min(dx, dy)
    end
    local first = { x = math.floor(x), y = math.floor(y), g = 0 }
    first.h = left(first.x, first.y)
    local known, piles, at, top = { [first.x .. "," .. first.y] = first }, { [first.h] = { first } }, first.h, first.h
    local near, looked = first, 0
    s.known = known
    local function finish(n, whole) s.way, s.whole, s.looked, s.cost = wayTo(n), whole, looked, n.g return true end
    s.step = function(slice)
      local till = slice and looked + slice or 1e9
      while at <= top and looked < (most or 700) do
        if looked >= till then return false end
        local pile = piles[at]
        local n = pile and table.remove(pile) or nil
        if n == nil then at = at + 1
        elseif not n.done then
            n.done, looked = true, looked + 1
            if n.h < near.h then near = n end
            if n.x == gx and n.y == gy then return finish(n, true) end
            for _, d in ipairs(AROUND) do
                local nx, ny, straight = n.x + d[1], n.y + d[2], d[1] == 0 or d[2] == 0
                local key = nx .. "," .. ny
                local m = known[key]
                if m == nil or not m.done then
                    local cost, kind, thing = straight and 2 or 3, nil, nil
                    if not P.canStep(cell, n.x + 0.5, n.y + 0.5, nx + 0.5, ny + 0.5, z, true) then
                        if straight then kind, thing = P.crossing(cell, n.x, n.y, nx, ny, z) end
                        local shut = kind == "door" and thing and thing.isLocked ~= nil and (thing:isLocked() or thing:isLockedByKey() or thing:isBarricaded()) or kind == "window" and thing:isBarricaded()
                        cost = kind and can[kind] and cost + P.PASS_COST[shut and "locked" or kind] or nil
                    end
                    if cost and (m == nil or n.g + cost < m.g) then
                        if m then m.done = true end           -- the longer way there is out
                        m = { x = nx, y = ny, g = n.g + cost, h = left(nx, ny), from = n, cross = kind }
                        known[key] = m
                        local f = m.g + m.h
                        piles[f] = piles[f] or {}
                        table.insert(piles[f], m)
                        if f > top then top = f end
                    end
                end
            end
        end
      end
      s.cut = at <= top
      return finish(near, false)
    end
    return s
end
function P.wayThrough(cell, x, y, tx, ty, z, can, most)          -- all at once
    local s = P.search(cell, x, y, tx, ty, z, can, most)
    s.step()
    return s.way, s.whole, s.looked
end

-- It has walked on while the way was looked for: the way from where it is now. False: can't get onto it from there.
local function join(cell, s, x, y, z)
    local way = s.way
    if way[1] == nil or (math.floor(s.x) == math.floor(x) and math.floor(s.y) == math.floor(y)) then return true end
    local last = 0
    while way[last + 1] and not way[last + 1].cross and last < 12 do last = last + 1 end
    for i = last, 1, -1 do
        if P.freeWay(cell, x, y, way[i].x, way[i].y, z) then
            for _ = 1, i - 1 do table.remove(way, 1) end
            return true
        end
    end
    local bx, by = math.floor(s.x) + 0.5, math.floor(s.y) + 0.5
    if not P.freeWay(cell, x, y, bx, by, z) then return false end
    table.insert(way, 1, { x = bx, y = by })
    return true
end
-- Keeps w.way up to date, a few squares a frame (test CA5: the whole search in one frame was a hitch of 0.1 s). Until the first one is
-- there w.way is nil; an old way is kept meanwhile. w.whole: it leads all the way.
P.SEEK = { SLICE = 40, MOST = 2000 }
function P.seek(w, cell, x, y, tx, ty, z, can, now)
    local s = w.look
    if s and (s.z ~= z or T.dist(s.tx, s.ty, tx, ty) > 8) then s = nil end          -- for another place
    if s == nil and (w.way == nil or now - (w.at or 0) > (w.whole and 700 or 2000)) then s = P.search(cell, x, y, tx, ty, z, can, P.SEEK.MOST) end
    w.look = s
    if s == nil or not s.step(P.SEEK.SLICE) then return end
    w.look, w.at = nil, now
    if join(cell, s, x, y, z) then w.way, w.whole, w.looked = s.way, s.whole, s.looked end
end
-- Until it knows: straight on as far as nothing is in the way, else nil.
function P.meanwhile(cell, x, y, ux, uy, z, step)
    if P.canStep(cell, x, y, x + ux * (step + 0.3), y + uy * (step + 0.3), z, true) then return x + ux * step, y + uy * step, ux, uy end
    return nil
end
-- It got into something that isn't free (a counter, a cupboard): where to step out to. good = the last free spot it stood on, the side it came
-- from; without one the nearest free square with no wall in between. Nil: it stands free.
function P.outOf(cell, x, y, z, good)
    local fx, fy = math.floor(x), math.floor(y)
    local sq = cell:getGridSquare(fx, fy, z)
    if sq == nil or sq:isFree(false) then return nil end
    if good and good.z == z and T.dist(good.x, good.y, x, y) < 2.5 then return good.x, good.y end
    local list, seen, at = { { fx, fy } }, { [fx .. "," .. fy] = true }, 1
    while list[at] and at <= 60 do
        local a = list[at]
        at = at + 1
        local s = cell:getGridSquare(a[1], a[2], z)
        for i = 1, 4 do
            local bx, by = a[1] + AROUND[i][1], a[2] + AROUND[i][2]
            local e = cell:getGridSquare(bx, by, z)
            if e and s and not seen[bx .. "," .. by] and not s:isWallTo(e) and not s:isWindowTo(e) and not s:isDoorBlockedTo(e) then
                if e:isFree(false) and not e:HasStairs() then return bx + 0.5, by + 0.5 end
                seen[bx .. "," .. by] = true
                list[#list + 1] = { bx, by }
            end
        end
    end
    return nil
end
-- What is round a square, for the log: which of its eight neighbours it can go to.
function P.around(cell, x, y, z, can)
    local list, sq = {}, cell:getGridSquare(math.floor(x), math.floor(y), z)
    for _, d in ipairs(AROUND) do
        local bx, by = math.floor(x) + d[1], math.floor(y) + d[2]
        local free = P.canStep(cell, math.floor(x) + 0.5, math.floor(y) + 0.5, bx + 0.5, by + 0.5, z, true)
        list[#list + 1] = d[1] .. "," .. d[2] .. " " .. (free and "free" or (d[1] == 0 or d[2] == 0) and tostring(P.crossing(cell, math.floor(x), math.floor(y), bx, by, z)) or "no")
    end
    return (sq and sq:isFree(false) and "a free square" or "a square with something on it") .. ", round it " .. table.concat(list, "; ")
end

-- The staircase towards floor tz, one flight: { ax, ay = where it begins for the one who takes it, bx, by = where it comes out, z, to = floors }.
-- The game's stairs climb towards smaller x or smaller y; the landing is the next square after the top step, one floor up. Flights of the
-- building the other one is in come first (the Angel's rule), then the shortest way there and on. nil: none within 25 tiles.
P.STAIRS_SCAN = 25
function P.stairsTo(cell, x, y, z, tz, tx, ty, building)
    local up, low = tz > z, tz > z and z or z - 1
    local fx, fy = math.floor(x), math.floor(y)
    local best, score = nil, 1e9
    for sx = fx - P.STAIRS_SCAN, fx + P.STAIRS_SCAN do
        for sy = fy - P.STAIRS_SCAN, fy + P.STAIRS_SCAN do
            local top = cell:getGridSquare(sx, sy, low)
            local north = top ~= nil and top:HasStairTopNorth()
            if top ~= nil and (north or top:HasStairTopWest()) then
                local dx, dy = north and 0 or -1, north and -1 or 0
                local land, foot = cell:getGridSquare(sx + dx, sy + dy, low + 1), nil
                for i = 1, 4 do
                    local s = cell:getGridSquare(sx - dx * i, sy - dy * i, low)
                    if s == nil or not s:HasStairs() then foot = s break end
                end
                if land and foot and land:isFree(false) and foot:isFree(false) then
                    local a, b = up and foot or land, up and land or foot
                    local d = T.dist(a:getX(), a:getY(), fx, fy) + T.dist(b:getX(), b:getY(), tx, ty)
                    if building ~= nil and b:getBuilding() ~= building then d = d + 1000 end
                    if d < score then
                        score = d
                        best = { ax = a:getX() + 0.5, ay = a:getY() + 0.5, bx = b:getX() + 0.5, by = b:getY() + 0.5, z = z, to = up and z + 1 or z - 1 }
                    end
                end
            end
        end
    end
    return best, score                    -- 1000 and more: not in that building
end

-- On the way over that flight, so many tiles from its beginning: where it is, how high (the game's own height of each step), nil at the end.
function P.onFlight(cell, g, along)
    local len = T.dist(g.ax, g.ay, g.bx, g.by)
    if along >= len then return nil end
    local x, y = g.ax + (g.bx - g.ax) * along / len, g.ay + (g.by - g.ay) * along / len
    local low = math.min(g.z, g.to)
    local s = cell:getGridSquare(math.floor(x), math.floor(y), low)
    if s ~= nil and s:HasStairs() then return x, y, math.min(low + 0.999, s:getApparentZ(x - math.floor(x), y - math.floor(y))) end
    return x, y, along < len / 2 and g.z or g.to
end

-- Over a fence or through a window, with the clips a player would use. w keeps it; done when P.climbNow gives no clip.
function P.climbFrom(w, kind, x, y, to, now, tail)
    local dx, dy = to.x - (math.floor(x) + 0.5), to.y - (math.floor(y) + 0.5)
    w.climb = { gait = kind == "tall" and "tall" or kind == "window" and "walk" or "run", t = now, x = x, y = y, dx = dx, dy = dy,
        tx = dx ~= 0 and to.x or x, ty = dy ~= 0 and to.y or y, tail = kind == "tall" and "" or tail }
end
function P.climbNow(w, now)
    local c = w.climb
    local k, f = P.climbAt(c.gait, now - c.t)
    if k == nil then w.climb = nil return c.tx, c.ty, c.dx, c.dy, nil end
    return c.x + (c.tx - c.x) * f, c.y + (c.ty - c.y) * f, c.dx, c.dy, k .. c.tail
end

-- The true form over a fence, with moves of its own (owner, 2026-12-27). They begin a run-up before the fence; closer than that it starts
-- as far into the move as it is near. w keeps it; done when P.jumpNow gives no clip.
P.JUMP = { low = "mv_fencelow", tall = "mv_fencetall" }
function P.jumpFrom(w, kind, x, y, from, to, now)
    local dx, dy = to.x - from.x, to.y - from.y
    local line = dx ~= 0 and (from.x + to.x) / 2 or (from.y + to.y) / 2
    local before = dx ~= 0 and (line - x) * dx or (line - y) * dy
    local way, ms = T.MimicProbeTravel[kind], P.moveMs(P.JUMP[kind])
    local i = 1
    while i < #way and way[i] < -before do i = i + 1 end
    w.jump = { kind = kind, x = x, y = y, line = line, dx = dx, dy = dy, skip = math.floor(ms * (i - 1) / (#way - 1)) }
    w.jump.t = now - w.jump.skip
end
function P.jumpNow(w, now)
    local j = w.jump
    local k = P.JUMP[j.kind]
    local f = (now - j.t) / P.moveMs(k)
    local at = P.travel(j.kind, f)
    if f >= 1 then w.jump, k = nil, nil end
    local x, y = j.x, j.y
    if j.dx ~= 0 then x = j.line + j.dx * at else y = j.line + j.dy * at end
    return x, y, j.dx, j.dy, k, j.skip
end

-- Is the next thing on its way a fence it runs straight at, near enough to take off? Returns the squares before and behind it.
function P.takeOff(cell, way, x, y, z)
    local a, b = way[1], way[2]
    if a and a.cross then a, b = { x = math.floor(x) + 0.5, y = math.floor(y) + 0.5 }, a end
    if b == nil or P.JUMP[b.cross or ""] == nil then return nil end
    local dx, dy = b.x - a.x, b.y - a.y
    local ahead, aside = (a.x - x) * dx + (a.y - y) * dy + 0.5, math.abs((a.x - x) * dy + (a.y - y) * dx)
    if aside > 0.35 or ahead > -T.MimicProbeTravel[b.cross][1] or ahead < 0 or not P.freeWay(cell, x, y, a.x, a.y, z) then return nil end
    return a, b
end

-- Its head hangs up to 0.4 tiles ahead of its feet, so right at a wall its skull would stick into it (half of it was gone in the
-- owner's picture of 2026-12-27). Eased away from whatever it can't step through, a little each frame.
P.WALL_GAP = 0.45
function P.offWalls(cell, x, y, z, ms)
    local sx, sy, most = math.floor(x), math.floor(y), 1.5 * ms / 1000
    local function shut(dx, dy) return not P.canStep(cell, sx + 0.5, sy + 0.5, sx + dx + 0.5, sy + dy + 0.5, z, true) end
    local function ease(at, low, high)
        local want = at
        if low and at < P.WALL_GAP then want = P.WALL_GAP elseif high and at > 1 - P.WALL_GAP then want = 1 - P.WALL_GAP end
        return at + math.max(-most, math.min(most, want - at))
    end
    local ax, ay = x - sx, y - sy
    if ax < P.WALL_GAP or ax > 1 - P.WALL_GAP then ax = ease(ax, ax < 0.5 and shut(-1, 0), ax > 0.5 and shut(1, 0)) end
    if ay < P.WALL_GAP or ay > 1 - P.WALL_GAP then ay = ease(ay, ay < 0.5 and shut(0, -1), ay > 0.5 and shut(0, 1)) end
    return sx + ax, sy + ay
end

-- Running off for good: the reachable square farthest from everybody (list = { { x, y } }). Nil when there is nothing better near.
function P.nearestOf(list, x, y)
    local d = 1e9
    for _, p in ipairs(list) do d = math.min(d, T.dist(p.x, p.y, x, y)) end
    return d
end
-- list = everybody, px, py = the one it hides from when it is cornered: then to the nearest square they can't see, else the one farthest from
-- them. In slices like P.search (all at once it was a hang of 66 to 83 ms, 0.7.0 on the dedicated server): step(n) says whether it is done;
-- then way and cornered are there.
function P.runFrom(cell, x, y, z, list, px, py, can)
    local s = { x = x, y = y, z = z }
    local f = flooding(cell, x, y, z, 600, can)
    local far, best, at = nil, P.nearestOf(list, x, y) + 2, 1
    local ax, ay, back, most = math.floor(px), math.floor(py), nil, -1
    s.step = function(slice)
        for _ = 1, slice or 1e9 do
            if s.way then return true end
            if not f.over then
                local n = f.next()
                if n then
                    local d = P.nearestOf(list, n.x + 0.5, n.y + 0.5)
                    if d > best then far, best = n, d end
                elseif far then s.way, s.cornered = wayTo(far), false end
            else
                local n = at < f.at and f.list[at] or nil
                at = at + 1
                if n == nil then s.way, s.cornered = wayTo(back), true
                elseif n.d then
                    local d = T.dist(n.x, n.y, ax, ay)
                    if d > most then back, most = n, d end
                    if n.d > 1 and d > 3 and not T.clearLine(cell, ax, ay, z, n.x, n.y) then s.way, s.cornered = wayTo(n), true end
                end
            end
        end
        return s.way ~= nil
    end
    return s
end
-- Keeps w.way up to date while it runs away, a few squares a frame. True once, when a new way is there.
function P.seekAway(w, cell, x, y, z, list, px, py, can, now)
    local s = w.off
    if s and s.z ~= z then s = nil end
    if s == nil and (w.way == nil or (w.way[1] == nil and now - (w.planned or 0) > 300)) then s = P.runFrom(cell, x, y, z, list, px, py, can) end
    w.off = s
    if s == nil or not s.step(P.SEEK.SLICE) then return false end
    w.off = nil
    if not join(cell, s, x, y, z) then return false end
    w.way, w.cornered, w.planned = s.way, s.cornered, now
    return true
end
-- The same for a few steps, away from one spot: { { x, y }, ... } with the start.
function P.awayWay(cell, x, y, z, px, py, most)
    local far, best = nil, -1
    flood(cell, x, y, z, 260, function(n)
        local d = T.dist(n.x + 0.5, n.y + 0.5, px, py)
        if (n.d or 0) <= most and T.dist(n.x + 0.5, n.y + 0.5, x, y) <= most and d > best then far, best = n, d end
        return false
    end)
    local way = { { x = x, y = y } }
    for _, p in ipairs(wayTo(far)) do way[#way + 1] = { x = p.x, y = p.y } end
    return way
end

-- One step along a way, corners cut where nothing is in between. Returns the new spot and its direction, or nil at the end; before
-- something it has to get through first: nil and that part of the way.
function P.follow(cell, way, x, y, z, step)
    while way[1] and not way[1].cross and T.dist(x, y, way[1].x, way[1].y) < 0.15 do table.remove(way, 1) end
    if way[1] == nil then return nil end
    if way[1].cross then return nil, nil, nil, nil, way[1] end
    local most = 1
    while most < math.min(#way, 5) and not way[most + 1].cross do most = most + 1 end
    for i = most, 2, -1 do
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
