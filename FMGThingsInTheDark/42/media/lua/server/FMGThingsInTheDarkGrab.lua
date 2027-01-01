-- FMG Things in the Dark: the Angel's grab (server side; also runs in single player).
-- Mirrors Project A-Life's kidnap move (ALifePlayerKidnap.lua K.move / K.stopActions / K.climbing):
-- the client shows glitch -> static, the server teleports under it to a random map square, the client
-- checks the landing (dry, floor, free) and asks for another spot if it's bad.
if isClient() then return end

local T = FMGThingsInTheDark
T.Server = T.Server or {}
local S = T.Server
local G = {}
S.Grab = G

G.active = {}          -- playerKey -> { phase, startMs, sentMs, tries, x, y }
G.protected = {}       -- playerKey -> { x, y, t0, near, movedMs } while zombies (and Angels) ignore them after landing
G.TELEPORT_AFTER_MS = 800
G.ANSWER_TIMEOUT_MS = 8000
G.MAX_TRIES = 10

function G.busy(key)
    return G.active[key] ~= nil or G.protected[key] ~= nil
end

local function inState(player, state)
    return state ~= nil and state.instance ~= nil and player:isCurrentState(state.instance())
end

-- a climb writes the position when it ends, so never move a climbing player
local function climbing(player)
    return inState(player, ClimbThroughWindowState) or inState(player, ClimbOverFenceState)
        or inState(player, ClimbOverWallState) or inState(player, ClimbState) or inState(player, ClimbDownState)
end

local function stopActions(player)
    -- the action queue lives in the player's game (client Lua); a hosted or dedicated server has none (test 2026-12-20:
    -- "attempted index: clear of non-table", which stops the game in debug mode). The client clears its own on grabLand.
    if ISTimedActionQueue ~= nil then pcall(function() ISTimedActionQueue.clear(player) end) end
    pcall(function()
        local finder = player:getPathFindBehavior2()
        if finder then finder:cancel() end
        player:setPath2(nil)
    end)
end

-- Random square inside an Angel Drop off Zone (Zone Manager), or with none, anywhere that exists in the map data.
-- Water and floors are checked by the client after the square loads.
local function pickSpot()
    if S.Zones then
        local x, y, name = S.Zones.randomSpot("angelDrop")
        if x then
            T.dbg("grab: landing picked in drop-off zone \"" .. tostring(name) .. "\"")
            return x, y
        end
    end
    local grid = getWorld():getMetaGrid()
    -- the map's bounds in cells (IsoMetaGrid getMinX / getMaxX; there is no getMinXCell: test 2026-12-19)
    local minX, maxX = grid:getMinX(), grid:getMaxX()
    local minY, maxY = grid:getMinY(), grid:getMaxY()
    for _ = 1, 300 do
        local cx = ZombRand(minX, maxX + 1)
        local cy = ZombRand(minY, maxY + 1)
        if grid:getCellData(cx, cy) ~= nil then
            local x = cx * T.CELL + ZombRand(T.CELL)
            local y = cy * T.CELL + ZombRand(T.CELL)
            if grid:isValidSquare(x, y) then return x, y end
        end
    end
    return nil
end

local function move(player, x, y, z)
    local cx, cy = x + 0.5, y + 0.5
    player:teleportTo(cx, cy, z)
    -- teleportTo floors x and y: put the player back on the centre, off any wall line
    pcall(function()
        player:setX(cx)
        player:setY(cy)
        player:setLastX(cx)
        player:setLastY(cy)
    end)
end

function G.start(player, angel)
    local key = T.playerKey(player)
    if G.active[key] then return end
    G.active[key] = { phase = "static", startMs = T.now(), tries = 0, angel = angel and angel.id }
    stopActions(player)
    T.toClient(player, "grabStart", {})
    T.log("grab started for " .. key)
end

local function teleport(player, g)
    if climbing(player) then return end
    g.tries = g.tries + 1
    local x, y = pickSpot()
    if x == nil then
        T.log("grab: no valid map square found; leaving " .. T.playerKey(player) .. " where they are")
        x, y = math.floor(player:getX()), math.floor(player:getY())
    end
    stopActions(player)
    move(player, x, y, 0)   -- single player; in multiplayer the player's own game moves them (client G.land)
    player:setZombiesDontAttack(true)
    T.raiseStat(player, CharacterStat.HUNGER, T.cfg("HungerLevel"))
    T.raiseStat(player, CharacterStat.THIRST, T.cfg("ThirstLevel"))
    g.phase, g.sentMs, g.x, g.y = "landing", T.now(), x, y
    T.toClient(player, "grabLand", { x = x, y = y, z = 0, try = g.tries, last = g.tries >= G.MAX_TRIES })
    T.log("grab: " .. T.playerKey(player) .. " sent to " .. x .. "," .. y .. " (try " .. g.tries .. ")")
