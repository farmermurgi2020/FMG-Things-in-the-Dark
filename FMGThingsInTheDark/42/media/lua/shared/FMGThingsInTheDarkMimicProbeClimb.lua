-- FMG Things in the Dark: MIMIC RISK TEST (RM-28), shared part of getting to another floor. TEST CODE, remove before an upload.
-- You are on a roof: which stairs, ladder or wall leads up to you (or down), and where it is and how high while it climbs (owner, 2026-12-28).
local T = FMGThingsInTheDark
local P = T.MimicProbe

-- SLICE = squares looked at a frame, MOST = altogether on one floor, MORE = how many more once stairs are found,
-- FLOORS = the highest wall (the game has no more floors)
P.ROOF = { SLICE = 25, MOST = 1600, MORE = 300, FLOORS = 32, LADDER_FLOORS = 32, RUNG = 0.336, OFF = 0.6 }        -- floors a second on the rungs; the last bit a ladder clip climbs
local ROUND = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local OVER = { door = true, window = true, low = true, tall = true, smash = true }
local EDGE = { [true] = { "WallN", "WallNTrans", "WallNW", "WindowN" }, [false] = { "WallW", "WallWTrans", "WallNW", "WindowW" } }

-- What stands on the north (or west) edge of a square: "wall", "door", "tall", "low" or nil.
local function onEdge(sq, north)
    if sq == nil then return nil end
    local list, hop, high = sq:getObjects(), north and IsoFlagType.HoppableN or IsoFlagType.HoppableW, north and IsoFlagType.TallHoppableN or IsoFlagType.TallHoppableW
    local door, found = north and IsoFlagType.DoorWallN or IsoFlagType.DoorWallW, nil
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        local is = o.getProperties and o:getProperties() or nil
        if is ~= nil then
            if is:has(door) then return "door" end
            if is:has(high) then found = "tall"
            elseif is:has(hop) then found = found or "low"
            else for _, n in ipairs(EDGE[north]) do if is:has(IsoFlagType[n]) then return "wall" end end end
        end
    end
    return found
end
P.wallEdge = onEdge
-- The window on that edge of a square: true when there is one (or an empty frame), and the thing itself, nil for a mere hole.
local function windowOn(sq, north)
    local list, hole, win = sq:getObjects(), false, nil
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        if instanceof(o, "IsoWindow") then
            if o:isNorth() == north then hole, win = true, o end
        else
            local is = o.getProperties and o:getProperties() or nil
            if is ~= nil and is:has(north and IsoFlagType.WindowN or IsoFlagType.WindowW) then hole = true end
        end
    end
    return hole, win
end
-- The same between the square (x, y) indoors and (x2, y2), which may not exist up there.
function P.windowAt(cell, x, y, x2, y2, z)
    local sq = cell:getGridSquare(math.max(x, x2), math.max(y, y2), z)          -- a wall belongs to the square south or east of it
    if sq == nil then return false end
    return windowOn(sq, x == x2)
end
local function floored(sq) return sq ~= nil and sq:TreatAsSolidFloor() end
-- Upstairs beside an edge or a stair hole: the game's own square for a zombie runs a tile ahead of it, finds no floor there and drops it (test HCL10,
-- 2026-12-30). Returns the floor to keep it on while the square it really stands on carries it, else nil. c remembers the floor between frames.
function P.keepUp(c, x, y, z)
    local cell, near = getCell(), math.floor(z + 0.05)
    local fx, fy, was = math.floor(x), math.floor(y), c.stand
    local level = math.abs(z - near) <= 0.05 and near or nil
    -- lower than a frame ago, on nearly the same spot: that is the drop
    if was and z < was.z - 0.05 and z > was.z - 1.1 and T.dist(x, y, was.x, was.y) < 1.5 then level = was.z end
    local own = level and level > 0 and cell:getGridSquare(fx, fy, level) or nil
    if not floored(own) or own:HasStairs() then c.stand = nil return nil end
    c.stand = { x = x, y = y, z = level }
    for ax = fx - 1, fx + 1 do for ay = fy - 1, fy + 1 do
        if not floored(cell:getGridSquare(ax, ay, level)) then return level end
    end end
    return z < level - 0.05 and level or nil
