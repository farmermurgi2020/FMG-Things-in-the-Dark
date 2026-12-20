-- FMG Things in the Dark: client side. Reports which Angels this player can see (only this game can
-- tell: the server always gets false from square:isCanSee) and plays the Angels' cues at their position.
if isServer() then return end

local T = FMGThingsInTheDark
T.Client = T.Client or {}
local C = T.Client

C.SCAN_MS = 200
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

local function scan()
    local player = getSpecificPlayer(0)
    if player == nil or player:isDead() then return end
    local pnum = player:getPlayerNum()
    local cell = getCell()
    if cell == nil then return end
    local seen = {}
    local counts = T.counts(player)   -- invisible / god mode / ghost mode: report seeing nothing
    for id, e in pairs(counts and C.angels or {}) do
        local sq = cell:getGridSquare(e.x, e.y, e.z)
        if sq ~= nil and sq:isCanSee(pnum) then seen[#seen + 1] = id end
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
    local now = T.now()
    if now - lastScan < C.SCAN_MS then return end
    lastScan = now
    local ok, err = pcall(scan)
    if not ok then T.log("vision scan error: " .. tostring(err)) end
end)
