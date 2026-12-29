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
local function floored(sq) return sq ~= nil and sq:TreatAsSolidFloor() end
local function footing(sq) return sq:isFree(false) and not sq:HasStairs() and not sq:isVehicleIntersecting() end

-- Can the wall below the edge of the square (rx, ry, tz) towards (dx, dy) be climbed? Returns the floor it begins on, what is on the edge
-- ("flat", "low", "tall") and how bad it is.
function P.ledge(cell, rx, ry, tz, dx, dy)
    local r, o = cell:getGridSquare(rx, ry, tz), cell:getGridSquare(rx + dx, ry + dy, tz)
    if r == nil or floored(o) then return nil end
    local north, mine = dx == 0, dx < 0 or dy < 0          -- a wall belongs to the square south or east of it
    local function at(z) return mine and cell:getGridSquare(rx, ry, z) or not mine and cell:getGridSquare(rx + dx, ry + dy, z) or nil end
    local w = at(tz)
    local edge = onEdge(w, north)
    if edge == nil then edge = "flat"
    elseif edge == "door" then return nil
    elseif edge == "wall" then          -- the game's rule for a tall fence: a wall outdoors with nothing above it (P.fence)
        if r:getBuilding() ~= nil or (o ~= nil and o:getBuilding() ~= nil) or w:has(IsoFlagType.CantClimb) or onEdge(at(tz + 1), north) ~= nil then return nil end
        edge = "tall"
    end
    local cost = 0
    for z = tz - 1, math.max(0, tz - P.ROOF.FLOORS), -1 do
        local on = onEdge(at(z), north)
        if on == "door" then cost = cost + 10
        elseif on ~= "wall" then
            if z < tz - 1 then return nil end
            cost = cost + 6                                -- a porch: nothing to hold on to for one floor at most
        end
        local below = cell:getGridSquare(rx + dx, ry + dy, z)
        if floored(below) then
            if not footing(below) then return nil end
            return z, edge, cost
        end
    end
    return nil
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
local function wallWay(rx, ry, tz, dx, dy, z0, edge, up)
    local fx, fy, ix, iy = rx + dx + 0.5, ry + dy + 0.5, -dx, -dy
    local base, laps, rise = P.laps(tz - z0, edge)
    local way = T.MimicProbeTravel["climb" .. base .. edge]
    local a, b = way[1] + 0.5, way[#way] + 0.5                      -- the arrays count from the wall, half a tile from the middle
    local g = { kind = "wall", edge = edge, n = tz - z0, dx = ix, dy = iy, mx = fx, my = fy, low = z0, high = tz, up = up, base = base, laps = laps, rise = rise }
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
function P.wayUp(cell, x, y, z, tx, ty, tz, ladders)
    local s = {}
    local up, level, gx, gy, goal, above = tz >= z, math.max(z, tz), tx, ty, tz, nil
    local seen, list, at, best = nil, nil, 1, nil
    local most = P.ROOF.MOST
    local function begin(px, py, l)
        level, at, best, most = l, 1, {}, P.ROOF.MOST
        local first = { math.floor(px), math.floor(py) }
        seen, list = { [first[1] .. "," .. first[2]] = true }, { first }
    end
    local function offer(kind, g, cost)
        local hx, hy, lx, ly = g.bx, g.by, g.ax, g.ay                -- g goes the way it is taken: from a to b
        g.score = T.dist(lx, ly, x, y) + T.dist(hx, hy, gx, gy) + (cost or 0) + 8 * math.abs((up and g.z or g.to) - (up and z or tz))
        if best[kind] == nil or g.score < best[kind].score then best[kind] = g end
    end
    begin(up and tx or x, up and ty or y, level)
    s.step = function()
        local till = at + P.ROOF.SLICE
        while list[at] and at <= most and at < till do
            local a = list[at]
            at = at + 1
            if up and z == tz and a[1] == math.floor(x) and a[2] == math.floor(y) then return true end          -- it can walk there
            local g = stairWay(cell, a[1], a[2], level, up)
            if g then
                if best.stairs == nil then most = math.min(most, at + P.ROOF.MORE) end          -- the nearest ones come first
                offer("stairs", g)
            end
            for i, d in ipairs(ROUND) do
                local nx, ny = a[1] + d[1], a[2] + d[2]
                if not seen[nx .. "," .. ny] then
                    local free = P.canStep(cell, a[1] + 0.5, a[2] + 0.5, nx + 0.5, ny + 0.5, level, true)
                    if not free and i <= 4 then
                        free = OVER[P.crossing(cell, a[1], a[2], nx, ny, level) or ""] == true
                        if not free then
                            local l = ladders and ladderWay(cell, a[1], a[2], level, d[1], d[2], up)
                            if l then offer("ladder", l) end
                            local z0, edge, cost = P.ledge(cell, a[1], a[2], level, d[1], d[2])
                            if z0 then offer("wall", wallWay(a[1], a[2], level, d[1], d[2], z0, edge, up), cost) end
                        end
                    end
                    if free then
                        seen[nx .. "," .. ny] = true
                        list[#list + 1] = { nx, ny }
                    end
                end
            end
        end
        if list[at] and at <= most then return false end
        local g = best.stairs or best.ladder or best.wall
        s.cut = s.cut or (g == nil and list[at] ~= nil)
        if g and up then g.next, g.goal, above = above, goal, g end
        if g == nil or not up or g.z == z then s.g = g return true end
        -- not down to its own floor yet: on from the foot of that one; below it: it has to get down first
        gx, gy = g.ax, g.ay
        if g.z < z then up, tz = false, g.z begin(x, y, z) else begin(gx, gy, g.z) end
        return false
    end
    return s
end

local function along(t, f)
    local at = math.max(0, math.min(1, f)) * (#t - 1)
    local i = math.min(#t - 1, math.floor(at) + 1)
    return t[i] + (t[i + 1] - t[i]) * (at - i + 1)
end
-- So many ms into the climb: where it is, how high, the clip and since when it shows; k = nil: it has arrived. Outside the wall it stays just
-- below the floor up there, or the game would take it for standing on the square under the roof. Also since when the clip shows and which round of
-- its middle this is: every round the clip has to go back.
function P.onWall(g, ms)
    local k = "mv_climb" .. (g.up and "up_" or "down_") .. g.base .. "_" .. g.edge
    local one, name = P.moveMs(k), "climb" .. g.base .. g.edge
    local frames = #T.MimicProbeTravel[name] - 1
    local frame = one / frames
    local all = one + g.laps * LAP.LEN * frame
    if ms >= all then return g.bx, g.by, g.to, nil end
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
    local past = along(way, f)
    local h = past >= g.line and g.high or math.min(g.high - 0.001, g.high - P.ROOF.OFF + P.ROOF.OFF * math.min(1, f / g.cross))
    return g.mx + g.dx * past, g.my + g.dy * past, h, name .. "off", g.up and on + rungs or 0
end

-- One frame of it. w = { g, at = ms so far, x0, y0 = where it stood }; it goes from there onto its line within a quarter second. Returns also
-- how far into its clip it is when that has to begin anew (the game held it for a moment), and the number that says so.
function P.onAir(w, now, ms)
    local g = w.g
    if w.last and now - w.last > ms + 50 then w.n = (w.n or 0) + 1 w.anew = true end
    w.last, w.at = now, w.at + ms
    local x, y, h, k, since, lap = (g.kind == "ladder" and P.onLadder or P.onWall)(g, w.at)
    if lap ~= w.lap then w.lap = lap if k == w.k then w.n = (w.n or 0) + 1 w.anew = true end end
    if k ~= w.k then w.k, w.anew, w.skip = k, nil, nil elseif w.anew then w.skip, w.anew = math.floor(w.at - since), nil end
    local e = k and math.max(0, 1 - w.at / 250) or 0
    return x + (w.x0 - g.ax) * e, y + (w.y0 - g.ay) * e, h, k, w.skip, w.n
end
-- Is it on a wall or a ladder with that animation? Every game that shows it has to keep the game from letting it fall then.
function P.inAir(k) return k ~= nil and (string.sub(k, 1, 8) == "mv_climb" or string.sub(k, 1, 7) == "ladder_") end
