-- FMG Things in the Dark: MIMIC RISK TEST (RM-28), shared part of the leaps along a wall. TEST CODE, remove before an upload.
-- The wall under the window can't be climbed from the ground: nothing to stand on, no way there, or the lowest floor is open. It goes up another
-- piece of wall it can get to and leaps across, 2 tiles at a time, level or up, also onto a wall up to 3 tiles nearer or farther back; where only
-- the lowest floor is open it jumps up past that (owner, 2026-12-29).
local T = FMGThingsInTheDark
local P = T.MimicProbe

-- MOVES = leaps in one way, BACK = tiles from one wall to the other, FLOORS = the highest window, TILES = what a leap counts when ways are
-- compared, LEDGES = windows looked at in one search, STARTS = pieces of wall to begin on for each, FAR = no way known yet, but this far off
P.LEAP = { MOVES = 5, BACK = 3, FLOORS = 32, TILES = 3, LEDGES = 24, STARTS = 6, FAR = 20 }
local LOW, HIGH = 0.3, 0.45          -- its feet below and its hands above its hips, in floors
local FENCE = 0.75                   -- floors: with its hips this high it is over a fence on the ground

local function floored(sq) return sq ~= nil and sq:TreatAsSolidFloor() end

-- t = { rx, ry, dx, dy, tz, edge }: the square indoors, the side of its window (or roof edge) and the floor. All ways there from floor z that need
-- a leap or a jump, the ones with the fewest leaps first. Places on the wall: c = tiles to its left of the window, s = tiles farther out,
-- j = rounds of the climb up from where it lands on the wall.
function P.leapWays(cell, t, z)
    local over, n, window = T.MimicProbeOver, t.tz - z, t.edge == "window"
    local base = window and 1 or 2
    if over == nil or n <= base or n > P.LEAP.FLOORS then
        if over == nil or n ~= 1 or not window then return {} end
    end
    local rounds = math.floor((n - base) / over.UNIT + 0.5)
    local unit = rounds > 0 and (n - base) / rounds or 0
    local dx, dy, north = t.dx, t.dy, t.dx == 0
    local mine = dx < 0 or dy < 0                                  -- a wall belongs to the square south or east of it
    local lx, ly = -dy, dx                                         -- its left, face to the wall
    local walls = {}
    local function out(c, s, f) return cell:getGridSquare(t.rx + dx * (s + 1) + lx * c, t.ry + dy * (s + 1) + ly * c, z + f) end
    local function wall(c, s, f)
        local key = c .. "," .. s .. "," .. f
        if walls[key] == nil then
            local sq = mine and cell:getGridSquare(t.rx + dx * s + lx * c, t.ry + dy * s + ly * c, z + f) or not mine and out(c, s, f) or nil
            walls[key] = P.wallEdge(sq, north) or "none"
            if f > 0 and floored(out(c, s, f)) then walls[key] = "floor" end          -- a balcony, a roof before it
        end
        return walls[key]
    end
    local function hips(j) return 0.514 + unit * j end
    local function solid(c, s, from, to)
        for f = math.max(0, math.floor(from)), math.min(n - 1, math.floor(to)) do if wall(c, s, f) ~= "wall" then return false end end
        return true
    end
    local function holds(c, s, j) return solid(c, s, hips(j) - LOW, hips(j) + HIGH) end
    -- where it can begin: something to stand on, wall all the way up; or the lowest floor open. Returns false, "climb" or "jump"
    local function foot(c, s, j)
        local sq = out(c, s, 0)
        if not floored(sq) or not P.footing(sq) or not solid(c, s, 1, math.max(1, hips(j) + HIGH)) then return false end
        if wall(c, s, 0) == "wall" then return "climb" end
        return j >= 1 and n > 1 and "jump" or false
    end
    -- from one place to the other: nothing sticks out of the wall in between. Along the wall that is farther out, then in (or first out)
    local function clear(c1, s1, c2, s2, h)
        local step, line = c2 > c1 and 1 or -1, { { c1, s1 } }
        if s1 < s2 then for s = s1 + 1, s2 do line[#line + 1] = { c1, s } end end
        for c = c1 + step, c2, step do line[#line + 1] = { c, math.max(s1, s2) } end
        if s1 > s2 then for s = s1 - 1, s2, -1 do line[#line + 1] = { c2, s } end end
        for f = math.max(0, math.floor(h - LOW)), math.floor(h + HIGH) do
            for i = 2, #line do
                local a, b = line[i - 1], line[i]
                local ax, ay = t.rx + dx * (a[2] + 1) + lx * a[1], t.ry + dy * (a[2] + 1) + ly * a[1]
                local bx, by = t.rx + dx * (b[2] + 1) + lx * b[1], t.ry + dy * (b[2] + 1) + ly * b[1]
                local edge = P.wallEdge(cell:getGridSquare(math.max(ax, bx), math.max(ay, by), z + f), ax == bx)
                if edge ~= nil and not (f == 0 and h >= FENCE and (edge == "low" or edge == "tall")) then return false end
                if f > 0 and floored(out(b[1], b[2], f)) then return false end
            end
        end
        return true
    end

    local found = {}
    local function begin(node, how, dir)
        local moves, at = {}, node
        while at.next do moves[#moves + 1] = { dc = at.next.c - at.c, ds = at.next.s - at.s, up = at.next.j > at.j } at = at.next end
        local g = { kind = "wall", edge = t.edge, rx = t.rx, ry = t.ry, n = n, dx = -dx, dy = -dy, mx = t.rx + dx + 0.5, my = t.ry + dy + 0.5, low = z, high = t.tz, up = true, z = z, to = t.tz,
            base = base, laps = 0, rise = 0, lx = lx, ly = ly, leaps = #moves, jump = how == "jump" and unit or nil, side = dir < 0 and "_r" or "" }
        P.leapParts(g, node, moves, node.j - (how == "jump" and 1 or 0), rounds - at.j, unit)
        found[#found + 1] = g
    end
    local least = 0                                                -- the lowest it can hang on the window's own piece of wall: it gets there about then
    while least <= rounds and not solid(0, 0, hips(least) - LOW, n - 1) do least = least + 1 end
    for _, more in ipairs({ 2, 1, 3, 0 }) do
        local last = least + more                                  -- how high up it is when it gets there
        if #found >= P.LEAP.STARTS then break end
        if last <= rounds then
            if foot(0, 0, last) == "jump" then begin({ c = 0, s = 0, j = last }, "jump", 1) end
            local dir = window and 1 or nil
            while dir do
                local list, seen, at = { { c = 0, s = 0, j = last, moves = 0 } }, {}, 1
                while list[at] and #found < P.LEAP.STARTS do
                    local b = list[at]
                    at = at + 1
                    if b.moves > 0 then
                        local how = foot(b.c, b.s, b.j)
                        if how then begin(b, how, dir) end
                    end
                    local function try(c, s, j)
                        local key = c .. "," .. s .. "," .. j
                        if j < 0 or seen[key] or not holds(c, s, j) then return end
                        if not clear(c, s, b.c, b.s, hips(j)) or (j ~= b.j and not clear(c, s, b.c, b.s, hips(b.j))) then return end
                        seen[key] = true
                        list[#list + 1] = { c = c, s = s, j = j, moves = b.moves + 1, next = b, odd = b.odd or c % 2 ~= 0 }
                    end
                    if b.moves < P.LEAP.MOVES then
                        for i = 0, 2 * P.LEAP.BACK do
                            local ds = math.floor((i + 1) / 2) * (i % 2 == 0 and -1 or 1)
                            try(b.c - 2 * dir, b.s + ds, b.j - 1)
                            try(b.c - 2 * dir, b.s + ds, b.j)
                        end
                        if not b.odd then try(b.c - dir, b.s, b.j) end          -- one tile left over: it climbs that far sideways
                    end
                end
                dir = dir == 1 and -1 or nil
            end
        end
    end
    return found
end

-- What comes between the beginning and the end of that climb, frame by frame, and where it begins and ends.
function P.leapParts(g, node, moves, before, after, unit)
    local over = T.MimicProbeOver
    local way = T.MimicProbeTravel["climb" .. g.base .. g.edge]
    local h = over.HIPS + (g.jump or 0)
    g.parts, g.c, g.s, g.frames = {}, node.c, node.s, #way - 1
    local c, s, total = node.c, node.s, 0
    local function add(k, table, dh, dc, ds)
        g.parts[#g.parts + 1] = { k = "mv_climb" .. k .. g.side, prog = table, from = total, len = #table - 1, h = h, dh = dh, c = c, dc = dc, s = s, ds = ds }
        total, h, c, s = total + #table - 1, h + dh, c + dc, s + ds
    end
    for _ = 1, before do add("round", over.round, unit, 0, 0) end
    for _, m in ipairs(moves) do
        if math.abs(m.dc) == 1 then add("side", over.round, 0, m.dc, 0) else add("leap" .. (m.up and "up" or ""), over.leap, m.up and unit or 0, m.dc, m.ds) end
    end
    for _ = 1, after do add("round", over.round, unit, 0, 0) end
    g.more, g.k = total, "mv_climbup_" .. g.base .. "_" .. g.edge .. g.side
    local a, b = way[1] + 0.5, way[#way] + 0.5
    g.ax, g.ay = g.mx + g.lx * node.c - g.dx * node.s + g.dx * a, g.my + g.ly * node.c - g.dy * node.s + g.dy * a
    g.bx, g.by = g.mx + g.dx * b, g.my + g.dy * b
end

local function soft(f) f = math.max(0, math.min(1, f)) return f * f * (3 - 2 * f) end
-- P.onWall for such a way: where it is so many ms into it, how high, the clip, since when that shows and which part it is.
function P.onLeaps(g, ms)
    local over, name = T.MimicProbeOver, "climb" .. g.base .. g.edge
    local frame = P.moveMs(g.k) / g.frames
    local all = (g.frames + g.more) * frame
    if g.edge == "window" and g.swing == nil then g.swing, g.hit = all - T.MimicProbeWindow.SWING * frame, all - (T.MimicProbeWindow.SWING - T.MimicProbeWindow.HIT) * frame end
    if ms >= all then return g.bx, g.by, g.to, nil end
    local at = ms / frame
    local c, s, past, h, k, since, part = g.c, g.s, nil, nil, g.k, 0, 0
    if at < over.SPLICE or at >= over.SPLICE + g.more then
        local own = at
        if at >= over.SPLICE then
            own, c, s, since, part = at - g.more, 0, 0, g.more * frame, #g.parts + 1
            h = g.n - g.base
        else h = g.jump and g.jump * soft((at - 8) / (over.SPLICE - 8)) or 0 end
        past, h = P.travel(name, own / g.frames), h + P.travel(name .. "up", own / g.frames)
    else
        for i, p in ipairs(g.parts) do
            local own = at - over.SPLICE - p.from
            if own < p.len then
                local f = P.along(p.prog, own / p.len)
                -- in towards a wall farther back once it is past the corner, out before it gets to one
                c, s, h = p.c + p.dc * f, p.s + p.ds * soft(p.ds < 0 and (own - 16.5) / 5.5 or (own - 12) / 5.5), p.h + p.dh * f
                past, k, since, part = over.WAY, p.k, (over.SPLICE + p.from) * frame, i
                break
            end
        end
    end
    h = past >= 0 and g.high or math.min(g.high - 0.001, g.low + h)
    return g.mx + g.lx * c - g.dx * s + g.dx * (past + 0.5), g.my + g.ly * c - g.dy * s + g.dy * (past + 0.5), h, k, since, part
end
