-- Pretend map for the Angel brain (server side). Run with tools/sim/run.sh. Squares, objects and players are plain
-- tables with just the methods the mod calls. Unloading wipes and reuses objects as the game does.
local VERBOSE = false
local realPrint, logs = print, {}
print = function(s) logs[#logs + 1] = s if VERBOSE then realPrint(s) end end
local NOW, HOURS, fails, checks = 1000000, 100, 0, 0
local function check(ok, what)
    checks = checks + 1
    if not ok then fails = fails + 1 realPrint("  FAIL " .. what) end
    return ok
end

-- engine stand-ins
local cbs = {}
Events = setmetatable({}, { __index = function(t, k)
    local e = { Add = function(f) cbs[k] = cbs[k] or {} table.insert(cbs[k], f) end }
    rawset(t, k, e) return e end })
local function fire(k, ...) for _, f in ipairs(cbs[k] or {}) do f(...) end end
isServer = function() return true end
isClient = function() return false end
getTimestampMs = function() return NOW end
local seed = 7
ZombRand = function(n) seed = (seed * 1103 + 12345) % 65536 return seed % n end
instanceof = function() return false end
IsoDirections = { N = 0 }
SandboxVars = { FMGThingsInTheDark = { DebugLog = true } }
local MD = {}
ModData = { getOrCreate = function(k) MD[k] = MD[k] or {} return MD[k] end }
getGameTime = function() return { getWorldAgeHours = function() return HOURS end } end
local players, sent = {}, {}
getOnlinePlayers = function() return { size = function() return #players end, get = function(_, i) return players[i + 1] end } end
sendServerCommand = function(p, m, c, a) sent[#sent + 1] = { p = p.name, c = c, a = a } end
local loadCb = {}
MapObjects = { OnLoadWithSprite = function(list, f) for _, s in ipairs(list) do loadCb[s] = f end end, OnNewWithSprite = function() end }

local map, walls, solid, mirrors, unloaded = {}, {}, {}, {}, {}
local function K(x, y, z) return x .. "," .. y .. "," .. z end
local function sprite(name)
    return { getName = function() return name end, getProperties = function()
        return { has = function(_, k) return k == "IsMirror" and name == "mirror" end, get = function() return nil end } end }
end
local OM = {}
OM.__index = OM
function OM:getSquare() return self.sq end
function OM:getSprite() return self.name and sprite(self.name) or nil end
function OM:hasModData() return self.md ~= nil end
function OM:getModData() self.md = self.md or {} return self.md end
function OM:getAttachedAnimSprite() return nil end
function OM:transmitCompleteItemToClients() end
function OM:getObjectIndex()
    for i, o in ipairs(self.sq and self.sq.objs or {}) do if o == self then return i - 1 end end
    return -1
end
IsoObject = { new = function(_, sq, name) return setmetatable({ sq = sq, name = name }, OM) end }
local SM = {}
SM.__index = SM
function SM:getX() return self.x end
function SM:getY() return self.y end
function SM:getZ() return self.z end
function SM:getObjects() local o = self.objs return { size = function() return #o end, get = function(_, i) return o[i + 1] end } end
function SM:AddTileObject(o) o.sq = self table.insert(self.objs, o) end
function SM:transmitRemoveItemFromSquare(o)
    if not (o.md and o.md.fmgTitD == "piece") and not string.find(tostring(o.name), "cemetary") then check(false, "removed a foreign object: " .. tostring(o.name)) end
    for i, q in ipairs(self.objs) do if q == o then table.remove(self.objs, i) return end end
end
function SM:isFree()
    if solid[K(self.x, self.y, self.z)] then return false end
    for _, o in ipairs(self.objs) do if o.name ~= "mirror" then return false end end
    return true
end
function SM:HasStairs() return false end
function SM:HasStairTopNorth() return false end
function SM:HasStairTopWest() return false end
function SM:isDoorTo() return false end
function SM:isDoorBlockedTo() return false end
function SM:isWallTo() return false end
function SM:isWindowTo() return false end
function SM:testCollideAdjacent() return false end
function SM:getBuilding() return nil end
local function newSq(x, y, z) return setmetatable({ x = x, y = y, z = z, objs = {} }, SM) end
local area = { 0, 0, 120, 120 }
local cell = { getGridSquare = function(_, x, y, z)
    if z ~= 0 or x < area[1] or y < area[2] or x > area[3] or y > area[4] then return nil end
    local k = K(x, y, z)
    if unloaded[k] then return nil end
    if map[k] == nil then map[k] = newSq(x, y, z) end
    return map[k]
end }
getCell = function() return cell end

runFile("shared/FMGThingsInTheDark.lua")
runFile("shared/FMGThingsInTheDarkTiming.lua")
runFile("server/FMGThingsInTheDarkAngel.lua")
runFile("server/FMGThingsInTheDarkServer.lua")
local T = FMGThingsInTheDark
local S, A = T.Server, T.Server.Angel
local grabs = 0
S.Grab = { busy = function() return false end, start = function() grabs = grabs + 1 end, tick = function() end }

local function player(name, x, y)
    local p = { name = name, x = x, y = y }
    function p:getX() return self.x end
    function p:getY() return self.y end
    function p:getZ() return 0 end
    function p:isDead() return false end
    function p:isInvisible() return false end
    function p:isGodMod() return false end
    function p:getUsername() return self.name end
    function p:getPlayerNum() return 0 end
    function p:getCurrentSquare() return cell:getGridSquare(math.floor(self.x), math.floor(self.y), 0) end
    players[#players + 1] = p
    return p
end
local function reset()
    map, solid, unloaded, players, sent, logs = {}, {}, {}, {}, {}, {}
    MD = {} S.data = nil A.run = {} A.wakes, A.hush = {}, {} grabs = 0
    fire("OnInitGlobalModData")
end
-- an Angel that is already out, standing as a statue at x, y
local function out(x, y, look)
    local a = A.ensure(x, y, 0, "S", "sim")
    a.state, a.px, a.py, a.pz, a.look, a.sf = "out", x, y, 0, look or "calm", "S"
    A.run[a.id] = { seen = {}, form = "pending", moved = 0, chordArmed = true, lastSeenMs = 0 }
    return a
end
local function where(a) local x, y, z = A.position(a) return x .. "," .. y .. "," .. z end
local function noShare(what)
    local at = {}
    for _, a in pairs(S.data.angels) do
        if a.state == "out" then
            local k = where(a)
            if at[k] then check(false, what .. ": Angels " .. at[k] .. " and " .. a.id .. " share " .. k) return false end
            at[k] = a.id
        end
    end
    return true
end
local function step(n, each)
    for i = 1, n do
        NOW = NOW + 100
        fire("OnTick")
        if each then each(i) end
    end
end
local function see(ids, p) S.onCommand(p or players[1], "seen", { ids = ids }) end
local function statues(id)
    local n, one = 0, nil
    for _, sq in pairs(map) do for _, o in ipairs(sq.objs) do
        if o.md and o.md.fmgTitDAngel == id and o.md.fmgTitDKind == nil and o.md.fmgTitD == "piece" then n, one = n + 1, o end
    end end
    return n, one
end
local saved = {}
local function unload(x1, y1, x2, y2)
    local far = cell:getGridSquare(119, 119, 0)
    for x = x1, x2 do for y = y1, y2 do
        local k = K(x, y, 0)
        local sq = map[k]
        if sq then
            saved[k] = {}
            for _, o in ipairs(sq.objs) do
                table.insert(saved[k], { name = o.name, md = o.md })
                o.md, o.name, o.sq = nil, "vanilla_tile", far      -- the game wipes and reuses it
                table.insert(far.objs, o)
            end
            sq.objs = {}
        end
        map[k], unloaded[k] = nil, true
    end end
end
local function reload()
    local ks = unloaded
    unloaded = {}
    for k in pairs(ks) do
        for _, o in ipairs(saved[k] or {}) do
            local c = {}
            for n in string.gmatch(k, "%d+") do c[#c + 1] = tonumber(n) end
            local sq = cell:getGridSquare(c[1], c[2], c[3])
            local obj = IsoObject.new(cell, sq, o.name)
            obj.md = o.md
            sq:AddTileObject(obj)
        end
        saved[k] = nil
    end
    for k in pairs(ks) do
        if map[k] then
            local list = {}
            for _, o in ipairs(map[k].objs) do list[#list + 1] = o end
            for _, o in ipairs(list) do if loadCb[o.name] then loadCb[o.name](o) end end
        end
    end
end
local function section(s) realPrint(s) end

section("1. open ground: four Angels side by side chase one player")
reset() player("P1", 50.5, 60.5)
local tracks = {}
for i = 1, 4 do out(48 + i, 20) tracks[i] = {} end
step(260, function() noShare("open") for id = 1, 4 do local a = S.data.angels[id] if a.state == "out" then tracks[id][where(a)] = true end end end)
local shared, total = 0, 0
for k in pairs(tracks[2]) do total = total + 1 if tracks[1][k] or tracks[3][k] then shared = shared + 1 end end
realPrint("  Angel 2 walked " .. total .. " tiles, " .. shared .. " of them also used by a neighbour; players caught: " .. grabs)
check(grabs >= 1, "someone reaches the player")
check(total > 0 and shared <= total * 0.5, "mostly separate paths")

section("2. one-tile corridor, 20 long, four Angels, looked at now and then")
reset() local p = player("P1", 50.5, 60.5)
for y = 30, 50 do for x = 0, 120 do if x ~= 50 then solid[K(x, y, 0)] = true end end end
for i = 1, 4 do out(48 + i, 25) end
step(600, function(i) noShare("corridor") if i % 70 < 12 then see({ 1, 2, 3, 4 }) end end)
realPrint("  players caught: " .. grabs)
check(grabs >= 4, "all four get through the corridor")

section("3. an Angel watched in a doorway for good: the others still get past")
reset() player("P1", 50.5, 60.5)
for x = 0, 120 do if x ~= 50 then solid[K(x, 40, 0)] = true end end
out(50, 40) out(49, 30) out(51, 30)
step(500, function() noShare("doorway") see({ 1 }) end)
check(S.data.angels[2].state == "dormant" and S.data.angels[3].state == "dormant", "2 and 3 reach the player")
check(where(S.data.angels[1]) == "50,40,0", "1 stays frozen in the doorway")

section("4. trapped by a mirror, leave and come back (every look)")
for _, look in ipairs({ "calm", "reach", "lunge", "kneel", "grab", "rising" }) do
    reset() local pl = player("P1", 50.5, 60.5)
    local a = out(50, 40, look)
    cell:getGridSquare(50, 44, 0):AddTileObject(IsoObject.new(cell, nil, "mirror"))
    a.trap = { x = 50, y = 44, z = 0, since = HOURS }
    local o = IsoObject.new(cell, nil, T.Angel.lookByFacing[look].S)      -- its statue, as saved
    o.md = { fmgTitD = "piece", fmgTitDAngel = 1 }
    cell:getGridSquare(50, 40, 0):AddTileObject(o)
    step(10)
    local n, st = statues(1)
    local before = st and st.name
    check(n == 1 and before == T.Angel.lookByFacing[look].S, look .. ": one statue before leaving")
    for round = 1, 2 do
        pl.x, pl.y = 5000, 5000
        step(5) unload(32, 32, 63, 47) step(30)
        pl.x, pl.y = 50.5, 60.5
        step(3) reload() step(30)
        n, st = statues(1)
        check(n == 1 and st.name == before and where(a) == "50,40,0" and a.trap ~= nil, look .. " round " .. round .. ": same statue, tile and trap after coming back (" .. n .. ")")
    end
    -- a statue that is already missing comes back
    st.sq.objs = {} step(5)
    n, st = statues(1)
    check(n == 1 and st.name == before, look .. ": a missing statue is put back")
    -- restart with the player 80 tiles off and its area not loaded: it must not walk off
    pl.x, pl.y = 50.5, 119.5
    unload(32, 32, 63, 47) A.run = {} step(50)
    check(where(a) == "50,40,0" and a.trap ~= nil, look .. ": still in place after a restart")
    pl.y = 60.5 reload() step(10)
    check(statues(1) == 1 and where(a) == "50,40,0", look .. ": one statue after the restart")
    -- mirror taken away: it hunts again and leaves nothing behind
    cell:getGridSquare(50, 44, 0).objs = {}
    step(30) see({ 1 }) step(2)
    check(where(a) ~= "50,40,0" and statues(1) == 1, look .. ": released, moved, no second statue")
end

section("5. two trapped Angels saved on one tile (v0.5.0 save)")
reset() player("P1", 50.5, 60.5)
cell:getGridSquare(50, 44, 0):AddTileObject(IsoObject.new(cell, nil, "mirror"))
for i = 1, 2 do
    local a = out(48 + i, 30, "reach")
    a.px, a.py, a.trap = 50, 40, { x = 50, y = 44, z = 0, since = HOURS }
    local o = IsoObject.new(cell, nil, T.Angel.lookByFacing.reach.S)
    o.md = { fmgTitD = "piece", fmgTitDAngel = i }
    cell:getGridSquare(50, 40, 0):AddTileObject(o)
end
unload(48, 40, 55, 47) reload()
step(20)
noShare("old save")
local n1, n2 = statues(1), 0
n2 = statues(2)
check(n1 == 1 and n2 == 1, "each has one statue (" .. n1 .. ", " .. n2 .. ")")
check(S.data.angels[1].trap ~= nil and S.data.angels[2].trap ~= nil, "both still trapped")

section("6. who hears what")
local function heard(name)
    local set = {}
    for _, m in ipairs(sent) do if m.c == "cue" and m.p == name then set[m.a.s .. "@" .. m.a.x] = true end end
    return set
end
local function xs(name) local lo, hi for k in pairs(heard(name)) do local x = tonumber(string.sub(k, string.find(k, "@") + 1)) lo = math.min(lo or x, x) hi = math.max(hi or x, x) end return lo, hi end
reset() player("P1", 50.5, 60.5)
out(20, 60) out(90, 60)            -- 30 and 40 tiles away, same player
step(100)
local lo, hi = xs("P1")
check(lo ~= nil and hi < 51, "one player, two Angels: only the closer one is heard (" .. tostring(lo) .. "-" .. tostring(hi) .. ")")
reset() player("P1", 30.5, 60.5) player("P2", 70.5, 60.5)
out(10, 60) out(90, 60)            -- 1 chases P1, 2 chases P2
step(60)
lo, hi = xs("P1") check(lo ~= nil and hi < 31, "P1 hears only Angel 1 (" .. tostring(lo) .. "-" .. tostring(hi) .. ")")
lo, hi = xs("P2") check(lo ~= nil and lo > 70, "P2 hears only Angel 2 (" .. tostring(lo) .. "-" .. tostring(hi) .. ")")
reset() player("P1", 50.5, 60.5)
for i = 1, 3 do A.ensure(48 + i, 50 - i, 0, "S", "sim") cell:getGridSquare(48 + i, 50 - i, 0):AddTileObject(IsoObject.new(cell, nil, T.Angel.graveByFacing.S)) end
see({ 1, 2, 3 }) step(5)
local n = 0
for _, m in ipairs(sent) do if m.c == "cue" then n = n + 1 check(m.a.x == 49, "the closest one screams") end end
check(n == 1, "three wake at once: one scream (" .. n .. ")")
step(330, function() noShare("after waking") end)
check(S.data.angels[1].state == "out" or grabs > 0, "they separate after the countdown")

section("7. player side: vision, sound and lag timing run without errors")
isServer = function() return false end
isClient = function() return true end
cbs.OnTick = {}
local played = {}
getSpecificPlayer = function() return players[1] end
getSoundManager = function() return { PlayWorldSoundImpl = function(_, n) played[#played + 1] = n NOW = NOW + 70 end } end
getActivatedMods = function() return { contains = function(_, m) return m == "\\Viewpoint" end } end
local seenSent = 0
sendClientCommand = function(_, _, c) if c == "seen" then seenSent = seenSent + 1 end end
function SM:isCanSee() return true end
reset() player("P1", 50.5, 60.5)
players[1].getLookDirectionX = function() return 0 end
players[1].getLookDirectionY = function() return -1 end
runFile("shared/FMGThingsInTheDarkTiming.lua")
runFile("client/FMGThingsInTheDarkClient.lua")
cell:getGridSquare(50, 50, 0):AddTileObject(IsoObject.new(cell, nil, T.Angel.lookByFacing.lunge.S))
T.Client.onCommand("angels", { list = { { id = 1, x = 50, y = 50, z = 0 } } })
step(5) T.Client.onCommand("cue", { s = "FMGTitD_AngelScream", x = 50, y = 50, z = 0 }) step(60)
local txt = table.concat(logs, "\n")
check(seenSent > 0 and #played == 1, "reports what it sees, plays one sound")
for _, w in ipairs({ "first in sight %(Viewpoint on%)", "first draw of fmg_titd_angel_01_12", "first time%), 70 ms to start", "sound 70", "5000 ms after" }) do
    check(string.find(txt, w) ~= nil, "timing log has: " .. w)
end

for _, l in ipairs(logs) do if string.find(l, "error") or string.find(l, "failed") then check(false, "log: " .. l) end end
realPrint(checks .. " checks, " .. fails .. " failed")
return fails
