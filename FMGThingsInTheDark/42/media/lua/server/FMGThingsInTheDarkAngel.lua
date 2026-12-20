-- FMG Things in the Dark: the Weeping Angel brain (server side; also runs in single player).
-- States: dormant (gravestone whole) -> countdown (seen once, 30 s) -> out (separated, hunting) -> home again.
-- While out players only ever see a statue tile; while nobody sees it an invisible, silent zombie walks for it and the
-- statue stays where it was last seen until someone faces it again. It walks with the game's path finding and passes through a wall, door or floor only when stuck. Where its area isn't loaded it stays a statue.
if isClient() then return end

local T = FMGThingsInTheDark
T.Server = T.Server or {}
local S = T.Server
local A = {}
S.Angel = A
local CFG = T.Angel

A.run = {}                  -- runtime per angel id (not saved): seen, form, zombie, piece, cue counters
A.SEEN_MS = 1200            -- a "seen" report counts this long
A.UNSEEN_TO_MOVE_MS = 400   -- nobody sees it this long before it turns zombie and moves
-- Owner, 2026-12-19: while out, it hunts the closest player who counts within the DeactivateTiles setting (default
-- 200) with normal zombie path finding (doors, stairs); only when it is stuck does it pass through the wall, door or
-- floor in its way. Nobody within that range: it waits as a statue where it is and goes home (gravestone whole) only
-- after ReturnDays in-game days alone (owner, 2026-12-20, RM-12). Where its area isn't loaded it stays a statue where
-- it was last, and moves on once a player is close enough to load it.
A.REPATH_MS = 1000
A.STUCK_MS = 2000           -- no progress this long while walking: it passes through what blocks it
A.STUCK_MIN_TILES = 0.3     -- less than this moved in one REPATH_MS counts as no progress
-- Test 2026-12-20 (church pews, hosted): asking for a new path every second kept it turning in place among the pews,
-- and pacing back and forth counted as progress. Like Project A-Life (ALifeMovement): keep the path it has and ask for
-- a new one only when its goal moved, it stopped, or now and then; never leaving a small circle counts as stuck too.
A.GOAL_MOVED_TILES = 1.5    -- its goal moved this far from the last path's end: new path
A.PATH_REFRESH_MS = 4000    -- otherwise a new path this often at most
A.JITTER_TILES = 1.0        -- never got this far from one spot ...
A.JITTER_MS = 4000          -- ... for this long while away from its target: stuck, even if it shuffles about
A.CLIP_TILES = { 2.0, 1.5, 1.0 }   -- tried in this order along the line to its target
A.CLIP_FAR_TILES = { 4.0, 3.0 }     -- tried first when it was stuck again right after passing through
A.CLIP_RING = 3                     -- nothing free on the line: any free square this close that is nearer its goal
-- The game loads 13 to 19 chunks of 8 tiles around each player, by screen size (IsoChunkMap.CalcChunkWidth): at
-- least 48 tiles out in each direction. Beyond 44 (square distance) from every player who counts, its zombie could
-- unload and the game would save it as a plain zombie (ZombiePopulationManager keeps no mod data), so it waits as a
-- statue there.
A.LOADED_TILES = 44
-- Owner, 2026-12-20: once a mirror traps it, it stays trapped facing the mirror until someone takes the mirror away or a
-- set number of in-game days has passed (sandbox TrapDays, 1 to 7; 0 = never). Once free it can be trapped again
-- (owner, 2026-12-20: otherwise a player could never escape it); it only ignores the mirror that held it for
-- A.FREED_HOURS, so it can leave that mirror's line instead of being caught by it again at once.
A.FREED_HOURS = 1
local function trapHours()
    local days = tonumber(T.cfg("TrapDays")) or 1
    if days <= 0 then return nil end
    return days * 24