end
local function footing(sq) return sq:isFree(false) and not sq:HasStairs() and not sq:isVehicleIntersecting() end
P.footing = footing

-- Can somebody at (ax, ay, az) see one who stands at (bx, by, bz) on another floor? A straight line from the eyes to the chest: no floor and no wall in between,
-- windows, open doors and fences are no bar. Heights in floors.
P.EYES = { EYE = 0.65, CHEST = 0.45, STEP = 0.1 }
local function shutEdge(cell, ax, ay, bx, by, z)
    local sq, north = cell:getGridSquare(math.max(ax, bx), math.max(ay, by), z), ax == bx          -- a wall belongs to the square south or east of it
    local on = onEdge(sq, north)
    if on == "wall" then return not windowOn(sq, north) end
    if on ~= "door" then return false end
    local a, b = cell:getGridSquare(ax, ay, z), cell:getGridSquare(bx, by, z)
    return a ~= nil and b ~= nil and a:isDoorBlockedTo(b)
end
function P.viewAcross(cell, ax, ay, az, bx, by, bz)
    local h1, h2 = az + P.EYES.EYE, bz + P.EYES.CHEST
    local n = math.max(1, math.ceil(math.max(T.dist(ax, ay, bx, by), 2 * math.abs(h2 - h1)) / P.EYES.STEP))
    local px, py, pz = math.floor(ax), math.floor(ay), math.floor(h1)
    for i = 1, n do
        local f = i / n
        local qx, qy, qz = math.floor(ax + (bx - ax) * f), math.floor(ay + (by - ay) * f), math.floor(h1 + (h2 - h1) * f)
        if qx ~= px and qy ~= py then            -- over a corner: past either side of it
            if (shutEdge(cell, px, py, qx, py, pz) or shutEdge(cell, qx, py, qx, qy, pz)) and (shutEdge(cell, px, py, px, qy, pz) or shutEdge(cell, px, qy, qx, qy, pz)) then return false end
        elseif (qx ~= px or qy ~= py) and shutEdge(cell, px, py, qx, qy, pz) then return false end
        if qz ~= pz and floored(cell:getGridSquare(qx, qy, math.max(pz, qz))) then return false end
        px, py, pz = qx, qy, qz
    end
    return true
end

-- Something low stands behind the window (owner, 2026-12-29): in over the sill and over that on all fours, one tile after the other, and down behind the last.
-- How high (96 = a floor) what blocks that square is, nil when it can't be crawled over: too high, or something without a top. MOST = tiles in a row.
P.CRAWL = { LOW = 14, HIGH = 46, MOST = 10 }
function P.crawlTop(sq)
    if not floored(sq) or sq:isFree(false) or sq:HasStairs() or sq:isVehicleIntersecting() then return nil end
    local list, top = sq:getObjects(), nil
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        local is = o.getProperties and o:getProperties() or nil
        if is ~= nil and (is:has(IsoFlagType.solid) or is:has(IsoFlagType.solidtrans)) then
            local h = o.getSurfaceOffsetNoTable and o:getSurfaceOffsetNoTable() or 0          -- of a stacked crate: from the floor
            if h < P.CRAWL.LOW or h > P.CRAWL.HIGH then return nil end
            top = math.max(top or 0, h)
        end
    end
    return top
end
-- From the free square (x, y) towards (dx, dy): only such things up to a window? Returns the square at the window, how many there are and the highest top.
function P.crawlRow(cell, x, y, z, dx, dy)
    local high = 0
    for n = 1, P.CRAWL.MOST do
        local qx, qy = x + dx * n, y + dy * n
        local top = P.crawlTop(cell:getGridSquare(qx, qy, z))
        if top == nil or onEdge(cell:getGridSquare(math.max(qx, qx - dx), math.max(qy, qy - dy), z), dx == 0) ~= nil then return nil end
        high = math.max(high, top)
        if P.windowAt(cell, qx, qy, qx + dx, qy + dy, z) then return qx, qy, n, high end
    end
    return nil
end