end

-- The others see the white outline too (owner, 2027-01-01). The player's own game knows by itself (FMGThingsInTheDarkGrabFX.lua).
local function tellOthers(player, id, on)
    if not isServer() then return end
    for _, p in ipairs(T.players()) do
        if p ~= player then T.toClient(p, "protected", { id = id, on = on }) end
    end
end

-- The player's game says when protection is over (it sees each step); this is the safety net, in case that message never
-- comes: a few seconds after the server itself saw them move off the landing spot, or once they left the game.
G.PROTECT_LATE_MS = 3000
local function protectionTick(now)
    for key, p in pairs(G.protected) do
        local player = T.findPlayer(key)
        if player == nil or player:isDead() then
            G.protected[key] = nil
            tellOthers(player, p.id, false)
            T.log("grab: protection ended for " .. key .. " (left the game or died)")
        else
            local d = T.dist(player:getX(), player:getY(), p.x + 0.5, p.y + 0.5)
            -- where the server has them can lag behind the landing for a moment
            if d <= 2 or now - p.t0 > 10000 then p.near = true end
            if p.near and d > 2 and p.movedMs == nil then p.movedMs = now end
            if p.movedMs and now - p.movedMs >= T.cfg("ProtectSeconds") * 1000 + G.PROTECT_LATE_MS then
                G.endProtection(player, key, "the server's own check")
            end
        end
    end
end

function G.tick(now)
    protectionTick(now)
    for key, g in pairs(G.active) do
        local player = T.findPlayer(key)
        if player == nil or player:isDead() then
            G.active[key] = nil
        elseif g.phase == "static" and now - g.startMs >= G.TELEPORT_AFTER_MS then
            teleport(player, g)
        elseif g.phase == "landing" and now - g.sentMs >= G.ANSWER_TIMEOUT_MS then
            T.log("grab: no landing answer from " .. key .. "; trying another spot")
            if g.tries >= G.MAX_TRIES then G.finish(player, key) else teleport(player, g) end
        end
    end
end

-- Owner, 2026-12-19: zombies within 2 tiles of where the player lands are removed.
G.CLEAR_TILES = 2
local function clearZombiesAround(player)
    local cell = getCell()
    if cell == nil then return 0 end
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local found = {}
    for x = px - G.CLEAR_TILES, px + G.CLEAR_TILES do
        for y = py - G.CLEAR_TILES, py + G.CLEAR_TILES do
            local sq = cell:getGridSquare(x, y, pz)
            local list = sq and sq:getMovingObjects()
            if list then
                for i = 0, list:size() - 1 do
                    local o = list:get(i)
                    if instanceof(o, "IsoZombie") then found[#found + 1] = o end
                end
            end
        end
    end
    for _, z in ipairs(found) do
        pcall(function()
            z:removeFromWorld()
            z:removeFromSquare()
        end)
    end
    return #found
end

function G.finish(player, key)
    local n = clearZombiesAround(player)
    if n > 0 then T.log("grab: removed " .. n .. " zombie(s) within " .. G.CLEAR_TILES .. " tiles of the landing") end
    local g = G.active[key]
    G.active[key] = nil
    G.protected[key] = { x = g and g.x or player:getX(), y = g and g.y or player:getY(), t0 = T.now(), id = player:getOnlineID() }
    tellOthers(player, G.protected[key].id, true)
    T.log("grab: " .. key .. " landed; zombies ignore them until they have moved for " .. T.cfg("ProtectSeconds") .. " s")
end

-- Client's verdict on the landing square.
function G.onResult(player, args)
    local key = T.playerKey(player)
    local g = G.active[key]
    if g == nil or g.phase ~= "landing" or args.try ~= g.tries then return end
    if args.ok == true or g.tries >= G.MAX_TRIES then
        G.finish(player, key)
    else
        T.log("grab: landing at " .. tostring(g.x) .. "," .. tostring(g.y) .. " refused (" .. tostring(args.why) .. ")")
        teleport(player, g)
    end
end

function G.endProtection(player, key, how)
    local was = G.protected[key]
    G.protected[key] = nil
    if was then tellOthers(player, was.id, false) end
    player:setZombiesDontAttack(false)
    T.log("grab: protection ended for " .. key .. " (" .. how .. "); Angels hunt them again")
end

function G.onProtectEnd(player)
    local key = T.playerKey(player)
    if G.protected[key] then G.endProtection(player, key, "moved for " .. T.cfg("ProtectSeconds") .. " s") end
end
