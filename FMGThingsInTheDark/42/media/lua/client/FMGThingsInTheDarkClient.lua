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
    elseif command == "protected" then
        if C.Grab then C.Grab.other(args.id, args.on == true) end
    elseif command == "itemXp" then
        local player, n = getSpecificPlayer(0), tonumber(args.n) or 0
        if player and n > 0 then
            player:setHaloNote(tostring(args.why) .. ": +" .. tostring(args.pct) .. "% XP on " .. n .. (n == 1 and " item" or " items"), 120, 220, 120, 400)
        end
    elseif command == "adminNote" then
        local player = getSpecificPlayer(0)
        if player then player:setHaloNote(tostring(args.text), 220, 220, 220, 300) end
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
    -- the ...Impl call plays it in this game only. PlayWorldSound also has the server pass it on to every other player,
    -- who gets the cue from us already, so with two players each heard it twice (owner, 2026-12-25).
    local pt = T.Timing.start()
    getSoundManager():PlayWorldSoundImpl(args.s, false, args.x, args.y, args.z, 0, 60, 1.0, false)
    T.Timing.stop("sound", pt)
    if pt then
        C.played = C.played or {}
        T.Timing.mark("sound " .. args.s .. (C.played[args.s] and "" or " (first time)") .. ", " .. (T.now() - pt) .. " ms to start")
        C.played[args.s] = true
    end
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

-- Lag timing (RM-15, debug logging only): mark the first time each Angel is seen and each of our pictures is on screen.
C.sawAngel, C.sawSprite, C.nextLook = {}, {}, {}
local function timingMarks(seen, now)
    for _, id in ipairs(seen) do
        local e = C.angels[id]
        if not C.sawAngel[id] then
            C.sawAngel[id] = true
            -- is its 3D view on right now? (Not in getActivatedMods() on a server that doesn't list it, test LT3)
            local loot = Viewpoint and Viewpoint.Loot
            local vp = loot ~= nil and loot.viewOn ~= nil and loot.viewOn()
            T.Timing.mark("Angel " .. id .. " first in sight (Viewpoint " .. (vp and "on" or "off") .. ")")
        end
        if e and now >= (C.nextLook[id] or 0) then
            C.nextLook[id] = now + 200
            local sq = getCell():getGridSquare(e.x, e.y, e.z)
            local objects = sq and sq:getObjects() or nil
            for i = 0, (objects and objects:size() or 0) - 1 do
                local name = T.spriteName(objects:get(i))
                if name and T.Angel.pieceSprites[name] and not C.sawSprite[name] then
                    C.sawSprite[name] = true
                    T.Timing.mark("first draw of " .. name .. " (Angel " .. id .. ")")
                end
            end
        end
    end
end

local function scan()
    local player = getSpecificPlayer(0)
    if player == nil or player:isDead() then return end
    local pnum = player:getPlayerNum()
    local cell = getCell()
    if cell == nil then return end
    local seen = {}
    local counts = T.counts(player)   -- invisible / god mode / ghost mode: report seeing nothing
    for id, e in pairs(counts and C.angels or {}) do
        -- the statue, or its moving spot (the statue goes there the moment either one is faced)
        local sq = cell:getGridSquare(e.x, e.y, e.z)
        local wsq = e.wx and cell:getGridSquare(e.wx, e.wy, e.wz) or nil
        if (sq ~= nil and sq:isCanSee(pnum) and facing(player, e.x, e.y))
            or (wsq ~= nil and wsq:isCanSee(pnum) and facing(player, e.wx, e.wy)) then
            seen[#seen + 1] = id
        end
    end
    table.sort(seen)
    if #seen > 0 and T.cfg("DebugLog") then timingMarks(seen, T.now()) end
    local sig = table.concat(seen, ",")
    local now = T.now()
    if sig ~= lastSig or (#seen > 0 and now - lastSentMs >= C.HEARTBEAT_MS) then
        lastSig, lastSentMs = sig, now
        T.toServer("seen", { ids = seen })
    end
end

Events.OnTick.Add(function()
    local now = T.now()
    if now - lastScan < C.SCAN_MS then return end
    lastScan = now
    local pt = T.Timing.start()
    local ok, err = pcall(scan)
    T.Timing.stop("vision scan", pt)
    if not ok then T.log("vision scan error: " .. tostring(err)) end
end)