-- Can the wall below the edge of the square (rx, ry, tz) towards (dx, dy) be climbed? Returns the floor it begins on, what is on the edge
-- ("flat", "low", "tall", and going up "window": in through that, owner, 2026-12-29) and how bad it is. Without a floor: nil, and what is on the edge and
-- how bad that is, for a way by leaps (P.leapWays).
-- over: it crawls in over what stands behind that window (P.crawlRow).
function P.ledge(cell, rx, ry, tz, dx, dy, up, over)
    local r, o = cell:getGridSquare(rx, ry, tz), cell:getGridSquare(rx + dx, ry + dy, tz)
    if r == nil or floored(o) then return nil end
    local north, mine = dx == 0, dx < 0 or dy < 0          -- a wall belongs to the square south or east of it
    local function at(z) return mine and cell:getGridSquare(rx, ry, z) or not mine and cell:getGridSquare(rx + dx, ry + dy, z) or nil end
    local w = at(tz)
    local edge = onEdge(w, north)
    if edge == nil then edge = "flat"
    elseif edge == "door" then return nil
    end
    local hole, win = false, nil
    if edge == "wall" and up and P.moveMs("mv_climbup_1_window") > 0 then hole, win = windowOn(w, north) end
    if hole then
        if not (over or footing(r)) or (win ~= nil and win:isInvincible()) then return nil end          -- something right behind it: only by crawling
        edge = "window"
    elseif edge == "wall" then          -- the game's rule for a tall fence: a wall outdoors with nothing above it (P.fence)
        if r:getBuilding() ~= nil or (o ~= nil and o:getBuilding() ~= nil) or w:has(IsoFlagType.CantClimb) or onEdge(at(tz + 1), north) ~= nil then return nil end
        edge = "tall"
    end
    local cost = 0
    if win ~= nil and win:isBarricaded() then cost = 5 end
    local bad = cost
    for z = tz - 1, math.max(0, tz - P.ROOF.FLOORS), -1 do
        local on = onEdge(at(z), north)
        if on == "door" then cost = cost + 10
        elseif on ~= "wall" then
            if z < tz - 1 or edge == "window" then return nil, edge, bad end
            cost = cost + 6                                -- a porch: nothing to hold on to for one floor at most
        end
        local below = cell:getGridSquare(rx + dx, ry + dy, z)
        if floored(below) then
            if not footing(below) then return nil, edge, bad end
            return z, edge, cost
        end
    end
    return nil, edge, bad
end

-- There are moves for walls of 1 to 4 floors. A higher one (owner, 2026-12-29) is one of them with its middle, two reaches of the climb, taken
-- as often as needed: BEGIN and LEN say which frames. Returns the move's floors, how often more, and how many floors each time adds.
local LAP = { BEGIN = 22, LEN = 22 }
function P.laps(n, edge)
    if n <= 4 then return n, 0, 0 end
    local base, laps, rise, off = nil, nil, nil, 1e9
    for b = 2, 4 do
        local up = T.MimicProbeTravel["climb" .. b .. edge .. "up"]
        local each = up[LAP.BEGIN + LAP.LEN + 1] - up[LAP.BEGIN + 1]
        local k = math.floor((n - b) / each + 0.5)
        local d = math.abs(k * each - (n - b)) / (k + 1)
        if d < off then base, laps, rise, off = b, k, each, d end          -- the rest is shared out over the whole climb: a few percent
    end
    return base, laps, rise
end

-- The way up that wall, or down it: { kind, ax, ay = where it begins for the one who takes it, bx, by, z, to, dx, dy = towards the wall }.
-- crawl = { n = tiles behind the window it crawls over, top = how high }: it lands behind the last of them.
function P.crawlsIn(g, crawl)
    if crawl == nil then return g end
    g.crawl = { n = crawl.n, lift = math.max(0, crawl.top - T.MimicProbeCrawl.LOWEST) / 96 }
    g.bx, g.by = g.mx + g.dx * (crawl.n + 1), g.my + g.dy * (crawl.n + 1)
    return g