end
A.LAND_TILES = 38           -- tracking out of range lands only this close, so it doesn't flip at the edge (test 2026-12-20)
A.GRAB_TILES = 1.2
-- Owner, 2026-12-19: at a staircase it doesn't climb step by step; from the foot it goes straight to the landing at the
-- top, and from the top straight to the foot (one flight at a time, toward its target's floor).
A.STAIRS_PAUSE_MS = 1500    -- after one flight, wait this long before the next
A.STAIRS_SCAN_TILES = 25    -- with its target on another floor it heads for the best staircase this close
A.STAIRS_GOAL_MS = 3000     -- how long a chosen staircase is kept before looking again
A.CUE_TILES = 60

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
local function addTile(sq, sprite, angelId)
    local obj = IsoObject.new(getCell(), sq, sprite)
    if angelId then
        local md = obj:getModData()
        md.fmgTitD = "piece"
        md.fmgTitDAngel = angelId
    end
    sq:AddTileObject(obj)
    obj:transmitCompleteItemToClients()
    return obj
end

local function removeObject(obj)
    local sq = obj and obj:getSquare()
    if sq then sq:transmitRemoveItemFromSquare(obj) end
end

local function removeZombie(zed)
    if zed == nil then return end
    pcall(function()
        zed:removeFromWorld()
        zed:removeFromSquare()
    end)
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

-- Where the Angel is right now (whole tiles): its zombie while it moves, else its last spot, else home.
function A.position(a)
    local r = A.run[a.id]
    if a.state == "out" then
        local zed = r and r.zombie
        if zed then return math.floor(zed:getX()), math.floor(zed:getY()), math.floor(zed:getZ()) end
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
    if a.state == "out" and r.form == "zombie" and r.zombie then
        local zx, zy = r.zombie:getX(), r.zombie:getY()
        local ok, err = pcall(A.toTile, a, r, (closestPlayer(zx, zy)))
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
function A.cue(name, x, y, z)
    for _, p in ipairs(T.players()) do
        if T.dist(p:getX(), p:getY(), x, y) <= A.CUE_TILES then
            T.toClient(p, "cue", { s = name, x = x, y = y, z = z })
        end
    end
    T.dbg("cue " .. name .. " at " .. x .. "," .. y)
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

-- Walk towards (x, y, z) with the game's path finding. Setting only the path goal leaves the zombie standing (test
-- 2026-12-19); start the walk the way Project A-Life does: goal, bPathfind on, PathFindState (ALifeMovement.lua).
local function walkTo(zed, x, y, z)
    zed:setUseless(true)
    pcall(function() zed:setTarget(nil) end)
    zed:getPathFindBehavior2():pathToLocationF(x, y, z)
    pcall(function() zed:setVariable("bPathfind", true) end)
    if PathFindState ~= nil then zed:changeState(PathFindState.instance()) end
end

-- Put the zombie at (x, y, z) directly, through walls (used only when it is stuck): the way the game's teleportTo does it, but with decimals so
-- the steps are smooth (IsoGameCharacter.teleportTo: setX/Y/Z, setLastX/Y, ensureOnTile).
local function placeZombie(zed, x, y, z, faceX, faceY)
    zed:setUseless(true)
    pcall(function() zed:setTarget(nil) end)
    zed:setX(x)
    zed:setY(y)
    zed:setZ(z)
    zed:setLastX(x)
    zed:setLastY(y)
    -- The character keeps its cached square (current / last) until it moves on; ensureOnTile only fills an empty one.
    -- Left on the stair below, the game's stair and fall code put it back on that floor within a frame (test
    -- 2026-12-20: every jump up ended on the ground floor under the landing). Point both at the new square.
    local sq = square(math.floor(x), math.floor(y), math.floor(z))
    pcall(function()
        zed:setLastZ(z)
        if sq then
            zed:setCurrent(sq)
            zed:setLast(sq)
            zed:setMovingSquareNow()
        end
    end)
    zed:ensureOnTile()
    -- facing its own spot prints "faceLocationF at itself!" with a stack trace in the server log
    if faceX and T.dist(x, y, faceX, faceY) > 0.1 then pcall(function() zed:faceLocationF(faceX, faceY) end) end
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

