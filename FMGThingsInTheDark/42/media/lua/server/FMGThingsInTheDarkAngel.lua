-- FMG Things in the Dark: the Weeping Angel brain (server side; also runs in single player).
-- States: dormant (gravestone whole) -> countdown (seen once, 30 s) -> out (separated, hunting) -> home again.
-- While out players only ever see a statue tile; while nobody sees it the server moves it along a route it works out
-- itself (no zombie), and the statue stays where it was last seen until someone faces it or its moving spot again. It
-- passes through a wall or floor only when no route gets it closer. Where its area isn't loaded it moves "on paper".
if isClient() then return end

local T = FMGThingsInTheDark
T.Server = T.Server or {}
local S = T.Server
local A = {}
S.Angel = A
local CFG = T.Angel

A.run = {}                  -- runtime per angel id (not saved): seen, form, moving spot and route, piece, cue counters
A.SEEN_MS = 1200            -- a "seen" report counts this long
A.UNSEEN_TO_MOVE_MS = 400   -- nobody sees it this long before it moves
-- Owner, 2026-12-19: while out, it hunts the closest player who counts within the DeactivateTiles setting (default
-- 200). Nobody within that range: it waits as a statue where it is and goes home (gravestone whole) only after
-- ReturnDays in-game days alone (owner, 2026-12-20, RM-12).
-- Owner, 2026-12-20 (hosted test PW1/PW2, replaces the invisible walker zombie of 2026-12-19): the server works out the
-- route itself, square by square, and moves the Angel along it at WalkSpeed / SprintSpeed. On a hosted or dedicated
-- server the game hands every zombie near a player to that player's game to run (NetworkZombieManager.updateAuth), so
-- the server's walker never took a step and its pass-through jumps snapped back. Doors (open or closed) let it
-- through; walls, windows, fences, hedges and furniture block it. When no route gets it any closer it passes through.
A.PATH_BOX = 60             -- the route search looks at most this far from where it stands (square distance)
-- Test PW10 (hosted, 0.4.0): 39 of 44 searches took under 50 ms, but the 5 that hit a 3000-square cap (goal out of
-- reach) took 0.3-0.7 s each, a server hitch. 800 squares kept a search to 0.1-0.36 s, still a hitch (batch 7, RM-15), so
-- since 0.5.2 a search is spread over several ticks: all searches together get SEARCH_MS per tick.
A.PATH_MAX_NODES = 800      -- and at most this many squares; then it heads for the reachable square nearest its goal
A.SEARCH_MS = 10            -- per server tick (about 10 a second)
A.SEARCH_MS_SP = 3          -- per frame in single player
A.SEARCH_AHEAD_S = 1        -- a new route starts from the tile it reaches this many seconds on, so it walks on meanwhile
A.SEARCH_LATE_MS = 2000     -- a search waiting longer than this (a slow or busy server): twice the time per tick,
A.SEARCH_GIVE_UP_MS = 3500  -- and after this it makes do with the best way found so far (once it looked at 300 squares)
A.GRID_MS = 4000            -- which steps are open is remembered this long, for all searches together
A.PATH_REFRESH_MS = 3000    -- a fresh route this often while it moves (twice as long after one that fell short)
A.PATH_MIN_MS = 1000        -- and when its goal moved, at most once a second
A.GOAL_MOVED_TILES = 1.5    -- its goal moved this far (or a fifth of the way to it, if more) from the route's end
A.CLIP_PAUSE_MS = 1500      -- after passing through, this long before it may pass through again
A.CLIP_TILES = { 2.0, 1.5, 1.0 }   -- tried in this order along the line to its target
A.CLIP_FAR_TILES = { 4.0, 3.0 }     -- tried first when it was stuck again right after passing through
A.DROP_RING = 6                     -- stuck on another floor than its target: comes out on a free square this close, on their floor
A.CLIP_RING = 3                     -- nothing free on the line: any free square this close that is nearer its goal
-- The game loads 13 to 19 chunks of 8 tiles around each player, by screen size (IsoChunkMap.CalcChunkWidth): at
-- least 48 tiles out in each direction. Beyond 44 (square distance) from every player who counts its squares may not
-- be loaded, so the route search can't see them: there it moves "on paper" (straight line, TrackSpeed).
A.LOADED_TILES = 44
-- Owner, 2026-12-20: once a mirror traps it, it stays trapped facing the mirror until someone takes the mirror away or a
-- set number of in-game days has passed (sandbox TrapDays, 1 to 7; 0 = never). Once free it can be trapped again
-- (owner, 2026-12-20: otherwise a player could never escape it); it only ignores the mirror that held it for
-- A.FREED_HOURS, so it can leave that mirror's line instead of being caught by it again at once.
A.FREED_HOURS = 1
local function holdHours(option)
    local days = tonumber(T.cfg(option)) or 1
    if days <= 0 then return nil end
    return days * 24