end
local function wallWay(rx, ry, tz, dx, dy, z0, edge, up)
    local fx, fy, ix, iy = rx + dx + 0.5, ry + dy + 0.5, -dx, -dy
    local base, laps, rise = P.laps(tz - z0, edge)
    local way = T.MimicProbeTravel["climb" .. base .. edge]
    local a, b = way[1] + 0.5, way[#way] + 0.5                      -- the arrays count from the wall, half a tile from the middle
    local g = { kind = "wall", edge = edge, rx = rx, ry = ry, n = tz - z0, dx = ix, dy = iy, mx = fx, my = fy, low = z0, high = tz, up = up, base = base, laps = laps, rise = rise }
    local ax, ay, bx, by = fx + ix * a, fy + iy * a, fx + ix * b, fy + iy * b
    if up then g.ax, g.ay, g.bx, g.by, g.z, g.to = ax, ay, bx, by, z0, tz else g.ax, g.ay, g.bx, g.by, g.z, g.to = bx, by, ax, ay, tz, z0 end
    return g
end

-- A ladder outside the edge (rx, ry, tz), as the wall above. The game's ladders say which side of their square is climbed to.
local SIDES = { ["0,1"] = "LADDER_N", ["0,-1"] = "LADDER_S", ["-1,0"] = "LADDER_E", ["1,0"] = "LADDER_W" }
local function ladderWay(cell, rx, ry, tz, dx, dy, up)
    if floored(cell:getGridSquare(rx + dx, ry + dy, tz)) then return nil end
    local z0 = nil
    for z = tz - 1, math.max(0, tz - P.ROOF.LADDER_FLOORS), -1 do
        local sq = cell:getGridSquare(rx + dx, ry + dy, z)
        local l = sq and sq:getLadder()
        if l == nil or not l:getProperties():has(IsoPropertyType[SIDES[dx .. "," .. dy]]) then break end
        if floored(sq) then if footing(sq) then z0 = z end break end
    end
    if z0 == nil then return nil end
    local ax, ay = rx + dx + 0.54, ry + dy + 0.6                    -- where the game puts whoever climbs one
    local way = T.MimicProbeLadderOff
    local bx, by = ax - dx * way[#way], ay - dy * way[#way]
    local g = { kind = "ladder", n = tz - z0, dx = -dx, dy = -dy, mx = ax, my = ay, low = z0, high = tz, up = up }
    g.line = dx ~= 0 and math.abs(rx + (dx > 0 and 1 or 0) - ax) or math.abs(ry + (dy > 0 and 1 or 0) - ay)
    if up then g.ax, g.ay, g.bx, g.by, g.z, g.to = ax, ay, bx, by, z0, tz else g.ax, g.ay, g.bx, g.by, g.z, g.to = bx, by, ax, ay, tz, z0 end
    return g
end

-- Stairs with their landing on that square.
local function stairWay(cell, x, y, tz, up)
    for i = 1, 2 do
        local dx, dy = i == 1 and 0 or -1, i == 1 and -1 or 0
        local top = cell:getGridSquare(x - dx, y - dy, tz - 1)
        if top ~= nil and ((i == 1 and top:HasStairTopNorth()) or (i == 2 and top:HasStairTopWest())) then
            for k = 2, 5 do
                local foot = cell:getGridSquare(x - dx * k, y - dy * k, tz - 1)
                if foot == nil then break end
                if not foot:HasStairs() then
                    if not foot:isFree(false) then break end
                    local g = { low = tz - 1, high = tz, n = 1, up = up }
                    local fx, fy = foot:getX() + 0.5, foot:getY() + 0.5
                    if up then g.ax, g.ay, g.bx, g.by, g.z, g.to = fx, fy, x + 0.5, y + 0.5, tz - 1, tz else g.ax, g.ay, g.bx, g.by, g.z, g.to = x + 0.5, y + 0.5, fx, fy, tz, tz - 1 end
                    return g
                end
            end
        end
    end
    return nil
end

-- How it gets from (x, y, z) to somebody at (tx, ty, tz) on another floor, a slice a frame: step() until it says true, then g = the next
-- flight for it (stairs first, then a ladder, then a wall) or nil. Everything the one higher up can walk to is looked at, from them down to
-- its own floor. ladders: a copy takes them, its true form climbs the wall. g.next: the flight after that one, or it would have to look all over
-- again on every floor of a tower; g.goal: the floor they all lead to.
-- can (what it goes through): the shortest way of all (owner, 2026-12-29, test BR3), counted in tiles: stairs, and up a wall straight to your
-- floor or in through a window there. The three best ones are then really looked for on its own floor, doors and what it has to break included.
-- CHANGE: a copy has to take its true form for a wall, so a ladder or stairs about as near come first.
P.SHORT = { FLOOR = 2.5, STAIRS = 4, CHANGE = 6, TRY = 3, SLICE = 40, MOST = 2000 }
function P.wayUp(cell, x, y, z, tx, ty, tz, ladders, can)
    local s = {}
    local all, behind, final = {}, 0, nil                        -- whole ways, tiles behind the flight looked at now, the last part of the choice
    local quick = can ~= nil and tz > z
    local gaps, flood = {}, nil                                  -- windows and edges that may be got to by leaps, what it can walk to
    local function whole(g, tiles, next)
        g.next, g.goal, g.tiles = next, tz, tiles
        all[#all + 1] = { g = g, tiles = tiles, score = tiles + T.dist(g.ax, g.ay, x, y) }
    end
    -- by leaps, if that can be shorter than the best of the others, or there is none: everywhere it can get to on its own floor first, then one window a frame
    local function byLeaps()
        if final.list == nil then
            final.list = {}
            for _, m in ipairs(gaps) do
                m.score = m.tiles + (m.tz - z) * P.SHORT.FLOOR + (ladders and P.SHORT.CHANGE or 0) + T.dist(m.rx + 0.5, m.ry + 0.5, x, y) / 2
                if final.best == nil or m.score < final.best then final.list[#final.list + 1] = m end
            end
            table.sort(final.list, function(a, b) return a.score < b.score end)
            final.ledge = 0
        end
        if #final.list == 0 then return true end
        if flood == nil then flood = P.search(cell, x, y, nil, nil, z, can, P.SHORT.MOST) end
        if not flood.over then flood.over = flood.step(P.SHORT.SLICE) return false end
        final.ledge = final.ledge + 1
        local m = final.list[final.ledge]
        if m == nil or final.ledge > P.LEAP.LEDGES or (final.best and m.score >= final.best) then return true end
        for _, g in ipairs(P.leapWays(cell, m, z)) do
            local known, there = flood.known[math.floor(g.ax) .. "," .. math.floor(g.ay)], nil
            local far = T.dist(g.ax, g.ay, x, y)
            if known then there = known.g / 2 elseif flood.cut and far > P.LEAP.FAR then there = 1.3 * far + 10 end
            if there then
                local tiles = m.tiles + g.n * P.SHORT.FLOOR + g.leaps * P.LEAP.TILES + (ladders and P.SHORT.CHANGE or 0) + there
                if final.best == nil or tiles < final.best then
                    final.best, final.g = tiles, g
                    g.next, g.goal, g.tiles = m.next, tz, tiles - there
                end
            end
        end
        return false
    end
    local function choose()
        final = final or { at = 1 }
        if final.direct then
            if not byLeaps() then return false end
            s.g, s.tiles = final.g or (all[1] and all[1].g) or s.fall, final.best
            return true
        end
        if #all == 0 then final.direct = true return false end
        if #all == 1 and #gaps == 0 then s.g, s.tiles = all[1].g, all[1].score return true end
        if final.sorted == nil then final.sorted = true table.sort(all, function(a, b) return a.score < b.score end) end
        local a = all[final.at]
        if a == nil or final.at > P.SHORT.TRY or (final.best and a.score >= final.best) then          -- the rest can't be shorter
            final.direct = true
            return false
        end
        final.look = final.look or P.search(cell, x, y, a.g.ax, a.g.ay, z, can, P.SHORT.MOST)
        if not final.look.step(P.SHORT.SLICE) then return false end
        if final.look.whole then
            local tiles = a.tiles + final.look.cost / 2
            if final.best == nil or tiles < final.best then final.best, final.g = tiles, a.g end
        end
        final.at, final.look = final.at + 1, nil
        return false
    end
    local up, level, gx, gy, goal, above = tz >= z, math.max(z, tz), tx, ty, tz, nil
    local seen, list, at, best = nil, nil, 1, nil
    local most = P.ROOF.MOST
    local function begin(px, py, l)
        level, at, best, most = l, 1, {}, P.ROOF.MOST
        local first = { math.floor(px), math.floor(py), 0 }
        seen, list = { [first[1] .. "," .. first[2]] = true }, { first }
    end
    local function offer(kind, g, cost, far)
        g.far, g.cost = far, cost or 0
        if quick and kind == "wall" and g.z == z then whole(g, behind + far + g.n * P.SHORT.FLOOR + g.cost + (ladders and P.SHORT.CHANGE or 0), above) end
        local hx, hy, lx, ly = g.bx, g.by, g.ax, g.ay                -- g goes the way it is taken: from a to b
        g.score = T.dist(lx, ly, x, y) + T.dist(hx, hy, gx, gy) + (cost or 0) + 8 * math.abs((up and g.z or g.to) - (up and z or tz))
        if best[kind] == nil or g.score < best[kind].score then best[kind] = g end
    end
    begin(up and tx or x, up and ty or y, level)
    s.step = function()
        if final then return choose() end
        local till = at + P.ROOF.SLICE
        while list[at] and at <= most and at < till do
            local a = list[at]
            at = at + 1
            if up and z == tz and a[1] == math.floor(x) and a[2] == math.floor(y) then return true end          -- it can walk there
            local g = stairWay(cell, a[1], a[2], level, up)
            if g then
                if best.stairs == nil then most = math.min(most, at + P.ROOF.MORE) end          -- the nearest ones come first
                offer("stairs", g, 0, a[3])
            end
            for i, d in ipairs(ROUND) do
                local nx, ny = a[1] + d[1], a[2] + d[2]
                -- a window with something low behind it, this the first free square after that
                if up and i <= 4 and T.MimicProbeCrawl ~= nil and P.crawlTop(cell:getGridSquare(nx, ny, level)) and footing(cell:getGridSquare(a[1], a[2], level)) then
                    local rx, ry, n, top = P.crawlRow(cell, a[1], a[2], level, d[1], d[2])
                    if rx then
                        local z0, edge, cost = P.ledge(cell, rx, ry, level, d[1], d[2], up, true)
                        local crawl = { n = n, top = top }
                        cost = (cost or 0) + 2 * n
                        if quick and level > z and edge == "window" then gaps[#gaps + 1] = { rx = rx, ry = ry, dx = d[1], dy = d[2], tz = level, edge = edge, tiles = behind + a[3] + cost, next = above, crawl = crawl } end
                        if z0 and edge == "window" then offer("wall", P.crawlsIn(wallWay(rx, ry, level, d[1], d[2], z0, edge, up), crawl), cost, a[3]) end
                    end
                end
                if not seen[nx .. "," .. ny] then
                    local free, more = P.canStep(cell, a[1] + 0.5, a[2] + 0.5, nx + 0.5, ny + 0.5, level, true), i <= 4 and 1 or 1.5
                    if not free and i <= 4 then
                        local kind = P.crossing(cell, a[1], a[2], nx, ny, level)
                        free = OVER[kind or ""] == true
                        if free then more = more + P.PASS_COST[kind] / 2 end
                        if not free then
                            local l = ladders and ladderWay(cell, a[1], a[2], level, d[1], d[2], up)
                            if l then offer("ladder", l, 0, a[3]) end
                            local z0, edge, cost = P.ledge(cell, a[1], a[2], level, d[1], d[2], up)
                            if quick and level > z and edge and (z0 == nil or edge == "window") then gaps[#gaps + 1] = { rx = a[1], ry = a[2], dx = d[1], dy = d[2], tz = level, edge = edge, tiles = behind + a[3] + cost, next = above } end
                            if z0 then offer("wall", wallWay(a[1], a[2], level, d[1], d[2], z0, edge, up), cost, a[3]) end
                        end
                    end
                    if free then
                        seen[nx .. "," .. ny] = true
                        list[#list + 1] = { nx, ny, a[3] + more }
                    end
                end
            end
        end
        if list[at] and at <= most then return false end
        local g = best.stairs or best.ladder or best.wall
        if quick and g ~= nil and g == best.wall and #all > 0 then return choose() end          -- no stairs from here
        if quick and g ~= nil then
            behind = behind + g.far + g.cost + (g.kind and g.n * P.SHORT.FLOOR or P.SHORT.STAIRS)
            if g.z == z and g ~= best.wall then whole(g, behind, above) end
        end
        s.cut = s.cut or (g == nil and list[at] ~= nil)
        if g and up then g.next, g.goal, above = above, goal, g end
        if (#all > 0 or #gaps > 0 and (g == nil or g.z == z)) and (g == nil or g.z <= z) then s.fall = g return choose() end
        if g == nil or not up or g.z == z then s.g = g return true end
        -- not down to its own floor yet: on from the foot of that one; below it: it has to get down first
        gx, gy = g.ax, g.ay
        if g.z < z then up, tz = false, g.z begin(x, y, z) else begin(gx, gy, g.z) end
        return false
    end
    return s
end

function P.along(t, f)
    local at = math.max(0, math.min(1, f)) * (#t - 1)
    local i = math.min(#t - 1, math.floor(at) + 1)
    return t[i] + (t[i + 1] - t[i]) * (at - i + 1)
end
-- So many ms into the climb: where it is, how high, the clip and since when it shows; k = nil: it has arrived. Outside the wall it stays just
-- below the floor up there, or the game would take it for standing on the square under the roof. Also since when the clip shows and which round of
-- its middle this is: every round the clip has to go back.
-- From hanging on the frame of a window over what stands behind it, ms since then (the clips: tools/mimic_crawl.js).
local function onCrawl(g, ms)
    local c, tail, n, lift = T.MimicProbeCrawl, g.side or "", g.crawl.n, g.crawl.lift
    local IN, OVER, DOWN = P.moveMs("mv_climbcrawl_in"), P.moveMs("mv_climbcrawl_over"), P.moveMs("mv_climbcrawl_down")
    local past, h, k, since, lap = nil, nil, "in", 0, 0
    local last = IN + (n - 1) * OVER
    if ms < IN then
        past = P.along(c.crawlin, ms / IN)
        h = past < 0 and math.min(g.high - 0.001, g.high + P.along(c.rise, ms / IN)) or g.high + lift * P.along(c.liftin, ms / IN)
    elseif ms < last then
        lap = math.floor((ms - IN) / OVER)
        since = IN + lap * OVER
        past, h, k = lap + P.along(c.crawlover, (ms - since) / OVER), g.high + lift, "over"
    elseif ms < last + DOWN then
        since = last
        past, h, k = n - 1 + P.along(c.crawldown, (ms - last) / DOWN), g.high + lift * P.along(c.liftdown, (ms - last) / DOWN), "down"
    else return g.bx, g.by, g.to, nil end
    return g.mx + g.dx * (past + 0.5), g.my + g.dy * (past + 0.5), h, "mv_climbcrawl_" .. k .. tail, g.swing + since, lap
end
-- all = when the climb would be over: from when on it hangs on the window's frame, and when it hits the glass.
function P.atWindow(g, all, frame)
    if g.edge ~= "window" or g.swing ~= nil then return end
    g.swing = all - T.MimicProbeWindow.SWING * frame
    g.hit = g.swing + (g.crawl and T.MimicProbeCrawl.HIT or T.MimicProbeWindow.HIT) * frame
end
function P.onWall(g, ms)
    if g.crawl and g.swing and ms >= g.swing then return onCrawl(g, ms - g.swing) end
    if g.parts then return P.onLeaps(g, ms) end
    local k = "mv_climb" .. (g.up and "up_" or "down_") .. g.base .. "_" .. g.edge
    local one, name = P.moveMs(k), "climb" .. g.base .. g.edge
    local frames = #T.MimicProbeTravel[name] - 1
    local frame = one / frames
    local all = one + g.laps * LAP.LEN * frame
    if ms >= all then return g.bx, g.by, g.to, nil end
    P.atWindow(g, all, frame)
    local at = (g.up and ms or all - ms) / frame                    -- frames from the foot of the wall
    local lap = math.max(0, math.min(g.laps, math.floor((at - LAP.BEGIN) / LAP.LEN)))
    local own = at - lap * LAP.LEN                                  -- the frame of the clip
    local f = own / frames
    local past = P.travel(name, f)
    local rest = g.n - g.base - g.laps * g.rise
    local h = P.travel(name .. "up", f) + lap * g.rise + rest * math.max(0, math.min(1, (at - LAP.BEGIN) / (LAP.LEN * (g.laps + 1))))
    h = past >= 0 and g.high or math.min(g.high - 0.001, g.low + h)
    return g.mx + g.dx * (past + 0.5), g.my + g.dy * (past + 0.5), h, k, ms - (g.up and own or frames - own) * frame, lap
end
function P.onLadder(g, ms)
    local on, off, rungs = P.moveMs("ladder_on"), P.moveMs("ladder_off"), (g.n - P.ROOF.OFF) / P.ROOF.RUNG * 1000
    local all, name = on + rungs + off, g.up and "ladder_" or "ladder_down_"
    if ms >= all then return g.bx, g.by, g.to, nil end
    local t = g.up and ms or all - ms
    if t < on then return g.mx, g.my, g.low, name .. "on", g.up and 0 or off + rungs end
    if t < on + rungs then return g.mx, g.my, g.low + (t - on) / 1000 * P.ROOF.RUNG, name .. "up", g.up and on or off end
    local way, f = T.MimicProbeLadderOff, (t - on - rungs) / off
    if g.cross == nil then for i = 1, #way do if way[i] >= g.line then g.cross = (i - 1) / (#way - 1) break end end end
    local past = P.along(way, f)
    local h = past >= g.line and g.high or math.min(g.high - 0.001, g.high - P.ROOF.OFF + P.ROOF.OFF * math.min(1, f / g.cross))
    return g.mx + g.dx * past, g.my + g.dy * past, h, name .. "off", g.up and on + rungs or 0
end

-- One frame of it. w = { g, at = ms so far, x0, y0 = where it stood }; it goes from there onto its line within a quarter second. Returns also
-- how far into its clip it is when that has to begin anew (the game held it for a moment), and the number that says so.
-- At a window it hangs on the frame and kicks as long as there are boards, then goes in through the glass. strike(): its feet hit it.
local function kicking(w, ms, strike)
    local g = w.g
    if g.swing == nil then P.onWall(g, 0) end
    local one = P.moveMs("mv_climbkick")
    local function boards() local _, win = P.windowAt(getCell(), g.rx, g.ry, g.rx - g.dx, g.ry - g.dy, g.high) return win ~= nil and win:isBarricaded() end
    if w.kick == nil then
        if w.done or w.at < g.swing then return false end
        w.done = true
        if one == 0 or not boards() then return false end
        w.kick, w.at, w.n = 0, g.swing, (w.n or 0) + 1
        P.log("boards on the window: it kicks them in")
    else w.kick = w.kick + ms end
    if not w.struck and w.kick >= one * T.MimicProbeWindow.HIT / T.MimicProbeWindow.KICK then w.struck = true strike() end
    if w.kick >= one then
        w.struck = nil
        if boards() then w.kick, w.n = w.kick - one, (w.n or 0) + 1
        else w.kick, w.at, w.anew, w.n = nil, g.swing, true, (w.n or 0) + 1 return false end
    end
    return true
end
function P.onAir(w, now, ms, strike)
    local g = w.g
    if w.last and now - w.last > ms + 50 then w.n = (w.n or 0) + 1 w.anew = true end
    w.last = now
    if w.kick == nil then w.at = w.at + ms end
    if g.edge == "window" and strike then
        if kicking(w, ms, strike) then
            local x, y, h = P.onWall(g, g.swing)
            local held = w.anew
            w.k, w.anew = "mv_climbkick", nil
            return x, y, h, w.k, held and math.floor(w.kick) or nil, w.n
        end
        if not w.broke and w.at >= g.hit then w.broke = true strike() end
    end
    local x, y, h, k, since, lap = (g.kind == "ladder" and P.onLadder or P.onWall)(g, w.at)
    if lap ~= w.lap then w.lap = lap if k == w.k then w.n = (w.n or 0) + 1 w.anew = true end end
    if k ~= w.k and not (w.k == "mv_climbkick" and k) then
        w.k, w.anew, w.skip = k, nil, nil
        if k and g.parts and w.at - since > 50 then w.skip, w.n = math.floor(w.at - since), (w.n or 0) + 1 end          -- after its leaps on in the middle of the climb
    elseif w.anew then w.k, w.skip, w.anew = k, math.floor(w.at - since), nil end
    local e = k and math.max(0, 1 - w.at / 250) or 0
    return x + (w.x0 - g.ax) * e, y + (w.y0 - g.ay) * e, h, k, w.skip, w.n
end
-- Is it on a wall or a ladder with that animation? Every game that shows it has to keep the game from letting it fall then.
function P.inAir(k) return k ~= nil and (string.sub(k, 1, 8) == "mv_climb" or string.sub(k, 1, 7) == "ladder_") end