-- Every piece of this Angel on a square.
local function removePieces(sq, id)
    if sq == nil then return 0 end
    local found = {}
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if T.isPiece(o) and o:getModData().fmgTitDAngel == id then found[#found + 1] = o end
    end
    for _, o in ipairs(found) do removeObject(o) end
    return #found
end

-- Form changes ------------------------------------------------------------------------------------
-- Owner, 2026-12-19: players only ever see the statue. While it moves, an invisible, silent zombie walks the path
-- (setDoRender(false): both renderers skip it; every game hides its own copy, see the client). The statue stays where
-- it was last seen; the moment a player faces the statue or the walker, the walker goes and the statue stands where
-- the walker was (owner, 2026-12-19: it must never be seen moving, not even at the edge of the screen).
-- Forms while out: "zombie" (moving), "tile" (standing still), "pending" (its square isn't loaded, or its saved
-- statue isn't found yet after a restart: put back or picked up as soon as the square loads).
local function setPos(a, r, x, y, z)
    a.px, a.py, a.pz = math.floor(x), math.floor(y), math.floor(z)
end

-- Has its walker left the world (unloaded, removed, dead)? Not isExistInTheWorld(): that reads a square field a hosted
-- or dedicated server fills in only later, so there a fresh walker counted as gone within 0.3 s and was respawned every
-- second without ever moving (hosted test, 2026-12-20). The cell's zombie list is the same on both sides.
local function zombieGone(zed)
    if zed == nil or zed:isDead() then return true end
    local cell = getCell()
    local list = cell and cell:getZombieList()
    return list ~= nil and not list:contains(zed)
end

local function hideZombie(zed)
    zed:setDoRender(false)
    pcall(function() zed:getEmitter():stopAll() end)
end

-- The statue on square sq, turned toward its target. Menacing within CloseTiles of its target: it gets there only
-- by moving unseen, so walking up to a statue you watch never changes it (a statue that isn't moving isn't redrawn).
local function placeStatue(a, r, sq, target, mirror)
    local facing, look = a.facing, "calm"
    if mirror then
        -- trapped: it turns to the mirror and keeps its look
        facing = T.facingTowards(sq:getX(), sq:getY(), mirror.x, mirror.y)
        look = a.look or "calm"
    elseif target then
        facing = T.facingTowards(sq:getX(), sq:getY(), target:getX(), target:getY())
        -- owner, 2026-12-20: menacing only on the target's own floor
        if math.floor(target:getZ()) == sq:getZ()
            and T.dist(sq:getX(), sq:getY(), target:getX(), target:getY()) <= T.cfg("CloseTiles") then look = "menace" end
    end
    local sprite = (look == "menace" and CFG.menaceByFacing or CFG.statueByFacing)[facing]
    local old = r.piece
    if old and old:getSquare() == sq and T.spriteName(old) == sprite then return end
    edit("statue", function()
        if old then removeObject(old) end
        removePieces(sq, a.id)
        r.piece = addTile(sq, sprite, a.id)
    end)
    if a.look ~= look then T.dbg("Angel " .. a.id .. " now " .. look .. " at " .. sq:getX() .. "," .. sq:getY()) end
    a.look = look
end

local function spawnZombie(a, r)
    local list = addZombiesInOutfit(a.px, a.py, a.pz, 1, nil, 100)
    local zed = list and list:size() > 0 and list:get(0) or nil
    if zed == nil then
        T.log("Angel " .. a.id .. ": zombie spawn failed at " .. a.px .. "," .. a.py)
        return false
    end
    hideZombie(zed)
    zed:setUseless(true)
    zed:setAvoidDamage(true)
    pcall(function() zed:setWalkType("1") end)
    pcall(function() zed:setTarget(nil) end)
    zed:getModData().fmgTitDAngel = a.id
    r.zombie = zed
    r.form = "zombie"
    r.lastX, r.lastY = zed:getX(), zed:getY()
    r.checkX, r.checkY, r.stuckMs = zed:getX(), zed:getY(), 0
    r.anchorX, r.anchorY, r.anchorMs = zed:getX(), zed:getY(), T.now()
    r.goalX, r.walkMs = nil, nil
    r.pathMs = 0
    r.sprint = nil
    return true
end

-- Where the statue stands (players look for this square), or nil.
local function statueSquare(r)
    local piece = r.piece
    return piece and piece:getSquare() or nil
end

-- Nobody sees it: the invisible walker starts at its spot; the statue stays there until someone faces it again.
function A.toZombie(a, r)
    if r.zombie then removeZombie(r.zombie) r.zombie = nil end
    if spawnZombie(a, r) then
        T.dbg("Angel " .. a.id .. " moving from " .. a.px .. "," .. a.py)
    end
end

-- Seen (or nothing to hunt): the walker goes and the statue stands where the walker was.
function A.toTile(a, r, target, mirror)
    local zed = r.zombie
    local sq = (zed and zed:getCurrentSquare()) or statueSquare(r) or square(a.px, a.py, a.pz)
    if zed then
        removeZombie(zed)
        r.zombie = nil
    end
    if sq == nil then
        if r.piece then
            local piece = r.piece
            edit("remove statue", function() removeObject(piece) end)
            r.piece = nil
        end
        r.form = "pending"
        T.dbg("Angel " .. a.id .. " waits at " .. tostring(a.px) .. "," .. tostring(a.py) .. " (square not loaded)")
        return
    end
    setPos(a, r, sq:getX(), sq:getY(), sq:getZ())
    if statueSquare(r) ~= sq or mirror then placeStatue(a, r, sq, target, mirror) end
    r.form = "tile"
    T.dbg("Angel " .. a.id .. " frozen as " .. tostring(a.look) .. " statue at " .. a.px .. "," .. a.py)
end

-- Stuck: pass through what blocks it, along the line to its target (or straight up / down to its target's floor
-- when it stands under or over it). Lands only where a zombie can stand.
local function clipThrough(a, r, zed, target, gx, gy)
    local zx, zy, zz = zed:getX(), zed:getY(), math.floor(zed:getZ())
    local tx, ty, tz = target:getX(), target:getY(), math.floor(target:getZ())
    if gx and tz ~= zz then tx, ty = gx, gy end   -- heading for a staircase: pass through toward it
    local d = T.dist(zx, zy, tx, ty)
    local tries = {}
    if tz ~= zz and d < 1.5 then tries[#tries + 1] = { tx, ty, tz } end
    -- stuck again soon after passing through (a long fence, a hedge row): take longer steps first
    local again = r.clipMs and T.now() - r.clipMs < A.STUCK_MS * 2
    local steps = {}
    if again then for _, st in ipairs(A.CLIP_FAR_TILES) do steps[#steps + 1] = st end end
    for _, st in ipairs(A.CLIP_TILES) do steps[#steps + 1] = st end
    if d > 0 then
        for _, step in ipairs(steps) do
            if step < d then tries[#tries + 1] = { zx + (tx - zx) / d * step, zy + (ty - zy) / d * step, zz } end
        end
    end
    local fx, fy = math.floor(zx), math.floor(zy)
    for _, p in ipairs(tries) do
        local sq = square(math.floor(p[1]), math.floor(p[2]), p[3])
        if sq and sq:isFree(false) and not (sq:getX() == fx and sq:getY() == fy and p[3] == zz) then
            placeZombie(zed, math.floor(p[1]) + 0.5, math.floor(p[2]) + 0.5, p[3], tx, ty)
            r.clipMs = T.now()
            T.dbg("Angel " .. a.id .. " stuck; passed through to " .. sq:getX() .. "," .. sq:getY() .. "," .. p[3])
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
                if sq and sq:isFree(false) then
                    local dd = T.dist(fx + dx + 0.5, fy + dy + 0.5, tx, ty)
                    if dd < bestD - 0.5 then best, bestD = sq, dd end
                end
            end
        end
    end
    if best then
        placeZombie(zed, best:getX() + 0.5, best:getY() + 0.5, zz, tx, ty)
        r.clipMs = T.now()
        T.dbg("Angel " .. a.id .. " stuck; passed through (around) to " .. best:getX() .. "," .. best:getY() .. "," .. zz)
        return true
    end
    T.dbg("Angel " .. a.id .. " stuck and found no square to pass through to")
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

local function findStairGoal(r, zed, target, now)
    local zx, zy, zz = math.floor(zed:getX()), math.floor(zed:getY()), math.floor(zed:getZ())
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
                    if top and top:isFree(false) then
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
                    if landing and foot and foot:isFree(false) and not skip[landing:getX() .. "," .. landing:getY() .. "," .. zz] then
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
local function walkGoal(a, r, zed, target, now)
    local zz, tz = math.floor(zed:getZ()), math.floor(target:getZ())
    if zz == tz then
        r.stairGoal = nil
        return target:getX(), target:getY(), target:getZ()
    end
    if r.stairGoal == nil or r.stairGoal.z ~= zz or r.stairGoal.tz ~= tz or now - r.stairGoal.ms > A.STAIRS_GOAL_MS then
        local g = findStairGoal(r, zed, target, now)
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

-- Owner, 2026-12-20: farther than SprintTiles from its target it sprints, closer it walks (the game's own sprinter and
-- walker speeds: IsoZombie.doSprinter / doFakeShambler).
local function setSpeed(a, r, zed, sprint)
    if r.sprint == sprint then return end
    r.sprint = sprint
    pcall(function()
        if sprint then
            zed:doSprinter()
        else
            zed:doFakeShambler(2)
            zed:setWalkType("1")
        end
    end)
    T.dbg("Angel " .. a.id .. (sprint and " sprints" or " walks"))
end

-- At a staircase while its target is on another floor: straight to the other end of the flight.
local function takeStairs(a, r, zed, target, now)
    if now - (r.stairsMs or 0) < A.STAIRS_PAUSE_MS then return false end
    local zx, zy, zz = math.floor(zed:getX()), math.floor(zed:getY()), math.floor(zed:getZ())
    local tz = math.floor(target:getZ())
    if tz == zz then return false end
    -- only the flight it chose (target's building, not skipped), once it is next to it
    local goal = r.stairGoal and r.stairGoal.z == zz and r.stairGoal.sq or nil
    if goal and T.dist(zed:getX(), zed:getY(), goal:getX() + 0.5, goal:getY() + 0.5) > 1.6 then return false end
    local fromKey = goal and (goal:getX() .. "," .. goal:getY() .. "," .. goal:getZ()) or nil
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
    if dest == nil or not dest:isFree(false) then return false end
    r.stairsMs = now
    placeZombie(zed, dest:getX() + 0.5, dest:getY() + 0.5, dest:getZ(), target:getX(), target:getY())
    r.lastX, r.lastY = zed:getX(), zed:getY()
    r.checkX, r.checkY, r.stuckMs = zed:getX(), zed:getY(), 0
    r.anchorX, r.anchorY, r.anchorMs = zed:getX(), zed:getY(), now
    r.stairGoal = nil
    -- the old path led back down (test 2026-12-20: it walked off the landing and dropped a floor every time)
    pcall(function() zed:getPathFindBehavior2():reset() end)
    r.pathMs = now
    local sx, sy, sz = walkGoal(a, r, zed, target, now)
    walkTo(zed, sx, sy, sz)
    r.goalX, r.goalY, r.goalZ, r.walkMs = sx, sy, sz, now
    r.stairsCheck = { z = dest:getZ(), ms = now, key = fromKey }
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
        if CFG.pedestalByFacing then addTile(hs, CFG.pedestalByFacing[a.facing], a.id) end
    end)
    a.state = "out"
    setPos(a, r, a.hx + 0.5, a.hy + 0.5, a.hz)
    r.moved, r.chordArmed, r.tickMs = 0, true, nil
    if hs then placeStatue(a, r, hs, nil) end   -- the statue stands at home until the walker leaves the square
    T.log("Angel " .. a.id .. " separated from its pedestal at " .. a.homeKey)
    A.toZombie(a, r)
end

-- Back to a whole gravestone at home. If home isn't loaded, finish later (state "restore").
function A.goHome(a, why)
    local r = A.run[a.id]
    if r then
        removeZombie(r.zombie)
        r.zombie = nil
        if r.piece then
            local piece = r.piece
            edit("remove statue", function() removeObject(piece) end)
            r.piece = nil
        end
    end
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
    -- Owner, 2026-12-19: the zombie just disappears and the gravestone stands whole again at home.
    edit("restore gravestone", function()
        removePieces(hs, a.id)
        if findObject(hs, T.isGrave) == nil then addTile(hs, CFG.graveByFacing[a.facing] or CFG.graveByFacing.S, nil) end
    end)
    if findObject(hs, T.isGrave) == nil then
        T.log("Angel " .. a.id .. ": gravestone not rebuilt at " .. a.homeKey .. " (on the square: " .. describe(hs) .. ")")
    end
    a.state = "dormant"
    a.px, a.py, a.pz, a.look = nil, nil, nil, nil
    a.trap, a.freedFrom, a.freedUntil = nil, nil, nil
    a.aloneSince = nil
    A.run[a.id] = nil
    T.log("Angel " .. a.id .. " home asleep at " .. a.homeKey .. " (" .. tostring(why) .. ")")
end

-- A piece loaded from the save (restart or chunk reload). An Angel that is out keeps the statue at its last spot
-- (owner, 2026-12-19: it stays a statue where it was until a player comes back); anything else is a leftover.
function A.onPieceLoad(obj)
    local sq = obj:getSquare()
    if sq == nil then return end
    local id = obj:getModData().fmgTitDAngel
    local a = id and S.getData().angels[id] or nil
    if a and a.state == "out" and a.px == sq:getX() and a.py == sq:getY() and a.pz == sq:getZ() then
        local r = runOf(a)
        if r.piece == obj then return end
        if r.piece == nil and r.form ~= "zombie" then
            r.piece, r.form = obj, "tile"
            T.dbg("Angel " .. a.id .. " statue loaded at " .. sq:getX() .. "," .. sq:getY())
            return
        end
    end
    edit("leftover statue", function() removeObject(obj) end)
    T.log("removed a leftover Angel piece at " .. sq:getX() .. "," .. sq:getY())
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
            A.cue(CFG.cues.wake, a.hx, a.hy, a.hz)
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

-- A free square near (x, y): on floor z first, then the ground floor (for landing after moving where nothing was loaded).
local function freeNear(x, y, z)
    local floors = { z }
    if z ~= 0 then floors[2] = 0 end
    for _, fz in ipairs(floors) do
        for rad = 0, 6 do
            for dx = -rad, rad do
                for dy = -rad, rad do
                    if math.max(math.abs(dx), math.abs(dy)) == rad then
                        local sq = square(x + dx, y + dy, fz)
                        if sq and sq:isFree(false) then return sq end
                    end
                end
            end
        end
    end
    return nil
end

-- Owner, 2026-12-20: within TrackTiles of a player it keeps heading for them even where the map isn't loaded (it would
-- lose them when they ran off). There is no zombie or statue then (nothing can be loaded to hold it): it moves in a
-- straight line at TrackSpeed and lands on a free square once a player is close enough for its area to load.
-- (Replaces the 2026-12-19 rule "where its area unloads it stays a statue".)
local function startTracking(a, r, target, d, now)
    if r.zombie then removeZombie(r.zombie) r.zombie = nil end
    if r.piece then
        local piece = r.piece
        edit("remove statue", function() removeObject(piece) end)
        r.piece = nil
    end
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
    -- its walker becomes a statue on the spot; moving where nothing is loaded ("paper") just stops there
    if r.form == "zombie" then A.toTile(a, r, nil) end
end

local function tickOut(a, r, now, seen)
    if r.form == nil then r.form = "pending" end   -- fresh runtime (after a restart): its statue is picked up on load
    local x, y, z = A.position(a)
    if not anyoneNear(x, y, deactivateTiles()) then
        return waitAlone(a, r, x, y)
    end
    if a.aloneSince then
        T.log("Angel " .. a.id .. " has a player within " .. deactivateTiles() .. " tiles again after "
            .. string.format("%.1f", getGameTime():getWorldAgeHours() - a.aloneSince) .. " in-game hours alone; the hunt resumes")
        a.aloneSince = nil
    end
    local target, d = closestPlayer(x, y)

    -- SINISTER CHORD when it moves into range (re-armed once it is farther again). Owner, 2026-12-20: only when the
    -- Angel closes in, not when a player walks up to its statue: coming within range while it stands still disarms it.
    if target then
        local close = T.cfg("CloseTiles")
        if d <= close then
            if r.chordArmed then
                r.chordArmed = false
                if r.form == "zombie" then A.cue(CFG.cues.close, x, y, z) end
            end
        elseif d > close + 0.5 then
            r.chordArmed = true
        end
    end

    local tracking = target ~= nil and d <= T.cfg("TrackTiles") and not seen

    -- moving where nothing is loaded: on until a player is close enough for its area to load, then land near there
    if r.form == "paper" then
        if not areaLoaded(x, y, A.LAND_TILES) then
            if tracking then trackStep(a, r, target, now) end
            return
        end
        local sq = freeNear(x, y, z)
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
        local saved = findObject(sq, function(o) return T.isPiece(o) and o:getModData().fmgTitDAngel == a.id end)
        if saved then
            r.piece, r.form = saved, "tile"
            T.dbg("Angel " .. a.id .. " statue found at " .. x .. "," .. y)
        else
            if not sq:isFree(false) then
                local free = freeNear(x, y, z)
                if free then a.px, a.py, a.pz = free:getX(), free:getY(), free:getZ() end
            end
            A.toTile(a, r, nil)
        end
        return
    end

    -- its zombie should never unload (it turns to a statue first), but if it did: wait there as a statue
    if r.form == "zombie" and zombieGone(r.zombie) then
        T.log("Angel " .. a.id .. ": its zombie left the world at " .. tostring(a.px) .. "," .. tostring(a.py) .. "; waits there as a statue")
        removeZombie(r.zombie)
        r.zombie, r.form = nil, "pending"
        return
    end

    -- Hold still as a statue: seen or just seen, trapped, nobody to hunt, or its area could unload.
    -- it looks toward its target (or, with none, the way its statue faces)
    local lookX, lookY
    if target then lookX, lookY = target:getX(), target:getY() else lookX, lookY = T.lookPoint(x, y, a.facing) end
    local trapped = false
    local hours = getGameTime():getWorldAgeHours()
    if a.trap then
        local t = a.trap
        local msq = square(t.x, t.y, t.z)
        if msq ~= nil and not T.squareHasMirror(msq) then
            a.trap = nil
            T.log("Angel " .. a.id .. " released: the mirror at " .. t.x .. "," .. t.y .. "," .. t.z .. " is gone")
        elseif trapHours() and hours - t.since >= trapHours() then
            a.trap = nil
            a.freedFrom = t.x .. "," .. t.y .. "," .. t.z
            a.freedUntil = hours + A.FREED_HOURS
            T.log("Angel " .. a.id .. " broke free after " .. T.cfg("TrapDays") .. " in-game day(s) facing the mirror at " .. a.freedFrom
                .. " (ignores that mirror for " .. A.FREED_HOURS .. " in-game hour, then any mirror traps it again)")
        else
            trapped = true   -- its mirror square unloaded counts as still there
        end
    end
    if a.freedFrom and hours >= (a.freedUntil or 0) then a.freedFrom, a.freedUntil = nil, nil end
    if not a.trap then
        local hit, mx, my, mnear = T.isTrapped(x, y, z, lookX, lookY, a.freedFrom)
        if hit then
            a.freedFrom, a.freedUntil = nil, nil
            trapped = true
            a.trap = { x = mx, y = my, z = z, since = hours }
            T.log("Angel " .. a.id .. " trapped by a mirror at " .. x .. "," .. y .. ": " .. (mnear and "next to it" or "in front of it")
                .. " at " .. mx .. "," .. my .. "," .. z .. " (" .. describe(square(mx, my, z)) .. "); held until it is moved"
                .. (trapHours() and (" or for " .. T.cfg("TrapDays") .. " in-game day(s)") or " (never breaks free)"))
            -- turn the statue to the mirror
            if r.form == "zombie" then
                A.toTile(a, r, target, a.trap)
            elseif r.form == "tile" and statueSquare(r) then
                placeStatue(a, r, statueSquare(r), target, a.trap)
            end
        end
    end
    r.trapped = trapped
    -- debug: each mirror nearby once per 10 s, with the reason it does or doesn't trap
    if T.cfg("DebugLog") and not trapped then
        r.mirrorLogged = r.mirrorLogged or {}
        for _, m in ipairs(T.mirrorReport(x, y, z, lookX, lookY)) do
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
        if r.form == "zombie" then A.toTile(a, r, target, a.trap) end
        return
    end
    if r.form == "tile" then return A.toZombie(a, r) end

    -- zombie form: walk with the game's path finding
    local zed = r.zombie
    local zx, zy = zed:getX(), zed:getY()
    r.moved = r.moved + T.dist(zx, zy, r.lastX or zx, r.lastY or zy)
    r.lastX, r.lastY = zx, zy
    local every = T.cfg("StepTiles")
    if r.moved >= every then
        r.moved = r.moved - every
        local list = CFG.cues.step
        A.cue(list[ZombRand(#list) + 1], math.floor(zx), math.floor(zy), math.floor(zed:getZ()))
    end
    setPos(a, r, zx, zy, zed:getZ())
    hideZombie(zed)

    setSpeed(a, r, zed, d > T.cfg("SprintTiles"))
    if r.stairsCheck and now - r.stairsCheck.ms >= 500 then
        local zNow = math.floor(zed:getZ() + 0.05)
        if zNow ~= r.stairsCheck.z then
            T.log("Angel " .. a.id .. " fell back to floor " .. zNow .. " after the stairs (expected " .. r.stairsCheck.z .. ")")
            local key = r.stairsCheck.key
            if key then
                r.stairFalls = r.stairFalls or {}
                r.stairFalls[key] = (r.stairFalls[key] or 0) + 1
                if r.stairFalls[key] >= 2 then
                    r.stairFalls[key] = 0
                    r.stairSkip = r.stairSkip or {}
                    r.stairSkip[key] = now + 60000
                    r.stairGoal = nil
                    T.log("Angel " .. a.id .. " skips the stairs at " .. key .. " for 60 s (no way to its target from the top)")
                end
            end
        end
        r.stairsCheck = nil
    end
    if takeStairs(a, r, zed, target, now) then return end

    if d <= A.GRAB_TILES and math.abs(target:getZ() - zed:getZ()) < 1 then
        T.log("Angel " .. a.id .. " caught " .. T.playerKey(target))
        A.goHome(a, "caught a player")
        if S.Grab then S.Grab.start(target, a) end
        return
    end

    if now - (r.pathMs or 0) >= A.REPATH_MS then
        local elapsed = r.pathMs > 0 and now - r.pathMs or 0
        r.pathMs = now
        -- stuck: hardly moved since the last check while still away from its target
        local away = d > A.GRAB_TILES + 0.5 or math.floor(target:getZ()) ~= math.floor(zed:getZ())
        if T.dist(zx, zy, r.checkX or zx, r.checkY or zy) < A.STUCK_MIN_TILES and away then
            r.stuckMs = (r.stuckMs or 0) + elapsed
        else
            r.stuckMs = 0
        end
        -- pacing about one spot (between pews, test 2026-12-20) is no progress either
        if T.dist(zx, zy, r.anchorX or zx, r.anchorY or zy) >= A.JITTER_TILES or not away then
            r.anchorX, r.anchorY, r.anchorMs = zx, zy, now
        end
        local jitter = now - (r.anchorMs or now) >= A.JITTER_MS
        local gx, gy, gz = walkGoal(a, r, zed, target, now)
        local why = nil
        if r.stuckMs >= A.STUCK_MS or jitter then
            T.dbg("Angel " .. a.id .. (jitter and " kept pacing within " .. A.JITTER_TILES .. " tile for " .. A.JITTER_MS / 1000 .. " s"
                or " made no progress for " .. A.STUCK_MS / 1000 .. " s") .. " at " .. math.floor(zx) .. "," .. math.floor(zy))
            r.stuckMs = 0
            r.anchorX, r.anchorY, r.anchorMs = zx, zy, now
            if clipThrough(a, r, zed, target, gx, gy) then gx, gy, gz = walkGoal(a, r, zed, target, now) end
            why = "stuck"
            r.anchorX, r.anchorY = zed:getX(), zed:getY()
        end
        r.checkX, r.checkY = zed:getX(), zed:getY()
        -- keep the path it has unless its goal moved, it stands idle, it was stuck, or it is due a fresh one
        if why == nil then
            local idle = false
            pcall(function() idle = ZombieIdleState ~= nil and zed:getCurrentState() == ZombieIdleState.instance() end)
            if r.goalX == nil then why = "first path"
            elseif gz ~= r.goalZ or T.dist(gx, gy, r.goalX, r.goalY) > A.GOAL_MOVED_TILES then why = "goal moved"
            elseif idle then why = "idle"
            elseif now - (r.walkMs or 0) >= A.PATH_REFRESH_MS then why = "refresh" end
        end
        if why then
            walkTo(zed, gx, gy, gz)
            r.goalX, r.goalY, r.goalZ, r.walkMs = gx, gy, gz, now
        end
        if T.cfg("DebugLog") then
            T.dbg("Angel " .. a.id .. (why and " new path (" .. why .. ")" or " keeps its path") .. " to " .. T.playerKey(target)
                .. " (" .. string.format("%.1f", d) .. " tiles, state " .. tostring(zed:getCurrentState()) .. ")")
        end
    end
end

function A.tick(now)
    local data = S.getData()
    for _, a in pairs(data.angels) do
        if a.state == "restore" then
            A.goHome(a, "finishing restore")
        else
            local r = runOf(a)
            local seen = isSeen(r, now)
            if seen then r.lastSeenMs = now end
            if a.state == "dormant" then
                tickDormant(a, r, now, seen)
            elseif a.state == "out" then
                local ok, err = pcall(tickOut, a, r, now, seen)
                if not ok then T.log("Angel " .. a.id .. " tick error: " .. tostring(err)) end
            end
        end
    end
end

-- Positions for each player's vision check: angels within 60 tiles. x, y, z is the statue; wx, wy, wz the invisible
-- walker (facing either one freezes it); zid is the walker's online id, so each game can hide and silence its copy.
function A.positionsFor(player)
    local list = {}
    local px, py = player:getX(), player:getY()
    for _, a in pairs(S.getData().angels) do
        if a.state == "dormant" or a.state == "out" then
            local r = A.run[a.id]
            local x, y, z = A.position(a)
            local sq = r and statueSquare(r)
            if sq then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
            if T.dist(px, py, x, y) <= A.CUE_TILES then
                local e = { id = a.id, x = x, y = y, z = z }
                local zed = r and r.zombie
                if zed then
                    e.zid = zed:getOnlineID()
                    e.wx, e.wy, e.wz = math.floor(zed:getX()), math.floor(zed:getY()), math.floor(zed:getZ())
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
    S.whenReady(function() A.ensure(sq:getX(), sq:getY(), sq:getZ(), facing, "map") end)
end

local function onPieceSpriteLoaded(obj)
    if T.isPiece(obj) then S.whenReady(function() A.onPieceLoad(obj) end) end
end

local graveList, menaceList = {}, {}
for sprite in pairs(CFG.graveSet) do graveList[#graveList + 1] = sprite end
for _, sprite in pairs(CFG.menaceByFacing) do
    if not CFG.graveSet[sprite] then menaceList[#menaceList + 1] = sprite end
end
MapObjects.OnLoadWithSprite(graveList, onGraveLoaded, 5)
MapObjects.OnNewWithSprite(graveList, onGraveLoaded, 5)
if #menaceList > 0 then MapObjects.OnLoadWithSprite(menaceList, onPieceSpriteLoaded, 5) end

Events.OnObjectAdded.Add(function(obj)
    if S.data == nil or S.editing > 0 or not T.isGrave(obj) then return end
    local sq = obj:getSquare()
    if sq == nil then return end
    A.ensure(sq:getX(), sq:getY(), sq:getZ(), CFG.facingOfGrave[T.spriteName(obj)], "placed by a player")
end)

Events.OnObjectAboutToBeRemoved.Add(function(obj)
    if S.data == nil or S.editing > 0 or not T.isGrave(obj) then return end
    local sq = obj:getSquare()
    if sq == nil then return end
    local a = A.byKey(homeKey(sq:getX(), sq:getY(), sq:getZ()))
    if a and a.state == "dormant" then A.forget(a, "gravestone picked up") end
end)

-- Before the game saves (quitting single player, a server save): a moving Angel becomes a statue where it stands,
-- so the save holds the statue, never its zombie (the game would keep the zombie as a plain one).
Events.OnSave.Add(function()
    if S.data == nil then return end
    for _, a in pairs(S.getData().angels) do
        local r = A.run[a.id]
        if a.state == "out" and r and r.form == "zombie" then
            local ok, err = pcall(A.toTile, a, r, nil)
            if not ok then T.log("Angel " .. a.id .. ": statue before save failed: " .. tostring(err)) end
        end
    end
end)
