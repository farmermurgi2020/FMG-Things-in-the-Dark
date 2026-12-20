-- FMG Things in the Dark: the Weeping Angel brain (server side; also runs in single player).
-- States: dormant (gravestone whole) -> countdown (seen once, 30 s) -> out (separated, hunting) -> home again.
-- While out it is a statue tile when anyone sees it, and a zombie only while nobody does; it moves straight at its
-- target through walls (no clipping), on paper where its square isn't loaded.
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
-- Owner, 2026-12-19: while out, it moves toward the closest player who counts within the DeactivateTiles setting
-- (default 200), straight through walls (no clipping). Nobody within that range: it goes home, gravestone whole.
-- Where its square is loaded it moves as a zombie pushed along each tick; where it isn't, it moves "on paper" (no
-- object) and appears when the square loads. So its zombie is never saved into the map.
A.SPEED = 1.7               -- tiles a second: the game's walking pace (Claude's choice, to confirm)
A.GRAB_TILES = 1.2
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

local function addTile(sq, sprite, angelId)
    local obj = IsoObject.new(sq, sprite)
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

-- Where the Angel is right now (whole tiles). While out: its runtime position (decimals in r.fx / r.fy / r.fz),
-- else the last saved one (a.px / a.py / a.pz), else home.
function A.position(a)
    local r = A.run[a.id]
    if a.state == "out" then
        if r and r.fx then return math.floor(r.fx), math.floor(r.fy), math.floor(r.fz) end
        if a.px then return a.px, a.py, a.pz end
    end
    return a.hx, a.hy, a.hz
end

function A.markSeen(id, playerKey)
    local a = S.getData().angels[id]
    if a == nil then return end
    local r = runOf(a)
    r.seen[playerKey] = T.now() + A.SEEN_MS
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
local function closestPlayer(x, y)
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

-- Put the zombie at (x, y, z) directly, through walls: the way the game's teleportTo does it, but with decimals so
-- the steps are smooth (IsoGameCharacter.teleportTo: setX/Y/Z, setLastX/Y, ensureOnTile).
local function placeZombie(zed, x, y, z, faceX, faceY)
    zed:setUseless(true)
    pcall(function() zed:setTarget(nil) end)
    zed:setX(x)
    zed:setY(y)
    zed:setZ(z)
    zed:setLastX(x)
    zed:setLastY(y)
    zed:ensureOnTile()
    if faceX then pcall(function() zed:faceLocationF(faceX, faceY) end) end
end

