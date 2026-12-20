-- FMG Things in the Dark: client side. Reports which Angels this player can see (only this game can
-- tell: the server always gets false from square:isCanSee) and plays the Angels' cues at their position.
if isServer() then return end

local T = FMGThingsInTheDark
T.Client = T.Client or {}
local C = T.Client

C.SCAN_MS = 0          -- every frame: the statue must be in place the moment a player turns to it
C.HEARTBEAT_MS = 500
C.angels = {}          -- id -> { x, y, z } from the server
local lastScan, lastSentMs, lastSig = 0, 0, ""

function C.onCommand(command, args)
    if command == "angels" then
        local list = {}
        for _, e in pairs(args.list or {}) do
            if type(e) == "table" and e.id then list[e.id] = e end
        end
        C.angels = list
    elseif command == "cue" then
        C.playCue(args)
    elseif command == "grabStart" then
        if C.Grab then C.Grab.start() end
    elseif command == "grabLand" then
        if C.Grab then C.Grab.land(args) end
    elseif command == "zones" or command == "zoneResult" then
        if C.ZoneManager then C.ZoneManager.onCommand(command, args) end
    end
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= T.MODULE then return end
    C.onCommand(command, args or {})
end)

-- Cue at the Angel's square: a world sound, so everyone near hears it from the Angel's position.
function C.playCue(args)
    if type(args.s) ~= "string" then return end
    local cell = getCell()
    local sq = cell and cell:getGridSquare(args.x, args.y, args.z) or nil
    if sq == nil then return end
    getSoundManager():PlayWorldSound(args.s, sq, 0, 60, 1.0, false)
end

-- Owner, 2026-12-19: you see the Angel only when you face it. The game also marks squares close behind a player as
-- visible (and Keen Hearing widens that), so a square counts only if it's also within 90 degrees of where the player
-- looks (body, twist and head: getLookDirection), plus 10 degrees so it freezes just before it comes into view.
-- The game's own view cone is 144 degrees in good light.
C.FACING_DOT = -0.17    -- cos(100 degrees)
local function facing(player, x, y)
    local dx, dy = x + 0.5 - player:getX(), y + 0.5 - player:getY()
    if dx * dx + dy * dy < 0.5 then return true end
    local ok, lx, ly = pcall(function() return player:getLookDirectionX(), player:getLookDirectionY() end)
    if not ok or lx == nil then return true end
    local len = math.sqrt(dx * dx + dy * dy) * math.sqrt(lx * lx + ly * ly)
    if len == 0 then return true end
    return (dx * lx + dy * ly) / len >= C.FACING_DOT
end

-- The walker zombie is invisible and silent on every game: find this game's copy by its online id (single player:
-- the server's own object), then keep it hidden and its voice and steps stopped.
C.walkers = {}          -- angel id -> zombie
local function findWalker(cell, id, e)
    if not isClient() then
        local S = T.Server
        local r = S and S.Angel and S.Angel.run[id]
        return r and r.zombie or nil
    end
    if e.zid == nil or e.zid < 0 then return nil end
    local list = cell:getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z:getOnlineID() == e.zid then return z end
    end
    return nil
end

local lastFindMs = 0
local function updateWalkers(cell)
    local keep = {}
    local now = T.now()
    local canSearch = now - lastFindMs >= 250   -- the zombie-list search runs at most 4 times a second
    for id, e in pairs(C.angels) do
        if e.zid ~= nil or not isClient() then
            local z = C.walkers[id]
            if (z == nil or not z:isExistInTheWorld() or (isClient() and z:getOnlineID() ~= e.zid)) and canSearch then
                lastFindMs = now
                z = findWalker(cell, id, e)
            end
            keep[id] = z
        end
    end
    C.walkers = keep
end

local function hideWalkers()
    for _, z in pairs(C.walkers) do
        z:setDoRender(false)
        local em = z:getEmitter()
        if em then em:stopAll() end
    end
end

local function scan()
    local player = getSpecificPlayer(0)
    if player == nil or player:isDead() then return end
    local pnum = player:getPlayerNum()
    local cell = getCell()
    if cell == nil then return end
    updateWalkers(cell)
    local seen = {}
    local counts = T.counts(player)   -- invisible / god mode / ghost mode: report seeing nothing
    for id, e in pairs(counts and C.angels or {}) do
        -- the statue, or the invisible walker's square (the statue goes there the moment either one is faced)
        local sq = cell:getGridSquare(e.x, e.y, e.z)
        local wsq = e.wx and cell:getGridSquare(e.wx, e.wy, e.wz) or nil
        if (sq ~= nil and sq:isCanSee(pnum) and facing(player, e.x, e.y))
            or (wsq ~= nil and wsq:isCanSee(pnum) and facing(player, e.wx, e.wy)) then
            seen[#seen + 1] = id
        end
    end
    table.sort(seen)
    local sig = table.concat(seen, ",")
    local now = T.now()
    if sig ~= lastSig or (#seen > 0 and now - lastSentMs >= C.HEARTBEAT_MS) then
        lastSig, lastSentMs = sig, now
        T.toServer("seen", { ids = seen })
    end
end

Events.OnTick.Add(function()
    pcall(hideWalkers)
    local now = T.now()
    if now - lastScan < C.SCAN_MS then return end
    lastScan = now
    local ok, err = pcall(scan)
    if not ok then T.log("vision scan error: " .. tostring(err)) end
end)