end
-- Owner, 2026-12-25 (RM-17): two Angels in menacing or reach poses hold each other when one has the other in front of it, up to 1
-- tile off to either side, on the same floor with no wall between: right in front of it (1 tile ahead) the other may face
-- any way but the same way; 2 to PAIR_TILES ahead the other must face back. They keep the way they face (sandbox AngelTrap) for AngelTrapDays in-game days (0 = never free). Then
-- they ignore each other for A.FREED_HOURS.
A.PAIR_TILES = 5
A.PAIR_SIDE = 1             -- how far off the straight line the other may stand
A.LAND_TILES = 38           -- tracking out of range lands only this close, so it doesn't flip at the edge (test 2026-12-20)
A.GRAB_TILES = 1.2
-- Owner, 2026-12-19: at a staircase it doesn't climb step by step; from the foot it goes straight to the landing at the
-- top, and from the top straight to the foot (one flight at a time, toward its target's floor).
A.STAIRS_PAUSE_MS = 1500    -- after one flight, wait this long before the next
A.STAIRS_SCAN_TILES = 25    -- with its target on another floor it heads for the best staircase this close
A.STAIRS_GOAL_MS = 3000     -- how long a chosen staircase is kept before looking again
A.CUE_TILES = 60
-- Owner, 2026-12-25 (RM-14): no two Angels ever share a tile, and each takes its own path where there is room.
A.SPREAD_ROUTE = 0.5        -- extra route cost of a tile on another Angel's route (only its next SPREAD_AHEAD tiles)
A.SPREAD_AHEAD = 10
A.SPREAD_HERE = 2           -- extra route cost of a tile another moving Angel is on
A.BLOCKED_SEARCH_MS = 1000  -- held up by another Angel this long: look for a way round it
A.BLOCKED_CLIP_MS = 2000    -- and this long: pass through to a free tile beyond it
A.WAKE_HUSH_MS = 3000       -- one scream per player, however many Angels wake at about the same time
local P = T.Timing

S.editing = S.editing or 0

-- Our own object changes must not look like a player picking up or placing a gravestone.
local function edit(what, fn)
    S.editing = S.editing + 1
    local ok, err = pcall(fn)
    S.editing = S.editing - 1
    if not ok then T.log("edit failed (" .. what .. "): " .. tostring(err)) end
    return ok
end

local function square(x, y, z)
    local cell = getCell()
    return cell and cell:getGridSquare(x, y, z) or nil
end

local function findObject(sq, pred)
    if sq == nil then return nil end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local obj = objects:get(i)
        if pred(obj) then return obj end
    end
    return nil
end

-- IsoObject.new(cell, square, name) uses the game's own named sprite. The two-argument new(square, name) used up to
-- 0.1.4 builds a nameless copy of the sprite: the mod could no longer recognise the gravestone it rebuilt, so the
-- copy stayed at home when the Angel left (test 2026-12-19).
-- zone: the spawn zone a whole gravestone belongs to (RM-34); the vanilla ones look the same.
local function addTile(sq, sprite, angelId, kind, zone)
    local obj = IsoObject.new(getCell(), sq, sprite)
    if zone then obj:getModData().fmgTitDZone = zone end
    if angelId then
        local md = obj:getModData()
        md.fmgTitD = "piece"
        md.fmgTitDAngel = angelId
        md.fmgTitDKind = kind   -- "pedestal", or nil for the statue
    end
    sq:AddTileObject(obj)
    obj:transmitCompleteItemToClients()
    return obj
end

local function removeObject(obj)
    local sq = obj and obj:getSquare()
    if sq then sq:transmitRemoveItemFromSquare(obj) end
end

local function homeKey(x, y, z)
    return tostring(x) .. "," .. tostring(y) .. "," .. tostring(z)
end

local function runOf(a)
    local r = A.run[a.id]
    if r == nil then
        r = { seen = {}, form = nil, moved = 0, chordArmed = true, lastSeenMs = 0 }
        A.run[a.id] = r
    end
    return r
end

-- The statue object this Angel has on the map, and its square; nil when it isn't there any more. Always ask this, never
-- use r.piece directly: when its area unloads, the game wipes the object and hands it out again as some other tile
-- (IsoChunk.doReuseGridsquares), so an old reference can point at anything (RM-13, test 2026-12-25).
local function liveStatue(a, r)
    local obj = r and r.piece
    if obj == nil then return nil end
    local sq = obj:getSquare()
    if sq ~= nil and obj:hasModData() and T.isPiece(obj) and not T.isPedestal(obj) and obj:getModData().fmgTitDAngel == a.id
        and square(sq:getX(), sq:getY(), sq:getZ()) == sq and obj:getObjectIndex() ~= -1 then
        return obj, sq
    end
    r.piece = nil
    return nil
end

local function dropStatue(a, r)
    local obj = liveStatue(a, r)
    if obj then edit("remove statue", function() removeObject(obj) end) end
    if r then r.piece = nil end
end

-- Registry ---------------------------------------------------------------------------------------
function A.byKey(key)
    local data = S.getData()
    for _, a in pairs(data.angels) do
        if a.homeKey == key then return a end
    end
    return nil
end

-- A gravestone exists at (x, y, z): make sure it has a record.
function A.ensure(x, y, z, facing, why)
    local key = homeKey(x, y, z)
    local a = A.byKey(key)
    if a then return a end
    local data = S.getData()
    data.nextId = (data.nextId or 0) + 1
    a = { id = data.nextId, hx = x, hy = y, hz = z, facing = facing or "S", homeKey = key, state = "dormant" }
    data.angels[a.id] = a
    T.log("Angel " .. a.id .. " registered at " .. key .. " (" .. tostring(why) .. ")")
    return a
end

function A.forget(a, why)
    S.getData().angels[a.id] = nil
    A.run[a.id] = nil
    T.log("Angel " .. a.id .. " forgotten (" .. tostring(why) .. ")")
end

-- Spawn zones (RM-34): a gravestone of ours on a free square, with its record. nil when it couldn't be put down.
function A.placeGrave(sq, facing, zone)
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    edit("spawn gravestone", function() addTile(sq, CFG.graveByFacing[facing], nil, nil, zone) end)
    if not A.graveAt(x, y, z) then
        T.log("zone " .. tostring(zone) .. ": gravestone not placed at " .. homeKey(x, y, z))
        return nil
    end
    local a = A.ensure(x, y, z, facing, "spawn zone " .. tostring(zone))
    a.zone = zone
    return a
end

function A.graveAt(x, y, z)
    return findObject(square(x, y, z), T.isGrave) ~= nil
end

-- Where the Angel is right now (whole tiles): its moving spot while it moves, else its last spot, else home.
function A.position(a)
    local r = A.run[a.id]
    if a.state == "out" then
        if r and r.form == "ghost" then return math.floor(r.gx), math.floor(r.gy), r.gz end
        if a.px then return a.px, a.py, a.pz end
    end
    return a.hx, a.hy, a.hz
end

local closestPlayer   -- defined under Cues

function A.markSeen(id, playerKey)
    local a = S.getData().angels[id]
    if a == nil then return end
    local r = runOf(a)
    r.seen[playerKey] = T.now() + A.SEEN_MS
    -- freeze at once, not on the next brain tick, so the statue is in place the moment a player faces it
    if a.state == "out" and r.form == "ghost" then
        local ok, err = pcall(A.toTile, a, r, (closestPlayer(r.gx, r.gy)))
        if not ok then T.log("Angel " .. a.id .. ": freeze failed: " .. tostring(err)) end
    end
end

local function isSeen(r, now)
    for key, untilMs in pairs(r.seen) do
        if untilMs > now then return true end
        r.seen[key] = nil
    end
    return false
end

-- Cues ---------------------------------------------------------------------------------------------
-- Owner, 2026-12-25: with several Angels around, each player hears only one. A player who is being chased hears the
-- closest moving Angel that is chasing them; anyone else hears the closest moving Angel. Frozen and trapped ones make no
-- sound, so they don't silence one that is still coming.
local function voiceFor(p)
    local key = T.playerKey(p)
    local hunted, mine, mineD, any, anyD = false, nil, nil, nil, nil
    for _, b in pairs(S.getData().angels) do
        local r = A.run[b.id]
        if b.state == "out" and r then
            local his = r.hunting == key
            if his then hunted = true end
            if r.form == "ghost" then
                local d = T.dist(p:getX(), p:getY(), r.gx, r.gy)
                if his and (mineD == nil or d < mineD) then mine, mineD = b.id, d end
                if anyD == nil or d < anyD then any, anyD = b.id, d end
            end
        end
    end
    if hunted then return mine end
    return any
end

function A.cue(a, name, x, y, z)
    local heard = {}
    for _, p in ipairs(T.players()) do
        if T.dist(p:getX(), p:getY(), x, y) <= A.CUE_TILES and voiceFor(p) == a.id then
            T.toClient(p, "cue", { s = name, x = x, y = y, z = z })
            heard[#heard + 1] = T.playerKey(p)
        end
    end
    T.dbg("Angel " .. a.id .. " cue " .. name .. " at " .. x .. "," .. y .. ": "
        .. (#heard > 0 and ("heard by " .. table.concat(heard, ", ")) or "silent (a closer Angel makes the sound)"))
end

-- Wake screams are collected during a tick, then each player gets the closest one only.
A.wakes, A.hush = {}, {}
function A.flushWakes(now)
    if #A.wakes == 0 then return end
    for _, p in ipairs(T.players()) do
        local best, bestD
        for _, a in ipairs(A.wakes) do
            local d = T.dist(p:getX(), p:getY(), a.hx, a.hy)
            if d <= A.CUE_TILES and (bestD == nil or d < bestD) then best, bestD = a, d end
        end
        local key = T.playerKey(p)
        if best and now >= (A.hush[key] or 0) then
            A.hush[key] = now + A.WAKE_HUSH_MS
            T.toClient(p, "cue", { s = CFG.cues.wake, x = best.hx, y = best.hy, z = best.hz })
            T.dbg("Angel " .. best.id .. " cue " .. CFG.cues.wake .. " heard by " .. key)
        end
    end
    A.wakes = {}
end

-- Closest player who counts (T.counts: no animals, no invisible / god mode / ghost mode admins), not caught in a
-- grab or under arrival protection.
function closestPlayer(x, y)
    local best, bestD
    for _, p in ipairs(T.hunters()) do
        if not (S.Grab and S.Grab.busy(T.playerKey(p))) then
            local d = T.dist(p:getX(), p:getY(), x, y)
            if bestD == nil or d < bestD then best, bestD = p, d end
        end
    end
    return best, bestD
end

local function anyoneNear(x, y, tiles)
    for _, p in ipairs(T.hunters()) do
        if T.dist(p:getX(), p:getY(), x, y) <= tiles then return true end
    end
    return false
end

local function deactivateTiles()
    return T.cfg("DeactivateTiles")
end

-- Route search (owner, 2026-12-20: the server finds the way itself; see the note at A.PATH_BOX) --------------------
-- A square it can stand on: a floor and nothing solid on it (pews, tables, counters: IsoGridSquare.isFree checks
-- solid / solidtrans / trees and a solid floor). Not stair squares (isFree passes them): it never stands on steps, the
-- stairs jump takes it from next to the flight to the other end.
local function standable(sq)
    return sq ~= nil and sq:isFree(false) and not sq:HasStairs()
end

-- One straight step (dx or dy is 0) from square s to its neighbour n. Doors let it through, open or closed; walls,
-- windows, and whatever else the game's collision grid blocks there (fences, hedges, railings) don't.
local function stepOpen(s, n, dx, dy)
    if not standable(n) then return false end
    if s:isDoorTo(n) then return true end
    if s:isWallTo(n) or s:isWindowTo(n) then return false end
    return not s:testCollideAdjacent(nil, dx, dy, 0)
end
A.standable, A.stepOpen = standable, stepOpen     -- also for the spawn zones

-- A small binary heap of { f, key } for the search.
local function heapPush(h, f, k)
    local i = #h + 1
    h[i] = { f, k }
    while i > 1 do
        local p = math.floor(i / 2)
        if h[p][1] <= h[i][1] then break end
        h[p], h[i] = h[i], h[p]
        i = p
    end
end

local function heapPop(h)
    local top = h[1]
    local last = h[#h]
    h[#h] = nil
    if #h > 0 then
        h[1] = last
        local i = 1
        while true do
            local l, rr, m = i * 2, i * 2 + 1, i
            if l <= #h and h[l][1] < h[m][1] then m = l end
            if rr <= #h and h[rr][1] < h[m][1] then m = rr end
            if m == i then break end
            h[m], h[i] = h[i], h[m]
            i = m
        end
    end
    return top
end

-- Tiles taken by the other Angels (owner, 2026-12-25): where each stands or moves, the next tile a moving one has
-- claimed, and the statue it left behind. Keys from tileKey. `soft`: extra route costs that keep Angels on paths of
-- their own (their next route tiles, and where moving ones are right now).
local function tileKey(x, y, z)
    return ((z + 40) * 100000 + x) * 100000 + y
end

local function othersAt(a)
    local taken, soft = {}, {}
    for _, b in pairs(S.getData().angels) do
        if b.id ~= a.id and b.state == "out" then
            local r = A.run[b.id]
            if r and r.form == "ghost" then
                local k = tileKey(math.floor(r.gx), math.floor(r.gy), r.gz)
                taken[k], soft[k] = true, A.SPREAD_HERE
                if r.claim then taken[tileKey(r.claim[1], r.claim[2], r.gz)] = true end
                if r.route then
                    for i = r.routeI, math.min(#r.route, r.routeI + A.SPREAD_AHEAD - 1) do
                        local rk = tileKey(r.route[i][1], r.route[i][2], r.gz)
                        if soft[rk] == nil then soft[rk] = A.SPREAD_ROUTE end
                    end
                end
            elseif b.px and not (r and r.form == "paper") then
                taken[tileKey(b.px, b.py, b.pz)] = true
            end
            local _, ssq = liveStatue(b, r)
            if ssq then taken[tileKey(ssq:getX(), ssq:getY(), ssq:getZ())] = true end
        end
    end
    return taken, soft
end

-- A free square near (x, y) that no other Angel has: on floor z first, then the ground floor.
local function freeNear(a, x, y, z)
    local taken = othersAt(a)
    local floors = { z }
    if z ~= 0 then floors[2] = 0 end
    for _, fz in ipairs(floors) do
        for rad = 0, 6 do
            for dx = -rad, rad do
                for dy = -rad, rad do
                    if math.max(math.abs(dx), math.abs(dy)) == rad and not taken[tileKey(x + dx, y + dy, fz)] then
                        local sq = square(x + dx, y + dy, fz)
                        if sq and sq:isFree(false) then return sq end
                    end
                end
            end
        end
    end
    return nil
end

-- Where to come out at the end of a staircase: that square, or one right next to it when an Angel is standing there.
local function landingSpot(a, dest)
    if dest == nil then return nil end
    local taken = othersAt(a)
    local x, y, z = dest:getX(), dest:getY(), dest:getZ()
    if not taken[tileKey(x, y, z)] then
        return dest:isFree(false) and dest or nil
    end
    for dx = -1, 1 do
        for dy = -1, 1 do
            local sq = (dx ~= 0 or dy ~= 0) and square(x + dx, y + dy, z) or nil
            if sq and not taken[tileKey(x + dx, y + dy, z)] and standable(sq) and not dest:isWallTo(sq) then return sq end
        end
    end
    return nil
end

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local KEY = 100000   -- map coordinates stay below this

-- What the searches know about the map, shared by all of them for GRID_MS: squares and which steps are open.
A.grid = {}
local function gridFor(z)
    local g, now = A.grid[z], T.now()
    if g == nil or now - g.t >= A.GRID_MS then
        g = { t = now, sq = {}, open = {} }
        A.grid[z] = g
    end
    return g
end

local function gridOpen(g, z, x, y, dx, dy)
    local k = (x * KEY + y) * 4 + (dx == 1 and 0 or dx == -1 and 1 or dy == 1 and 2 or 3)
    local v = g.open[k]
    if v == nil then
        local k1, k2 = x * KEY + y, (x + dx) * KEY + y + dy
        local s, n = g.sq[k1], g.sq[k2]
        if s == nil then s = square(x, y, z) or false g.sq[k1] = s end
        if n == nil then n = square(x + dx, y + dy, z) or false g.sq[k2] = n end
        v = s ~= false and n ~= false and stepOpen(s, n, dx, dy)
        g.open[k] = v
    end
    return v
end

-- Route on floor z from (sx, sy) toward (tx, ty), A* over squares, diagonal steps only where both straight ways round
-- are open (no cutting corners past a wall end or a pew). newSearch sets it up; runSearch works on it until untilMs and
-- returns true when it is done: s.route is the list of squares to walk ({ x, y }, its own square left out), s.found
-- whether it reaches the goal, s.nodes how many squares it looked at. With the goal out of reach (or beyond the search
-- box) the route ends at the reachable square nearest the goal; nil when no square is nearer than where it stands.
-- soft: extra cost per tile (othersAt); hard: tiles to stay off altogether, or nil. near: { x, y, tiles }: squares farther
-- than that from the player are left out: a detour that leaves the loaded area never works (batch 7: an Angel 41 tiles off
-- set out on one, dropped out of the loaded area, came back at the same spot, and so on).
local function newSearch(sx, sy, z, tx, ty, soft, hard, near)
    local s = { sx = sx, sy = sy, z = z, tx = tx, ty = ty, soft = soft, hard = hard, near = near,
        g = { [sx * KEY + sy] = 0 }, parent = {}, closed = {}, heap = {}, nodes = 0, found = false, ticks = 0, ms = 0 }
    s.best = sx * KEY + sy
    local ax, ay = math.abs(sx - tx), math.abs(sy - ty)
    s.bestH = math.max(ax, ay) + 0.41 * math.min(ax, ay)
    heapPush(s.heap, s.bestH, s.best)
    return s
end

local function runSearch(s, untilMs)
    local z, tx, ty, soft, hard, near = s.z, s.tx, s.ty, s.soft, s.hard, s.near
    local g, parent, closed, heap = s.g, s.parent, s.closed, s.heap
    local goal = tx * KEY + ty
    local grid = gridFor(z)
    local t0 = T.now()
    s.ticks = s.ticks + 1
    local count = 0
    while #heap > 0 and s.nodes < s.enough do
        count = count + 1
        if count % 2 == 0 and T.now() >= untilMs then
            s.ms = s.ms + (T.now() - t0)
            return false
        end
        local k = heapPop(heap)[2]
        if not closed[k] then
            closed[k] = true
            s.nodes = s.nodes + 1
            local x, y = math.floor(k / KEY), k % KEY
            if k == goal then s.best, s.found = k, true break end
            local ax, ay = math.abs(x - tx), math.abs(y - ty)
            local hk = math.max(ax, ay) + 0.41 * math.min(ax, ay)
            if hk < s.bestH then s.best, s.bestH = k, hk end
            for _, d in ipairs(DIRS) do
                local dx, dy = d[1], d[2]
                local nx, ny = x + dx, y + dy
                if math.abs(nx - s.sx) <= A.PATH_BOX and math.abs(ny - s.sy) <= A.PATH_BOX
                    and math.abs(nx - near.x) <= near.tiles and math.abs(ny - near.y) <= near.tiles then
                    local ok
                    if dx == 0 or dy == 0 then
                        ok = gridOpen(grid, z, x, y, dx, dy)
                    else
                        ok = gridOpen(grid, z, x, y, dx, 0) and gridOpen(grid, z, x + dx, y, 0, dy)
                            and gridOpen(grid, z, x, y, 0, dy) and gridOpen(grid, z, x, y + dy, dx, 0)
                    end
                    local tk = tileKey(nx, ny, z)
                    if ok and not (hard and hard[tk]) then
                        local nk = nx * KEY + ny
                        local ng = g[k] + ((dx == 0 or dy == 0) and 1 or 1.41) + (soft and soft[tk] or 0)
                        if not closed[nk] and (g[nk] == nil or ng < g[nk]) then
                            g[nk], parent[nk] = ng, k
                            local bx, by = math.abs(nx - tx), math.abs(ny - ty)
                            heapPush(heap, ng + math.max(bx, by) + 0.41 * math.min(bx, by), nk)
                        end
                    end
                end
            end
        end
    end
    s.ms = s.ms + (T.now() - t0)
    local start = s.sx * KEY + s.sy
    if s.best ~= start then
        local back, k = {}, s.best
        while k ~= start do
            back[#back + 1] = { math.floor(k / KEY), k % KEY }
            k = parent[k]
        end
        s.route = {}
        for i = #back, 1, -1 do s.route[#s.route + 1] = back[i] end
    end
    return true
end

-- The walk is over or starts somewhere else: no route, no search under way.
local function clearRoute(r)
    r.route, r.routeI, r.claim, r.blockedMs, r.search, r.needClip = nil, nil, nil, nil, nil, nil
end

-- Its moving spot ("ghost"): r.gx, r.gy (tile decimals), r.gz (floor). Put it somewhere directly (stairs, passing
-- through): the old route no longer fits.
local function setGhost(r, x, y, z)
    r.gx, r.gy, r.gz = x, y, z
    clearRoute(r)
end

-- Walk the route at `speed` tiles a second for dt seconds; returns how far it went, and true when another Angel has the
-- next tile (it waits on its own tile then). It claims each tile before stepping toward it. While a new route is being
-- searched from a tile further along (search.from), it walks no farther than that tile.
local function ghostStep(a, r, speed, dt)
    local budget, went = speed * dt, 0
    local taken = othersAt(a)
    while budget > 0 and r.route and r.routeI <= #r.route do
        if r.search and r.search.from and r.routeI > r.search.from then break end
        local n = r.route[r.routeI]
        if taken[tileKey(n[1], n[2], r.gz)] then
            r.claim = nil
            return went, true
        end
        r.claim = n
        local nx, ny = n[1] + 0.5, n[2] + 0.5
        local dd = T.dist(r.gx, r.gy, nx, ny)
        if dd <= budget then
            r.gx, r.gy = nx, ny
            budget, went = budget - dd, went + dd
            r.routeI = r.routeI + 1
        else
            r.gx, r.gy = r.gx + (nx - r.gx) / dd * budget, r.gy + (ny - r.gy) / dd * budget
            went, budget = went + budget, 0
        end
    end
    return went, false
end

-- What stands on a square (sprite names, our pieces marked), for log lines.
local function describe(sq)
    if sq == nil then return "square not loaded" end
    local out = {}
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local att = ""
        local list = o.getAttachedAnimSprite ~= nil and o:getAttachedAnimSprite() or nil
        if list and list:size() > 0 then
            local names = {}
            for j = 0, list:size() - 1 do
                local ps = list:get(j):getParentSprite()
                names[#names + 1] = ps and tostring(ps:getName()) or "?"
            end
            att = " [on it: " .. table.concat(names, ", ") .. "]"
        end
        out[#out + 1] = tostring(T.spriteName(o)) .. att .. (T.isPiece(o) and "(piece " .. tostring(o:getModData().fmgTitDAngel) .. ")" or "")
    end
    return #out > 0 and table.concat(out, ", ") or "nothing"
end

-- Every piece of this Angel on a square; with statuesOnly, its pedestal stays (the statue stands on the home square
-- right after it separates, RM-8).
local function removePieces(sq, id, statuesOnly)
    if sq == nil then return 0 end
    local found = {}
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if T.isPiece(o) and o:getModData().fmgTitDAngel == id and not (statuesOnly and T.isPedestal(o)) then
            found[#found + 1] = o
        end
    end
    for _, o in ipairs(found) do removeObject(o) end
    return #found
end

-- Form changes ------------------------------------------------------------------------------------
-- Owner, 2026-12-19: players only ever see the statue. While it moves, the statue stays where it was last seen; the
-- moment a player faces the statue or its moving spot, the statue stands at the moving spot (owner, 2026-12-19: it must
-- never be seen moving, not even at the edge of the screen). Since 2026-12-20 the moving spot is the server's own
-- ("ghost"), not an invisible zombie.
-- Forms while out: "ghost" (moving), "tile" (standing still), "pending" (its square isn't loaded, or its saved statue
-- isn't found yet after a restart: put back or picked up as soon as the square loads), "paper" (moving where nothing
-- is loaded).
local function setPos(a, r, x, y, z)
    a.px, a.py, a.pz = math.floor(x), math.floor(y), math.floor(z)
end

-- The menacing poses are dealt like a shuffled pack, so each one comes up once in every four (the plain random pick showed
-- no lunge in 11 poses, tests LG1).
A.poses = {}
local function nextPose()
    if #A.poses == 0 then
        for _, look in ipairs(CFG.menaceLooks) do table.insert(A.poses, ZombRand(#A.poses + 1) + 1, look) end
    end
    return table.remove(A.poses)
end

-- The statue's look on square sq (owner, 2026-12-21): within CloseTiles of its target one of the menacing poses at
-- random; within ReachTiles the "reach" statue ReachChance % of the time; calm otherwise. Only on the target's own
-- floor (owner, 2026-12-20); calm with no target.
local function chooseLook(sq, target)
    if not target or math.floor(target:getZ()) ~= sq:getZ() then return "calm" end
    local d = T.dist(sq:getX(), sq:getY(), target:getX(), target:getY())
    if d <= T.cfg("CloseTiles") then return nextPose() end
    if d <= T.cfg("ReachTiles") and ZombRand(100) < T.cfg("ReachChance") then return "reach" end
    return "calm"
end

-- The statue on square sq, turned toward its target. The look is chosen once each time it lands on a new square: it
-- gets there only by moving unseen, so walking up to a statue you watch never changes it (a statue that isn't moving
-- isn't redrawn).
-- `keep`: put a missing statue back as it was (same look and facing).
local function placeStatue(a, r, sq, target, mirror, keep)
    local facing, look = a.facing, "calm"
    if (keep and not mirror) or (mirror and mirror.angel) then   -- held by another Angel: it keeps look and facing
        facing, look = a.sf or a.facing, a.look or "calm"
    elseif mirror then
        -- trapped: it turns to the mirror and keeps its look
        facing = T.facingTowards(sq:getX(), sq:getY(), mirror.x, mirror.y)
        -- on the mirror's own tile (it hangs on the wall behind that tile)
        if mirror.facing and mirror.x == sq:getX() and mirror.y == sq:getY() then facing = T.OPPOSITE[mirror.facing] end
        look = a.look or "calm"
    elseif target then
        facing = T.facingTowards(sq:getX(), sq:getY(), target:getX(), target:getY())
        look = chooseLook(sq, target)
    end
    -- a look saved by v0.4.x ("menace") or an unknown one falls back to a menacing pose / calm
    if look == "menace" then look = CFG.menaceLooks[1] end
    if not CFG.lookByFacing[look] then look = "calm" end
    local sprite = CFG.lookByFacing[look][facing]
    a.sf = facing                                              -- saved: which way the statue faces
    a.sx, a.sy, a.sz = sq:getX(), sq:getY(), sq:getZ()         -- saved: where the statue stands
    local old, oldSq = liveStatue(a, r)
    if old and oldSq == sq and T.spriteName(old) == sprite then return end
    edit("statue", function()
        if old then removeObject(old) end
        removePieces(sq, a.id, true)
        r.piece = addTile(sq, sprite, a.id)
    end)
    if a.look ~= look then T.dbg("Angel " .. a.id .. " now " .. look .. " at " .. sq:getX() .. "," .. sq:getY()) end
    a.look = look
end

-- Where the statue stands (players look for this square), or nil.
local function statueSquare(a, r)
    local _, sq = liveStatue(a, r)
    return sq
end

-- Nobody sees it: it starts moving from its spot; the statue stays there until someone faces it again.
function A.toGhost(a, r)
    r.form = "ghost"
    setGhost(r, a.px + 0.5, a.py + 0.5, a.pz)
    r.moveMs, r.searchMs, r.sprint = nil, 0, nil
    T.dbg("Angel " .. a.id .. " moving from " .. a.px .. "," .. a.py)
end

-- Seen (or nothing to hunt): the statue stands where its moving spot was.
function A.toTile(a, r, target, mirror, keep)
    local sq
    if r.form == "ghost" then
        local fx, fy = math.floor(r.gx), math.floor(r.gy)
        sq = square(fx, fy, r.gz)
        -- last guard: it crossed the corner of a tile another Angel has
        if sq and othersAt(a)[tileKey(fx, fy, r.gz)] then sq = freeNear(a, fx, fy, r.gz) or sq end
    end
    sq = sq or statueSquare(a, r) or square(a.px, a.py, a.pz)
    clearRoute(r)
    if sq == nil then
        dropStatue(a, r)
        r.form = "pending"
        T.dbg("Angel " .. a.id .. " waits at " .. tostring(a.px) .. "," .. tostring(a.py) .. " (square not loaded)")
        return
    end
    setPos(a, r, sq:getX(), sq:getY(), sq:getZ())
    if statueSquare(a, r) ~= sq or mirror then placeStatue(a, r, sq, target, mirror, keep) end
    r.form = "tile"
    T.dbg("Angel " .. a.id .. " frozen as " .. tostring(a.look) .. " statue at " .. a.px .. "," .. a.py)
end

-- No route gets it closer: pass through what blocks it, along the line to its goal (or straight up / down to its
-- target's floor when it stands under or over it). Lands only where it could stand.
-- Up on a roof or an upper floor with no way left to a target below (its stairs were taken away, or it came up through the
-- ceiling): straight down to their floor, or the next one under it that has a free square near. Owner, 2026-12-30: it stood at the
-- edge of a roof for over 4 minutes, until its area unloaded.
local function dropDown(a, r, target)
    local fx, fy, zz, tz = math.floor(r.gx), math.floor(r.gy), r.gz, math.floor(target:getZ())
    if tz >= zz then return false end
    local floors, taken = {}, othersAt(a)
    for z = tz, math.min(tz, 0), -1 do floors[#floors + 1] = z end
    for z = tz + 1, zz - 1 do floors[#floors + 1] = z end
    for _, z in ipairs(floors) do
        local best, bestD = nil, nil
        for dx = -A.DROP_RING, A.DROP_RING do
            for dy = -A.DROP_RING, A.DROP_RING do
                local sq = square(fx + dx, fy + dy, z)
                if standable(sq) and not taken[tileKey(fx + dx, fy + dy, z)] then
                    -- the nearest one; of two as near, the one closer to its target
                    local d = math.max(math.abs(dx), math.abs(dy)) + T.dist(fx + dx + 0.5, fy + dy + 0.5, target:getX(), target:getY()) / 1000
                    if bestD == nil or d < bestD then best, bestD = sq, d end
                end
            end
        end
        if best then
            setGhost(r, best:getX() + 0.5, best:getY() + 0.5, z)
            r.stairGoal = nil
            T.dbg("Angel " .. a.id .. " no way down from floor " .. zz .. "; came out below at " .. best:getX() .. "," .. best:getY() .. "," .. z)
            return true
        end
    end
    return false
end

local function clipThrough(a, r, target, gx, gy)
    local zx, zy, zz = r.gx, r.gy, r.gz
    local tx, ty, tz = target:getX(), target:getY(), math.floor(target:getZ())
    if gx and tz ~= zz then tx, ty = gx, gy end   -- heading for a staircase: pass through toward it
    local d = T.dist(zx, zy, tx, ty)
    local tries = {}
    if tz ~= zz and d < 1.5 then tries[#tries + 1] = { tx, ty, tz } end
    -- passing through again soon after the last time (a long fence, a hedge row): take longer steps first
    local again = r.clipMs and T.now() - r.clipMs < A.CLIP_PAUSE_MS * 3
    local steps = {}
    if again then for _, st in ipairs(A.CLIP_FAR_TILES) do steps[#steps + 1] = st end end
    for _, st in ipairs(A.CLIP_TILES) do steps[#steps + 1] = st end
    if d > 0 then
        for _, step in ipairs(steps) do
            if step < d then tries[#tries + 1] = { zx + (tx - zx) / d * step, zy + (ty - zy) / d * step, zz } end
        end
    end
    local fx, fy = math.floor(zx), math.floor(zy)
    local taken = othersAt(a)
    for _, p in ipairs(tries) do
        local sq = square(math.floor(p[1]), math.floor(p[2]), p[3])
        if sq and sq:isFree(false) and not taken[tileKey(sq:getX(), sq:getY(), p[3])] and not (sq:getX() == fx and sq:getY() == fy and p[3] == zz) then
            setGhost(r, math.floor(p[1]) + 0.5, math.floor(p[2]) + 0.5, p[3])
            r.clipMs = T.now()
            T.dbg("Angel " .. a.id .. " no way round; passed through to " .. sq:getX() .. "," .. sq:getY() .. "," .. p[3])
            return true
        end
    end
    -- nothing free on the line (boxed in by railings and a bench, test 2026-12-20): the free square within a few
    -- tiles that is nearest its goal, if nearer than where it stands
    local best, bestD = nil, T.dist(zx, zy, tx, ty)
    for dx = -A.CLIP_RING, A.CLIP_RING do
        for dy = -A.CLIP_RING, A.CLIP_RING do
            if dx ~= 0 or dy ~= 0 then
                local sq = square(fx + dx, fy + dy, zz)
                if sq and sq:isFree(false) and not taken[tileKey(fx + dx, fy + dy, zz)] then
                    local dd = T.dist(fx + dx + 0.5, fy + dy + 0.5, tx, ty)
                    if dd < bestD - 0.5 then best, bestD = sq, dd end
                end
            end
        end
    end
    if best then
        setGhost(r, best:getX() + 0.5, best:getY() + 0.5, zz)
        r.clipMs = T.now()
        T.dbg("Angel " .. a.id .. " no way round; passed through (around) to " .. best:getX() .. "," .. best:getY() .. "," .. zz)
        return true
    end
    r.clipMs = T.now()
    if dropDown(a, r, target) then return true end
    T.dbg("Angel " .. a.id .. " no way round and found no square to pass through to")
    return false
end

-- Stairs: the game climbs toward smaller x (stairs "W") or smaller y (stairs "N"); the top step is stairsTW / stairsTN,
-- and the landing is the next square that way, one floor up (IsoGridSquare.isStairBlockedTo, HasStairTopNorth).
local function stairStep(north)
    if north then return 0, -1 end
    return -1, 0
end

local function landingAbove(s)
    local north = s:HasStairsNorth()
    local dx, dy = stairStep(north)
    local t = s
    for _ = 1, 4 do
        if (north and t:HasStairTopNorth()) or (not north and t:HasStairTopWest()) then
            return square(t:getX() + dx, t:getY() + dy, t:getZ() + 1)
        end
        t = square(t:getX() + dx, t:getY() + dy, t:getZ())
        if t == nil or not (north and t:HasStairsNorth() or (not north and t:HasStairsWest())) then return nil end
    end
    return nil
end

local function footBelow(top, north)
    local dx, dy = stairStep(north)
    local b = top
    for _ = 1, 4 do
        local nxt = square(b:getX() - dx, b:getY() - dy, b:getZ())
        if nxt == nil or not (north and nxt:HasStairsNorth() or (not north and nxt:HasStairsWest())) then
            return nxt
        end
        b = nxt
    end
    return nil
end

-- Target on another floor: walk to a staircase, not to the spot under or over the target. The game's path finder
-- didn't climb (test 2026-12-20: the walker stood under the player). Picks the flight with the shortest walk to it plus
-- the distance from its other end to the target. Up: the bottom step on this floor. Down: the landing on this floor of a
-- flight whose top step is on the floor below. Returns x, y, z to walk to, or nil.
local function isBottomStep(s)
    local north = s:HasStairsNorth()
    local dx, dy = stairStep(north)
    local below = square(s:getX() - dx, s:getY() - dy, s:getZ())
    return not (below and (north and below:HasStairsNorth() or (not north and below:HasStairsWest())))
end

-- Test 2026-12-20: with the target upstairs in another building, it took the nearest building's stairs, found no way
-- across on that floor, and the path finder walked it straight back down (38 times). So: with the target inside a
-- building, only that building's flights count (any flight if it has none in range), and a flight it came back down
-- from twice is skipped for a while.
local function buildingOf(sq)
    local ok, b = pcall(function() return sq and sq:getBuilding() end)
    return ok and b or nil
end

local function findStairGoal(a, r, target, now)
    local zx, zy, zz = math.floor(r.gx), math.floor(r.gy), r.gz
    local tx, ty, tz = target:getX(), target:getY(), math.floor(target:getZ())
    local wantB = buildingOf(target:getCurrentSquare())
    local skip = r.stairSkip or {}
    for k, untilMs in pairs(skip) do if untilMs <= now then skip[k] = nil end end
    local fallbackBest, fallbackScore
    local R = A.STAIRS_SCAN_TILES
    local best, bestScore
    for x = zx - R, zx + R do
        for y = zy - R, zy + R do
            if tz > zz then
                local s = square(x, y, zz)
                if s and s:HasStairs() and isBottomStep(s) and not skip[x .. "," .. y .. "," .. zz] then
                    local top = landingAbove(s)
                    if landingSpot(a, top) then
                        local score = T.dist(zx, zy, x, y) + T.dist(top:getX(), top:getY(), tx, ty)
                        if wantB == nil or buildingOf(top) == wantB then
                            if bestScore == nil or score < bestScore then best, bestScore = s, score end
                        elseif fallbackScore == nil or score < fallbackScore then
                            fallbackBest, fallbackScore = s, score
                        end
                    end
                end
            else
                local t = square(x, y, zz - 1)
                if t and (t:HasStairTopNorth() or t:HasStairTopWest()) then
                    local north = t:HasStairTopNorth()
                    local dx, dy = stairStep(north)
                    local landing = square(x + dx, y + dy, zz)
                    local foot = footBelow(t, north)
                    if landing and landingSpot(a, foot) and not skip[landing:getX() .. "," .. landing:getY() .. "," .. zz] then
                        local score = T.dist(zx, zy, landing:getX(), landing:getY()) + T.dist(foot:getX(), foot:getY(), tx, ty)
                        if wantB == nil or buildingOf(foot) == wantB then
                            if bestScore == nil or score < bestScore then best, bestScore = landing, score end
                        elseif fallbackScore == nil or score < fallbackScore then
                            fallbackBest, fallbackScore = landing, score
                        end
                    end
                end
            end
        end
    end
    return best or fallbackBest
end

-- Where to walk now: the target, or a staircase while the target is on another floor (kept a few seconds).
local function walkGoal(a, r, target, now)
    local zz, tz = r.gz, math.floor(target:getZ())
    if zz == tz then
        r.stairGoal = nil
        return target:getX(), target:getY(), target:getZ()
    end
    if r.stairGoal == nil or r.stairGoal.z ~= zz or r.stairGoal.tz ~= tz or now - r.stairGoal.ms > A.STAIRS_GOAL_MS then
        local g = findStairGoal(a, r, target, now)
        local had = r.stairGoal and r.stairGoal.sq
        r.stairGoal = { sq = g, z = zz, tz = tz, ms = now }
        if g and g ~= had then
            T.dbg("Angel " .. a.id .. " heads for the stairs at " .. g:getX() .. "," .. g:getY() .. "," .. g:getZ() .. " (target on floor " .. tz .. ")")
        elseif g == nil and had ~= nil then
            T.dbg("Angel " .. a.id .. " found no staircase within " .. A.STAIRS_SCAN_TILES .. " tiles")
        end
    end
    local g = r.stairGoal.sq
    if g then return g:getX() + 0.5, g:getY() + 0.5, g:getZ() end
    return target:getX(), target:getY(), target:getZ()
end

-- At a staircase while its target is on another floor: straight to the other end of the flight.
local function takeStairs(a, r, target, now)
    if now - (r.stairsMs or 0) < A.STAIRS_PAUSE_MS then return false end
    local zx, zy, zz = math.floor(r.gx), math.floor(r.gy), r.gz
    local tz = math.floor(target:getZ())
    if tz == zz then return false end
    -- only the flight it chose (target's building, not skipped), once it is next to it
    local goal = r.stairGoal and r.stairGoal.z == zz and r.stairGoal.sq or nil
    if goal and T.dist(r.gx, r.gy, goal:getX() + 0.5, goal:getY() + 0.5) > 1.6 then return false end
    local dest
    if goal and tz > zz then dest = landingAbove(goal) end
    for dx = -1, 1 do
        for dy = -1, 1 do
            if dest == nil then
                if tz > zz then
                    local s = square(zx + dx, zy + dy, zz)
                    if s and s:HasStairs() then dest = landingAbove(s) end
                else
                    -- a top step on the floor below, whose landing is this square or next to it
                    local n = square(zx + dx, zy + dy + 1, zz - 1)
                    local w = square(zx + dx + 1, zy + dy, zz - 1)
                    if n and n:HasStairTopNorth() then dest = footBelow(n, true)
                    elseif w and w:HasStairTopWest() then dest = footBelow(w, false) end
                end
            end
        end
    end
    dest = landingSpot(a, dest)
    if dest == nil then return false end
    r.stairsMs = now
    setGhost(r, dest:getX() + 0.5, dest:getY() + 0.5, dest:getZ())   -- a fresh route is searched on the new floor
    r.stairGoal = nil
    T.dbg("Angel " .. a.id .. " took the stairs " .. (tz > zz and "up" or "down") .. " to " .. dest:getX() .. "," .. dest:getY() .. "," .. dest:getZ())
    return true
end

-- Countdown over and nobody looking: the figure leaves its pedestal.
-- A gravestone picked up by a player is forgotten when it's picked up (OnObjectAboutToBeRemoved), so a missing one
-- here is unexpected: log what is on the square and separate anyway (test 2026-12-19 lost an Angel this way).
function A.separate(a, r)
    local hs = square(a.hx, a.hy, a.hz)
    local grave = findObject(hs, T.isGrave)
    if grave == nil then
        T.log("Angel " .. a.id .. ": no whole gravestone at " .. a.homeKey .. " at separation (on the square: " .. describe(hs) .. "); separating anyway")
    end
    edit("separate", function()
        if grave then removeObject(grave) end
        removePieces(hs, a.id)
        if hs and CFG.pedestalByFacing then
            addTile(hs, CFG.pedestalByFacing[a.facing] or CFG.pedestalByFacing.S, a.id, "pedestal")
        end
    end)
    a.state = "out"
    setPos(a, r, a.hx + 0.5, a.hy + 0.5, a.hz)
    r.moved, r.chordArmed, r.tickMs = 0, true, nil
    if hs then placeStatue(a, r, hs, nil) end   -- the statue stands at home until someone faces its moving spot
    T.log("Angel " .. a.id .. " separated from its pedestal at " .. a.homeKey)
    P.mark("Angel " .. a.id .. " separated")
    A.toGhost(a, r)
end

-- Back to a whole gravestone at home. If home isn't loaded, finish later (state "restore").
function A.goHome(a, why)
    local r = A.run[a.id]
    if r then dropStatue(a, r) end
    if a.px then
        local ps = square(a.px, a.py, a.pz)
        edit("remove statue", function() removePieces(ps, a.id) end)
        -- a statue on an unloaded square is removed when it loads (onPieceLoad: no live Angel owns it there)
    end
    local hs = square(a.hx, a.hy, a.hz)
    if hs == nil then
        a.state = "restore"
        A.run[a.id] = nil
        T.log("Angel " .. a.id .. " going home (" .. tostring(why) .. "); home not loaded, will finish there")
        return
    end
    -- Owner, 2026-12-19: the moving Angel just disappears and the gravestone stands whole again at home.
    edit("restore gravestone", function()
        removePieces(hs, a.id)
        if findObject(hs, T.isGrave) == nil then addTile(hs, CFG.graveByFacing[a.facing] or CFG.graveByFacing.S, nil, nil, a.zone) end
    end)
    if findObject(hs, T.isGrave) == nil then
        T.log("Angel " .. a.id .. ": gravestone not rebuilt at " .. a.homeKey .. " (on the square: " .. describe(hs) .. ")")
    end
    a.state = "dormant"
    a.px, a.py, a.pz, a.look = nil, nil, nil, nil
    a.sf, a.sx, a.sy, a.sz = nil, nil, nil, nil
    a.trap, a.freedFrom, a.freedUntil = nil, nil, nil
    a.freedAngel, a.freedAngelUntil = nil, nil
    a.aloneSince = nil
    A.run[a.id] = nil
    T.log("Angel " .. a.id .. " home asleep at " .. a.homeKey .. " (" .. tostring(why) .. ")")
end

-- An admin deletes an Angel for good, asleep or awake (owner, 2026-12-31): its gravestone, pedestal, statue and record.
-- id: the Angel a statue or pedestal belongs to; nil for a whole gravestone. It may have woken or moved on since the
-- menu opened, so its record counts, not only what still stands on the square. What stands where nothing is loaded is
-- removed as a leftover when that place loads (onPieceLoad). Returns whether there was anything to delete.
function A.delete(x, y, z, id, who)
    local a
    if id then a = S.getData().angels[id] else a = A.byKey(homeKey(x, y, z)) end
    local sq, n = square(x, y, z), 0
    edit("delete", function()
        if id == nil then
            local grave = findObject(sq, T.isGrave)
            if grave then removeObject(grave) n = n + 1 end
        else
            n = n + removePieces(sq, id)
        end
        if a == nil then return end
        local r = A.run[a.id]
        local statue = liveStatue(a, r)
        if statue then removeObject(statue) n = n + 1 end
        if a.px then n = n + removePieces(square(a.px, a.py, a.pz), a.id) end
        n = n + removePieces(square(a.hx, a.hy, a.hz), a.id)
    end)
    if a then A.forget(a, "deleted by " .. tostring(who)) end
    return a ~= nil or n > 0
end

-- A piece loaded from the save (restart or chunk reload). An Angel that is out keeps the statue at its last spot
-- (owner, 2026-12-19: it stays a statue where it was until a player comes back); anything else is a leftover.
function A.onPieceLoad(obj)
    local sq = obj:getSquare()
    if sq == nil then return end
    local id = obj:getModData().fmgTitDAngel
    local a = id and S.getData().angels[id] or nil
    -- the pedestal stays at home while its Angel is out (RM-8); anything else is a leftover
    if T.isPedestal(obj) then
        if a and a.state == "out" and a.hx == sq:getX() and a.hy == sq:getY() and a.hz == sq:getZ() then return end
        edit("leftover pedestal", function() removeObject(obj) end)
        T.log("removed a leftover Angel pedestal at " .. sq:getX() .. "," .. sq:getY())
        return
    end
    if a and a.state == "out" then
        local r = runOf(a)
        local x, y, z = sq:getX(), sq:getY(), sq:getZ()
        local live = liveStatue(a, r)
        if live == nil or live == obj then
            if r.form == "ghost" then
                -- it is moving: this is the statue it left where it was last seen
                if a.sx == x and a.sy == y and a.sz == z then r.piece = obj return end
            elseif r.form ~= "paper" and a.px == x and a.py == y and a.pz == z then
                r.piece, r.form = obj, "tile"
                T.dbg("Angel " .. a.id .. " statue loaded at " .. x .. "," .. y .. (a.trap and " (still trapped)" or ""))
                return
            end
        end
    end
    edit("leftover statue", function() removeObject(obj) end)
    T.log("removed a leftover Angel piece at " .. sq:getX() .. "," .. sq:getY())
end

-- The piece of map with its home was reset (FMGThingsInTheDarkSpawn.lua). It sleeps at home again; whether a gravestone
-- stands there, as for the map's own ones, shows once that place is loaded. Without one it is gone: test AZ7, 2026-12-31,
-- one put there by a player went hunting without a gravestone.
function A.homeReset(a)
    local hs = square(a.hx, a.hy, a.hz)
    if hs and findObject(hs, T.isGrave) then
        if a.state ~= "dormant" then A.goHome(a, "its piece of the map was reset") end
        return
    end
    if hs then return A.delete(a.hx, a.hy, a.hz, nil, "a map reset") end
    a.state, a.anew = "dormant", true
    a.px, a.py, a.pz, a.look = nil, nil, nil, nil
    a.sf, a.sx, a.sy, a.sz = nil, nil, nil, nil
    a.trap, a.freedFrom, a.freedUntil, a.freedAngel, a.freedAngelUntil, a.aloneSince = nil, nil, nil, nil, nil, nil
    A.run[a.id] = nil
end

local function lookAnew()
    local list = {}
    for _, a in pairs(S.getData().angels) do
        if a.anew and square(a.hx, a.hy, a.hz) then list[#list + 1] = a end
    end
    for _, a in ipairs(list) do
        a.anew = nil
        if not A.graveAt(a.hx, a.hy, a.hz) then A.forget(a, "no gravestone at " .. a.homeKey .. " after a map reset") end
    end
end

-- Brain tick -----------------------------------------------------------------------------------------
-- A sleeping gravestone looks the way it faces.
local function homeTrapped(a)
    local lx, ly = T.lookPoint(a.hx, a.hy, a.facing)
    return T.isTrapped(a.hx, a.hy, a.hz, lx, ly)
end

local function tickDormant(a, r, now, seen)
    if r.countdownMs == nil then
        if seen and not homeTrapped(a) then
            r.countdownMs = now
            A.wakes[#A.wakes + 1] = a
            P.mark("Angel " .. a.id .. " first seen, wakes")
            T.log("Angel " .. a.id .. " woke at " .. a.homeKey .. "; " .. T.cfg("GraceSeconds") .. " s countdown")
        end
        return
    end
    if not anyoneNear(a.hx, a.hy, deactivateTiles()) then
        A.run[a.id] = nil
        T.log("Angel " .. a.id .. " countdown cancelled: nobody within " .. deactivateTiles() .. " tiles")
        return
    end
    if now - r.countdownMs < T.cfg("GraceSeconds") * 1000 then return end
    if seen or now - r.lastSeenMs < A.UNSEEN_TO_MOVE_MS then return end
    if homeTrapped(a) then return end
    A.separate(a, r)
end

-- Is some player who counts close enough that the Angel's area stays loaded? (square distance, as the game loads)
local function areaLoaded(x, y, tiles)
    tiles = tiles or A.LOADED_TILES
    for _, p in ipairs(T.hunters()) do
        if math.max(math.abs(p:getX() - x), math.abs(p:getY() - y)) <= tiles then return true end
    end
    return false
end

-- Two statues on one tile (a save from v0.5.0 or earlier, or both landed there from the save): the one with the higher
-- number moves to the nearest free tile, only while nobody sees it. It keeps its look and stays trapped if it was.
local function unstack(a, r)
    for _, b in pairs(S.getData().angels) do
        local rb = A.run[b.id]
        if b.id < a.id and b.state == "out" and b.px == a.px and b.py == a.py and b.pz == a.pz
            and not (rb and (rb.form == "ghost" or rb.form == "paper")) then
            local sq = freeNear(a, a.px, a.py, a.pz)
            if sq == nil then return end
            T.log("Angel " .. a.id .. " shared " .. a.px .. "," .. a.py .. " with Angel " .. b.id .. "; moved to " .. sq:getX() .. "," .. sq:getY())
            setPos(a, r, sq:getX(), sq:getY(), sq:getZ())
            placeStatue(a, r, sq, nil, a.trap, true)
            return
        end
    end
end

-- Owner, 2026-12-20: within TrackTiles of a player it keeps heading for them even where the map isn't loaded (it would
-- lose them when they ran off). There is no statue then (nothing can be loaded to hold it): it moves in a
-- straight line at TrackSpeed and lands on a free square once a player is close enough for its area to load.
-- (Replaces the 2026-12-19 rule "where its area unloads it stays a statue".)
local function startTracking(a, r, target, d, now)
    clearRoute(r)
    dropStatue(a, r)
    r.form, r.paperMs = "paper", now
    r.fx, r.fy = (a.px or a.hx) + 0.5, (a.py or a.hy) + 0.5
    T.dbg("Angel " .. a.id .. " tracks " .. T.playerKey(target) .. " out of loaded range (" .. string.format("%.0f", d) .. " tiles)")
end

local function trackStep(a, r, target, now)
    local dt = math.min(now - (r.paperMs or now), 2000) / 1000
    r.paperMs = now
    local fx, fy = r.fx or (a.px + 0.5), r.fy or (a.py + 0.5)
    local tx, ty = target:getX(), target:getY()
    local d = T.dist(fx, fy, tx, ty)
    local step = math.min(T.cfg("TrackSpeed") * dt, d)
    if d > 0 then fx, fy = fx + (tx - fx) / d * step, fy + (ty - fy) / d * step end
    r.fx, r.fy = fx, fy
    a.px, a.py = math.floor(fx), math.floor(fy)
    a.pz = math.floor(target:getZ())
end

-- Owner, 2026-12-20 (RM-12): nobody who counts within DeactivateTiles (a log-off, a restart before anyone is back in the
-- world, or a player who ran far away) no longer sends it home at once. It waits as a statue where it is and goes home
-- only after ReturnDays in-game days alone. When it started waiting is saved with the Angel (a.aloneSince, in-game
-- hours), so a restart doesn't reset the wait; a player back in range does.
local function returnHours()
    return math.max(1, tonumber(T.cfg("ReturnDays")) or 1) * 24
end

local function waitAlone(a, r, x, y)
    local hours = getGameTime():getWorldAgeHours()
    if a.aloneSince == nil or a.aloneSince > hours then
        a.aloneSince = hours
        T.log("Angel " .. a.id .. " waits as a statue at " .. x .. "," .. y .. ": nobody within " .. deactivateTiles()
            .. " tiles; goes home after " .. T.cfg("ReturnDays") .. " in-game day(s) alone")
    end
    if hours - a.aloneSince >= returnHours() then
        return A.goHome(a, "alone for " .. T.cfg("ReturnDays") .. " in-game day(s)")
    end
    -- a moving Angel becomes a statue on the spot; moving where nothing is loaded ("paper") just stops there
    if r.form == "ghost" then A.toTile(a, r, nil) end
end

-- Trapped: by a mirror (a.trap.x, y, z) or by another Angel (a.trap.angel, with x, y, z where that one stands) ---------
local function freePair(a, b, hours, why)
    for _, m in ipairs({ { a, b }, { b, a } }) do
        local one, other = m[1], m[2]
        one.trap = nil
        if hours then one.freedAngel, one.freedAngelUntil = other.id, hours + A.FREED_HOURS end
    end
    T.log("Angels " .. a.id .. " and " .. b.id .. " no longer hold each other (" .. why .. ")")
end

-- Is it still held by what trapped it?
local function stillTrapped(a, r, x, y, hours)
    local t = a.trap
    -- set to never: the clock stands still, so changing never to N days gives N full days from then (test AP14, 2026-12-25)
    if holdHours(t.angel and "AngelTrapDays" or "TrapDays") == nil then t.since = hours end
    if t.angel then
        local b = S.getData().angels[t.angel]
        if b == nil or b.state ~= "out" or b.trap == nil or b.trap.angel ~= a.id then
            a.trap = nil
            T.log("Angel " .. a.id .. " released: Angel " .. t.angel .. " no longer faces it")
        elseif not T.cfg("AngelTrap") then
            freePair(a, b, nil, "switched off in the sandbox settings")
        elseif holdHours("AngelTrapDays") and hours - t.since >= holdHours("AngelTrapDays") then
            freePair(a, b, hours, "after " .. T.cfg("AngelTrapDays") .. " in-game day(s); they ignore each other for "
                .. A.FREED_HOURS .. " in-game hour")
        end
        return a.trap ~= nil
    end
    local msq = square(t.x, t.y, t.z)
    if msq ~= nil and not T.squareHasMirror(msq) then
        a.trap = nil
        T.log("Angel " .. a.id .. " released: the mirror at " .. t.x .. "," .. t.y .. "," .. t.z .. " is gone")
    elseif holdHours("TrapDays") and hours - t.since >= holdHours("TrapDays") then
        a.trap = nil
        a.freedFrom = t.x .. "," .. t.y .. "," .. t.z
        a.freedUntil = hours + A.FREED_HOURS
        T.log("Angel " .. a.id .. " broke free after " .. T.cfg("TrapDays") .. " in-game day(s) facing the mirror at " .. a.freedFrom
            .. " (ignores that mirror for " .. A.FREED_HOURS .. " in-game hour, then any mirror traps it again)")
    elseif msq ~= nil and not r.trapChecked then
        -- once after a load: a save from before 0.5.2 may hold Angels trapped from beside or behind the mirror
        r.trapChecked = true
        local ok, why = T.mirrorCovers(msq, x, y)
        if not ok then
            a.trap = nil
            T.log("Angel " .. a.id .. " released: it can't see itself in the mirror at " .. t.x .. "," .. t.y .. " from " .. x .. "," .. y
                .. " (" .. tostring(why) .. ")")
        end
    end
    return a.trap ~= nil      -- a mirror whose square is unloaded counts as still there
end

-- The looks that can hold each other: the menacing poses and reach, not calm (it covers its eyes). Reach: owner, 2026-12-25.
local PAIR_LOOKS = { reach = true }
for _, look in ipairs(CFG.menaceLooks) do PAIR_LOOKS[look] = true end

-- Another menacing or reaching statue in front of it that holds it, and it that one (rule at A.PAIR_TILES; the nearest), or nil; with debug logging, why a close one isn't.
local function faceToFace(a, r, now)
    if not T.cfg("AngelTrap") or a.trap or r.form ~= "tile" or not PAIR_LOOKS[a.look] then return nil end
    local s = T.FACING_STEP[a.sf]
    if s == nil then return nil end
    local best, bestD
    for _, b in pairs(S.getData().angels) do
        local rb = A.run[b.id]
        if b.id ~= a.id and b.state == "out" and not b.trap and rb and rb.form == "tile" and PAIR_LOOKS[b.look] and b.pz == a.pz then
            local dx, dy = b.px - a.px, b.py - a.py
            if math.max(math.abs(dx), math.abs(dy)) <= A.PAIR_TILES then
                local ahead = dx * s[1] + dy * s[2]
                local side = math.abs(dx * s[2]) + math.abs(dy * s[1])
                local why = nil
                if ahead < 1 or side > A.PAIR_SIDE then why = "not in front of it (" .. ahead .. " ahead, " .. side .. " to the side)"
                elseif b.sf == a.sf then why = "both face " .. a.sf
                elseif ahead > 1 and b.sf ~= T.OPPOSITE[a.sf] then why = "not facing back (they face " .. a.sf .. " and " .. tostring(b.sf) .. ")"
                elseif a.freedAngel == b.id or b.freedAngel == a.id then why = "they just broke free of each other"
                elseif not T.clearLine(getCell(), a.px, a.py, a.pz, b.px, b.py) then why = "wall or closed door between" end
                if why == nil then
                    if bestD == nil or ahead < bestD then best, bestD = b, ahead end
                elseif T.cfg("DebugLog") and now >= (r.pairLogMs or 0) then
                    r.pairLogMs = now + 5000
                    T.dbg("Angel " .. a.id .. " at " .. a.px .. "," .. a.py .. " and Angel " .. b.id .. " at " .. b.px .. "," .. b.py
                        .. " don't hold each other: " .. why)
                end
            end
        end
    end
    return best, bestD
end

-- Run fn and note its time by name, for the lag log (FMGThingsInTheDarkTiming).
local function timed(name, fn, ...)
    local t0 = T.Timing.start()
    local v1, v2, v3, v4, v5 = fn(...)
    T.Timing.detail(name, t0)
    return v1, v2, v3, v4, v5
end

local function tickOut(a, r, now, seen)
    if r.form == nil then r.form = "pending" end   -- fresh runtime (after a restart): its statue is picked up on load
    -- its area unloaded, or the statue is gone: pick it up again, or put it back, once the square is loaded
    if r.form == "tile" and liveStatue(a, r) == nil then r.form = "pending" end
    local x, y, z = A.position(a)
    if not anyoneNear(x, y, deactivateTiles()) then
        r.hunting = nil
        -- a trapped Angel stays put however long nobody counts (away, or god mode on); its wait to go home starts only once
        -- it is free (owner, 2026-12-25: with the hold time at 0 = never, pairs still went home after a day)
        if a.trap and stillTrapped(a, r, x, y, getGameTime():getWorldAgeHours()) then
            a.aloneSince, r.trapped = nil, true
            return
        end
        r.trapped = false
        return waitAlone(a, r, x, y)
    end
    if a.aloneSince then
        T.log("Angel " .. a.id .. " has a player within " .. deactivateTiles() .. " tiles again after "
            .. string.format("%.1f", getGameTime():getWorldAgeHours() - a.aloneSince) .. " in-game hours alone; the hunt resumes")
        a.aloneSince = nil
    end
    local target, d = closestPlayer(x, y)
    r.hunting = target and not a.trap and T.playerKey(target) or nil   -- whose cues it makes (voiceFor)

    -- SINISTER CHORD when it moves into range (re-armed once it is farther again). Owner, 2026-12-20: only when the
    -- Angel closes in, not when a player walks up to its statue: coming within range while it stands still disarms it.
    if target then
        local close = T.cfg("CloseTiles")
        if d <= close then
            if r.chordArmed then
                r.chordArmed = false
                if r.form == "ghost" then A.cue(a, CFG.cues.close, x, y, z) end
            end
        elseif d > close + 0.5 then
            r.chordArmed = true
        end
    end

    local tracking = target ~= nil and d <= T.cfg("TrackTiles") and not seen and not a.trap

    -- moving where nothing is loaded: on until a player is close enough for its area to load, then land near there
    if r.form == "paper" then
        if not areaLoaded(x, y, A.LAND_TILES) then
            if tracking then trackStep(a, r, target, now) end
            return
        end
        local sq = freeNear(a, x, y, z)
        if sq == nil then
            if tracking then trackStep(a, r, target, now) end   -- nothing free to land on yet: keep coming
            return
        end
        a.px, a.py, a.pz = sq:getX(), sq:getY(), sq:getZ()
        r.form = "pending"
        T.dbg("Angel " .. a.id .. " back in loaded range at " .. a.px .. "," .. a.py .. "," .. a.pz)
        x, y, z = a.px, a.py, a.pz
    end

    -- a statue whose square wasn't loaded: pick up the saved one, or put it back, once the square is there
    if r.form == "pending" then
        local sq = square(x, y, z)
        if sq == nil then
            if tracking and not areaLoaded(x, y) then startTracking(a, r, target, d, now) end
            return
        end
        local saved = findObject(sq, function(o)
            return T.isPiece(o) and not T.isPedestal(o) and o:getModData().fmgTitDAngel == a.id
        end)
        if saved then
            r.piece, r.form = saved, "tile"
            T.dbg("Angel " .. a.id .. " statue found at " .. x .. "," .. y)
        else
            if not sq:isFree(false) then
                local free = freeNear(a, x, y, z)
                if free then a.px, a.py, a.pz = free:getX(), free:getY(), free:getZ() end
            end
            T.dbg("Angel " .. a.id .. " puts its statue back at " .. a.px .. "," .. a.py .. (a.trap and " (still trapped)" or ""))
            A.toTile(a, r, nil, a.trap, true)
        end
        return
    end
    if r.form == "tile" and not seen then
        unstack(a, r)
        x, y, z = A.position(a)
    end

    -- Hold still as a statue: seen or just seen, trapped, nobody to hunt, or its area could unload.
    -- it looks toward its target (or, with none, the way its statue faces)
    local lookX, lookY
    if target then lookX, lookY = target:getX(), target:getY() else lookX, lookY = T.lookPoint(x, y, a.facing) end
    local hours = getGameTime():getWorldAgeHours()
    local trapped = a.trap ~= nil and stillTrapped(a, r, x, y, hours)
    if a.freedFrom and hours >= (a.freedUntil or 0) then a.freedFrom, a.freedUntil = nil, nil end
    if a.freedAngel and hours >= (a.freedAngelUntil or 0) then a.freedAngel, a.freedAngelUntil = nil, nil end
    -- a statue that hasn't moved is checked once a second, a moving Angel every time
    local spot = x .. "," .. y .. "," .. z
    if not a.trap and (r.form ~= "tile" or r.trapSpot ~= spot or now - (r.trapMs or 0) >= 1000) then
        r.trapSpot, r.trapMs = spot, now
        local hit, mx, my, how, mfacing = timed("mirror check", T.isTrapped, x, y, z, lookX, lookY, a.freedFrom)
        if hit then
            a.freedFrom, a.freedUntil = nil, nil
            trapped, r.trapChecked = true, true
            r.hunting = nil
            a.trap = { x = mx, y = my, z = z, since = hours, facing = mfacing }
            T.log("Angel " .. a.id .. " trapped by a mirror at " .. x .. "," .. y .. ": " .. how
                .. " of " .. mx .. "," .. my .. "," .. z .. " (" .. describe(square(mx, my, z)) .. "); held until it is moved"
                .. (holdHours("TrapDays") and (" or for " .. T.cfg("TrapDays") .. " in-game day(s)") or " (never breaks free)"))
            -- turn the statue to the mirror
            if r.form == "ghost" then
                A.toTile(a, r, target, a.trap)
            elseif r.form == "tile" and statueSquare(a, r) then
                placeStatue(a, r, statueSquare(a, r), target, a.trap)
            end
            S.trapXp(target, { a })
        end
    end
    local other, apart = timed("pair check", faceToFace, a, r, now)
    if other then
        a.trap = { angel = other.id, x = other.px, y = other.py, z = other.pz, since = hours }
        other.trap = { angel = a.id, x = a.px, y = a.py, z = a.pz, since = hours }
        trapped = true
        r.hunting, runOf(other).hunting = nil, nil
        T.log("Angels " .. a.id .. " (" .. a.look .. " at " .. a.px .. "," .. a.py .. ") and " .. other.id .. " (" .. other.look .. " at "
            .. other.px .. "," .. other.py .. ") face each other (" .. a.sf .. " and " .. other.sf .. ") " .. apart .. " tile(s) apart and hold each other"
            .. (holdHours("AngelTrapDays") and (" for " .. T.cfg("AngelTrapDays") .. " in-game day(s)") or " (never break free)"))
        S.trapXp(target, { a, other })
    end
    r.trapped = trapped
    -- debug: each mirror nearby once per 10 s, with the reason it does or doesn't trap
    -- (each Angel every 2 s only, and one Angel per tick: it checks 121 squares)
    if T.cfg("DebugLog") and not trapped and now - (r.mirrorScanMs or 0) >= 2000 and A.reportTick ~= now then
        r.mirrorScanMs, A.reportTick = now, now
        r.mirrorLogged = r.mirrorLogged or {}
        for _, m in ipairs(timed("mirror log", T.mirrorReport, x, y, z, lookX, lookY)) do
            local key = m.x .. "," .. m.y .. "," .. z
            if (r.mirrorLogged[key] or 0) <= now then
                r.mirrorLogged[key] = now + 10000
                T.dbg("Angel " .. a.id .. " at " .. x .. "," .. y .. " sees mirror at " .. key .. " (" .. describe(square(m.x, m.y, z)) .. "): " .. m.why
                    .. (a.freedFrom == key and " [ignored for now: it just broke free of it]" or ""))
            end
        end
    end
    if tracking and not trapped and not areaLoaded(x, y) and now - r.lastSeenMs >= A.UNSEEN_TO_MOVE_MS then
        return startTracking(a, r, target, d, now)
    end
    local frozen = seen or now - r.lastSeenMs < A.UNSEEN_TO_MOVE_MS or target == nil or trapped
        or not areaLoaded(x, y)
    if frozen then
        if r.form == "ghost" then timed("statue", A.toTile, a, r, target, a.trap) end
        return
    end
    if r.form == "tile" then return timed("start moving", A.toGhost, a, r) end

    -- moving: along the server's own route (owner, 2026-12-20)
    local dt = math.min(now - (r.moveMs or now), 1000) / 1000
    r.moveMs = now
    -- owner, 2026-12-20: farther than SprintTiles from its target it sprints, closer it walks
    local sprint = d > T.cfg("SprintTiles")
    if r.sprint ~= sprint then
        r.sprint = sprint
        T.dbg("Angel " .. a.id .. (sprint and " sprints" or " walks"))
    end
    if timed("stairs", takeStairs, a, r, target, now) then
        setPos(a, r, r.gx, r.gy, r.gz)
        return
    end

    local td = T.dist(r.gx, r.gy, target:getX(), target:getY())
    if td <= A.GRAB_TILES and math.floor(target:getZ()) == r.gz then
        T.log("Angel " .. a.id .. " caught " .. T.playerKey(target))
        A.goHome(a, "caught a player")
        if S.Grab then S.Grab.start(target, a) end
        return
    end

    local gx, gy = timed("goal", walkGoal, a, r, target, now)
    local speed = sprint and T.cfg("SprintSpeed") or T.cfg("WalkSpeed")
    -- another Angel has had the next tile for a while: a way round it, else pass through to a free tile beyond it
    local held = r.blockedMs and now - r.blockedMs or 0
    if held >= A.BLOCKED_CLIP_MS and now - (r.clipMs or 0) >= A.CLIP_PAUSE_MS then
        T.dbg("Angel " .. a.id .. " held up by another Angel for " .. held .. " ms")
        clipThrough(a, r, target, gx, gy)
        setPos(a, r, r.gx, r.gy, r.gz)
        return
    end
    -- the last search found nothing nearer than where it stands
    if r.needClip then
        if now - (r.clipMs or 0) < A.CLIP_PAUSE_MS then return end
        r.needClip = nil
        clipThrough(a, r, target, gx, gy)
        setPos(a, r, r.gx, r.gy, r.gz)
    end
    if r.search == nil then
        local why = nil
        if r.route == nil then why = "first route"
        elseif r.routeI > #r.route then why = "end of route"
        elseif now - r.searchMs >= A.PATH_REFRESH_MS * (r.routeFound and 1 or 2) then why = "refresh"
        elseif now - r.searchMs >= A.PATH_MIN_MS * (r.routeFound and 1 or 2)
            and T.dist(gx, gy, r.goalX, r.goalY) > math.max(A.GOAL_MOVED_TILES, td * 0.2) then why = "goal moved" end
        if held >= A.BLOCKED_SEARCH_MS and why ~= "first route" then
            why = now - r.searchMs >= A.PATH_MIN_MS and "round another Angel" or nil
        end
        if why and (why ~= "end of route" or now - r.searchMs >= 250) then
            timed("search set-up", A.startSearch, a, r, target, gx, gy, speed, why)
        end
    end

    local went, blocked = timed("step", ghostStep, a, r, speed, dt)
    setPos(a, r, r.gx, r.gy, r.gz)
    if r.search and r.search.round and went > 0 then r.search = nil end   -- the way is free again
    if not blocked or went > 0 then r.blockedMs = nil end
    if blocked and r.blockedMs == nil then r.blockedMs = now end
    r.moved = (r.moved or 0) + went
    local every = T.cfg("StepTiles")
    if r.moved >= every then
        r.moved = r.moved - every
        local list = CFG.cues.step
        A.cue(a, list[ZombRand(#list) + 1], math.floor(r.gx), math.floor(r.gy), r.gz)
    end
end

-- Set up a route search; A.runSearches does the work a little each tick. With a route under way the new one starts at the
-- tile it will be on in a second and joins on there, so it keeps walking.
function A.startSearch(a, r, target, gx, gy, speed, why)
    local taken, soft = othersAt(a)
    local round = why == "round another Angel"
    local sx, sy, from = math.floor(r.gx), math.floor(r.gy), nil
    if not round and r.route and r.routeI <= #r.route then
        from = math.min(#r.route, r.routeI + math.ceil(speed * A.SEARCH_AHEAD_S) - 1)
        sx, sy = r.route[from][1], r.route[from][2]
    end
    local px, py = target:getX(), target:getY()
    local near = { x = px, y = py, tiles = math.max(A.LOADED_TILES - 2, math.abs(sx - px) + 1, math.abs(sy - py) + 1) }
    local s = newSearch(sx, sy, r.gz, math.floor(gx), math.floor(gy), not r.noSpread and soft or nil, round and taken or nil, near)
    A.searchSeq = (A.searchSeq or 0) + 1
    s.seq, s.from, s.round, s.why, s.gx, s.gy, s.t0 = A.searchSeq, from, round, why, gx, gy, T.now()
    r.search = s
end

local function finishSearch(a, r, s)
    r.search = nil
    r.searchMs = T.now()
    -- (a search that ran into its limit goes without the spreading costs next time: they make it look further)
    r.noSpread = not s.found and s.nodes >= A.PATH_MAX_NODES and not r.noSpread or nil
    -- no way round the other Angel: keep the route and go on waiting in line
    if not s.round or s.found then
        r.goalX, r.goalY = s.gx, s.gy
        if s.from then
            local joined = {}
            for i = r.routeI, s.from do joined[#joined + 1] = r.route[i] end
            for _, n in ipairs(s.route or {}) do joined[#joined + 1] = n end
            r.route, r.routeI, r.routeFound = joined, 1, s.found
        else
            r.route, r.routeI, r.routeFound = s.route, 1, s.found
            r.needClip = s.route == nil or nil
        end
    end
    if T.cfg("DebugLog") then
        T.dbg("Angel " .. a.id .. " route (" .. s.why .. ") from " .. s.sx .. "," .. s.sy .. "," .. s.z .. " toward " .. s.tx .. "," .. s.ty .. ": "
            .. (s.route == nil and "no square nearer" or (#s.route .. " squares" .. (s.found and "" or ", ends short of it")))
            .. " (looked at " .. s.nodes .. " squares in " .. s.ms .. " ms over " .. s.ticks .. " tick(s), ready after " .. (T.now() - s.t0) .. " ms)")
    end
end

-- Every server tick: work on the searches under way, at most SEARCH_MS in all. Angels standing still without a route
-- come first, then in the order they asked.
function A.runSearches()
    local list = {}
    for _, a in pairs(S.getData().angels) do
        local r = A.run[a.id]
        if r and r.search then
            if a.state == "out" and r.form == "ghost" then list[#list + 1] = { a, r, r.search } else r.search = nil end
        end
    end
    if #list == 0 then return end
    table.sort(list, function(p, q)
        local pf, qf = p[3].from and 1 or 0, q[3].from and 1 or 0
        if pf ~= qf then return pf < qf end
        return p[3].seq < q[3].seq
    end)
    local now = T.now()
    local late = false
    for _, e in ipairs(list) do late = late or now - e[3].t0 > A.SEARCH_LATE_MS end
    local untilMs = now + (isServer() and A.SEARCH_MS or A.SEARCH_MS_SP) * (late and 2 or 1)
    for _, e in ipairs(list) do
        local s = e[3]
        s.enough = now - s.t0 > A.SEARCH_GIVE_UP_MS and 300 or A.PATH_MAX_NODES
        if runSearch(s, untilMs) then finishSearch(e[1], e[2], e[3]) end
        if T.now() >= untilMs then return end
    end
end

function A.tick(now)
    local data = S.getData()
    lookAnew()
    for _, a in pairs(data.angels) do
        if a.state == "restore" then
            -- only once its home is loaded (until v0.5.5 it tried, and logged a line, ten times a second for each one)
            if square(a.hx, a.hy, a.hz) then A.goHome(a, "finishing restore") end
        else
            local r = runOf(a)
            local t0 = T.Timing.start()
            local seen = isSeen(r, now)
            if seen then r.lastSeenMs = now end
            if a.state == "dormant" then
                tickDormant(a, r, now, seen)
            elseif a.state == "out" then
                local ok, err = pcall(tickOut, a, r, now, seen)
                if not ok then T.log("Angel " .. a.id .. " tick error: " .. tostring(err)) end
            end
            T.Timing.slowest("Angel " .. a.id, t0)
        end
    end
    A.flushWakes(now)
end

-- Positions for each player's vision check: angels within 60 tiles. x, y, z is the statue; wx, wy, wz its moving spot
-- while it moves (facing either one freezes it).
function A.positionsFor(player)
    local list = {}
    local px, py = player:getX(), player:getY()
    for _, a in pairs(S.getData().angels) do
        if a.state == "dormant" or a.state == "out" then
            local r = A.run[a.id]
            local x, y, z = A.position(a)
            local sq = r and statueSquare(a, r)
            if sq then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
            if T.dist(px, py, x, y) <= A.CUE_TILES then
                local e = { id = a.id, x = x, y = y, z = z }
                if r and r.form == "ghost" then
                    e.wx, e.wy, e.wz = math.floor(r.gx), math.floor(r.gy), r.gz
                end
                list[#list + 1] = e
            end
        end
    end
    return list
end

-- Map hooks: gravestones found as the map loads, placed or picked up by players --------------------
local function onGraveLoaded(obj)
    if T.isPiece(obj) then return S.whenReady(function() A.onPieceLoad(obj) end) end
    local sq = obj:getSquare()
    if sq == nil then return end
    local facing = CFG.facingOfGrave[T.spriteName(obj)]
    local zone = obj:hasModData() and obj:getModData().fmgTitDZone or nil
    S.whenReady(function()
        local known = A.byKey(homeKey(sq:getX(), sq:getY(), sq:getZ()))
        local a = A.ensure(sq:getX(), sq:getY(), sq:getZ(), facing, "map")
        if not known and zone then a.zone = S.Zones.idNow(zone) end     -- a zone's gravestone whose record was lost: it still counts
    end)
end

local function onPieceSpriteLoaded(obj)
    if T.isPiece(obj) then S.whenReady(function() A.onPieceLoad(obj) end) end
end

local graveList, pieceList = {}, {}
for sprite in pairs(CFG.graveSet) do graveList[#graveList + 1] = sprite end
-- every tile of our own: all looks and the pedestal (until 0.5.0 calm and the pedestal were left out, so a calm statue
-- was lost track of after its area reloaded and stayed behind as a second one, RM-13)
for sprite in pairs(CFG.pieceSprites) do
    if not CFG.graveSet[sprite] then pieceList[#pieceList + 1] = sprite end
end
MapObjects.OnLoadWithSprite(graveList, onGraveLoaded, 5)
MapObjects.OnNewWithSprite(graveList, onGraveLoaded, 5)
if #pieceList > 0 then MapObjects.OnLoadWithSprite(pieceList, onPieceSpriteLoaded, 5) end

Events.OnObjectAdded.Add(function(obj)
    if S.data == nil or S.editing > 0 or not T.isGrave(obj) then return end
    local sq = obj:getSquare()
    if sq == nil then return end
    -- moved by a player: it no longer belongs to a zone (owner, 2026-12-31)
    if obj:hasModData() then obj:getModData().fmgTitDZone = nil end
    -- not one of the map's own: a map reset takes it away for good (owner, 2026-12-31, test AZ7)
    A.ensure(sq:getX(), sq:getY(), sq:getZ(), CFG.facingOfGrave[T.spriteName(obj)], "placed by a player").moved = true
end)

Events.OnObjectAboutToBeRemoved.Add(function(obj)
    if S.data == nil or S.editing > 0 or not T.isGrave(obj) then return end
    local sq = obj:getSquare()
    if sq == nil then return end
    local a = A.byKey(homeKey(sq:getX(), sq:getY(), sq:getZ()))
    if a and a.state == "dormant" then A.forget(a, "gravestone picked up") end
end)

-- Before the game saves (quitting single player, a server save): a moving Angel becomes a statue where it stands,
-- so the save holds the statue.
Events.OnSave.Add(function()
    if S.data == nil then return end
    for _, a in pairs(S.getData().angels) do
        local r = A.run[a.id]
        if a.state == "out" and r and r.form == "ghost" then
            local ok, err = pcall(A.toTile, a, r, nil)
            if not ok then T.log("Angel " .. a.id .. ": statue before save failed: " .. tostring(err)) end
        end
    end
end)