-- What stands on a square (sprite names, our pieces marked), for log lines.
local function describe(sq)
    if sq == nil then return "square not loaded" end
    local out = {}
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        out[#out + 1] = tostring(T.spriteName(o)) .. (T.isPiece(o) and "(piece " .. tostring(o:getModData().fmgTitDAngel) .. ")" or "")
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
-- Forms while out: "zombie" (moving, nobody sees it, square loaded), "tile" (a statue: seen, trapped or no target),
-- "away" (its square isn't loaded: no object at all; it shows up once the square loads).
local function setPos(a, r, x, y, z)
    r.fx, r.fy, r.fz = x, y, z
    a.px, a.py, a.pz = math.floor(x), math.floor(y), math.floor(z)
end

local function dropObjects(a, r)
    if r.zombie then
        removeZombie(r.zombie)
        r.zombie = nil
    end
    if r.piece then
        local piece = r.piece
        edit("remove statue", function() removeObject(piece) end)
        r.piece = nil
    end
end

local function spawnZombie(a, r, faceX, faceY)
    local x, y, z = math.floor(r.fx), math.floor(r.fy), math.floor(r.fz)
    local list = addZombiesInOutfit(x, y, z, 1, nil, 100)
    local zed = list and list:size() > 0 and list:get(0) or nil
    if zed == nil then
        T.log("Angel " .. a.id .. ": zombie spawn failed at " .. x .. "," .. y)
        return false
    end
    zed:setAvoidDamage(true)
    pcall(function() zed:setWalkType("1") end)
    zed:getModData().fmgTitDAngel = a.id
    placeZombie(zed, r.fx, r.fy, r.fz, faceX, faceY)
    r.zombie = zed
    r.form = "zombie"
    return true
end

-- Nobody sees it: from a statue (or from nothing) to the moving zombie at its current position.
function A.toZombie(a, r, faceX, faceY)
    dropObjects(a, r)
    if spawnZombie(a, r, faceX, faceY) then
        T.dbg("Angel " .. a.id .. " moving (zombie) from " .. a.px .. "," .. a.py)
    end
end

-- Its square isn't loaded: no object, it keeps moving on paper.
function A.toAway(a, r)
    dropObjects(a, r)
    r.form = "away"
    T.dbg("Angel " .. a.id .. " out of the loaded area at " .. a.px .. "," .. a.py .. "; moving on paper")
end

-- A statue where it stands. Menacing only if it got within range of its target while unseen; walking up to a
-- statue you are watching never changes it (a statue that is already standing keeps its look).
function A.toTile(a, r, target)
    local sq = square(a.px, a.py, a.pz)
    if sq == nil then
        if r.form ~= "away" then A.toAway(a, r) end
        return
    end
    dropObjects(a, r)
    local facing, look = a.facing, "calm"
    if target then
        facing = T.facingTowards(a.px, a.py, target:getX(), target:getY())
        if T.dist(r.fx, r.fy, target:getX(), target:getY()) <= T.cfg("CloseTiles") then look = "menace" end
    end
    local sprite = (look == "menace" and CFG.menaceByFacing or CFG.statueByFacing)[facing]
    edit("statue", function()
        removePieces(sq, a.id)
        r.piece = addTile(sq, sprite, a.id)
    end)
    a.look = look
    r.form = "tile"
    T.dbg("Angel " .. a.id .. " frozen as " .. look .. " statue at " .. a.px .. "," .. a.py)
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
    A.run[a.id] = nil
    T.log("Angel " .. a.id .. " home asleep at " .. a.homeKey .. " (" .. tostring(why) .. ")")
end

-- A piece loaded from the save (restart or chunk reload). Keep it only if a live Angel owns it.
function A.onPieceLoad(obj)
    local id = obj:getModData().fmgTitDAngel
    local a = id and S.getData().angels[id] or nil
    local r = a and A.run[a.id] or nil
    if r and r.form == "tile" and r.piece == nil and a.px == obj:getSquare():getX() and a.py == obj:getSquare():getY() then
        r.piece = obj
        return
    end
    if r and r.piece == obj then return end
    edit("leftover statue", function() removeObject(obj) end)
    T.log("removed a leftover Angel piece at " .. obj:getSquare():getX() .. "," .. obj:getSquare():getY())
end

-- Brain tick -----------------------------------------------------------------------------------------
local function tickDormant(a, r, now, seen)
    if r.countdownMs == nil then
        if seen and not T.isTrapped(a.hx, a.hy, a.hz) then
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
    if T.isTrapped(a.hx, a.hy, a.hz) then return end
    A.separate(a, r)
end

local function tickOut(a, r, now, seen)
    local dt = math.min(1000, now - (r.tickMs or now)) / 1000
    r.tickMs = now
    if r.fx == nil then
        -- fresh runtime (separation, or after a restart): start at the saved spot as "away"; the statue is put back
        -- as soon as its square is loaded (a statue saved there is removed and placed again)
        setPos(a, r, (a.px or a.hx) + 0.5, (a.py or a.hy) + 0.5, a.pz or a.hz)
        r.form = r.form or "away"
    end
    local x, y, z = A.position(a)
    if not anyoneNear(r.fx, r.fy, deactivateTiles()) then
        return A.goHome(a, "nobody within " .. deactivateTiles() .. " tiles")
    end
    local target, d = closestPlayer(r.fx, r.fy)

    -- SINISTER CHORD every time it comes within range (re-armed once it is farther again).
    if target then
        local close = T.cfg("CloseTiles")
        if d <= close then
            if r.chordArmed then
                r.chordArmed = false
                A.cue(CFG.cues.close, x, y, z)
            end
        elseif d > close + 0.5 then
            r.chordArmed = true
        end
    end

    -- a zombie unloaded with its chunk: carry on on paper
    if r.form == "zombie" and (r.zombie == nil or not r.zombie:isExistInTheWorld()) then
        T.dbg("Angel " .. a.id .. ": its zombie left the loaded area")
        A.toAway(a, r)
    end

    -- Seen, just seen, trapped or nobody to hunt: hold still as a statue (placed as soon as its square is loaded).
    local frozen = seen or now - r.lastSeenMs < A.UNSEEN_TO_MOVE_MS or target == nil or T.isTrapped(x, y, z)
    if frozen then
        if r.form ~= "tile" then A.toTile(a, r, target) end
        return
    end

    -- Move straight toward the target at walking pace, through walls.
    local tx, ty, tz = target:getX(), target:getY(), target:getZ()
    local step = math.min(A.SPEED * dt, d)
    local nx, ny = r.fx, r.fy
    if d > 0 then
        nx = r.fx + (tx - r.fx) / d * step
        ny = r.fy + (ty - r.fy) / d * step
    end
    local nz = r.fz
    if math.floor(tz) ~= math.floor(nz) and T.dist(nx, ny, tx, ty) < 2 then nz = math.floor(tz) end   -- changes floor next to its target
    setPos(a, r, nx, ny, nz)
    r.moved = r.moved + step
    local every = T.cfg("StepTiles")
    if r.moved >= every then
        r.moved = r.moved - every
        local list = CFG.cues.step
        A.cue(list[ZombRand(#list) + 1], a.px, a.py, a.pz)
    end

    if square(a.px, a.py, a.pz) == nil then
        if r.form ~= "away" then A.toAway(a, r) end
    elseif r.form == "zombie" then
        placeZombie(r.zombie, nx, ny, nz, tx, ty)
    else
        A.toZombie(a, r, tx, ty)
    end

    local left = T.dist(nx, ny, tx, ty)
    if left <= A.GRAB_TILES and math.abs(tz - nz) < 1 then
        T.log("Angel " .. a.id .. " caught " .. T.playerKey(target))
        A.goHome(a, "caught a player")
        if S.Grab then S.Grab.start(target, a) end
        return
    end
    if T.cfg("DebugLog") and now - (r.logMs or 0) >= 2000 then
        r.logMs = now
        T.dbg("Angel " .. a.id .. " " .. r.form .. " at " .. a.px .. "," .. a.py .. ", " .. string.format("%.1f", left)
            .. " tiles from " .. T.playerKey(target))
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

-- Positions for each player's vision check: angels within 60 tiles.
function A.positionsFor(player)
    local list = {}
    local px, py = player:getX(), player:getY()
    for _, a in pairs(S.getData().angels) do
        if a.state == "dormant" or a.state == "out" then
            local x, y, z = A.position(a)
            if T.dist(px, py, x, y) <= A.CUE_TILES then
                list[#list + 1] = { id = a.id, x = x, y = y, z = z }
            end
        end
    end
    return list
end

-- Map hooks: gravestones found as the map loads, placed or picked up by players --------------------
local function onGraveLoaded(obj)
    if T.isPiece(obj) then return A.onPieceLoad(obj) end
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
