-- Pretend map for the Angel brain (server side). Run with tools/sim/run.sh. Squares, objects and players are plain
-- tables with just the methods the mod calls. Unloading wipes and reuses objects as the game does.
local VERBOSE = false
local realPrint, logs = print, {}
local LASTCHECK
local errors = {}        -- kept when the log starts over
print = function(s) logs[#logs + 1] = s if string.find(tostring(s), "mimic probe: error") then errors[#errors + 1] = s .. " after check " .. tostring(LASTCHECK) end if VERBOSE then realPrint(s) end end
local NOW, HOURS, fails, checks = 1000000, 100, 0, 0
local function check(ok, what)
    LASTCHECK = what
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
CharacterTrait = { DESENSITIZED = "desensitized" }
CharacterStat = { PANIC = { getMaximumValue = function() return 100 end }, STRESS = { getMaximumValue = function() return 1 end } }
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
    -- "mirror": one that doesn't say which way it faces; "mirrorS" and so on: a wall mirror; "dresserS": a standing one
    local kind, face = string.match(name, "^(mirror)([NESW]?)$")
    if not kind then kind, face = string.match(name, "^(dresser)([NESW])$") end
    return { getName = function() return name end, getProperties = function()
        return { has = function(_, k) return kind ~= nil and (k == "IsMirror" or (k == "Facing" and face ~= "")) end,
            get = function(_, k)
                if k == "Facing" and kind and face ~= "" then return face end
                if k == "MoveType" and kind == "mirror" then return "WallObject" end
                return nil
            end } end }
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
local reads = 0     -- how often a square's objects are read
function SM:getObjects() reads = reads + 1 local o = self.objs return { size = function() return #o end, get = function(_, i) return o[i + 1] end } end
function SM:AddTileObject(o) o.sq = self table.insert(self.objs, o) end
function SM:transmitRemoveItemFromSquare(o)
    if not (o.md and o.md.fmgTitD == "piece") and not string.find(tostring(o.name), "cemetary") then check(false, "removed a foreign object: " .. tostring(o.name)) end
    for i, q in ipairs(self.objs) do if q == o then table.remove(self.objs, i) return end end
end
local COST = 0      -- pretend milliseconds each look at a square takes
function SM:isFree()
    NOW = NOW + COST
    if solid[K(self.x, self.y, self.z)] then return false end
    for _, o in ipairs(self.objs) do if string.sub(o.name, 1, 6) ~= "mirror" then return false end end
    return true
end
local stairTiles, indoor = {}, {}      -- for the spawn zones
function SM:HasStairs() return stairTiles[K(self.x, self.y, self.z)] == true end
function SM:isOutside() return self.z == 0 and not indoor[K(self.x, self.y, self.z)] end
function SM:isInARoom() return self.z ~= 0 or indoor[K(self.x, self.y, self.z)] == true end
function SM:isVehicleIntersecting() return false end
local asphalt, marked = {}, {}      -- tiles with a street's floor; rectangles the map itself marks as a road
function SM:getFloor() return asphalt[self.x] and IsoObject.new(nil, self, "blends_street_01_86") or IsoObject.new(nil, self, "blends_grassoverlays_01_0") end
function SM:HasStairTopNorth() return false end
function SM:HasStairTopWest() return false end
function SM:isDoorTo() return false end
function SM:isDoorBlockedTo() return false end
function SM:isWallTo(n)     -- slantwise too, as the game does
    local function w(ax, ay, bx, by) return walls[K(ax, ay, 0) .. ">" .. K(bx, by, 0)] == true end
    if self.x == n.x or self.y == n.y then return w(self.x, self.y, n.x, n.y) end
    return w(self.x, self.y, n.x, self.y) or w(self.x, self.y, self.x, n.y) or w(n.x, self.y, n.x, n.y) or w(self.x, n.y, n.x, n.y)
end
function SM:isWindowTo() return false end
function SM:testCollideAdjacent() return false end
function SM:getBuilding() return nil end
local function newSq(x, y, z) return setmetatable({ x = x, y = y, z = z, objs = {} }, SM) end
local area = { 0, 0, 120, 120 }
local upper = {}     -- squares that exist above the ground
local cell = { getGridSquare = function(_, x, y, z)
    if (z ~= 0 and not upper[K(x, y, z)]) or x < area[1] or y < area[2] or x > area[3] or y > area[4] then return nil end
    local k = K(x, y, z)
    if unloaded[k] then return nil end
    if map[k] == nil then map[k] = newSq(x, y, z) end
    return map[k]
end }
getCell = function() return cell end

runFile("shared/FMGThingsInTheDark.lua")
runFile("shared/FMGThingsInTheDarkTiming.lua")
runFile("server/FMGThingsInTheDarkAngel.lua")
runFile("server/FMGThingsInTheDarkFear.lua")
runFile("server/FMGThingsInTheDarkServer.lua")
runFile("server/FMGThingsInTheDarkRewards.lua")
runFile("server/FMGThingsInTheDarkSpawn.lua")
runFile("server/FMGThingsInTheDarkZones.lua")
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
    function p:hasTrait(t) return self.trait == t end
    p.stats = {}
    function p.stats:get(s) return self[s] or 0 end
    function p.stats:set(s, v) self[s] = math.max(0, math.min(v, s:getMaximumValue())) end
    function p.stats:add(s, v) self:set(s, self:get(s) + v) end
    function p:getStats() return self.stats end
    function p:getPlayerNum() return 0 end
    function p:getCurrentSquare() return cell:getGridSquare(math.floor(self.x), math.floor(self.y), 0) end
    players[#players + 1] = p
    return p
end
local function reset()
    map, solid, unloaded, players, sent, logs = {}, {}, {}, {}, {}, {}
    walls, A.grid, COST = {}, {}, 0
    if T.forgetMirrors then T.forgetMirrors() end
    SandboxVars.FMGThingsInTheDark = { DebugLog = true }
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
-- PART (tools/sim/run.sh runs them all at once): "angels" = 1 to 14, "mimic" = 14 and 15, "doors" = doors and stairs, "roofs" = roofs in 15, "stage2" = the hunt in 15,
-- nil = everything
if (PART == nil or PART == "angels") then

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

-- a pretend FMG-RNGesus: two levelling items, one that can't level
local paidXp = {}
local function rngesus()
    paidXp = {}
    local items = { { lvl = 1 }, { lvl = 4 }, { dull = true } }
    FMG_RNGesus = { Skills = { equipped = function() return items end }, Registry = { xpMult = function() return 1 end },
        Core = { isEligible = function(i) return not i.dull end, getData = function(i) return i end, xpForNextLevel = function(l) return l * 100 end,
            addXP = function(i, track, n) paidXp[#paidXp + 1] = track .. " " .. n end } }
end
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

section("7. where a mirror holds an Angel (owner's drawing)")
local function mirrorAt(x, y, name) cell:getGridSquare(x, y, 0):AddTileObject(IsoObject.new(cell, nil, name)) end
for _, f in ipairs({ "S", "E", "N", "W" }) do
    reset() mirrorAt(50, 50, "mirror" .. f)
    local s, n, rows = T.FACING_STEP[f], 0, {}
    for x = 40, 60 do for y = 40, 60 do
        if T.isTrapped(x, y, 0) then
            n = n + 1
            local ahead = (x - 50) * s[1] + (y - 50) * s[2] + 1
            rows[ahead] = (rows[ahead] or 0) + 1
        end
    end end
    check(n == 23 and rows[1] == 3 and rows[2] == 3 and rows[3] == 5 and rows[4] == 5 and rows[5] == 7,
        f .. ": rows of 3, 3, 5, 5, 7 tiles (" .. n .. ")")
end
reset() mirrorAt(50, 50, "mirrorS")
check(not T.isTrapped(55, 50, 0), "5 tiles straight beside it (the church, 2026-12-25): free")
check(not T.isTrapped(50, 49, 0), "behind it: free")
check(T.isTrapped(50, 53, 0, 50.5, 40.5) and not T.isTrapped(50, 53, 0, 50.5, 90.5), "looking its way: held; its back to it: free")
walls["50,53,0>50,52,0"] = true
check(not T.isTrapped(50, 53, 0), "a wall between: free")
reset() mirrorAt(50, 50, "dresserS")
check(T.isTrapped(50, 55, 0) and not T.isTrapped(50, 56, 0) and T.isTrapped(51, 51, 0) and not T.isTrapped(52, 51, 0), "a standing mirror: 5 tiles from the furniture")
-- an Angel walking past the side of a mirror gets by; one walking at it is held and turns to it
reset() player("P1", 70.5, 60.5) mirrorAt(56, 60, "mirrorS")
local a = out(40, 60)
step(400)
check(a.trap ~= nil and where(a) == "55,60,0" and a.sf == "E", "walking along the wall it is held next to the mirror (" .. where(a) .. " " .. tostring(a.sf) .. ")")
-- item XP for trapping it (RM-30)
reset() player("P1", 70.5, 60.5) mirrorAt(56, 60, "mirrorS") rngesus() a = out(40, 60) step(400)
check(#paidXp == 2 and paidXp[1] == "challenge 20" and paidXp[2] == "challenge 80", "trapped: 20% of each item's level, once: " .. table.concat(paidXp, ", "))
a.trap = nil step(400) check(a.trap ~= nil and #paidXp == 2, "trapped again the same day: nothing more")
a.trap = nil HOURS = HOURS + 25 step(400) check(a.trap ~= nil and #paidXp == 4, "a day later it pays again (" .. #paidXp .. ")")
SandboxVars.FMGThingsInTheDark.AngelTrapXp = 0 a.trap = nil HOURS = HOURS + 25 step(400) check(#paidXp == 4, "set to 0: nothing") SandboxVars.FMGThingsInTheDark.AngelTrapXp = nil
FMG_RNGesus = nil a.trap = nil HOURS = HOURS + 25 step(400) check(a.trap ~= nil, "without FMG-RNGesus: trapped, no error")
reset() player("P1", 50.5, 50.5) mirrorAt(50, 50, "mirrorS")
players[1].y = 40.5 a = out(50, 50, "calm") a.trap = { x = 50, y = 50, z = 0, facing = "S", since = HOURS } step(5)
check(a.sf == "N" and a.trap ~= nil, "on the mirror's own tile it faces the wall")
reset() player("P1", 50.5, 90.5) mirrorAt(50, 50, "mirrorS")
a = out(55, 50, "reach") a.trap = { x = 50, y = 50, z = 0, since = HOURS } step(5)
check(a.trap == nil, "trapped from beside it in a v0.5.1 save: released")

section("8. two menacing Angels face to face")
local pl
local function pair(o)
    reset()
    for k, v in pairs(o.set or {}) do SandboxVars.FMGThingsInTheDark[k] = v end
    player("P1", 50.5, 60.5)
    local a, b = out(48, 60, o.a or "grab"), out(48 + (o.dx or 4), 60 + (o.dy or 0), o.b or "kneel")
    a.sf, b.sf = o.af or "E", o.bf or "W"
    if o.wall then walls["50,60,0>51,60,0"], walls["51,60,0>50,60,0"] = true, true end
    if o.first then o.first(a, b) end
    step(12, function() see({ 1, 2 }) end)
    return a, b
end
local function held(a, b) return a.trap ~= nil and a.trap.angel == b.id and b.trap ~= nil and b.trap.angel == a.id end
do rngesus() local a, b = pair({}) check(held(a, b) and #paidXp == 2, "a pair pays once, not twice: " .. #paidXp) FMG_RNGesus = nil end
for d = 1, 5 do if d ~= 2 then local a, b = pair({ dx = d }) check(held(a, b), d .. " tiles apart: held") end end
local b
a, b = pair({ dx = 6 }) check(not held(a, b), "6 tiles apart: free")
for _, dy in ipairs({ -1, 1 }) do for d = 1, 5 do
    a, b = pair({ dx = d, dy = dy }) check(held(a, b), d .. " ahead, a tile to the side, facing back: held")
end end
a, b = pair({ dy = 2 }) check(not held(a, b), "two tiles off the line: free")
a, b = pair({ dx = 0, dy = 1 }) check(not held(a, b), "beside each other: free")
for _, f in ipairs({ "N", "S", "W" }) do for dy = -1, 1 do
    a, b = pair({ dx = 1, dy = dy, bf = f }) check(held(a, b), "right in front, " .. dy .. " to the side, facing " .. f .. ": held")
    check(a.sf == "E" and b.sf == f, "and both keep the way they face")
end end
for dy = -1, 1 do a, b = pair({ dx = 1, dy = dy, bf = "E" }) check(not held(a, b), "right in front but facing the same way: free") end
a, b = pair({ dx = 2, bf = "S" }) check(not held(a, b), "2 ahead, facing across: free")
a, b = pair({ dx = 1, dy = 1, bf = "S" }) b.look = "kneel" pl = players[1]
pl.x, pl.y = 5000, 5000 step(5) unload(32, 48, 63, 71) step(30) pl.x, pl.y = 50.5, 63.5 step(3) reload() A.run = {} step(30)
local _, q1 = statues(1) local _, q2 = statues(2)
check(held(a, b) and q1.name == T.Angel.lookByFacing.grab.E and q2.name == T.Angel.lookByFacing.kneel.S, "facing across, leave and come back: same facings")
q2.sq.objs = {} step(5) _, q2 = statues(2)
check(q2 ~= nil and q2.name == T.Angel.lookByFacing.kneel.S, "a missing statue is put back facing the same way")
a, b = pair({ bf = "E" }) check(not held(a, b), "facing the same way: free")
a, b = pair({ af = "W", bf = "E" }) check(not held(a, b), "back to back: free")
a, b = pair({ b = "reach" }) check(held(a, b), "menacing and reach: held")
a, b = pair({ a = "reach", b = "reach" }) check(held(a, b) and a.look == "reach" and b.look == "reach", "two reaching: held, looks kept")
a, b = pair({ b = "calm" }) check(not held(a, b), "one calm: free")
a, b = pair({ a = "calm", b = "calm" }) check(not held(a, b), "two calm: free")
a, b = pair({ wall = true }) check(not held(a, b), "a wall between: free")
a, b = pair({ set = { AngelTrap = false } }) check(not held(a, b), "switched off: free")
a, b = pair({}) step(100)
check(held(a, b) and where(a) == "48,60,0" and where(b) == "52,60,0" and grabs == 0, "nobody looking: they stay")
check(statues(1) == 1 and statues(2) == 1, "one statue each")
pl = players[1]
pl.x, pl.y = 5000, 5000 step(5) unload(32, 48, 63, 71) step(30) pl.x, pl.y = 50.5, 63.5 step(3) reload() A.run = {} step(30)
local _, s1 = statues(1) local _, s2 = statues(2)
check(held(a, b) and statues(1) == 1 and statues(2) == 1 and s1.name == T.Angel.lookByFacing.grab.E and s2.name == T.Angel.lookByFacing.kneel.W,
    "leaving, coming back and a restart: same pair, looks and facings")
HOURS = HOURS + 23 step(5) check(held(a, b), "23 hours: still held")
HOURS = HOURS + 1.1 step(12, function() see({ 1, 2 }) end)
check(a.trap == nil and b.trap == nil, "a day: both free, and not held again at once")
HOURS = HOURS + 1.1 step(12, function() see({ 1, 2 }) end)
check(held(a, b), "an hour later the same two can hold each other again")
SandboxVars.FMGThingsInTheDark.AngelTrap = false step(5) check(a.trap == nil and b.trap == nil, "switching it off frees them")
a, b = pair({ set = { AngelTrapDays = 0 } }) HOURS = HOURS + 500 step(5) check(held(a, b), "0 days: never free")
a, b = pair({ set = { AngelTrapDays = 0 } }) pl = players[1] pl.isGodMod = function() return true end
HOURS = HOURS + 30 step(5) HOURS = HOURS + 30 step(5)
check(held(a, b) and a.state == "out" and b.state == "out", "0 days, god mode on for 60 hours: still held, not gone home")
a, b = pair({ set = { AngelTrapDays = 0 } }) pl = players[1] pl.x, pl.y = 5000, 5000 step(5) HOURS = HOURS + 60 step(5)
check(held(a, b) and a.state == "out", "0 days, everyone far away for 60 hours: still held")
a, b = pair({}) pl = players[1] pl.isGodMod = function() return true end step(5) HOURS = HOURS + 24.1 step(5)
check(a.trap == nil and b.trap == nil and a.state == "out" and b.state == "out", "1 day, god mode on: broke free on time, still there")
HOURS = HOURS + 24.1 step(5) check(a.state == "dormant" and b.state == "dormant", "a day alone after that: gone home")
reset() pl = player("P1", 50.5, 90.5) mirrorAt(50, 50, "mirrorS") a = out(50, 53, "reach") a.trap = { x = 50, y = 50, z = 0, facing = "S", since = HOURS }
SandboxVars.FMGThingsInTheDark.TrapDays = 0 pl.isGodMod = function() return true end step(5) HOURS = HOURS + 60 step(5)
check(a.trap ~= nil and a.state == "out", "a mirror set to never: held too with nobody around")
a, b = pair({ set = { AngelTrapDays = 0 } }) HOURS = HOURS + 60 step(5) SandboxVars.FMGThingsInTheDark.AngelTrapDays = 1 step(5)
check(held(a, b), "never changed to 1 day after 60 hours: still held") HOURS = HOURS + 23 step(5) check(held(a, b), "23 hours after the change: held")
HOURS = HOURS + 1.1 step(5) check(a.trap == nil and b.trap == nil, "24 hours after the change: free")
a, b = pair({ set = { AngelTrapDays = 3 } }) HOURS = HOURS + 71 step(5) check(held(a, b), "3 days: held after 71 hours")
HOURS = HOURS + 2 step(5) check(a.trap == nil, "3 days: free after 73")
a, b = pair({}) A.goHome(b, "sim") step(5) check(a.trap == nil, "the other one gone: free")

section("9. every menacing pose comes up")
reset() pl = player("P1", 50.5, 60.5) a = out(50, 20)
A.poses = {}
local seenPose = {}
for i = 1, 4 do
    pl.y = 60.5 step(4)
    A.run[1].form, A.run[1].gx, A.run[1].gy, A.run[1].gz = "ghost", 48.5 + i, 57.5, 0
    A.toTile(a, A.run[1], pl)
    seenPose[a.look] = true
end
check(seenPose.lunge and seenPose.kneel and seenPose.grab and seenPose.rising, "four landings close by: all four poses")

section("10. route searches: a little each tick, still walking meanwhile")
reset() player("P1", 50.5, 60.5)
for x = 0, 120 do for y = 56, 58 do solid[K(x, y, 0)] = true end end     -- no way to the player at all
for i = 1, 4 do out(46 + i, 25) end
COST = 0.04       -- 800 squares then take about 135 ms, as measured on the hosted server
local worst, spread = 0, 0
for i = 1, 400 do
    local t = NOW + 100
    step(1)
    if NOW - t > worst then worst = NOW - t end
end
COST = 0
for _, l in ipairs(logs) do local n = string.match(l, "over (%d+) tick") if n and tonumber(n) > spread then spread = tonumber(n) end end
realPrint("  worst tick " .. string.format("%.1f", worst) .. " ms; longest search spread over " .. spread .. " ticks; players caught: " .. grabs)
check(worst < 16, "no tick over 16 ms")
check(spread > 1, "long searches are split")
check(grabs == 4, "they all still get to the player")
reset() player("P1", 50.5, 60.5)
for x = 0, 120 do for y = 56, 58 do solid[K(x, y, 0)] = true end end
for i = 1, 4 do out(46 + i, 25) end
COST = 0.12 step(500) COST = 0
realPrint("  a server three times slower: players caught " .. grabs)
check(grabs >= 3, "a slow server: they still get to the player")

section("11. a detour that leaves the loaded area (batch 7 bug)")
reset() player("P1", 50.5, 60.5)
-- in a pocket whose only way out leads away from the player, past the loaded area
for x = 44, 56 do solid[K(x, 25, 0)] = true end
for y = 10, 25 do solid[K(44, y, 0)], solid[K(56, y, 0)] = true, true end
a = out(50, 21)
local n = 0
step(900, function() if grabs > 0 then return end n = n + 1 end)
local loops = 0
for _, l in ipairs(logs) do if string.find(l, "out of loaded range") then loops = loops + 1 end end
realPrint("  left the loaded area " .. loops .. " times; reached the player after " .. n / 10 .. " s")
check(grabs == 1 and loops == 0, "it comes through instead of going round and round")

section("11b. on a roof with no way down (owner, 2026-12-30: over 4 minutes at its edge)")
reset() local pr = player("P1", 50.5, 75.5)
for x = 46, 54 do for y = 40, 48 do upper[K(x, y, 2)] = true solid[K(x, y, 0)] = true end end
local ar = out(50, 44) ar.pz = 2
step(60)
check(ar.pz == 0, "comes out on the ground below: " .. where(ar)) check(ar.state ~= "out" or ar.py > 48, "and goes on to the player: " .. where(ar))
step(200) check(grabs >= 1, "and catches them")
reset() player("P1", 50.5, 75.5)
for x = 46, 54 do for y = 40, 48 do upper[K(x, y, 2)] = true solid[K(x, y, 0)] = true end end
ar = out(50, 44) ar.pz = 2
step(60, function() see({ 1 }) end) check(where(ar) == "50,44,2", "watched: it stays up there: " .. where(ar))
upper = {}

section("12. after a grab, and what the mirror check costs")
do
    local stub = S.Grab
    runFile("server/FMGThingsInTheDarkGrab.lua")
    local G = S.Grab
    local function landed(how)
        reset() G.protected = {}
        local pl = player("P1", 50.5, 60.5)
        pl.setZombiesDontAttack = function(_, v) pl.safe = v end
        local a = out(50, 20)
        G.protected.P1 = { x = 50, y = 60, t0 = NOW }
        step(50) check(where(a) == "50,20,0", how .. ": while protected no Angel comes")
        return pl, a
    end
    local pl, a = landed("message")
    fire("OnClientCommand", T.MODULE, "protectEnd", pl, nil)      -- an empty table arrives as nothing
    check(not G.busy("P1") and pl.safe == false, "the player's own message (without data) ends protection")
    step(50) check(where(a) ~= "50,20,0", "and the Angel hunts again")
    pl, a = landed("no message") pl.y = 70.5
    step(60) check(G.busy("P1"), "no message: still protected 6 s after moving off")
    step(80) check(not G.busy("P1") and where(a) ~= "50,20,0", "no message: the server ends it itself and the Angel comes")
    pl, a = landed("log off") players = {} step(5) check(not G.busy("P1"), "logging off ends it")
    S.Grab = stub
    reset() player("P1", 50.5, 60.5)
    for i = 1, 8 do out(40 + i * 2, 50) end
    step(10, function() see({ 1, 2, 3, 4, 5, 6, 7, 8 }) end)
    local most = 0 reads = 0
    step(100, function() see({ 1, 2, 3, 4, 5, 6, 7, 8 }) most = math.max(most, reads) reads = 0 end)
    realPrint("  eight still Angels: at most " .. most .. " square reads in a tick")
    check(most < 400, "mirror checks stay small")
end

section("13. fear: an awake Angel within 5 tiles gives full panic and growing stress")
do
    local PANIC, STRESS = CharacterStat.PANIC, CharacterStat.STRESS
    local function held(dx, setup)     -- a trapped Angel (stays put) and a player dx tiles away, for 60 s
        reset() local q = player("P1", 50.5 + dx, 40.5)
        local a = out(50, 40, "lunge")
        cell:getGridSquare(50, 44, 0):AddTileObject(IsoObject.new(cell, nil, "mirror"))
        a.trap = { x = 50, y = 44, z = 0, since = HOURS }
        if setup then setup(q, a) end
        step(600)
        return q
    end
    local q = held(5)
    check(q.stats:get(PANIC) == 100, "5 tiles away: full panic")
    check(math.abs(q.stats:get(STRESS) - 0.5) < 0.02, "5 tiles away: half the stress bar after a minute, got " .. q.stats:get(STRESS))
    q.x, q.stats[PANIC] = 56.6, 40
    local s = q.stats:get(STRESS)
    step(50)
    check(q.stats:get(PANIC) == 40 and q.stats:get(STRESS) == s, "stepping beyond 5 tiles: left to the game to calm down")
    q = held(6) check(q.stats:get(PANIC) == 0 and q.stats:get(STRESS) == 0, "6 tiles away: nothing")
    q = held(3, function(p) p.getZ = function() return 1 end end) check(q.stats:get(PANIC) == 0, "another floor: nothing")
    q = held(3, function(p) p.isGodMod = function() return true end end) check(q.stats:get(PANIC) == 0, "god mode: nothing")
    q = held(3, function(p) p.trait = CharacterTrait.DESENSITIZED end)
    check(q.stats:get(PANIC) == 0 and q.stats:get(STRESS) > 0.4, "Desensitized: stress only")
    q = held(3, function() SandboxVars.FMGThingsInTheDark.FearTiles = 0 end) check(q.stats:get(PANIC) == 0 and q.stats:get(STRESS) == 0, "range 0: off")
    reset() q = player("P1", 52.5, 40.5) A.ensure(50, 40, 0, "S", "sim")
    step(50) check(q.stats:get(PANIC) == 0, "a gravestone nobody looked at: nothing")
    see({ 1 }) step(20) check(q.stats:get(PANIC) == 100, "once it woke: full panic")
end

section("13b. Angel Spawn Zones: one more per restart, basements, blocked ways, a map reset, the settings (RM-34)")
do
    local rooms, chunks, calls = {}, {}, 0
    local function arr() local l = {} return { l = l, size = function() return #l end, get = function(_, i) return l[i + 1] end } end
    ArrayList = { new = arr }
    checkSaveFileExists = function(f) return chunks[f] == true end
    getWorld = function() return { getMetaGrid = function() return { getZonesAt = function(_, x, y)
        local a = arr() table.insert(a.l, { getType = function() return "TownZone" end })
        for _, r in ipairs(marked) do if x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4] then table.insert(a.l, { getType = function() return "Nav" end }) end end
        return a end, getRoomsIntersecting = function(_, x, y, w, h, out)
        calls = calls + 1
        check(w <= 256 and h <= 256 and math.floor(x / 256) == math.floor((x + w - 1) / 256), "asked one map cell at a time")
        for _, r in ipairs(rooms) do
            if r.x < x + w and r.x + r.w > x and r.y < y + h and r.y + r.h > y then
                table.insert(out.l, { getName = function() return r.name or "room" end, getZ = function() return r.z end, getRects = function()
                    local a = arr()
                    table.insert(a.l, { getX = function() return r.x end, getY = function() return r.y end, getW = function() return r.w end, getH = function() return r.h end })
                    return a end })
            end
        end
    end } end } end
    local function restart() S.Spawn.rooms, S.Spawn.search = {}, nil fire("OnServerStarted") end
    local function zone(set, purpose, x1, y1, x2, y2)
        S.data.zones.Z1 = { name = "test", purpose = purpose or "angelSpawn", x1 = x1 or 10, y1 = y1 or 10, x2 = x2 or 60, y2 = y2 or 60, settings = set }
    end
    local function graves()
        local list = {}
        for _, sq in pairs(map) do for _, o in ipairs(sq.objs) do if T.isGrave(o) then list[#list + 1] = o end end end
        return list
    end
    local function save()       -- the game saves every piece of map that has a gravestone of ours
        chunks = {}
        for _, a in pairs(S.data.angels) do chunks["map/" .. math.floor(a.hx / 8) .. "/" .. math.floor(a.hy / 8) .. ".bin"] = true end
    end
    local function basement(x1, y1, x2, y2, stair)
        for x = x1, x2 do for y = y1, y2 do upper[K(x, y, -1)] = true end end
        rooms[#rooms + 1] = { x = x1, y = y1, w = x2 - x1 + 1, h = y2 - y1 + 1, z = -1 }
        if stair then stairTiles[K(stair[1], stair[2], -1)] = true end
    end
    local function clear() reset() rooms, chunks, stairTiles, indoor, calls = {}, {}, {}, {}, 0 for k in pairs(upper) do upper[k] = nil end end

    clear() zone({ basement = 0, max = 3 })
    player("P1", 100.5, 100.5)
    step(50) check(#S.data.plans == 0 or S.data.plans[1] == nil, "nothing is added during play")
    for i = 1, 5 do
        restart() save()
        check(S.Spawn.count("Z1") + select(2, S.Spawn.count("Z1")) == math.min(i, 3), "restart " .. i .. ": one more, at most 3")
        step(100)
        check(#graves() == math.min(i, 3), "restart " .. i .. ": " .. #graves() .. " gravestones stand")
    end
    for _, o in ipairs(graves()) do
        local sq = o:getSquare()
        check(sq.x >= 10 and sq.x <= 60 and sq.y >= 10 and sq.y <= 60 and sq.z == 0 and o.md.fmgTitDZone == "Z1", "inside the zone, marked as its own")
    end
    -- never on a road (owner, 2027-01-01): asphalt, or what the map marks as one
    clear() zone({ basement = 0, max = 12 }) player("P1", 100.5, 100.5)
    for x = 10, 34 do asphalt[x] = true end marked = { { 35, 10, 60, 30 } }
    check(S.Spawn.isRoad(cell:getGridSquare(12, 50, 0)) and S.Spawn.isRoad(cell:getGridSquare(40, 20, 0)) and not S.Spawn.isRoad(cell:getGridSquare(40, 50, 0)), "what a road is")
    for _ = 1, 12 do restart() save() step(400) end
    check(#graves() == 12, "three quarters of the zone are road: all 12 find a place, got " .. #graves())
    for _, o in ipairs(graves()) do local sq = o:getSquare() check(sq.x >= 35 and sq.y > 30, "a gravestone on a road at " .. sq.x .. "," .. sq.y) end
    asphalt, marked = {}, {}
    clear() zone({ basement = 0, max = 3 }) player("P1", 100.5, 100.5) for _ = 1, 3 do restart() save() step(100) end
    -- picked up by a player: doesn't count any more
    local g = graves()[1]
    fire("OnObjectAboutToBeRemoved", g)
    check(S.Spawn.count("Z1") == 2, "a gravestone picked up no longer counts")
    table.remove(g.sq.objs, 1)
    g.sq = cell:getGridSquare(80, 80, 0) table.insert(g.sq.objs, g) fire("OnObjectAdded", g)
    check(S.Spawn.count("Z1") == 2 and g.md.fmgTitDZone == nil and A.byKey("80,80,0") ~= nil, "put down elsewhere: an ordinary Angel")
    restart() check(#S.data.plans == 1, "and the next restart adds one")

    -- a map reset: zone Angels go, vanilla ones and those in kept pieces stay
    clear() zone({ basement = 0, max = 3 })
    player("P1", 100.5, 100.5)
    local v = A.ensure(5, 5, 0, "S", "vanilla")
    cell:getGridSquare(5, 5, 0):AddTileObject(IsoObject.new(cell, nil, T.Angel.graveByFacing.S))
    for _ = 1, 3 do restart() step(100) save() end
    check(S.Spawn.count("Z1") == 3, "three before the reset")
    local out1, kept
    for _, a in pairs(S.data.angels) do if a.zone and not out1 then out1 = a elseif a.zone then kept = a end end
    A.separate(out1, A.run[out1.id] or { seen = {}, lastSeenMs = 0 })
    chunks = { ["map/" .. math.floor(kept.hx / 8) .. "/" .. math.floor(kept.hy / 8) .. ".bin"] = true }
    local expect = 0
    for _, a in pairs(S.data.angels) do if a.zone and chunks["map/" .. math.floor(a.hx / 8) .. "/" .. math.floor(a.hy / 8) .. ".bin"] then expect = expect + 1 end end
    map, A.run = {}, {}
    cell:getGridSquare(5, 5, 0):AddTileObject(IsoObject.new(cell, nil, T.Angel.graveByFacing.S))       -- the map's own is back
    restart()
    check(S.Spawn.count("Z1") == expect and expect < 3, "after a reset only those in kept pieces of map stay (" .. expect .. ")")
    check(S.data.angels[v.id] ~= nil and S.data.angels[out1.id] == nil, "the vanilla one stays, one that was out goes")
    check(#S.data.plans == 1, "the restart after it adds one")

    -- a map reset and the ones that are no zone's (test AZ7): put down by a player = gone; the map's own = asleep at home again
    clear() S.data.zones = {}
    player("P1", 100.5, 100.5)
    local function graveAt(x, y) local s = cell:getGridSquare(x, y, 0) local o = IsoObject.new(cell, s, T.Angel.graveByFacing.S) s:AddTileObject(o) return o end
    fire("OnObjectAdded", graveAt(20, 20))
    local moved, own, awake, old = A.byKey("20,20,0"), A.ensure(30, 30, 0, "S", "map"), A.ensure(40, 40, 0, "S", "map"), A.ensure(50, 50, 0, "S", "from a version before")
    graveAt(30, 30) graveAt(40, 40) graveAt(50, 50)
    check(moved.moved == true and own.moved == nil, "one a player put down is marked")
    A.separate(awake, { seen = {}, lastSeenMs = 0 }) awake.px, awake.py = 44, 44
    save() restart() step(20) check(S.data.angels[moved.id] and S.data.angels[own.id] and awake.state == "out" and S.data.angels[old.id], "a restart without a reset changes nothing")
    chunks = {} map, A.run = {}, {}
    for x = 0, 60 do for y = 0, 60 do unloaded[K(x, y, 0)] = true end end
    restart() check(S.data.angels[moved.id] == nil, "reset: the one a player put down is gone at once")
    check(S.data.angels[own.id] and awake.state == "dormant" and awake.px == nil and awake.anew, "the map's own stay, an awake one is asleep again")
    step(20) check(S.data.angels[old.id] ~= nil, "nothing decided while its place isn't loaded")
    unloaded = {} graveAt(30, 30) graveAt(40, 40) step(2)
    check(S.data.angels[own.id] and S.data.angels[awake.id] and awake.anew == nil, "their gravestones are back: they stay")
    check(S.data.angels[old.id] == nil, "no gravestone there: gone, it never hunts without one")

    -- basement
    clear() zone({ basement = 100, max = 1 })
    basement(20, 20, 26, 26, { 20, 20 })
    player("P1", 60.5, 60.5)
    for n = 1, 12 do
        map, S.data.angels, S.data.plans, A.run = {}, {}, {}, {}
        restart()
        check(S.data.plans[1].z == -1, "chance 100: a basement place")
        step(100)
        local o = graves()[1]
        check(o and o.sq.z == -1 and o.sq.x >= 20 and o.sq.x <= 26, "it stands in the basement room")
        -- never next to the stairs so that they are shut off: from the stairs every other tile is still reachable
        if o then check(not (o.sq.x + o.sq.y == 41 and (solid[K(21, 20, -1)] or solid[K(20, 21, -1)])), "the stairs stay open") end
    end
    -- close by: not in front of a player's eyes
    map, S.data.angels, S.data.plans, A.run = {}, {}, {}, {}
    players[1].x, players[1].y = 23.5, 23.5
    players[1].getZ = function() return -1 end
    restart() step(200) check(#graves() == 0, "not while a player stands 10 tiles or less away")
    players[1].x = 60.5 step(100) check(#graves() == 1, "but once they left")

    -- a sealed cellar: no stairs, so ground level in the end
    clear() zone({ basement = 100, max = 1 })
    basement(20, 20, 26, 26)
    player("P1", 100.5, 100.5)
    restart() step(6000)
    check(#graves() == 1 and graves()[1].sq.z == 0, "a cellar without stairs is never used")
    -- not loaded yet: waits
    clear() zone({ basement = 100, max = 1 })
    basement(20, 20, 26, 26, { 20, 20 })
    player("P1", 100.5, 100.5)
    for x = 0, 60 do for y = 0, 60 do unloaded[K(x, y, 0)] = true unloaded[K(x, y, -1)] = true end end
    restart() step(300) check(#graves() == 0 and S.data.plans[1].moves == 0, "waits while the area isn't loaded")
    unloaded = {} step(100) check(#graves() == 1, "appears once it is")
    -- none in the zone
    clear() zone({ basement = 100, max = 1 }) player("P1", 100.5, 100.5) restart() step(100)
    check(#graves() == 1 and graves()[1].sq.z == 0, "no basement in the zone: ground level")

    -- ways: a one-tile corridor is never blocked, its dead end may be
    clear()
    for y = 30, 40 do for x = 28, 32 do if x ~= 30 then solid[K(x, y, 0)] = true end end end
    check(S.Spawn.blocksWay(cell:getGridSquare(30, 35, 0)), "a corridor would be blocked")
    check(not S.Spawn.blocksWay(cell:getGridSquare(50, 50, 0)), "open ground isn't")
    solid[K(30, 41, 0)] = true check(not S.Spawn.blocksWay(cell:getGridSquare(30, 40, 0)), "a dead end isn't")
    walls[K(60, 60, 0) .. ">" .. K(61, 60, 0)], walls[K(61, 60, 0) .. ">" .. K(60, 60, 0)] = true, true
    check(not S.Spawn.blocksWay(cell:getGridSquare(60, 60, 0)), "along a wall isn't")
    clear() basement(20, 20, 20, 26, { 20, 20 })
    check(S.Spawn.blocksWay(cell:getGridSquare(20, 21, -1)), "the foot of the stairs would be blocked")

    -- a large zone is read cell by cell, a room across two cells counted once
    clear() zone({ basement = 100, max = 1 }, nil, 0, 0, 999, 999)
    rooms = { { x = 250, y = 20, w = 12, h = 5, z = -1 }, { x = 500, y = 700, w = 4, h = 4, z = -1 }, { x = 30, y = 30, w = 9, h = 9, z = 0 } }
    restart()
    check(S.Spawn.rooms.Z1.tiles == 12 * 5 + 16, "every basement tile once, got " .. S.Spawn.rooms.Z1.tiles)

    -- the Zone Manager's settings
    clear() isClient = function() return false end
    local pl = player("P1", 100.5, 100.5)
    pl.getAccessLevel = function() return "admin" end
    local function saveZone(set, id, purpose)
        NOW = NOW + 1000 sent = {}
        S.onCommand(pl, "zoneSave", { id = id, name = "Z", purpose = purpose or "angelSpawn", x1 = 10, y1 = 10, x2 = 60, y2 = 60, settings = set })
        local res, list for _, m in ipairs(sent) do if m.c == "zoneResult" then res = m.a elseif m.c == "zones" then list = m.a.zones end end
        return res, list
    end
    local r, list = saveZone({ basement = 25, max = 4 })
    check(r.ok and list.ASZ1.settings.basement == 25 and list.ASZ1.settings.max == 4 and #list.ASZ1.spots == 0, "settings are saved and sent back")
    for _, bad in ipairs({ { basement = 101, max = 4 }, { basement = -1, max = 4 }, { basement = 1.5, max = 4 }, { basement = 50, max = 21 }, { basement = "x", max = 4 }, { basement = 0 / 0, max = 1 } }) do
        r = saveZone(bad, "ASZ1") check(r.ok == false and S.data.zones.ASZ1.settings.max == 4, "a wrong value is refused")
    end
    r = saveZone(nil, "ASZ1") check(r.ok and S.data.zones.ASZ1.settings.basement == 50 and S.data.zones.ASZ1.settings.max == 3, "without values: the defaults")
    restart() check(#S.data.plans == 1, "planned")
    r, list = saveZone({ basement = 50, max = 0 }, "ASZ1") check(r.ok and #S.data.plans == 0, "maximum 0: the plan goes")
    restart() check(#S.data.plans == 0, "and nothing is added")
    saveZone({ basement = 50, max = 2 }, "ASZ1") restart()
    r, list = saveZone(nil, "ASZ1", "angelDrop") check(r.ok == false and S.data.zones.ASZ1.purpose == "angelSpawn", "a saved zone keeps its purpose")
    -- ids by kind, by whom and when (owner, 2026-12-31)
    local first = list or S.data.zones check(S.data.zones.ASZ1.by == "P1" and S.data.zones.ASZ1.editor == "P1" and string.find(S.data.zones.ASZ1.saved, "^%d%d%d%d%-%d%d%-%d%d$"), "by whom and when, got " .. tostring(S.data.zones.ASZ1.saved))
    pl.getUsername = function() return "P9" end local realKey = T.playerKey T.playerKey = function(p) return p == pl and "P9" or realKey(p) end
    r, list = saveZone({ basement = 50, max = 2 }, "ASZ1") T.playerKey = realKey
    check(list.ASZ1.by == "P1" and list.ASZ1.editor == "P9" and list.ASZ1.saved ~= nil, "edited by another admin: created by stays, edited by changes")
    r, list = saveZone(nil, nil, "angelDrop") check(r.ok and r.id == "ADoZ1" and list.ADoZ1, "a drop-off zone counts on its own, got " .. tostring(r.id))
    r = saveZone() check(r.id == "ASZ2", "the second one") NOW = NOW + 1000 S.onCommand(pl, "zoneDelete", { id = "ASZ2" }) r = saveZone() check(r.id == "ASZ3", "a number is never used twice") NOW = NOW + 1000 S.onCommand(pl, "zoneDelete", { id = "ASZ3" })
    restart() NOW = NOW + 1000 S.onCommand(pl, "zoneDelete", { id = "ASZ1" })
    check(#S.data.plans == 0, "a deleted zone's plan goes")

    -- zones of before v0.5.75 get their new ids once, with what belongs to them
    clear() local D = S.getData() D.zoneNumbers = nil
    D.zones = { Z10 = { name = "b", purpose = "angelSpawn", x1 = 1, y1 = 1, x2 = 9, y2 = 9 }, Z2 = { name = "a", purpose = "angelSpawn", x1 = 1, y1 = 1, x2 = 9, y2 = 9 }, Z3 = { name = "d", purpose = "angelDrop", x1 = 1, y1 = 1, x2 = 9, y2 = 9 }, Z4 = { name = "?", purpose = "gone", x1 = 1, y1 = 1, x2 = 9, y2 = 9 } }
    D.angels = { x = { id = 1, zone = "Z10" }, y = { id = 2 } } D.plans = { { zone = "Z2", x = 1, y = 1, z = 0 } }
    S.Zones.renameOld() S.Zones.renameOld()
    check(D.zones.ASZ1.name == "a" and D.zones.ASZ2.name == "b" and D.zones.ADoZ1.name == "d" and D.zones.Z10 == nil and D.zones.Z4 ~= nil, "renamed in their old order; an unknown kind stays")
    check(D.angels.x.zone == "ASZ2" and D.angels.y.zone == nil and D.plans[1].zone == "ASZ1" and S.Zones.idNow("Z10") == "ASZ2" and S.Zones.idNow("ASZ2") == "ASZ2" and S.Zones.idNow(nil) == nil, "Angels, plans and old marks follow")
    D.angels = {} D.plans = {} D.zones = {}
    clear()
end

section("13c. an admin deletes an Angel; nobody destroys one; the Zone Manager says Saved")
do
    isClient = function() return false end
    local menuCbs = #(cbs.OnFillWorldObjectContextMenu or {})
    isServer = function() return false end
    runFile("client/FMGThingsInTheDarkAdmin.lua")
    isServer = function() return true end
    local fill = cbs.OnFillWorldObjectContextMenu[menuCbs + 1]
    local role = "admin"
    local function menuOf(sq)
        local opts = {}
        isClient, isServer = function() return true end, function() return false end
        getAccessLevel = function() return role end
        fill(0, { addOption = function(_, name, e, f) opts[#opts + 1] = { name = name, e = e, f = f } end }, sq.objs, false)
        isClient, isServer = function() return false end, function() return true end
        return opts
    end
    local function pieces() local n = 0 for _, sq in pairs(map) do for _, o in ipairs(sq.objs) do if T.isPiece(o) or T.isGrave(o) then n = n + 1 end end end return n end
    local admin, guest
    local function new()
        reset() sent = {}
        S.data.zones = {}
        admin, guest = player("P1", 100.5, 100.5), player("P2", 101.5, 100.5)
        admin.getAccessLevel, guest.getAccessLevel = function() return "admin" end, function() return "user" end
        return A.placeGrave(cell:getGridSquare(50, 50, 0), "S", "Z1")
    end
    local function del(who, e) S.onCommand(who, "angelDelete", e) end

    local a = new()
    role = "user" check(#menuOf(cell:getGridSquare(50, 50, 0)) == 0, "a player without the role gets no such option")
    role = "admin"
    local o = menuOf(cell:getGridSquare(50, 50, 0))
    check(#o == 1 and o[1].name == "Delete Weeping Angel" and o[1].e.id == nil, "an admin gets it once on a gravestone")
    check(#menuOf(cell:getGridSquare(51, 50, 0)) == 0, "not on other squares")
    del(guest, o[1].e) check(A.byKey("50,50,0") == a and pieces() == 1, "the server refuses a player")
    for _, bad in ipairs({ {}, { x = "50", y = 50, z = 0 }, { x = 50.5, y = 50, z = 0 }, { x = 50, y = 50, z = 0, id = "1" } }) do del(admin, bad) end
    check(pieces() == 1, "wrong messages do nothing")
    del(admin, o[1].e) check(pieces() == 0 and A.byKey("50,50,0") == nil and S.Spawn.count("Z1") == 0, "asleep: gravestone and record gone, no longer counts")
    check(sent[#sent].c == "adminNote" and sent[#sent].a.text == "Weeping Angel deleted", "the admin is told")
    del(admin, o[1].e) check(sent[#sent].a.text == "It isn't there any more", "a second time: nothing there")

    -- awake: by its pedestal, by its statue, and after it moved on while the menu was open
    for _, how in ipairs({ "pedestal", "statue", "moved" }) do
        a = new()
        A.separate(a, { seen = {}, lastSeenMs = 0 })
        o = menuOf(cell:getGridSquare(50, 50, 0))
        check(#o == 1 and o[1].e.id == a.id, "statue on its pedestal: one option")
        if how ~= "pedestal" then step(200) end
        local e = o[1].e
        if how == "statue" then
            A.markSeen(a.id, "P1")
            for _, sq in pairs(map) do for _, ob in ipairs(sq.objs) do if T.isPiece(ob) and not T.isPedestal(ob) then e = menuOf(sq)[1].e end end end
            check(e.x ~= 50 or e.y ~= 50, "its statue stands somewhere else")
        end
        check(pieces() == 2, how .. ": pedestal and statue stand, got " .. pieces())
        del(admin, e)
        check(pieces() == 0 and S.data.angels[a.id] == nil, how .. ": all of it gone, got " .. pieces())
        step(100) check(pieces() == 0 and S.data.angels[a.id] == nil, how .. ": and it stays gone")
    end

    -- the sledgehammer: the cursor, the action and its last step
    local broke = 0
    ISMoveableSpriteProps = { canPickUpMoveable = function() return true end, canRotateMoveable = function() return true end, canScrapObject = function() return { canScrap = true } end }
    ISDestroyCursor = { canDestroy = function() return true end }
    ISDestroyStuffAction = { isValid = function() return true end, complete = function() broke = broke + 1 return true end }
    fire("OnServerStarted")
    a = new()
    local grave = cell:getGridSquare(50, 50, 0).objs[1]
    local function safe(ob) local act = { item = ob } return not ISDestroyCursor.canDestroy({}, ob) and not ISDestroyStuffAction.isValid(act) and not ISDestroyStuffAction.complete(act) end
    check(safe(grave) and broke == 0, "a gravestone can't be destroyed")
    check(ISMoveableSpriteProps.canPickUpMoveable({}, nil, grave:getSquare(), grave) == true, "but picked up")
    A.separate(a, { seen = {}, lastSeenMs = 0 })
    for _, ob in ipairs(cell:getGridSquare(50, 50, 0).objs) do check(safe(ob), "nor its pedestal or statue") end
    local wall = IsoObject.new(cell, cell:getGridSquare(52, 50, 0), "walls_exterior_house_01_0")
    check(ISDestroyCursor.canDestroy({}, wall) and ISDestroyStuffAction.isValid({ item = wall }) and ISDestroyStuffAction.complete({ item = wall }) and broke == 1, "anything else can")
    ISMoveableSpriteProps, ISDestroyCursor, ISDestroyStuffAction = nil, nil, nil

    reset()
end

end
-- sets up the player's side for 15 too, so it runs in both halves
section("14. player side: vision, sound and lag timing run without errors")
isServer = function() return false end
isClient = function() return true end
cbs.OnTick = {}
local played = {}
getSpecificPlayer = function(i) if (i or 0) == 0 then return players[1] end return nil end
getSoundManager = function() return { PlayWorldSoundImpl = function(_, n) played[#played + 1] = n NOW = NOW + 70 end } end
Viewpoint = { Loot = { viewOn = function() return true end } }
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

-- The Mimic
if PART ~= "angels" then
section("15. The Mimic: mirror, hits, shots, fire")
do
    isServer = function() return false end
    isClient = function() return false end
    getOnlinePlayers = function() return nil end
    for _, e in ipairs({ "OnTick", "OnWeaponHitCharacter", "OnWeaponSwingHitPoint", "OnZombieDead", "OnZombieUpdate", "OnGameStart", "OnServerStarted", "OnPostUIDraw", "OnFillWorldObjectContextMenu" }) do cbs[e] = {} end
    local realInstance = instanceof
    instanceof = function(o, c) return type(o) == "table" and o.kind == c end
    local listed = {}
    cell.getZombieList = function()
        local all = {}
        for z in pairs(listed) do all[#all + 1] = z end
        return { contains = function(_, z) return listed[z] == true end, size = function() return #all end, get = function(_, i) return all[i + 1] end }
    end
    local function list(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end, clear = function() t = {} end, add = function(_, v) t[#t + 1] = v end } end
    local visual = { getSkinTexture = function() return "Skin1" end, getHairModel = function() return "Bald" end, getBeardModel = function() return "" end,
        copyFrom = function(s) s.copied = true s.bandaged = true end, getBodyVisuals = function(s) return { clear = function() s.bandaged = false end } end, setSkinTextureName = function() end, setHairModel = function() end, setBeardModel = function() end }
    ItemVisual = { new = function() local v = {} function v:setItemType(n) self.item = n end function v:setClothingItemName(n) self.name = n end function v:getClothingItemName() return self.name end return v end }
    -- any game call not listed here does nothing
    local function body(b) return setmetatable(b, { __index = function() return function() end end }) end
    local health, zed, pids = nil, nil, 0
    local smoke, deaths = 0, 0
    IsoFireManager = { StartSmoke = function() smoke = smoke + 1 end }
    -- a bag: a list with the calls the test uses
    local function bag()
        local items = {}
        local b = { items = items }
        function b:getItems() return { size = function() return #items end, get = function(_, i) return items[i + 1] end } end
        function b:AddItem(i) if type(i) == "string" then local n = string.gsub(i, "Base%.", "") i = { t = n, getType = function() return n end, getFullType = function() return "Base." .. n end, getContainer = function() return b end } end items[#items + 1] = i return i end
        function b:Remove(i) for k = #items, 1, -1 do if items[k] == i then table.remove(items, k) end end end
        function b:getFirstTypeRecurse(n) for _, i in ipairs(items) do if i.t == n then return i end end return nil end
        function b:contains(i) for _, o in ipairs(items) do if o == i then return true end end return false end
        function b:haveThisKeyId() return nil end function b:setExplored(v) self.explored = v end
        function b:getItemById(id) for _, i in ipairs(items) do if i.getID and i:getID() == id then return i end end return nil end
        return b
    end
    addZombiesInOutfit = function(x, y)
        zed = body({ kind = "IsoZombie", x = x + 0.5, y = y + 0.5, vars = {} })
        function zed:getX() return self.x end function zed:getY() return self.y end function zed:getZ() return 0 end
        function zed:setX(v) self.x = v end function zed:setY(v) self.y = v end
        function zed:setHealth(v) health = v end function zed:getHealth() return health end
        function zed:setVariable(k, v) self.vars[k] = v end
        function zed:setTargetAndCurrentDirection(a, b) self.fx, self.fy = a, b end
        function zed:setCollidable(v) self.collidable = v end
        function zed:setAvoidDamage(v) self.avoid = v end
        function zed:isOnFire() return self.fire == true end function zed:isDead() return self.dead == true end
        pids = pids + 1 zed.pid, zed.inv, zed.visuals = pids, bag(), list({}) zed.data = {} function zed:getModData() return self.data end
        function zed:getPersistentOutfitID() return self.pid end function zed:getInventory() return self.inv end
        function zed:getCurrentSquare() local z = self return { getDeadBodys = function() return list(z.dead and { { getContainer = function() return z.inv end } } or {}) end } end
        function zed:setPrimaryHandItem(i) self.hand = i end
        function zed:die() self.dead = true deaths = deaths + 1 self.inv:AddItem("Base.Hat") self.inv:AddItem("Base." .. T.MimicProbe.DEAD) fire("OnZombieDead", self) listed[self] = nil end
        function zed:getOnlineID() return -1 end function zed:getEmitter() local z = self return { stopAll = function() z.silent = (rawget(z, "silent") or 0) + 1 end } end
        function zed:getItemVisuals() return self.visuals end
        function zed:getWornItems() return { setFromItemVisuals = function() end } end function zed:getHumanVisual() return visual end
        function zed:getAttachedItems() return list({}) end
        function zed:setHitReaction(v) self.reaction = v end function zed:getPathFindBehavior2() return { pathToLocationF = function() end } end
        function zed:getCurrentActionContextStateName() return self.state or "idle" end
        function zed:climbOverFence(d) self.climbed, self.state = d, "climbfence" end
        function zed:removeFromWorld() listed[self] = nil end
        listed[zed] = true
        return list({ zed })
    end
    IsoDirections = { N = "N", S = "S", E = "E", W = "W" }
    local fences = {}
    function SM:getHoppableTo(n) local k = fences[K(self.x, self.y, 0) .. ">" .. K(n.x, n.y, 0)] return k == "low" and { isHoppable = function() return true end, isTallHoppable = function() return false end } or k == "window" and { isHoppable = function() return false end } or nil end
    -- a tall fence is a wall on the square south or east of it
    IsoFlagType = { WallN = "WN", WallW = "WW", WallNTrans = "WNt", WallWTrans = "WWt", WallNW = "WNW", WindowN = "WiN", WindowW = "WiW", DoorWallN = "DN", DoorWallW = "DW", collideN = "cN", collideW = "cW", HoppableN = "hN", HoppableW = "hW", CantClimb = "cc" } IsoObjectType = { wall = "wall" }
    local tall, houses = {}, {}
    function SM:has(what) local t = tall[K(self.x, self.y, 0)] return t ~= nil and (what == "wall" or what == t) end
    function SM:isOutside() return true end
    function SM:isVehicleIntersecting() return false end
    function SM:TreatAsSolidFloor() return true end function SM:getLadder() return nil end
    IsoPropertyType = { LADDER_N = "lN", LADDER_S = "lS", LADDER_E = "lE", LADDER_W = "lW" } IsoFlagType.TallHoppableN, IsoFlagType.TallHoppableW = "tN", "tW"
    function SM:getBuilding() return houses[K(self.x, self.y, 0)] end
    local fished = 0
    getActivatedMods = function() return { contains = function(_, id) return id == "GunsOfMarz" end } end
    PathFindState = { instance = function() return "pathfind" end }
    Fishing = { Handler = { handleFishing = function() fished = fished + 1 end } }
    runFile("shared/FMGThingsInTheDarkMimicProbe.lua")
    runFile("shared/FMGThingsInTheDarkMimicProbe2.lua")
    runFile("shared/FMGThingsInTheDarkMimicProbeActions.lua")
    runFile("shared/FMGThingsInTheDarkMimicProbeClimb.lua") runFile("shared/FMGThingsInTheDarkMimicProbeLeaps.lua")
    runFile("shared/FMGThingsInTheDarkMimicProbeMoves.lua")
    runFile("shared/FMGThingsInTheDarkMimicProbeScene.lua")
    runFile("shared/FMGThingsInTheDarkMimicProbe3.lua")
    runFile("shared/FMGThingsInTheDarkMimicProbeZones.lua")
    runFile("server/FMGThingsInTheDarkMimicProbeFear.lua")
    runFile("server/FMGThingsInTheDarkMimicProbeHuskServer.lua")
    runFile("server/FMGThingsInTheDarkMimicProbeServer.lua")
    runFile("client/FMGThingsInTheDarkMimicProbeEcho.lua")
    runFile("client/FMGThingsInTheDarkMimicProbeCrowd.lua")
    Viewpoint = nil          -- the game's own view
    runFile("client/FMGThingsInTheDarkView3D.lua")
    runFile("client/FMGThingsInTheDarkMimicProbeFace.lua") runFile("client/FMGThingsInTheDarkMimicProbeLimbs.lua")
    runFile("client/FMGThingsInTheDarkMimicProbeClient.lua")
    runFile("client/FMGThingsInTheDarkMimicProbeHuskClient.lua")
    runFile("client/FMGThingsInTheDarkMimicProbeClient2.lua")
    runFile("client/FMGThingsInTheDarkMimicProbePoint.lua")
    runFile("server/FMGThingsInTheDarkMimicProbeHaunt.lua")
    runFile("server/FMGThingsInTheDarkMimicProbeHunt.lua")
    runFile("server/FMGThingsInTheDarkMimicProbeZones.lua")
    runFile("client/FMGThingsInTheDarkMimicProbeLurk.lua")
    runFile("shared/FMGThingsInTheDarkMimicProbeRecorder.lua")
    -- its voice: every sound that plays, by name
    local playing, everPlayed, muted = {}, {}, 0
    playFails = 0
    local oldWorld = getWorld
    getWorld = function() return { getFreeEmitter = function(_, x, y)
        local e = { x = x, y = y }
        function e:playSoundImpl(name, world, parent) if world == nil then playFails = playFails + 1 error("NullPointerException: square") end self.name, self.ref = string.gsub(name, "FMGTitDMimicProbe_", ""), 5 playing[self] = true everPlayed[self.name] = (everPlayed[self.name] or 0) + 1 return 5 end
        function e:setParameterValueByName(_, n, v) if n ~= "CharacterVoicePitch" or v ~= 3 then error("wrong pitch") end end function e:setVolume(_, v) self.vol = v end function e:setPitch(_, v) lowPitch = v end function e:setPos(a, b) self.x, self.y = a, b end
        local born, round = NOW, { Wail = true, Idle = true, Run = true, Laugh = true, MirrorLaugh = true, Choke = true, Lose = true } -- the others play once, 2.9 s
        function e:isPlaying() if not round[self.name] and NOW - born > 2900 then playing[self] = nil end return playing[self] == true end function e:stopSoundLocal() playing[self] = nil muted = muted + 1 end
        return e
    end } end
    local function heard(name) local n, one = 0, nil for e in pairs(playing) do if e.name == name then n, one = n + 1, e end end return n, one end
    MainScreen = { instance = { isReallyVisible = function() return false end } }
    ISPostDeathUI = { onRespawn = function() end, onExit = function() end }
    runFile("client/FMGThingsInTheDarkMimicProbeSound.lua")
    T.MimicProbe.VOICE_ON = true
    local P = T.MimicProbe
    local clouds = {} P.smoke = function(_, _, _, ms) clouds[#clouds + 1] = ms end
    local function smokeReady() local real = P.smoke P.smoke = function(x, y, z, ms) clouds[#clouds + 1] = ms return real(x, y, z, ms) end end
    local gun = body({ kind = "HandWeapon" })
    function gun:isRanged() return true end function gun:getMaxRange() return 15 end function gun:getMaxDamage() return 1.6 end function gun:getSwingSound() return "Shot" end
    function gun:getFullType() return "Base.Pistol" end function gun:getID() return 1 end
    function gun:getAllWeaponParts() return list({}) end
    function gun:getName() return "Pistol" end
    gun.data = { RNGesus = { gems = { "a", "b" }, wm = 0.5 } }
    function gun:getModData() return self.data end function gun:copyModData(d) self.data = d end
    instanceItem = function(n) return n == "Base.KitchenKnife" and body({ kind = "HandWeapon", setWeaponSprite = function(s, m) s.model = m end }) or gun end
    -- the player's running action, as vanilla keeps it
    ISBaseTimedAction = { setOverrideHandModels = function() end, setOverrideHandModelsString = function() end }
    local queue = {}
    ISTimedActionQueue = { getTimedActionQueue = function() return { queue = queue } end }
    P.watchHands() P.watchHands()
    local function doing(a, b, plain) local action = setmetatable({}, { __index = ISBaseTimedAction }) queue[1] = action if not plain then action:setOverrideHandModels(a, b) end end
    local wounds, me, headWorn = 0, nil, false
    triggerEvent = function() end
    Perks, PerkFactory = { None = {} }, { PerkList = list({}) }
    local function fresh()
        reset() players = {}
        me = body(player("P1", 50.5, 60.5))
        me.fx, me.fy, me.kind = 0, -1, "IsoPlayer"
        function me:getForwardDirectionX() return self.fx end function me:getForwardDirectionY() return self.fy end
        function me:isPlayerMoving() return self.moving == true end function me:isAiming() return self.aim == true end
        me.str, me.bool, me.vars, me.inv, me.xp = { Weapon = "handgun" }, {}, {}, bag(), 0
        function me:getVariableString(k) return self.str[k] or "" end function me:getVariableBoolean(k) return self.bool[k] == true end
        me.reload = 1 function me:getVariableFloat(k, v) return k == "ReloadSpeed" and self.reload or v end
        function me:setVariable(k, v) self.vars[k] = v end function me:clearVariable(k) self.vars[k] = nil end
        function me:setBlockMovement(v) self.blocked = v end function me:setX(v) self.x = v end function me:setY(v) self.y = v end
        function me:getInventory() return self.inv end me.says = {} function me:getEmitter() local p = self return { stopSoundByName = function() end, isPlaying = function(_, n) return p.says[n] == true end } end
        function me:getDescriptor() return { getVoicePrefix = function() return "VoiceMale" end } end function me:getVoicePitch() return 3 end
        me.mult = {} function me:getPerkLevel() return 3 end
        function me:getXp() local p = self return { getMultiplier = function(_, k) return p.mult[k] or 0 end } end
        me.hand, me.off = gun, nil
        function me:getPrimaryHandItem() return rawget(self, "hand") end function me:getSecondaryHandItem() return rawget(self, "off") end
        function me:setPrimaryHandItem(i) self.hand = i end function me:setSecondaryHandItem(i) self.off = i end
        function me:getCurrentSquare() return cell:getGridSquare(math.floor(self.x), math.floor(self.y), 0) end
        me.data = {} function me:getModData() return self.data end function me:getHumanVisual() return visual end
        me.worn = {} function me:getWornItems() local w = self.worn local l = list(w) function l:remove(i) for k = #w, 1, -1 do if w[k].item == i then table.remove(w, k) end end if i.t == P.HEAD then headWorn = false end end return l end
        function me:setWornItem(_, i) table.insert(self.worn, { item = i, getItem = function(s) return s.item end }) end function me:getAttachedItems() return list({}) end
        function me:isFemale() return false end function me:isRunning() return self.runs == true end function me:isSprinting() return false end function me:isSneaking() return false end
        function me:isDoShove() return false end function me:isAimAtFloor() return false end
        function me:getBodyDamage() return { getOverallBodyHealth = function() return 100 - wounds end, DamageFromWeapon = function() wounds = wounds + 1 end } end
        wounds = 0
        P.toServer("spawn", { x = 50.5, y = 52.5 }) P.toServer("set", { fight = false })
    end
    local HOURS = 0
    getGameTime = function() return { getWorldAgeHours = function() return HOURS end } end
    local function run(n, dx, dy)
        me.moving = dx ~= nil
        for _ = 1, n do
            NOW = NOW + 20 HOURS = HOURS + 0.0001 me.x, me.y = me.x + (dx or 0), me.y + (dy or 0) fire("OnTick")
            -- the game's own update: collision on again, then the event; a low fence it touches or faces starts its lunge
            if zed and listed[zed] and rawget(zed, "state") == nil then
                zed.collidable = true fire("OnZombieUpdate", zed)
                local fy = math.floor(zed.y + (rawget(zed, "fy") or 0) * 0.5)
                local a, b = K(50, math.floor(zed.y), 0), K(50, fy, 0)
                if zed.collidable and (fences[a .. ">" .. b] == "low" or fences[b .. ">" .. a] == "low") then zed:climbOverFence("S") end
            end
        end
    end
    local preloaded = nil
    loadZomboidModel = function(name, mesh) preloaded = (preloaded or "") .. name .. " " .. mesh end
    local function hit(w) zed.avoid = nil zed.reaction = "ShotChest" fire("OnWeaponHitCharacter", me, zed, w or gun, 1) end
    local function said(p) for _, l in ipairs(logs) do if string.find(l, p) then return true end end return false end
    local near = function(a, b) return math.abs(a - b) < 0.05 end

    if PART ~= "stage2" and PART ~= "doors" and PART ~= "roofs" then         -- stage 2 below runs on its own at the same time (tools/sim/run.sh)
    fresh() run(5)
    check(near(zed.fx, 0) and near(zed.fy, 1), "faces me while I face it")
    -- the readings for the log: both sides, and the same one again only after 5 s
    do
        local asIs = T.cfg T.cfg = function(n) if n == "DebugLog" then return true end return asIs(n) end
        local function count(p) local n = 0 for _, l in ipairs(logs) do if string.find(l, p) then n = n + 1 end end return n end
        run(60) check(said("read%-you at=50%.5,60%.5,0%.0 face=0%.0,%-1%.0"), "log: where I am") check(said("read%-it of=P1 copy/stand .* at=50%.5,52%.5,0%.0 d=8%.0 hp="), "log: where it is")
        check(said("read%-server P1 panic=.* its=copy/stand hp="), "log: the server's side") check(said("read%-settings Mimics="), "log: the settings")
        logs = {} run(200) check(count("read%-you") <= 1 and count("read%-it") <= 1, "log: nothing new, at most once in 4 s: " .. count("read%-you") .. ", " .. count("read%-it"))
        logs = {} run(100, 0.02, 0) check(count("read%-you") >= 3 and count("read%-it") >= 3, "log: moving, twice a second: " .. count("read%-you") .. ", " .. count("read%-it"))
        T.cfg = function(n) if n == "DebugLog" then return false end return asIs(n) end logs = {} run(300) check(count("read%-") == 0, "log: nothing without debug logging")
        T.cfg = asIs fresh() run(5)
    end
    -- The Mutants (Workshop 3796669056) claims looks 2 to 13 of 500: a Mimic must never keep one of those
    do
        local make, keep = addZombiesInOutfit, pids
        addZombiesInOutfit = function(...) local l = make(...) function zed:dressInPersistentOutfitID(v) self.pid = v end return l end
        local function look(pid) pids = pid - 1 fresh() local v = zed.pid % 32768 if v < 0 then v = v + 32768 end return v, zed.pid end
        local base = 7 * 65536
        check(look(base + 5) == 5, "without The Mutants the look number stays")
        PZTheMutants = { Classification = { getTypeForVariant = function(v) return v >= 2 and v <= 13 and "Puker" or nil end } }
        check(look(base + 5) == 14, "a look The Mutants claims is changed to a free one: " .. look(base + 5))
        check(look(base + 200) == 200, "a free look stays")
        local v, pid = look(-2147483648 + base + 5) check(v == 14 and pid == -2147483648 + base + 14, "a woman's look number (below zero) too: " .. v)
        PZTheMutants.Classification.getTypeForVariant = function() return "Puker" end
        check(look(base + 5) == 5 and said("claims every look"), "every look claimed: it stays and the log says so")
        PZTheMutants = nil addZombiesInOutfit, pids = make, keep fresh() run(5)
    end
    run(50, 0.04, 0) check(near(zed.x, 52.5) and near(zed.y, 52.5), "I step 2 tiles east, so does it: " .. zed.x .. "," .. zed.y)
    check(zed.vars.fmgTitDMimicAnim == "walk_handgun", "walk with the gun, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    fresh() run(5) run(50, 0, -0.04) check(near(zed.y, 54.5), "I come 2 tiles closer, so does it: " .. zed.y)
    run(100, 0, -0.04) check(T.dist(me.x, me.y, zed.x, zed.y) > 0 and zed.y < 57.5, "it doesn't walk into me")
    fresh() run(5) me.fx, me.fy = 1, 0 run(3) check(near(zed.fx, 1) and near(zed.fy, 0), "I turn east, so does it")
    me.fx, me.fy, me.aim = 0, -1, true run(10, 0.04, 0) check(zed.vars.fmgTitDMimicAnim == "aimleft_handgun", "aiming, stepping east: its left, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    Fishing.Handler.handleFishing(zed) check(fished == 0, "fishing code leaves the zombie alone")
    Fishing.Handler.handleFishing(me) check(fished == 1, "and still works for players")
    fresh() run(60) hit() check(zed.reaction == "", "a hit: the flinch is taken back at once")
    fresh() tall[K(50, 52, 0)] = "cN" walls[K(50, 52, 0) .. ">" .. K(50, 51, 0)] = true
    run(5) run(15, 0, 0.04) check(zed.vars.fmgTitDMimicAnim == "climbstart" or zed.vars.fmgTitDMimicAnim == "climbover", "tall fence: climbs, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    check(zed.collidable == false, "nothing stops it on the way over")
    run(150) check(near(zed.y, 51.5) and zed.vars.fmgTitDMimicAnim == "idle_handgun", "tall fence: over it: " .. zed.y)
    fences = {}
    fresh() tall[K(50, 52, 0)] = "cN" walls[K(50, 52, 0) .. ">" .. K(50, 51, 0)] = true houses[K(50, 51, 0)] = {}
    run(5) run(60, 0, 0.04) check(zed.y >= 52, "a house wall is no fence: " .. zed.y)
    tall, houses = {}, {}
    local function lowFence(anim, ticks)
        fresh() fences[K(50, 52, 0) .. ">" .. K(50, 51, 0)] = "low"
        me.runs = anim == "vaultrun"
        run(5) for _ = 1, 40 do run(1, 0, 0.04) if string.find(zed.vars.fmgTitDMimicAnim, "^vault") then break end end
        check(zed.vars.fmgTitDMimicAnim == anim .. "_handgun" and rawget(zed, "climbed") == nil and zed.y > 52.3, "low fence: the player's way, before it touches: " .. tostring(zed.vars.fmgTitDMimicAnim) .. " " .. zed.y)
        run(ticks) check(near(zed.y, 51.5) and rawget(zed, "climbed") == nil, "low fence: over it, no zombie lunge: " .. zed.y .. " " .. tostring(rawget(zed, "climbed")))
        run(10, 0, 0.04) check(near(zed.y, 51.1), "and copies again: " .. zed.y)
    end
    lowFence("vaultstart", 78) lowFence("vaultrun", 24)
    fresh() fences[K(50, 52, 0) .. ">" .. K(50, 51, 0)] = "window" run(5) run(40, 0, 0.04) check(not string.find(zed.vars.fmgTitDMimicAnim, "^vault"), "a window is not climbed")
    -- beside a fence it faces: stepping sideways or standing there starts nothing (test MP18)
    fresh() fences[K(50, 53, 0) .. ">" .. K(50, 52, 0)] = "low" fences[K(50, 52, 0) .. ">" .. K(50, 53, 0)] = "low"
    run(5) run(10, 0.01, 0) run(20) check(rawget(zed, "climbed") == nil, "facing a low fence, sideways along it: no zombie lunge")
    fences = {}
    -- bullets in the arms it holds before its face (test MP14)
    local d, limb = P.fairDamage(gun, 0.06) check(near(d, 1.2) and limb, "a shot in the arm counts as the body: " .. d)
    d, limb = P.fairDamage(gun, 0.24) check(d == 0.24 and not limb, "one stopped by armour doesn't")
    d, limb = P.fairDamage(gun, 4.4) check(d == 4.4 and not limb, "nor does one in the head")
    d, limb = P.fairDamage(body({ kind = "HandWeapon", isRanged = function() return false end }), 0.05) check(d == 0.05, "nor a weak swing")
    fresh() run(5) run(3, 0.04, 0) fire("OnWeaponSwingHitPoint", me, gun) P.toServer("set", { delay = 0 }) run(28, 0.04, 0)
    check(string.find(zed.vars.fmgTitDMimicAnim, "^attackleft%d_handgun_%d$") ~= nil, "shoots while walking on, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    run(2) run(10) check(zed.vars.fmgTitDMimicAnim == "idle_handgun", "I stop, so do its legs, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    fences = {}
    fresh() for x = 40, 60 do solid[K(x, 51, 0)] = true end
    run(5) run(100, 0, 0.04) check(zed.y >= 52, "stops at furniture: " .. zed.y)

    fresh() run(5) hit() check(zed.avoid == true and said("P1, 8%.%d tiles: %-1%.00, 19%.0 of 20"), "a hit at 8 tiles is refused by the game and counted by us")
    me.y = 64.5 P.toServer("set", { copying = false }) logs = {} hit() check(zed.avoid == true and said("NO damage %(too far%)"), "at 12 tiles: nothing")
    zed.y, me.y = 52.5, 62.4 logs = {} hit() check(said("%-1%.00"), "at 9.9 tiles: damage")
    me.y = 62.6 logs = {} hit() check(said("too far"), "at 10.1 tiles: nothing")
    local ground = me.getZ me.getZ = function() return 1 end me.y = 62.4 logs = {} hit() check(said("%-1%.00 %(another floor%)"), "me a floor up, 9.9 tiles: damage (owner, test WA1)") me.y = 62.6 logs = {} hit() check(said("too far"), "a floor up, 10.1 tiles: nothing") me.getZ = ground
    me.y = 60.5 for _ = 1, 25 do if listed[zed] then hit() end end
    check(said("KILLED") and listed[zed] and smoke > 0 and clouds[#clouds] == 0, "20 health gone: dying, in smoke")
    run(20) check(zed.vars.fmgTitDMimicAnim == "true_death" and rawget(zed, "hand") == nil, "falls in its true form")
    run(60) check(deaths == 1 and not listed[zed], "then becomes a body, once")
    check(#zed.inv.items == 2 and zed.inv.items[1].t == P.DEAD and zed.inv.items[2] == gun and zed.inv.explored, "the body holds the weapon and nothing else")
    check(P.countData(gun:getModData()) == 5 and said("yours 5, the copy 5"), "with the other mod's data")

    for _, d in ipairs({ 0, 0.5, 3 }) do
        fresh() P.toServer("set", { delay = d }) run(5) fire("OnWeaponSwingHitPoint", me, gun)
        if d > 0 then run(d * 50 - 2) check(wounds == 0, "delay " .. d .. " s: not yet") end
        run(4) check(wounds == 1, "delay " .. d .. " s: its shot hits me")
    end
    fresh() run(5) walls[K(50, 56, 0) .. ">" .. K(50, 57, 0)] = true fire("OnWeaponSwingHitPoint", me, gun) run(60)
    check(wounds == 0 and said("stopped by a wall"), "a wall stops its shot")
    for _, t in ipairs({ { 5, true, true }, { 5, false, false }, { 11, true, false } }) do local hits, why = P.shotHits(getCell(), 50, 50, 0, 1, 0, 50 + t[1], 50, 1, 20, t[2]) check(hits == t[3], "its shot a floor up, " .. t[1] .. " tiles, clear view " .. tostring(t[2]) .. ": " .. why) end
    check(not P.shotHits(getCell(), 50, 50, 0, 1, 0, 55, 50, 1, 20), "a taken body still can't")
    fresh() run(5) me.fx, me.fy = 1, 0 fire("OnWeaponSwingHitPoint", me, gun) run(60) check(wounds == 0 and said("degrees past"), "I shoot east, its shot goes east too")

    fresh() P.toServer("set", { copying = false }) run(5) zed.fire = true logs = {}
    for _ = 1, 120 do health = health - 0.0002 run(1) end
    check(said("fire, 8%.%d tiles: %-0%.") and health == P.BODY_HP, "fire near me counts, its own health is given back")
    me.y = 64.5 run(60) logs = {} for _ = 1, 120 do health = health - 0.0002 run(1) end
    check(said("fire, 12%.%d tiles: NO damage") and not said("%-0%."), "fire far from me: nothing")

    -- part 2
    fresh() run(5) P.toServer("set", { form = "true" }) run(3)
    check(P.isTrue(zed) and zed.vars.fmgTitDMimicAnim == "mv_stand" and rawget(zed, "hand") == nil, "true form: its body item only, empty hands")
    local y0 = zed.y P.toServer("set", { mode = "walk" }) run(50) check(near(zed.y - y0, 3.0) and zed.vars.fmgTitDMimicAnim == "true_walk", "walks at me: " .. zed.y - y0)
    check(heard("Idle") == 1, "its idle sound goes round") local _, idle = heard("Idle") check(near(idle.x, zed.x) and near(idle.y, zed.y) and idle.vol == 1, "from where it is")
    P.toServer("set", { mode = "run" }) run(16) check(heard("Run") == 1 and heard("Idle") == 0, "runs: the running sound instead") playing = {} run(2) check(heard("Run") == 1, "a loop the game let end starts again") run(170) check(near(me.y - zed.y, 1.5) and zed.vars.fmgTitDMimicAnim == "mv_stand", "runs up to me and stops: " .. me.y - zed.y)
    everPlayed = {} hit() run(1) check(everPlayed.Hurt == 1, "a hit hurts it, heard once: " .. tostring(everPlayed.Hurt))
    do      -- its skull must not stick into a wall
        local wx, wy = P.offWalls(cell, 50.1, 50.5, 0, 1000) check(wx == 50.1 and wy == 50.5, "nothing near: it stays where it is")
        solid[K(49, 50, 0)] = true wx = P.offWalls(cell, 50.1, 50.5, 0, 1000) check(near(wx, 50.45), "a wall to the west: kept off it, " .. wx) solid = {}
    end
    P.toServer("set", { form = "copy" }) run(3) check(not P.isTrue(zed) and zed.vars.fmgTitDMimicAnim == "idle_handgun" and zed.hand == gun, "and back into me")

    doing("OpenCan", nil)
    me.str.PerformingAction, me.str.FoodType = "Eat", "can" run(3)
    check(zed.vars.fmgTitDMimicAnim == "act_eatfromcan" and zed.hand and zed.hand.model == "OpenCan", "eating: the same, the can in hand, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    doing(gun, { getStaticModel = function() return "Plank" end }) run(3) check(zed.hand == gun, "sawing with my own tool: the same tool")
    doing(nil, nil) run(3) check(rawget(zed, "hand") == nil, "an action with empty hands: empty")
    me.str.FoodType = "" run(3) check(zed.vars.fmgTitDMimicAnim == "act_eat1hand", "plain eating, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    run(20, 0, -0.02) check(zed.vars.fmgTitDMimicAnim == "act_eat1hand_fwd", "eats on while walking, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    -- the steps and the hands go on through every change (tests MP17, MP8)
    do
        local C, prev, worst, at, start, frame, last = T.MimicProbeClips, nil, 0, "", nil, 0, 0
        local function feet()            -- where in the stride the animation on screen has the feet
            local k, v = zed.vars.fmgTitDMimicAnim, zed.vars
            local base, slot = string.match(k, "^(attack%a+%d_%a+)_(%d)$")
            if base then
                if start == nil or start.k ~= k then start = { k = k, t = frame } end
                return tonumber(slot) / T.MimicProbeSlots + (frame - start.t) / C[base].ms
            end
            start = nil
            local c = C[k]
            if c == nil or (c.kind == "act" and not c.steps) then return nil end
            return c.kind == "walk" and v.fmgTitDMimicLegs or v.fmgTitDMimicHands * c.steps
        end
        local function watch(n, dx, dy)
            for _ = 1, n do
                last, frame = frame, NOW + 20      -- when this frame begins (sending a message moves the pretend clock on)
                run(1, dx, dy) local now = feet()
                if now and prev then
                    local jump = now - prev - (frame - last) / 667 jump = math.abs(jump - math.floor(jump + 0.5))
                    if jump > worst then worst, at = jump, tostring(zed.vars.fmgTitDMimicAnim) end
                end
                prev = now
            end
        end
        local action = me.str.PerformingAction me.str.PerformingAction = nil
        run(10) prev = nil P.toServer("set", { delay = 0 }) watch(17, 0, -0.02)
        for i = 1, 6 do fire("OnWeaponSwingHitPoint", me, gun) watch(37 + i * 3, 0, i % 2 == 0 and -0.02 or 0.02) end
        check(worst < 0.06, "the steps never jump, shooting on the move: " .. worst .. " of a stride at " .. at)
        worst = 0 me.str.PerformingAction = "Eat" watch(60, 0, -0.02) check(zed.vars.fmgTitDMimicAnim == "act_eat1hand_fwd" and worst < 0.04, "nor when it begins to eat: " .. worst .. " at " .. at)
        local f = zed.vars.fmgTitDMimicHands
        run(10) check(zed.vars.fmgTitDMimicAnim == "act_eat1hand" and near(zed.vars.fmgTitDMimicHands - f, 0.04), "I stop: it eats on where it was: " .. zed.vars.fmgTitDMimicHands - f)
        run(10, 0, -0.02) check(zed.vars.fmgTitDMimicAnim == "act_eat1hand_fwd" and near(zed.vars.fmgTitDMimicHands - f, 0.08), "and walking again too: " .. zed.vars.fmgTitDMimicHands - f)
        me.str.PerformingAction = nil run(40) me.str.PerformingAction = "Eat" run(1) check(zed.vars.fmgTitDMimicHands == 0, "a new meal starts at its beginning")
        -- batch 22, test MP8: opening the revolver takes the game 3 s, its clip 1.2 s; the feet walk on before, in and after it
        local kind = me.str.WeaponReloadType
        me.str.PerformingAction = nil run(40, 0, -0.02) me.str.WeaponReloadType, me.bool.isRacking = "revolver", true
        for i = 1, 5 do
            me.str.PerformingAction = nil watch(27 + i * 5, 0, -0.02) worst = 0 me.str.PerformingAction = "Reload"
            local shown = 0 for _ = 1, 150 do watch(1, 0, -0.02) if zed.vars.fmgTitDMimicAnim == "act_rackrevolver_fwd" then shown = shown + 1 end end
            check(worst < 0.01, "the feet never stop or jump round a slow reload: " .. worst .. " of a stride at " .. at)
            check(shown >= 40 and shown <= 61 and zed.vars.fmgTitDMimicAnim == "walk_handgun", "it opens the gun once, then walks on: " .. shown .. " frames, then " .. zed.vars.fmgTitDMimicAnim)
        end
        run(3) check(zed.vars.fmgTitDMimicAnim == "act_rackrevolver" and zed.vars.fmgTitDMimicHands == 1, "I stop: the gun stays open")
        me.bool.isRacking, me.str.WeaponReloadType = nil, kind
        me.str.PerformingAction = action run(3)
    end
    me.str.PerformingAction = "Read" run(5, 0, -0.02) check(zed.vars.fmgTitDMimicAnim == "walk_handgun", "no such animation: just walks, got " .. tostring(zed.vars.fmgTitDMimicAnim)) me.str.PerformingAction = "Eat" run(3)
    doing(nil, nil, true)
    me.str.PerformingAction, me.str.WeaponReloadType, me.bool.isLoading = "Reload", "handgun", true run(3)
    check(zed.vars.fmgTitDMimicAnim == "act_loadhandgun" and zed.hand == gun, "reloading keeps the gun, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    run(10, 0, 0.02) check(zed.vars.fmgTitDMimicAnim == "act_loadhandgun_back", "reloads walking backwards, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    me.str.WeaponReloadType = "MarzRevolver" run(3) check(zed.vars.fmgTitDMimicAnim == "act_loadrevolver", "another mod's revolver: the nearest reload, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    me.bool.isRacking = true me.str.WeaponReloadType = "MarzPistol" run(3) check(zed.vars.fmgTitDMimicAnim == "act_rackhandgun", "racking another mod's pistol, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    -- batch 21 / 17, test MP8: Guns of Marz' own reload, no new body for the gun that is in hand anyway, legs for every way it goes
    me.bool.isRacking, me.str.WeaponReloadType, me.reload = nil, "revolver_reload", 1.5 run(1) local f0 = zed.vars.fmgTitDMimicHands
    check(zed.vars.fmgTitDMimicAnim == "act_gmloadactionrevolverhb", "the gun mod's own reload, got " .. tostring(zed.vars.fmgTitDMimicAnim)) run(10)
    check(near(zed.vars.fmgTitDMimicHands - f0, 200 * 1.5 / T.MimicProbeClips.act_gmloadactionrevolverhb.ms), "at my reloading speed: " .. zed.vars.fmgTitDMimicHands - f0)
    run(5, 0, -0.02) check(zed.vars.fmgTitDMimicAnim == "act_loadrevolver_fwd", "on the move the nearest of vanilla's, got " .. tostring(zed.vars.fmgTitDMimicAnim))
    do
        local built = 0 zed.resetModelNextFrame = function() built = built + 1 end
        doing(nil, nil, true) run(5) built = 0 doing(gun, nil) run(20) queue = {} run(20) check(built == 0, "the gun in hand stays: its body is never built again, got " .. built)
        doing("OpenCan", nil) run(3) check(built > 0 and zed.hand.model == "OpenCan", "a can: it is") queue = {} run(3)
        me.aim = true local ways = {} for _, d in ipairs({ { 0, -0.02 }, { 0, 0.02 }, { 0.02, 0 }, { -0.02, 0 } }) do run(5, d[1], d[2]) ways[#ways + 1] = string.gsub(zed.vars.fmgTitDMimicAnim, "act_loadrevolver_", "") end
        local w = table.concat(ways, " ") check(w == "aimfwd back right left" or w == "aimfwd back left right", "aiming: legs for each way, got " .. w)
        me.str.PerformingAction = nil me.says.VoiceMaleShoutHey = true run(40, 0.02, 0) check(string.find(zed.vars.fmgTitDMimicAnim, "^aimright") or string.find(zed.vars.fmgTitDMimicAnim, "^aimleft"), "I shout while aiming and going sideways: no hand to the mouth (test HMP17), got " .. zed.vars.fmgTitDMimicAnim)
        do local eight = {} for i = 0, 7 do local a = i * math.pi / 4 eight[#eight + 1] = tostring(P.strafe8(math.cos(a), math.sin(a), 1, 0, nil)) end local n = {} for _, w in ipairs(eight) do n[w] = true end local c = 0 for _ in pairs(n) do c = c + 1 end check(c == 8, "eight ways to step while aiming: " .. table.concat(eight, " "))
            local one, changes, was = nil, 0, nil for i = 1, 60 do local a = math.rad(22.5 + (i % 2 == 0 and 4 or -4)) was = P.strafe8(math.cos(a), math.sin(a), 1, 0, was) if one and was ~= one then changes = changes + 1 end one = was end check(changes == 0, "between two of them it keeps the one it has, changes: " .. changes) end
        me.says = {} run(130)
        -- test MP20 and batch 38: a flashlight in one hand while I aim, on the move, standing and shooting
        do
            local function arms(l, r) me.str.LeftHandMask, me.str.RightHandMask = l, r end
            check(P.torchArm(me, "handgun") == "" and P.torchArm(me, "two") == "", "no light: no other arm")
            arms("holdingtorchleft") run(5, 0, -0.02) local k = zed.vars.fmgTitDMimicAnim check(string.find(k, "^aim%a+_handgun_ltorch$") and T.MimicProbeClips[k], "gun and flashlight on the move, got " .. k)
            run(40) check(zed.vars.fmgTitDMimicAnim == "aim_handgun_ltorch", "standing, got " .. zed.vars.fmgTitDMimicAnim)
            check(P.torchArm(me, "two") == "" and P.torchArm(me, "one") == "_ltorch", "a two-handed weapon has no hand for it") arms("holdingheavytorchleft") check(P.torchArm(me, "handgun") == "_lheavy" and P.torchArm(me, "one") == "_ltorch", "the heavy one")
            arms(nil, "HoldingTorchRight") check(P.torchArm(me, "one") == "_rtorch" and P.torchArm(me, "handgun") == "", "in the right hand") arms(nil, nil)
            for _, d in ipairs({ "fwd", "back", "left", "right", "fwdleft", "fwdright", "backleft", "backright" }) do for _, c in ipairs({ "one", "two", "heavy", "spear", "handgun_ltorch", "handgun_lheavy", "handgun_langle", "one_ltorch", "one_langle", "one_rtorch", "one_rangle" }) do
                check(T.MimicProbeClips["aim" .. d .. "_" .. c], "a clip for aim" .. d .. "_" .. c) end end
            for _, d in ipairs({ "fwd", "back", "left", "right" }) do check(T.MimicProbeClips["attack" .. d .. "1_handgun_langle"], "a shot with a light, " .. d) end
        end
        me.aim = nil
        do          -- test MP23: not aiming either, and running at you; test MP24: eating sideways
            local function arms(l, r) me.str.LeftHandMask, me.str.RightHandMask = l, r end
            local was, loading = me.str.PerformingAction, me.bool.isLoading me.str.PerformingAction, me.bool.isLoading = nil, nil
            arms("holdingheavytorchleft") run(40) check(zed.vars.fmgTitDMimicAnim == "idle_handgun_ltorch", "at rest with a gun and a light, got " .. zed.vars.fmgTitDMimicAnim)
            run(5, 0, -0.02) check(zed.vars.fmgTitDMimicAnim == "walk_handgun_ltorch", "and walking, got " .. zed.vars.fmgTitDMimicAnim)
            check(P.lit(me, "sprint_one") == "sprint_one_ltorch" and P.lit(me, "sprint_two") == "sprint_two" and P.lit(me, "act_smoke") == "act_smoke" and P.lit(me, "aim_one") == "aim_one" and P.lit(me, "true_run") == "true_run", "the light's arm only where there is one")
            arms(nil, "holdingangletorchright") check(P.lit(me, "sneakwalk_one") == "sneakwalk_one_rangle", "in the right hand") arms(nil, nil) run(40)
            for _, d in ipairs({ "idle", "walk", "run", "sprint", "sneak", "sneakwalk" }) do for _, c in ipairs({ "handgun_ltorch", "handgun_langle", "one_ltorch", "one_langle", "one_rtorch", "one_rangle" }) do
                local k = d .. "_" .. c check(T.MimicProbeClips[k] or d == "idle" or d == "sneak", "a clip for " .. k) end end
            me.aim, me.str.PerformingAction, me.str.FoodType = true, "Eat", "" local ways = {}
            for _, d in ipairs({ { 0, -0.02 }, { 0, 0.02 }, { 0.02, 0 }, { -0.02, 0 } }) do run(5, d[1], d[2]) ways[#ways + 1] = string.gsub(zed.vars.fmgTitDMimicAnim, "act_eat1hand_", "") end
            local w = table.concat(ways, " ") check(w == "aimfwd back right left" or w == "aimfwd back left right", "eats with legs for each way, got " .. w)
            check(P.fourOf("fwdright") == "fwd" and P.fourOf("backleft") == "back" and P.fourOf("left") == "left" and P.fourOf(nil) == nil, "the nearest of four ways")
            for _, k in ipairs({ "eatpizza", "eatfromcan", "drinkbottle", "smoke", "takepills" }) do for _, d in ipairs({ "fwd", "aimfwd", "back", "left", "right" }) do check(P.walks("act_" .. k .. "_" .. d), k .. " " .. d) end end
            me.aim, me.str.PerformingAction, me.bool.isLoading = nil, was, loading run(3)
        end
        me.bool.isLoading, me.str.PerformingAction = nil, "Eat" for food, k in pairs({ ["2handforced"] = "act_eat2hands", ["2hand"] = "act_eat2hands", plate = "act_eatfromplate", bowl = "act_drinkbowl", [""] = "act_eat1hand" }) do
            me.str.FoodType = food run(3) check(zed.vars.fmgTitDMimicAnim == k, "eats " .. food .. " as I do, got " .. zed.vars.fmgTitDMimicAnim)
            run(5, 0, -0.02) check(zed.vars.fmgTitDMimicAnim == k .. "_fwd", "and on the move, got " .. zed.vars.fmgTitDMimicAnim) run(3) end
        me.str.FoodType = "pizza"
        do          -- test MP26: crouched it eats crouched, standing still and on the move; aiming on the move the game stands you up
            local sneaking = me.isSneaking me.isSneaking = function() return true end
            local rec, body, R = {}, zed, P.recorder me.setAnimRecorderActive = function(_, v) rec.me = v end body.setAnimRecorderActive = function(_, v) rec.it = v end
            run(5) check(zed.vars.fmgTitDMimicAnim == "act_eatpizza_sneak", "I crouch and eat: so does it, got " .. zed.vars.fmgTitDMimicAnim)
            R.player(NOW) check(rec.me == true and rec.it == true, "both are recorded while I eat crouched (test MP32)") R.player(NOW + R.RECORD_MS + 1) check(rec.me == false and rec.it == false, "for 6 s")
            run(5, 0, -0.02) check(zed.vars.fmgTitDMimicAnim == "act_eatpizza_sneakwalk", "and on the move, got " .. zed.vars.fmgTitDMimicAnim)
            do          -- test MP32: its step is mine, its hands at most half a step off, and it stops when I stop
                local tracks, S8 = {}, T.MimicProbeClips.act_eatpizza_sneakwalk.steps
                me.dbgGetAnimTrackName = function(_, l, i) local t = tracks[l] and tracks[l][i + 1] return t and t[1] or "" end
                me.dbgGetAnimTrackTime = function(_, l, i) local t = tracks[l] and tracks[l][i + 1] return t and t[2] or 0 end
                local function apart(a, b) local d = math.abs(a - b) % 1 return math.min(d, 1 - d) end
                local step, bite, worst, hands, leap, last = 0.31, 0.77, 0, 0, 0, nil
                run(5) me.bool.isMoving = true
                for i = 1, 200 do
                    step, bite = (step + 0.024) % 1, (bite + 0.0032) % 1
                    tracks = { [0] = { { "Bob_WalkSneak_Handgun", (step + 0.4) % 1 * 2 / 3 }, { "Bob_WalkSneak_Handgun_Slow", 0.1 }, { "Bob_WalkSneak_Handgun", step * 2 / 3 }, { "Bob_WalkSneakToStop_Hgun", 0.2 } }, { { "Bob_IdleSneakFlashlight", 0 } }, { { "Bob_IdleEatingPizza", bite * 4 } } }
                    run(1, 0, -0.02)
                    local f = zed.vars.fmgTitDMimicHands
                    if i > 2 then worst = math.max(worst, apart(f * S8, step)) if i < 20 then hands = math.max(hands, apart(f, bite)) end leap = math.max(leap, apart(f, last)) end
                    last = f
                end
                check(zed.vars.fmgTitDMimicAnim == "act_eatpizza_sneakwalk" and worst < 0.001, "its step is mine, " .. worst .. " off")
                check(hands < 0.075, "its hands are at most half a step off, " .. hands) check(leap < 0.02, "and never jump, " .. leap)
                me.bool.isMoving = false run(1, 0, -0.004) check(zed.vars.fmgTitDMimicAnim == "act_eatpizza_sneak", "I stop: it stops with me, got " .. zed.vars.fmgTitDMimicAnim)
                check(apart(zed.vars.fmgTitDMimicHands, bite) < 0.001, "standing, its hands are where mine are")
                local eats = me.str.PerformingAction me.str.PerformingAction, me.bool.isMoving = nil, true run(5, 0, -0.02)
                check(string.find(zed.vars.fmgTitDMimicAnim, "^sneakwalk_") and apart(zed.vars.fmgTitDMimicLegs, step) < 0.001, "and in step without the pizza, " .. zed.vars.fmgTitDMimicAnim)
                me.str.PerformingAction, me.bool.isMoving, me.dbgGetAnimTrackName, me.dbgGetAnimTrackTime = eats, nil, nil, nil
            end
            me.aim = true run(5, 0, -0.02) check(zed.vars.fmgTitDMimicAnim == "act_eatpizza_aimfwd", "aiming on the move: upright as I am, got " .. zed.vars.fmgTitDMimicAnim)
            run(5) check(zed.vars.fmgTitDMimicAnim == "act_eatpizza_sneak", "aiming, standing still: crouched, got " .. zed.vars.fmgTitDMimicAnim) me.aim = nil
            me.isSneaking = sneaking run(5) check(zed.vars.fmgTitDMimicAnim == "act_eatpizza", "I get up: so does it, got " .. zed.vars.fmgTitDMimicAnim)
            do local eats, handL = me.str.PerformingAction, me.str.LeftHandMask me.str.PerformingAction, me.runs, me.isSneaking = nil, true, function() return true end run(40, 0, -0.05)      -- batch 44: running crouched
                check(zed.vars.fmgTitDMimicAnim == "sneakrun_handgun", "I run crouched: so does it, got " .. zed.vars.fmgTitDMimicAnim) me.str.LeftHandMask = "holdingheavytorchleft" run(5, 0, -0.05)
                check(zed.vars.fmgTitDMimicAnim == "sneakrun_handgun_ltorch", "with a light too, got " .. zed.vars.fmgTitDMimicAnim) me.str.LeftHandMask = handL
                me.isSneaking = sneaking run(5, 0, -0.05) check(zed.vars.fmgTitDMimicAnim == "run_handgun", "upright again: it runs upright, got " .. zed.vars.fmgTitDMimicAnim) me.runs, me.str.PerformingAction = nil, eats run(5) end
            for _, c in ipairs({ "one", "two", "heavy", "spear", "handgun", "firearm", "chainsaw", "one_rtorch", "handgun_langle" }) do check(T.MimicProbeClips["sneakrun_" .. c], "a crouched run for " .. c) end
            for _, k in ipairs({ "eat1hand", "eatfromcan", "drinkbottle", "smoke", "takepills", "takepillssneaking", "loadhandgun", "rackshotgun", "bandageleftarm" }) do for _, d in ipairs({ "sneak", "sneakwalk" }) do
                local c = "act_" .. k .. "_" .. d check(P.walks(c) and T.MimicProbeClips[c] and (d == "sneak") == (T.MimicProbeClips[c].steps == nil), "a crouched " .. c) end end
        end
        me.str.FoodType = ""
    end
    me.bool.isRacking = nil queue = {}
    me.str.PerformingAction = nil run(3) check(zed.vars.fmgTitDMimicAnim == "idle_handgun" and zed.hand == gun, "done: stands with the gun again")

    local keys, mouse = false, {}
    ISWorldObjectContextMenu = {}
    Keyboard = { KEY_SPACE = 57 } isKeyDown = function() return keys end isMouseButtonDown = function(b) return mouse[b] == true end
    -- the struggle's own screen: which pictures it draws, and where
    local drawn, shown = {}, nil
    getTexture = function(n) return string.match(n, "([%w_]+)%.png$") end
    require = function() end
    ISUIElement = { derive = function(s) return setmetatable({}, { __index = s }) end, new = function(c) return setmetatable({}, { __index = c }) end, initialise = function() end, setAlwaysOnTop = function() end,
        addToUIManager = function(s) shown = s end, removeFromUIManager = function() shown = nil end,
        drawTextureScaled = function(_, tex, x, y, w, h, a, r, g, b) drawn[tex] = { x = x, y = y, w = w, h = h, a = a, r = r, g = g, b = b } end }
    getCore = function() return { getScreenWidth = function() return 1000 end, getScreenHeight = function() return 1080 end } end
    runFile("client/FMGThingsInTheDarkMimicProbeStruggle.lua")
    -- the smoke: never thin while the body changes
    isoToScreenX, isoToScreenY = function(_, x) return x * 100 end, function(_, _, y) return y * 100 end
    ISUIElement.backMost = function() end
    getCore = function() return { getScreenWidth = function() return 1000 end, getScreenHeight = function() return 1080 end, getZoom = function() return 1 end } end
    Viewpoint = nil          -- the game's own view, as before; its first person view has its checks at the end of the void's
    runFile("client/FMGThingsInTheDarkMimicProbeSmoke.lua") smokeReady()
    -- M.A.D. on the screen: grows as it comes, beats, shakes, ends with it
    local function value() return { setTargets = function(s, a, b) s.v = a if a ~= b then s.odd = true end end } end
    local sm = { on = false, own = false, r = value(), g = value(), b = value(), d = value(), k = value() }
    function sm:setOverrideSearchManager(_, v) self.own = v end function sm:isOverrideSearchManager() return self.own end function sm:setEnabled(_, v) self.on = v end function sm:isEnabled() return self.on end
    function sm:getRadius() return self.r end function sm:getGradientWidth() return self.g end function sm:getBlur() return self.b end function sm:getDesat() return self.d end function sm:getDarkness() return self.k end
    getSearchMode = function() return sm end
    local dice = 7 ZombRandFloat = function(a, b) dice = (dice * 16807) % 2147483647 return a + (b - a) * dice / 2147483647 end
    local cam = { x = 500, y = 300, rx = 20, ry = -10 }
    IsoCamera = { getOffX = function() return math.floor(cam.x + cam.rx) end, getOffY = function() return math.floor(cam.y + cam.ry) end, getRightClickOffX = function() return cam.rx end, getRightClickOffY = function() return cam.ry end,
        setOffX = function(v) cam.x = v end, setOffY = function(v) cam.y = v end }
    local edges, wrong = 0, 0 ISUIElement.drawRect = function(_, x, y, w, h, a) edges = edges + 1 if not (a >= 0 and a <= 1) then wrong = wrong + 1 end end
    runFile("client/FMGThingsInTheDarkMimicProbeMad.lua")
    do
        check(P.madAt(nil) == 0 and P.madAt(10.1) == 0 and near(P.madAt(10), 0.15) and P.madAt(2) == 1 and P.madAt(4) > P.madAt(8), "M.A.D.: none without it or beyond 10 tiles, faint at 10, all of it up close")
        local function shook(ticks) local most = 0 for _ = 1, ticks do cam.x, cam.y = 500, 300 run(1) if shown then shown:render() end most = math.max(most, math.abs(cam.x - 500), math.abs(cam.y - 300)) end return most end
        fresh() run(200) shook(1) local far, r1, away = P.madLevel(), sm.r.v, shook(60)
        check(sm.on and sm.own and far > 0.15, "the screen is M.A.D. while it is after me: " .. far)
        check(P.nearMimic() ~= nil and near(far, P.madAt(P.nearMimic()), 0.02), "as strong as it is near")
        P.toServer("set", { form = "true" }) P.toServer("set", { mode = "run" }) shook(150)
        local close, close2 = P.madLevel(), shook(60)
        check(close == 1 and close > far and sm.r.v < r1 and close2 > away and close2 <= 9.01, "right at me: narrower, shaking harder, never by more than 9: " .. close2)
        check(edges > 0 and wrong == 0 and not sm.r.odd and not sm.k.odd, "its edges can be drawn, the same indoors and out")
        check(near(cam.rx, 20), "looking round with the right mouse button still works")
        P.toServer("set", { kill = true }) run(250) check(P.madLevel() == 0 and not sm.on and not sm.own, "it is dead: my sight is back")
        fresh() run(60) check(sm.on, "another one: M.A.D. again") P.toServer("remove", {}) run(250) check(not sm.on, "it is gone: over")
        -- voices: the copy and a taken body each their own
        playing, everPlayed = {}, {} local now = T.now
        local t = now() for i = 1, 20 do NOW = NOW + 16 P.voice("run_one", 1, 2, 0, T.now(), true) P.voice("idle_two", 9, 9, 0, T.now(), false, "b1") P.voiceTick() end
        local _, r = heard("Run") local _, s = heard("Idle") check(heard("Run") == 1 and heard("Idle") == 1 and r.x == 1 and s.x == 9, "the copy runs, the taken body stands: two voices, each from its own place")
        P.voice("attack1_two", 9, 9, 0, T.now(), false, "b1") P.voice("attack2_two", 9, 9, 0, T.now(), false, "b1") check(everPlayed.Hurt == 1, "a grunt with a blow, not two at once")
        NOW = NOW + 900 P.voice("husk_busy", 9, 9, 0, T.now(), false, "b1") check(everPlayed.Hurt == 2, "and when it is hit")
        P.voiceTick() local _, q = heard("Idle") check(q and near(q.vol, 1, 0.01), "a taken body is heard in full")
        check(P.loudOf("run_one", 0) == 0.2 and near(P.loudOf("idle_two", 5), 0.1, 0.001) and P.loudOf("idle_two", 12) == 0 and P.loudOf("true_flee", 30) == 1 and P.loudOf("mv_leap", 2) == 1 and P.loudOf("idle_two", 12, true) == 1, "the copy a fifth as loud and silent from 10 tiles, the true form and taken bodies in full")
        check(r.vol <= 0.2, "and the copy's running sound is that quiet: " .. r.vol)
        local a, b = P.madLook(0, 0), P.madLook(1, 0) check(a.radius >= 14 and b.radius >= 6.4 and b.dark <= 0.55 and b.blur == 1, "M.A.D.: at least 3 tiles more to see, blurred rather than black")
        check(P.soundsOf("pv_choked") == nil and P.soundsOf("true_x") == nil and P.soundsOf("sprint_one")[1] == "Run" and P.soundsOf("act_eat")[1] == "Idle", "which sound for which animation")
        run(200) local left = 0 for _ in pairs(playing) do left = left + 1 end check(left == 0, "they end with the bodies: " .. left)
    end
    -- the void: with the true form only, a trail that closes behind it; the icons
    do
        local marks, taken, bad, smokes = 0, 0, 0, 0
        local before = { getCore = getCore, getTexture = getTexture, getTextManager = getTextManager, UIFont = UIFont, getMouseX = getMouseX, getMouseY = getMouseY, getWorldMarkers = getWorldMarkers }
        local ui = { drawTextureScaled = ISUIElement.drawTextureScaled, drawTextRight = ISUIElement.drawTextRight, addToUIManager = ISUIElement.addToUIManager, removeFromUIManager = ISUIElement.removeFromUIManager }
        local views = {} ISUIElement.addToUIManager = function(s) views[s] = true ui.addToUIManager(s) end ISUIElement.removeFromUIManager = function(s) views[s] = nil ui.removeFromUIManager(s) end
        local function draw() for v in pairs(views) do v:render() end end
        local function marker() local m = {} for _, k in ipairs({ "Alpha" }) do m["set" .. k] = function(_, v) if not (v >= 0 and v <= 1) then bad = bad + 1 end m[k] = v end end return m end
        getIsoMarkers = function() return { addIsoMarker = function(_, _, sq) if sq == nil then bad = bad + 1 end marks = marks + 1 return marker() end, removeIsoMarker = function() taken = taken + 1 end } end
        SM.getFloor = function() return {} end
        ISUIElement.drawTextureScaled = function(_, tex, x, y, w, h, a) smokes = smokes + 1 if not (a >= 0 and a <= 1) then bad = bad + 1 end end
        ISUIElement.drawTextureAllPoint = function(_, tex, x1, y1, x2, y2, x3, y3, x4, y4, r, g, b, a) smokes = smokes + 1 if not (a >= 0 and a <= 1) or x1 ~= x1 or y4 ~= y4 then bad = bad + 1 end end
        getTexture = function(n) return n end
        runFile("client/FMGThingsInTheDarkMimicProbeVoid.lua")
        fresh() run(60) check(P.voidPatches() == 0 and P.trueBody() == nil, "a copy brings no void")
        zed.getAlpha = function() return 1 end
        P.toServer("set", { form = "true" }) run(40) local n, dark = P.voidPatches()
        check(n >= 6 and n <= 14 and dark > 0.9, "its true form: black ground under it, " .. n .. " squares")
        check(zed:getHumanVisual().bandaged == false, "my bandages don't stick to its true form")
        P.toServer("set", { mode = "walk" }) local most = 0 for _ = 1, 150 do run(1) draw() most = math.max(most, (P.voidPatches())) end
        check(most > n and most < 60 and taken > 0, "it leaves a trail that closes: at most " .. most .. ", " .. taken .. " closed again")
        check(smokes == 0 and P.isTrue(zed), "the large flames are in its body (the blaze): nothing laid over the picture, " .. smokes)
        zed.getAlpha = function() return 0 end run(60) local _, hid = P.voidPatches() check(hid < 0.8, "I can't see it: its ground fades too")
        P.toServer("set", { kill = true }) run(320) local rn, ra = P.restPatches() check(P.voidPatches() == 0 and rn >= 6 and ra > 0.9 and bad == 0, "dead: its trail closes, a full shadow stays where it fell: " .. rn .. ", " .. ra)
        NOW = NOW + 80000 run(20) check((P.restPatches()) == rn, "still there after a minute and a half") NOW = NOW + 10000 run(100) local _, half = P.restPatches() check(half > 0.3 and half < 0.95, "then it fades: " .. half)
        NOW = NOW + 12000 run(100) check(P.restPatches() == 0 and marks == taken and bad == 0, "and is gone, every patch taken away: " .. marks .. " / " .. taken .. ", wrong " .. bad)
        -- the flames beside it have a setting
        fresh() zed.getAlpha = function() return 1 end P.toServer("set", { form = "true" }) local deep = zed.getZ zed.getZ = function() return -1 end run(60) check(P.voidPatches() == 0, "in a cellar no pictures on the ground (batch 30)") zed.getZ = deep
        fresh() zed.getAlpha = function() return 1 end P.toServer("set", { form = "true" }) run(60) SandboxVars.FMGThingsInTheDark.MimicFlames = false smokes = 0 run(3) draw() check(smokes == 0 and P.voidPatches() > 0 and P.isTrue(zed, P.CALM) and P.isTrueBody(zed) and P.trueBody() ~= nil, "the blaze off: the body without it, still a Mimic, its ground stays")
        P.liveLook = function() return true end run(3) check(P.isTrue(zed, P.CALM) and P.shownBodies(NOW)[1] ~= nil and P.shownBodies(NOW)[1].fire == false, "off with the Viewpoint add-on too: it is told") P.liveLook = nil
        SandboxVars.FMGThingsInTheDark.MimicFlames = nil run(3) check(P.isTrue(zed, P.BODY) and P.shownBodies(NOW)[1].fire == true, "on: its usual body again") P.toServer("remove", {}) run(300)
        -- on a wall: no shadow on the ground, back where it lands; the shreds go up with it (batch 36)
        do
            fresh() zed.getAlpha = function() return 1 end P.toServer("set", { form = "true" }) run(60)
            local bodiesOf, wall, high, ys = P.trueBodies, true, 1.5, {}
            P.trueBodies = function() local l = bodiesOf() for _, b in ipairs(l) do b[5], b[6] = high, wall end return l end
            local toY = isoToScreenY isoToScreenY = function(p, x, y, z) ys[#ys + 1] = z return toY and toY(p, x, y, z) or 0 end
            local _, d0 = P.voidPatches() run(5) local _, d1 = P.voidPatches() run(60) local left = P.voidPatches()
            check(d0 > 0.9 and d1 < d0 and d1 > 0.3 and left == 0, "on a wall its shadow on the ground fades, slowly: " .. d0 .. ", " .. d1 .. ", squares left " .. left)
            smokes = 0 draw() check(smokes == 0 and P.isTrue(zed, P.BODY), "the flames stay and go up with it: they are in its body")
            wall, high = false, 0 run(5) local _, u1 = P.voidPatches() run(60) local n2, u2 = P.voidPatches()
            check(u1 < 0.7 and n2 >= 6 and u2 > 0.9, "it spreads out again where it lands: " .. u1 .. ", " .. u2 .. ", " .. n2 .. " squares")
            P.trueBodies, isoToScreenY = bodiesOf, toY P.toServer("remove", {}) run(300)
        end
        -- Project Viewpoint's first and third person view: in its camera's place, the trail drawn here, no pool on a wall
        do
            local V, on, view = T.View3D, true, nil
            local function look(x, y, z, yaw, pitch) view = { mode = "FIRST_PERSON", fov = 90, eye = { x = x, y = y, z = z, yaw = yaw, pitch = pitch } } end
            getCore = function() return { getScreenWidth = function() return 1000 end, getScreenHeight = function() return 1080 end, getZoom = function() return 1 end } end
            look(0, 0, 0, 0, 0) NOW = NOW + 16
            Viewpoint = { Loot = { viewOn = function() return on end }, Addons = { viewState = function() return view end } }
            local x, y, tile = V.spot(10, 0, 0) check(near(x, 500) and near(y, 540) and near(tile, 54 * math.sqrt(2), 0.01), "straight ahead: the middle, sized by distance: " .. tostring(x) .. ", " .. tostring(y) .. ", " .. tostring(tile))
            check((V.spot(10, 2, 0)) > 500 and select(2, V.spot(10, 0, 1)) < 540 and V.spot(-10, 0, 0) == nil, "yaw 0 looks along x: y is to the right, higher is up, nothing behind the camera")
            look(0, 0, 0, 90, 0) NOW = NOW + 16 check((V.spot(-2, 10, 0)) > 500, "a quarter turn on: the other axis")
            on = false check((V.spot(3, 4, 0)) == 300, "its view off: the game's own place again") on = true
            view = nil NOW = NOW + 16 check(V.spot(1, 1, 0) == nil, "no camera yet: nothing is drawn")
            -- the real thing: a Mimic in its true form, seen from 6 tiles away
            local flats, tall, wrong, sky = 0, 0, 0, 0
            ISUIElement.drawTextureAllPoint = function(_, tex, x1, y1, x2, y2, x3, y3, x4, y4, r, g, b, a) if not tostring(tex):find("ground_", 1, true) then tall = tall + 1 return end flats = flats + 1 if not (a > 0 and a <= 1) then wrong = wrong + 1 end if math.min(y1, y2, y3, y4) < 0 then sky = sky + 1 end end
            ISUIElement.drawTextureScaled = function(_, tex, x, y, w, h, a) tall = tall + 1 if not (a >= 0 and a <= 1) or x ~= x or w <= 0 then wrong = wrong + 1 end end
            local across, open = P.viewAcross, true P.viewAcross = function() return open end
            local function face() local _, bx, by = P.trueBody() look(bx - 6, by, 0.65, 0, -5) return bx, by end
            fresh() zed.getAlpha = function() return 1 end P.toServer("set", { form = "true" }) view = nil run(60) face() run(20) NOW = NOW + 16 draw()
            check(tall > 0 and wrong == 0, "flames on it: " .. tall .. ", wrong " .. wrong)
            -- its face and limbs (VM1, 2027-01-01): the table against the clips, flames that hang on it
            do
                local F, plays = P.FACE, {}
                local function zedOf() return { dbgGetAnimTrackName = function(_, l, i) local p = plays[l * 10 + i + 1] return p and p[1] or "" end, dbgGetAnimTrackTime = function(_, l, i) return plays[l * 10 + i + 1][2] end,
                    dbgGetAnimTrackWeight = function(_, l, i) return plays[l * 10 + i + 1][3] end } end
                local far = 0
                local function gap(p, n, q) return math.sqrt((p[n + 1] - q[1]) ^ 2 + (p[n + 2] - q[2]) ^ 2 + ((p[n + 3] - q[3]) * 2.4494896) ^ 2) end
                for _, q in ipairs(F.PROOF) do
                    plays = { { q[1], q[2], 1 } }
                    local p = P.limbPoints(P.clipMix(zedOf()), 0, 0, 0, math.cos(0.7), math.sin(0.7))
                    far = math.max(far, gap(p, 3 + 3 * 5, q[3]), gap(p, 0, q[4]))
                end
                check(#F.PROOF == 8 and far < 0.06, "hand and head are where the clips put them, to " .. far .. " tiles")
                plays = { { F.PROOF[1][1], 0, 0.5 }, { F.PROOF[3][1], 0, 0.5 } } local m = P.clipMix(zedOf()) plays = { { F.PROOF[1][1], 0, 1 } } local a = P.clipMix(zedOf()) plays = { { F.PROOF[3][1], 0, 1 } } local b = P.clipMix(zedOf())
                check(math.abs(m[2] - (a[2] + b[2]) / 2) < 0.001, "two clips at once: in between")
                plays = { { "Bob_Idle", 0, 1 } } check(P.clipMix(zedOf()) == nil and P.clipMix(nil) == nil, "a clip it doesn't know: no places, the last ones stay")
                -- flames: on the body, tip behind it when it moves
                local p = {} for i = 1, 3 * (#F.ANCHORS + 1) do p[i] = 0 end for k = 0, #F.ANCHORS do p[3 + 3 * k] = 0.3 end
                local f, far2, tip = {}, 0, nil P.flameBorn(f, 2, NOW) f.limb = 5
                for i = 1, 60 do for k = 0, #F.ANCHORS do p[2 + 3 * k] = i * 0.08 end local x, y, h, _, ty = P.flameAt(f, 0.5, p, 1, 0, 16) far2 = math.max(far2, math.abs(y - i * 0.08), math.abs(h - 0.3) * 2.45) tip = y - ty end
                check(far2 < 0.3 and tip > 0.5 and tip <= P.FLAMES.FAR + 0.01, "a flame stays on the body that runs (" .. far2 .. "), its tip comes after: " .. tip .. " tiles")
                -- chaotic in every direction (VF1, 2027-01-02): left, right, up, sideways, downwards; each turns as it burns; never the same twice
                for k = 0, #F.ANCHORS do p[1 + 3 * k], p[2 + 3 * k] = (k % 2 == 0 and 1 or -1) * (k > 1 and 0.3 or 0), 0 end
                local ways, turned, limbs, same, last = {}, 0, {}, 0, nil
                for i = 1, 300 do
                    P.flameBorn(f, 3, NOW + i) limbs[f.limb] = true
                    local function at(u) f.x = nil local x, _, h, tx, _, th = P.flameAt(f, u, p, 1, 0, 16) return math.deg(math.atan2(tx - x, (th - h) * 2.4494896)) end
                    local a, b = at(0.5), at(1) local sort = math.floor((a + 180) / 45) ways[sort] = (ways[sort] or 0) + 1
                    if math.abs(a - b) > 10 then turned = turned + 1 end if last and math.abs(last - a) < 1 then same = same + 1 end last = a
                end
                local n, l = 0, 0 for _, c in pairs(ways) do if c > 5 then n = n + 1 end end for _ in pairs(limbs) do l = l + 1 end
                check(n >= 6 and turned > 200 and same < 30 and l == #F.ANCHORS + 1, "flames in " .. n .. " of 8 directions, " .. turned .. " of 300 turn while they burn, " .. same .. " like the one before, on " .. l .. " places")
                -- what the Viewpoint add-on asks
                local b = P.shownBodies(NOW) check(#b == 1 and math.abs(b[1].hh - b[1].h - 0.7) < 0.25 and b[1].pool > 0.9, "the add-on hears where it is and its head: " .. tostring(b[1] and b[1].hh - b[1].h))
                check(P.LIVE ~= nil and P.isTrueBody(zed) and P.liveLook == nil, "without the add-on it wears its usual skin")
                P.liveLook = function() return true end run(3) check(P.isTrue(zed, P.LIVE) and P.trueBody() ~= nil, "with it the living one, still a Mimic")
                tall = 0 NOW = NOW + 16 draw() check(tall == 0, "and no flames laid over it: " .. tall)
                SandboxVars.FMGThingsInTheDark.MimicFlames = false run(3) check(P.isTrue(zed, P.LIVE) and P.shownBodies(NOW)[1].fire == false, "the blaze off in Viewpoint: the living skin, the add-on leaves it out") SandboxVars.FMGThingsInTheDark.MimicFlames = nil
                P.liveLook = nil run(3) check(P.isTrue(zed), "switched off: the usual one again")
                -- in the dark the game takes it for unseen; Viewpoint draws it all the same (test VF9)
                P.liveLook = function() return true end local look = zed.getAlpha zed.getAlpha = function() return 0 end run(120) b = P.shownBodies(NOW)
                check(#b == 1 and b[1].seen == 1, "unseen for the game, in Viewpoint it still burns and shines: " .. tostring(b[1] and b[1].seen)) zed.getAlpha = look P.liveLook = nil run(3)
                local back = isClient isClient = function() return false end
                check(near(P.limbsNow({ points = { 1, 0, 0 }, before = { 0, 0, 0 }, pointsAt = 133, beforeAt = 100 }, 133)[1], 0) and near(P.limbsNow({ points = { 1, 0, 0 }, before = { 0, 0, 0 }, pointsAt = 133, beforeAt = 100 }, 149.5)[1], 0.5), "single player: it glides with Viewpoint between two steps")
                isClient = function() return true end check(P.limbsNow({ points = { 1, 0, 0 }, before = { 0, 0, 0 }, pointsAt = 133, beforeAt = 100 }, 133)[1] == 1, "on a server: where it is now") isClient = back
                run(2) face()
            end
            P.toServer("set", { mode = "walk" }) for _ = 1, 60 do run(1) face() end NOW = NOW + 16 flats = 0 draw()
            check(flats > 0 and sky == 0 and wrong == 0, "its trail lies on the ground: " .. flats .. " pictures, " .. sky .. " in the sky")
            open = false for _ = 1, 40 do NOW = NOW + 30 draw() end tall, flats = 0, 0 NOW = NOW + 30 draw() check(tall == 0 and flats == 0, "a wall in between: nothing shows through: " .. tall .. ", " .. flats)
            open = true for _ = 1, 40 do NOW = NOW + 30 draw() end tall = 0 NOW = NOW + 30 draw() check(tall > 0, "and back again")
            local cam, sides = V.now(), true for i = 0, 15 do local ox, oy = P.wispAt(i, 0.5, cam) if math.abs(ox * cam.rx + oy * cam.ry) < 0.45 then sides = false end end check(sides, "none of them over its face")
            SandboxVars.FMGThingsInTheDark.MimicFlames = false tall, flats = 0, 0 draw() check(tall == 0 and flats > 0, "flames off: the trail stays") SandboxVars.FMGThingsInTheDark.MimicFlames = nil
            tall, flats = 0, 0 P.smoke(view.eye.x + 4, view.eye.y, 0, 0) run(5) NOW = NOW + 100 draw() check(tall > 40 and flats > 0 and wrong == 0, "the thick smoke of a change, and its pool: " .. tall)
            on = false flats = 0 NOW = NOW + 16 draw() check(flats == 0, "back in the game's own view nothing is laid on the ground twice") on = true
            -- it dies with the Viewpoint add-on: shine and fire go out slowly, and its skin changes only when the shine is out (test VF13)
            P.liveLook = function() return true end run(3) local was, lows, early, steps = 1, 1, false, 0 check(P.isTrue(zed, P.LIVE) and P.shownBodies(NOW)[1].seen == 1, "alive: the living skin, its fire in full")
            P.toServer("set", { kill = true })
            for i = 1, 150 do
                run(1) local b = P.shownBodies(NOW)[1] local seen = b and b.seen or 0
                if seen > was + 0.001 or was - seen > 0.2 then early = true end if seen < was then steps = steps + 1 end was = seen
                if P.isTrue(zed, P.LIVE) then lows = seen elseif seen > 0.5 then early = true end
            end
            check(not early and steps > 5 and lows > 0.3 and lows < 0.6 and was == 0 and not P.isTrue(zed, P.LIVE), "it dies: the fire fades in " .. steps .. " steps, its skin changes when the shine is out (" .. lows .. ")")
            P.liveLook = nil
            P.viewAcross = across P.toServer("remove", {}) run(300) ISUIElement.drawTextureAllPoint = nil Viewpoint = nil
        end
        -- icons
        local colour = { getR = function() return 0.8 end, getG = function() return 0.2 end, getB = function() return 0.2 end } local mouse = 0
        getCore = function() return { getScreenWidth = function() return 1000 end, getScreenHeight = function() return 1080 end, getZoom = function() return 1 end, getOptionMoodleSize = function() return 2 end, getBadHighlitedColor = function() return colour end, getGoodHighlitedColor = function() return colour end } end
        getMouseX, getMouseY = function() return 900 end, function() return mouse end
        UIFont = UIFont or { Small = 1 } getTextManager = function() return { getFontHeight = function() return 16 end, MeasureStringX = function(_, _, s) return #s * 7 end } end
        local at, texts = {}, {} ISUIElement.drawTextureScaled = function(_, tex, x, y) at[tex] = { x, y } end ISUIElement.drawTextRight = function(_, s) texts[#texts + 1] = s end
        runFile("client/FMGThingsInTheDarkMimicProbeIcons.lua")
        run(250) P.xpOn = false P.toServer("fear", { on = false }) check(#P.iconsShown() == 0, "nothing wrong with me: no icons")
        fresh() run(80) local list = P.iconsShown() check(#list == 1 and list[1].id == "mad", "it is after me: the M.A.D. icon")
        P.xpOn, P.fearOn = true, true run(60) check(#P.iconsShown() == 3, "all three at once")
        P.iconTick() mouse = 120 + 58 + 5 draw()
        local m, d, f = at["media/ui/fmg_titd_mimicprobe/mad.png"], at["media/ui/fmg_titd_mimicprobe/death.png"], at["media/ui/fmg_titd_mimicprobe/fear.png"]
        check(m and d and f and m[2] == 120 and d[2] == 178 and f[2] == 236 and f[1] < 1000 - 10 - 48 - 9, "one column beside the game's own")
        check(texts[1] == "Fought off Death", "the text of the one under the mouse: " .. tostring(texts[1]))
        P.xpOn, P.fearOn = false, false P.toServer("remove", {}) run(250) check(#P.iconsShown() == 0, "and gone again")
        for _, k in ipairs({ "getCore", "getTexture", "getTextManager", "UIFont", "getMouseX", "getMouseY" }) do _G[k] = before[k] end
        for k, v in pairs(ui) do ISUIElement[k] = v end
    end
    -- test FL2: a setting changed in the game's own panel counts at once
    do
        local flames = false getSandboxOptions = function() return { getOptionByName = function(_, n) if n == "FMGThingsInTheDark.MimicFlames" then return { getValue = function() return flames end } end end } end
        check(T.cfg("MimicFlames") == false and T.cfg("GraceSeconds") == 30, "settings: the panel's value first, else the default") flames = true check(T.cfg("MimicFlames") == true, "changed: at once") getSandboxOptions = nil
        check(P.xpText() == "Double XP for your skills.", "the icon says what it gives: " .. P.xpText())
    end
    -- after the tests of 2026-12-27 (v0.5.28)
    do
        -- VD3: a player slower than it: one speed, one gait, one running sound
        fresh() run(5) P.toServer("set", { form = "true" }) run(3) P.toServer("set", { mode = "run" }) run(120) playing, everPlayed = {}, {}
        local swaps, last, lo, hi = 0, nil, 99, 0
        for i = 1, 400 do local by = zed.y run(1, 0, 0.098) local k = zed.vars.fmgTitDMimicAnim if last and k ~= last then swaps = swaps + 1 end last = k if i > 100 then lo, hi = math.min(lo, zed.y - by), math.max(hi, zed.y - by) end end
        check(swaps <= 3 and everPlayed.Run == 1, "I run ahead at 4.9: it changes its gait " .. swaps .. " times, starts the running sound " .. tostring(everPlayed.Run) .. " times")
        check(near(lo, 0.098) and near(hi, 0.098) and hi - lo < 0.02, "and keeps my speed: " .. lo .. " to " .. hi) check(me.y - zed.y < 2.6, "close behind: " .. me.y - zed.y)
        local a = zed.vars.fmgTitDMimicLegs run(10, 0, 0.098) local d = zed.vars.fmgTitDMimicLegs - a d = d - math.floor(d) local whole = 200 / T.MimicProbeClips.true_run.ms * 4.9 / 8
        check(math.abs(d - (whole - math.floor(whole))) < 0.08, "its steps are as slow as it is: " .. d .. " of a stride, " .. whole)
        everPlayed = {} for i = 1, 300 do run(1, 0, i % 20 < 10 and 0.08 or 0.02) end check((everPlayed.Run or 0) + (everPlayed.Idle or 0) <= 2, "stop and go: no sound begins again and again: " .. tostring(everPlayed.Run) .. " " .. tostring(everPlayed.Idle))
        -- CH7: god mode, invisible: it follows, no leap; switched on in the struggle: it lets go
        fresh() me.isGodMod = function() return true end P.toServer("set", { fight = true }) run(5) run(120, 0, -0.04) check(not P.isTrue(zed) and zed.vars.fmgTitDMimicAnim ~= "mv_copy_change", "god mode, up close: goes on copying")
        P.toServer("set", { form = "true" }) P.toServer("set", { mode = "pin" }) run(200) check(me.vars.fmgTitDPinned == nil and rawget(me, "blocked") ~= true and T.dist(me.x, me.y, zed.x, zed.y) < 2.2, "god mode, true form: follows, never leaps: " .. T.dist(me.x, me.y, zed.x, zed.y) .. " " .. zed.vars.fmgTitDMimicAnim .. " " .. tostring(me.blocked))
        me.isGodMod = function() return false end run(120) check(me.vars.fmgTitDPinned, "god mode off: it leaps") run(60) me.isInvisible = function() return true end run(3) check(P.pinState() and P.pinState().won, "invisible during the struggle: it lets go") P.toServer("remove", {}) run(5)
        -- its body can't be dragged away
        local dead, plain = { kind = "IsoDeadBody", getModData = function() return { fmgTitDMimicBody = true } end }, { kind = "IsoDeadBody", getModData = function() return {} end, getWornItems = function() return list({}) end }
        local worn = { kind = "IsoDeadBody", getModData = function() return {} end, getWornItems = function() return list({ { getItem = function() return { getType = function() return P.DEAD end } end } }) end }
        check(P.isMimicBody(dead) and P.isMimicBody(worn) and not P.isMimicBody(plain) and not P.isMimicBody(nil), "its body is known, others stay as they are")
        local grabbed, options = 0, {} ISGrabCorpseAction = { isValid = function() return true end, complete = function() return true end, PerformGrabCorpse = function() grabbed = grabbed + 1 end }
        local keep = ISWorldObjectContextMenu ISWorldObjectContextMenu = { addGrabCorpseSubmenuOption = function() grabbed = grabbed + 1 end } local gt, gp = getText, getPlayer getText = function(s) return s end getPlayer = function() return me end
        P.guardBody() P.guardBody()
        local menu = { addOption = function(_, n) options[#options + 1] = { n = n } return options[#options] end }
        check(ISGrabCorpseAction.isValid({ corpseBody = dead }) == false and ISGrabCorpseAction.complete({ corpseBody = dead }) == false and ISGrabCorpseAction.isValid({ corpseBody = plain }) == true, "grabbing: refused for its body only")
        me.findClosestCorpseOnGroundToPickup = function() return dead end ISGrabCorpseAction.PerformGrabCorpse() ISWorldObjectContextMenu.addGrabCorpseSubmenuOption(0, {}, menu, dead) check(grabbed == 0 and #options == 1 and options[1].notAvailable, "by key and by menu too")
        me.findClosestCorpseOnGroundToPickup = function() return plain end ISGrabCorpseAction.PerformGrabCorpse() ISWorldObjectContextMenu.addGrabCorpseSubmenuOption(0, {}, menu, plain) check(grabbed == 2, "an ordinary body as always")
        ISWorldObjectContextMenu, ISGrabCorpseAction, getText, getPlayer = keep, nil, gt, gp
        -- my voice from the copy
        fresh() run(5) everPlayed = {} local shout, heave = "VoiceMaleShoutHey", "VoiceMaleMeleeAttack"
        me.says[shout] = true run(20) check(everPlayed[shout] == nil, "a shout: not at once") run(10) check(everPlayed[shout] == 1, "half a second later from the copy") run(60) check(everPlayed[shout] == 1, "once") me.says[shout] = nil run(3) me.says[shout] = true run(30) check(everPlayed[shout] == 2, "the next one again") me.says = {}
        -- test VO1: a grunt with every blow, though mine is still fading out when the next one comes; hand to the mouth with a call
        local realRanged, bat = gun.isRanged, function() return false end gun.isRanged = bat me.str.Weapon = "2handed" me.says[heave] = true
        for i = 1, 5 do fire("OnWeaponSwingHitPoint", me, gun) run(50) end check(everPlayed[heave] == 5, "five blows, five grunts, got " .. tostring(everPlayed[heave]))
        gun.isRanged = realRanged me.str.Weapon = "handgun" fire("OnWeaponSwingHitPoint", me, gun) run(50) check(everPlayed[heave] == 5, "a shot: no grunt") me.says = {} check(heard("Idle") == 1, "its undertone goes on")
        check(P.gruntOf("heavy") == "MeleeAttackHeavy" and P.gruntOf("knife") == "MeleeStab" and P.gruntOf("barehand") == "MeleeShove" and P.gruntOf("barehand", false, true) == "MeleeStomp" and P.gruntOf("chainsaw") == nil, "each kind of blow its own grunt")
        run(60) me.says[shout] = true run(20) check(not string.find(zed.vars.fmgTitDMimicAnim, "^act_call"), "a call: the hand stays down at first") run(10) local one = zed.vars.fmgTitDMimicAnim check(string.find(one, "^act_call%d$"), "then goes to the mouth, got " .. one)
        run(20, 0, 0.03) check(string.find(zed.vars.fmgTitDMimicAnim, "^act_call%d_fwd$") or string.find(zed.vars.fmgTitDMimicAnim, "^act_call%d_back$"), "on walking legs too, got " .. zed.vars.fmgTitDMimicAnim) me.says = {} run(120) check(not string.find(zed.vars.fmgTitDMimicAnim, "^act_call"), "and down again")
        me.says[shout] = true run(30) check(string.find(zed.vars.fmgTitDMimicAnim, "^act_call%d$") and zed.vars.fmgTitDMimicAnim ~= one and zed.vars.fmgTitDMimicHands < 0.2, "the next call from its beginning") me.says = {} run(130)
        me.isSneaking = function() return true end me.says.VoiceMaleWhisperPsst = true run(30) check(string.find(zed.vars.fmgTitDMimicAnim, "^act_callsneak"), "a whisper: the crouched one, got " .. zed.vars.fmgTitDMimicAnim) me.says = {} me.isSneaking = function() return false end
        for _, k in ipairs({ "act_call1", "act_call2_run", "act_callsneak1_fwd", "strike1_two", "strike2_barehand" }) do check(T.MimicProbeClips[k], "an animation for " .. k) end check(math.abs(T.MimicProbeClips.act_call1.ms - P.CALL_MS) <= 1, "its length")
        P.toServer("set", { form = "true" }) run(5) everPlayed = {} me.says[shout] = true run(60) check(everPlayed[shout] == nil, "its true form doesn't have my voice")
        -- zombies keep away from the fight
        local function zombie(dx, dy) local z = body({ kind = "IsoZombie", x = me.x + dx, y = me.y + dy, useless = false }) function z:getX() return self.x end function z:getY() return self.y end function z:getZ() return 0 end function z:isDead() return false end function z:getPersistentOutfitID() return 999 end
            z.data = {} function z:getModData() return self.data end function z:setUseless(v) self.useless = v end function z:isUseless() return self.useless end function z:getOnlineID() return -1 end function z:getEmitter() return { stopAll = function() end } end
            function z:pathToLocationF() end -- refused by the game for one that is switched off (test ZO1)
            function z:getPathFindBehavior2() return { pathToLocationF = function(_, x, y) z.goal = { x, y } end } end function z:setVariable(k, v) if k == "bPathfind" then self.path = v end end
            function z:changeState(s) if s == "pathfind" and rawget(self, "path") then self.go = self.goal end end function z:getCurrentActionContextStateName() return "idle" end listed[z] = true function z:faceThisObject(o) self.faces = o end return z end
        fresh() run(300) local a, b, c = zombie(4, 0), zombie(0, 11), zombie(20, 0) local lazy = zombie(3, 3) lazy.useless = true run(60)
        check(P.fightSpot() ~= nil, "a copy 8 tiles away counts, no fight needed (test ZO1)")
        check(a.useless and b.useless and not c.useless and P.crowdHeld() == 2, "a fight: the near ones are held, " .. P.crowdHeld()) check(a.go and T.dist(a.go[1], a.go[2], me.x, me.y) > 10.4 and T.dist(a.go[1], a.go[2], zed.x, zed.y) > 10.4, "and sent 10 tiles away from me and from the Mimic")
        local m = zombie(zed.x - me.x, zed.y - me.y - 5) m.x, m.y = zed.x, zed.y - 5 run(60) check(m.useless and m.go and T.dist(m.go[1], m.go[2], zed.x, zed.y) > 10.4, "one behind the Mimic, 13 tiles from me: sent away too") listed[m] = nil check(rawget(lazy, "go") == nil, "another mod's still ones are left alone")
        a.x, a.y, a.go = a.go[1], a.go[2], nil run(130) check(rawget(a, "faces") == me and a.useless, "out there it turns to me and waits") run(500) check(a.go and T.dist(a.go[1], a.go[2], me.x, me.y) > 10.4 and T.dist(a.go[1], a.go[2], a.x, a.y) < 5, "and shuffles about")
        local cfg = SandboxVars.FMGThingsInTheDark cfg.MimicKeepAway = false run(30) check(not a.useless and P.crowdHeld() == 0, "sandbox: they attack as always, at once") cfg.MimicKeepAway = nil run(30) check(a.useless, "and keep away again")
        P.toServer("remove", {}) run(150) check(a.useless, "for 4 s after it") run(120) check(not a.useless and not b.useless and lazy.useless, "then they are free") for _, z in ipairs({ a, b, c, lazy }) do listed[z] = nil end
        do fresh() run(5) local it, cfg = zed, SandboxVars.FMGThingsInTheDark cfg.Mimics = false run(120) check(not listed[it], "sandbox: Mimics off, it is gone") P.toServer("spawn", { x = 50.5, y = 52.5 }) run(20) check(zed == it, "and none can be made") cfg.Mimics = nil run(120) check(zed == it, "on again: none by itself") end
        -- Fear of Reflections
        -- M.A.D. holds the panic up (owner, 2026-12-27)
        fresh() local PANIC = CharacterStat.PANIC me.stats[PANIC] = 0 me.y = 80.5 run(30) check(me.stats:get(PANIC) == 0, "27 tiles off: no panic") me.y = 60.5 run(3) check(me.stats:get(PANIC) == 100, "M.A.D.: full panic at once")
        for _ = 1, 40 do me.stats[PANIC] = 60 run(14) check(me.stats:get(PANIC) == 100, "and it can't fall") end P.toServer("remove", {}) run(200) me.stats[PANIC] = 60 run(100) check(me.stats:get(PANIC) == 60, "M.A.D. over: it falls as always")
        fresh() me.isGodMod = function() return true end me.stats[PANIC] = 0 run(30) check(me.stats:get(PANIC) == 0, "god mode: no panic") P.toServer("remove", {}) run(200)
        fresh() run(5) P.toServer("remove", {}) run(200) me.stats[PANIC] = 0 cell:getGridSquare(50, 58, 0):AddTileObject(IsoObject.new(cell, nil, "mirror")) me.x, me.y, me.fx, me.fy = 50.5, 60.5, 0, -1
        run(30) check(me.stats:get(PANIC) == 0, "a mirror without the fear: nothing") P.toServer("fear", { on = true }) run(30) check(me.stats:get(PANIC) == 100 and P.fearOn, "with it: full panic, and the icon")
        me.fy = 1 run(20) me.stats[PANIC] = 0 run(30) check(me.stats:get(PANIC) == 0, "my back to it: nothing") me.fy = -1 me.isGodMod = function() return true end run(30) check(me.stats:get(PANIC) == 0, "god mode: nothing") me.isGodMod = function() return false end run(30) check(me.stats:get(PANIC) == 100, "and again")
        me.stats[PANIC] = 0 HOURS = HOURS + 121 run(300) check(me.stats:get(PANIC) == 0 and P.fearOn == false, "over after 5 days") reset()
    end
    check(P.smokeAt(-600) == 0 and P.smokeAt(-100) == 1 and P.smokeAt(500) == 1 and P.smokeAt(1500) == 0, "smoke: thick from before the change until after it")
    check(P.struggleHue(5) == 0 and P.struggleHue(45) == 50 and P.struggleHue(100) == 120, "red when losing, yellow at the start, green at the end")
    WeaponCategory = { SMALL_BLADE = "blade" }
    do      -- how hard the struggle is (owner, 2026-12-27)
        local fall, push = P.struggleRates(2, 2, 5) check(fall == P.PIN_FALL and push == P.PIN_RIGHT, "Normal, Strength 5, 2nd time: as it was")
        local last = 0 for _, c in ipairs({ { 1, 1, 10 }, { 1, 1, 5 }, { 1, 2, 5 }, { 1, 3, 5 }, { 2, 3, 5 }, { 3, 3, 5 }, { 3, 3, 0 } }) do local a, b = P.struggleRates(c[1], c[2], c[3]) check(a / b > last, "harder each time: " .. a / b .. " keys a second hold it") last = a / b end
        local function wins(s, n, str, keys) local a, b = P.struggleRates(s, n, str) return (b * keys - a) * P.PIN_MAX_MS / 1000 >= 55 end
        check(not wins(2, 3, 0, 10), "Normal, Strength 0: the third can't be won, not even at 10 keys a second") check(wins(2, 1, 0, 3.7) and wins(2, 2, 0, 3.7), "the first two can")
        check(wins(2, 3, 5, 3.7) and wins(2, 3, 3, 4.6), "nor is it hopeless with more Strength")
        check(wins(1, 1, 0, 3.7) and wins(1, 2, 0, 3.7) and wins(1, 3, 0, 3.7), "Easy, Strength 0: all three can be won")
        check(wins(3, 1, 0, 3.7) and not wins(3, 2, 0, 6.5) and not wins(3, 3, 0, 10), "Hard, Strength 0: only the first")
        -- how long it takes at the owner's own 3.7 keys a second (test ST2): clearly longer from setting to setting and from struggle to struggle
        local function secs(s, n, str) local a, b = P.struggleRates(s, n, str or 5) local net = b * 3.7 - a return net > 0 and 55 / net or 99 end
        for s = 1, 3 do for n = 1, 2 do check(secs(s, n + 1) > secs(s, n) * 1.35, "struggle " .. n + 1 .. " takes longer: " .. secs(s, n + 1) .. " after " .. secs(s, n)) end end
        for n = 1, 3 do for s = 1, 2 do check(secs(s + 1, n) > secs(s, n) * 1.35, "setting " .. s + 1 .. " takes longer: " .. secs(s + 1, n) .. " after " .. secs(s, n)) end end
        local a, b = P.struggleRates(3, 3, 10) check(55 / (b * 4.5 - a) < 15, "Hard, third, Strength 10: won at 4.5 keys a second, " .. 55 / (b * 4.5 - a)) local a, b = P.struggleRates(9, 7, 40) local c, d = P.struggleRates(3, 3, 10) check(a == c and b == d, "nothing beyond the ends")
    end
    local jump = 0
    local function anim() return zed.vars.fmgTitDMimicAnim end
    local function tapKeys(on)
        keys, mouse = false, {}
        if on and drawn.key0_label then keys = true elseif on and drawn.key1_label then mouse[0] = true elseif on and drawn.key2_label then mouse[1] = true end
    end
    local function untilAnim(what, ticks) for i = 1, ticks do run(1) if string.find(tostring(anim()), what) then return i end end return nil end
    -- the struggle itself, from the first frame of the hold; true when it is over
    local function struggle(tapEvery)
        jump = 0
        for i = 1, 1100 do
            drawn = {} if shown then shown:render() local n = 0 for k in pairs(drawn) do if string.find(k, "^fill") then n = n + 1 end end if n ~= 24 and n ~= 0 then check(false, "the ring changes length: " .. n) end end
            if i == 2 then check(drawn.ring and drawn.ring.x == 335 and drawn.ring.w == 330 and (drawn.key0_label or drawn.key1_label or drawn.key2_label or {}).y == 699 and drawn.fill5 and drawn.fill5.r > 0.7 and drawn.fill5.g > 0.5 and drawn.fill23.r < 0.1, "ring and button on screen, yellow") end
            if i == 20 then check(heard("Choke") == 1 and heard("Idle") == 0 and heard("Leap") == 1, "leap and choking sounds: " .. heard("Choke") .. heard("Idle") .. heard("Leap")) end
            tapKeys(tapEvery and i % tapEvery == 0)
            run(1)
            if not string.find(anim(), "^mv_choke") and not string.find(anim(), "^mv_weapon2h") then break end
        end
        run(1) check(shown == nil, "the struggle screen is gone")
    end
    local whenHeld = nil
    local function pinMe(tapEvery)
        P.toServer("set", { mode = "pin" })
        check(untilAnim("^mv_leap", 300) ~= nil, "leaps") check(me.vars.fmgTitDPinned == nil, "I still stand during the leap")
        check(untilAnim("^mv_land_", 40) ~= nil and me.vars.fmgTitDPinAnim ~= nil, "lands: I go down, " .. tostring(me.vars.fmgTitDPinAnim))
        check(untilAnim("^mv_choke_", 40) ~= nil or string.find(anim(), "^mv_weapon2h"), "holds me: " .. anim())
        check(ISWorldObjectContextMenu.disableWorldMenu == true, "no right-click menu while pinned")
        check(me.blocked and me.vars.fmgTitDPinned and T.dist(me.x, me.y, zed.x, zed.y) < 0.35, "pinned: I lie down, can't move, it is on me")
        local h, v = anim(), me.vars.fmgTitDPinAnim
        check(T.MimicProbeClips[h] and T.MimicProbeClips[v], "both have a clip: " .. h .. ", " .. tostring(v))
        if whenHeld then whenHeld() whenHeld = nil end
        logs = {} struggle(tapEvery) return h, v
    end
    local function freed(ticks)
        for _ = 1, ticks do local bx, by = zed.x, zed.y run(1) jump = math.max(jump, T.dist(bx, by, zed.x, zed.y)) if not me.blocked then break end end
        check(not ISWorldObjectContextMenu.disableWorldMenu and not me.blocked and me.vars.fmgTitDPinned == nil and me.vars.fmgTitDPinAnim == nil, "and I can move again")
    end
    -- every name the two can ask for exists
    do
        local gone = {}
        for _, g in ipairs({ "2h", "1hblunt", "1hblade", "bare" }) do for _, h in ipairs({ "lefthand", "righthand", "bothhands" }) do
            for _, k in pairs(P.moves(g, h)) do if (T.MimicProbeClips[k] or {}).kind ~= "move" then gone[#gone + 1] = k end end
        end end
        check(#gone == 0, "all 12 holds have all 8 moves" .. (gone[1] and ", missing " .. gone[1] or ""))
    end
    -- a kick: 3 tiles off, on its knees, a copy again (owner, 2026-12-26)
    fresh() run(5) local h, v = pinMe(8) check(said("struggle WON"), "6 right keys a second win") check(v == "pv_1hblunt_vs_" .. string.match(h, "_(%a+)$"), "one-handed: my moves fit its hand, " .. v)
    check(heard("Kicked") == 1, "the kick is heard")
    check(string.find(anim(), "^mv_thrownoff_choke") and string.find(me.vars.fmgTitDPinAnim, "^pv_kickoff_1hblunt"), "thrown off by my kick")
    local seen = {} for _ = 1, 230 do local bx, by = zed.x, zed.y run(1) jump = math.max(jump, T.dist(bx, by, zed.x, zed.y)) seen[anim()] = true if seen["idle_handgun"] then break end end
    check(jump > 0.02 and jump < 0.45, "it flies, no jump: " .. jump)
    check(near(T.dist(me.x, me.y, zed.x, zed.y), 5), "5 tiles away: " .. T.dist(me.x, me.y, zed.x, zed.y))
    check(seen.mv_windup and seen.mv_changeback and seen.mv_copy_changeback and not seen.true_idle, "kneels, changes back")
    check(anim() == "idle_handgun" and not P.isTrue(zed) and zed.hand == gun and not me.blocked, "and copies me again, got " .. anim())
    check(everPlayed.ChangeBack == 1, "changing back is heard") run(160) check(heard("Idle") == 1 and heard("Choke") == 0 and heard("ChangeBack") == 0, "the copy has the Mimic's idle sound")
    fresh() run(5) whenHeld = function() for x = 40, 60 do solid[K(x, 58, 0)] = true end end pinMe(8) run(100)
    check(T.dist(me.x, me.y, zed.x, zed.y) < 2.7, "a wall behind it: it stops there, " .. T.dist(me.x, me.y, zed.x, zed.y))
    for x = 40, 60 do solid[K(x, 58, 0)] = nil end
    -- the whole fight from melee range, three kicks, then it runs off
    fresh() P.toServer("set", { fight = true }) run(5) zed.y = 56 run(3) for x = 40, 60 do solid[K(x, 40, 0)] = x ~= 50 or nil end
    for kick = 1, 3 do
        me.moving = false
        if kick == 1 then for _ = 1, 100 do run(1, 0, -0.04) if anim() == "mv_copy_change" then break end end else
            for _ = 1, 100 do run(1, 0, -0.04) if anim() == "mv_copy_change" then break end end end
        check(anim() == "mv_copy_change" and rawget(zed, "hand") == nil and not P.isTrue(zed), "kick " .. kick .. ": I come close, it doubles over, hands empty, got " .. anim())
        check(clouds[#clouds] == P.moveMs("mv_copy_change"), "thick smoke, ready for the moment it changes") check(untilAnim("^mv_change$", 60) ~= nil and P.isTrue(zed), "unfolds in its true form") check(untilAnim("^mv_leap", 90) ~= nil, "and leaps")
        check(untilAnim("^mv_[cw]", 60) ~= nil, "holds me") struggle(8) check(said(kick .. " of 3"), "kick " .. kick .. " counted")
        if kick < 3 then check(untilAnim("^idle_handgun", 230) ~= nil, "copies again") freed(60) end
    end
    P.xpOn = false local least = 0
    seen = {} for i = 1, 1000 do
        if listed[zed] then least = T.dist(me.x, me.y, zed.x, zed.y) end
        run(1) seen[anim()] = true
        if i == 90 then check(zed.collidable == false, "on the run: the game's collision is off, so no zombie lunge over fences") end
        -- hit on the run: the game holds it for a moment, then it runs on (test CH6)
        if i == 100 then zed.state = "hitreaction" elseif i == 115 then zed.state = nil elseif i == 125 then check(listed[zed] == nil or anim() == "true_flee", "hit on the run: it runs on, got " .. tostring(anim())) end
        if not listed[zed] then break end
    end
    check(seen.true_flee and not seen.mv_changeback, "the third time it runs") check(not listed[zed] and said("it got away") and said("out of your sight"), "and is gone once I don't see it") check(least >= 29.5, "not before it is 30 tiles away: " .. least) check(P.xpOn == false, "no Fought off Death for that")
    for x = 40, 60 do solid[K(x, 40, 0)] = nil end run(200) freed(1)
    -- its own way over fences (owner, 2026-12-27): it comes at me from y = 60 to 50.5, the fence between the rows 55 and 54
    for _, kind in ipairs({ "low", "tall" }) do
        local move = "mv_fence" .. kind
        local function row() for x = 30, 70 do
            if kind == "low" then fences[K(x, 55, 0) .. ">" .. K(x, 54, 0)] = "low" fences[K(x, 54, 0) .. ">" .. K(x, 55, 0)] = "low"
            else tall[K(x, 55, 0)] = "cN" walls[K(x, 55, 0) .. ">" .. K(x, 54, 0)] = true walls[K(x, 54, 0) .. ">" .. K(x, 55, 0)] = true end
        end end
        local function over(ticks, wrong)
            local s = { most = 0, n = 0 }
            for i = 1, ticks do
                local by = zed.y run(1) if not listed[zed] then break end
                s.most = math.max(s.most, math.abs(zed.y - by))
                if anim() == move then s.n = s.n + 1 s.from = s.from or by s.to = zed.y s.at = s.at or zed.vars["fmgTitDMv_fence" .. kind] s.off = zed.collidable == false
                elseif s.n > 0 then s.after = anim() break end
            end
            return s
        end
        fresh() row() me.y, zed.y = 48.5, 62.5 P.toServer("set", { form = "true" }) run(3) P.toServer("set", { mode = "run" })
        local s = over(300) local take = P.JUMP[kind] and -T.MimicProbeTravel[kind][1]
        check(s.n > 0 and s.off and s.to < 54.6 and s.to > 54.3, kind .. " fence, at a run: over it, lands at " .. tostring(s.to))
        check(s.from and s.from <= 55 + take + 0.01 and s.from > 55 + take - 0.35, kind .. " fence: takes off from " .. tostring(s.from) .. ", made for " .. 55 + take)
        check(math.abs(s.n * 20 - P.moveMs(move)) < 150, kind .. " fence: the whole move, " .. s.n * 20 .. " of " .. P.moveMs(move) .. " ms") check(s.after == "true_run", "and runs on, got " .. tostring(s.after)) check(s.most < 0.35, kind .. " fence: no jump in between, " .. s.most)
        run(100) check(zed.y < 51, kind .. " fence: reaches me, " .. zed.y)
        -- standing right at it: starts inside the move
        fresh() row() me.y, zed.y = 50.5, 55.5 P.toServer("set", { form = "true" }) run(3) P.toServer("set", { mode = "run" }) s = over(100)
        check(s.n > 0 and s.at > 0.05 and s.to < 54.6 and s.most < 0.35, kind .. " fence, from right before it: begins " .. tostring(s.at) .. " into the move, " .. s.most)
        -- hit on the fence: it still gets down on the other side
        fresh() row() me.y, zed.y = 48.5, 62.5 P.toServer("set", { form = "true" }) run(3) P.toServer("set", { mode = "run" })
        for _ = 1, 300 do run(1) if anim() == move then break end end run(8) zed.state = "hitreaction" run(20) zed.state = nil run(120) check(anim() == "mv_stand" and zed.y < 51, kind .. " fence: hit on it, comes down all the same, " .. zed.y .. " " .. anim())
        -- its flight: the only hiding place lies behind the fence
        fresh() row() me.x, me.y, me.fx, me.fy = 50.5, 62.5, 0, -1 zed.y = 58.5 for x = 30, 70 do if x % 6 ~= 0 then solid[K(x, 51, 0)] = true end end
        local state, told = nil, P.onClient P.onClient = function(c, a) if c == "state" then state = a end return told(c, a) end
        P.toServer("set", { form = "true" }) run(3) P.onClient = function(c, a) if c ~= "state" or a.mode == "flee" then return told(c, a) end end local flees = {} for k, v in pairs(state) do flees[k] = v end flees.mode = "flee" logs = {} P.onClient("state", flees) s = over(300) check(s.n > 0 and s.to < 54.6, kind .. " fence: flees over it, " .. tostring(s.to)) run(300) check(said("out of your sight"), "and out of my sight") P.onClient = told
        fences, tall, walls, solid = {}, {}, {}, {}
    end
    -- other weapons
    fresh() me.off = gun run(5) h, v = pinMe(16) check(string.find(h, "^mv_weapon2h_") and v == "pv_2h_hold" and said("struggle WON"), "two hands: my weapon across, 3 keys a second win") run(200)
    fresh() me.hand = nil run(5) h, v = pinMe(8) check(string.find(v, "^pv_bare_vs_"), "empty hands: " .. v) run(200)
    fresh() me.hand = setmetatable({ getScriptItem = function() return { containsWeaponCategory = function(_, c) return c == "blade" end } end }, { __index = gun }) run(5) h, v = pinMe(8) check(string.find(v, "^pv_1hblade_vs_"), "a knife: " .. v) run(200)

    -- losing: the weapon falls, the head, the ending, my body, and what gets up from it (owner, 2026-12-26)
    local floor, bodies, woken = {}, {}, nil
    local gunId = 77
    function gun:getID() return gunId end function gun:getCondition() return 5 end function gun:getCurrentAmmoCount() return rawget(self, "ammo") or 0 end function gun:setCurrentAmmoCount(n) self.ammo = n end
    function gun:isRoundChambered() return false end function gun:isTwoHandWeapon() return false end
    function SM:AddWorldInventoryItem(i) local o = { getItem = function() return i end, getSquare = function() return self end, removeFromWorld = function() end, removeFromSquare = function() end } floor[o] = K(self.x, self.y, 0) return i end
    function SM:getWorldObjects() local r = {} for o, k in pairs(floor) do if k == K(self.x, self.y, 0) then r[#r + 1] = o end end return list(r) end
    function SM:transmitRemoveItemFromSquare(o) floor[o] = nil end
    function SM:getDeadBodys() local r = {} for b in pairs(bodies) do if K(math.floor(b.x), math.floor(b.y), 0) == K(self.x, self.y, 0) then r[#r + 1] = b end end return list(r) end
    local died = 0
    local function lose(god)
        fresh()
        local late = false me.isGodMod = function() return god and late end          -- switched on once the struggle is lost: before that it would let go
        function me:isDead() return self.dead == true end
        me.inv.getItemById = function(_, id) if id == gunId then return gun end end
        me.inv:AddItem(gun)
        local add = me.inv.AddItem
        me.inv.AddItem = function(b, i) if i == "Base." .. P.HEAD then i = { t = P.HEAD, getType = function() return P.HEAD end, getFullType = function() return i end, getContainer = function() return b end, getBodyLocation = function() return "zeddmg" end, getVisual = function() return { setTextureChoice = function(_, n) headWorn = n end } end } end return add(b, i) end
        function me:removeWornItem() end          -- as in the game: nothing, in a place that holds several things (test CH7)
        visual.getSkinTextureIndex = function() return 2 end
        function me:die()
            self.dead = true died = died + 1
            local b = { x = self.x, y = self.y, data = {} } for k, x in pairs(self.data) do b.data[k] = x end
            function b:getModData() return self.data end
            function b:reanimateNow() bodies[b] = nil addZombiesInOutfit(math.floor(b.x), math.floor(b.y)) woken = zed zed.state = "onground" zed.data = b.data function zed:getModData() return self.data end zed.inv.getItemById = function() return nil end end
            bodies[b] = true
        end
        run(5) pinMe(nil) late = true check(said("struggle LOST"), "no keys lose") check(string.find(anim(), "^mv_lose_choke") and string.find(me.vars.fmgTitDPinAnim, "^pv_lose_"), "the grip opens")
        check(untilAnim("^mv_ending", 60) ~= nil and me.vars.fmgTitDPinAnim == "pv_ending", "it opens my mouth")
        check(P.isTrue(zed) and preloaded and string.find(preloaded, P.THIN), "still its own body, the thin one is loaded")
        check(untilAnim("^mv_ending_in$", 90) ~= nil and me.vars.fmgTitDPinAnim == "pv_ending", "its second part, mine goes on") run(1) check(P.isTrue(zed, P.THIN) and rawget(zed, "hand") == nil, "on its thin body") logs = {} run(5) check(not said("lost its body") and not said("true form"), "which stays on")
        check(rawget(me, "hand") == nil and #me.inv.items == 1 and me.inv.items[1].t == P.HEAD and headWorn == 2, "my weapon is gone from my hands, the head is on, skin " .. tostring(headWorn))
        local n = 0 for _ in pairs(floor) do n = n + 1 end check(n == 1, "the weapon lies on the floor, once")
        local hid = { n = 0, early = 0 } zed.setAlphaAndTarget = function(_, _, a) hid.n, hid.last = hid.n + 1, a end run(70) hid.early = hid.n
        check(died == 0 and me.blocked, "not dead yet halfway") run(136) local flat = T.View3D.on T.View3D.on = function() return true end run(3) check(P.isTrue(zed, P.NONE) and P.trueBody() == nil and P.isTrueBody(zed), "and in Viewpoint, which draws hidden bodies, there is nothing of it to see (test VF14)") T.View3D.on = flat run(1) check(headWorn ~= false and died == 0, "the ending is over, the head still on") check(hid.last == 0 and hid.n > 40 and hid.early == 0, "what is left of its thin body is hidden till I die (test HS36), " .. hid.n)
        run(6) check(headWorn == false and died == 0 and me.vars.fmgTitDPinAnim == "pv_ending", "my own head is back before I die, still in the same pose") run(40)
        check(headWorn == false and #me.inv.items == 0, "the head is off again") check(not me.blocked and me.vars.fmgTitDPinned == nil, "the scene is over")
        local left = 0 for _ in pairs(listed) do left = left + 1 end check(left == 0, "the Mimic is gone")
    end
    playing = {}
    lose(true) check(died == 0 and said("god mode is on"), "god mode: I live") floor = {}
    check(heard("Lose") == 1, "the losing sound") run(200) check(heard("Lose") == 0, "I live: it ends by itself")
    fire("OnGameStart") playing = {}
    lose(false) check(died == 1 and me.dead, "I die, once") pinMe = nil
    run(1500) check(heard("Lose") == 1, "half a minute on the death screen: still going, once") ISPostDeathUI:onRespawn() run(60) check(heard("Lose") == 0, "gone when I start a new character")
    local ghost = me run(300) check(P.afraid("P1"), "the next one fears reflections") P.toServer("fear", { on = false }) check(woken == nil, "nobody near: my body lies still")
    -- a new character comes along
    local hits, shoved, hp = 0, nil, 100
    local function newMe(x, y)
        local kept = P.savedProbe().husks fresh() P.savedProbe().husks = kept P.toServer("remove", {}) me.x, me.y = x, y
        function me:isDead() return false end me.isGodMod = function() return false end
        me.getBodyDamage = function() return { DamageFromWeapon = function() hits = hits + 1 end, AddDamage = function(_, part, n) hits = hits + 100 hp = hp - n * (({ [6] = 0.35, [7] = 0.4, [13] = 0.2, [14] = 0.2 })[part] or 0.3) end, calculateOverallHealth = function() end, getOverallBodyHealth = function() return hp end } end
        me.isFallOnFront = function() return false end
        function me:setVariable(k, val) self.vars[k] = val if k == "BumpFall" then shoved = NOW self.floored = true end end
        function me:isOnFloor() return rawget(self, "floored") == true end function me:isBumpFall() return false end function me:getCurrentActionContextStateName() return "idle" end
    end
    newMe(50.5, ghost.y - 11) run(300) check(woken == nil, "11 tiles away: still nothing")
    me.y = ghost.y - 9.5 run(60) check(woken ~= nil and said("the body gets up"), "9.5 tiles away: it gets up")
    zed = woken run(60) check(rawget(zed, "vars").fmgTitDMimicAnim == nil, "the game lets it get up by itself") zed.state = nil
    run(100) check(said("it takes the Pistol") and zed.hand ~= nil, "takes its weapon first") local n = 0 for _ in pairs(floor) do n = n + 1 end check(n == 0, "off the floor")
    run(600) check(T.dist(me.x, me.y, zed.x, zed.y) < 1.4, "runs up to me: " .. T.dist(me.x, me.y, zed.x, zed.y)) check(me.floored and hits >= 100, "an empty gun: shoves me down and stomps, " .. hits)
    -- as in the game: "on the floor" only from 0.4 to 1 s after a shove, then getting up until 3 s (test HCH9)
    do local always, name = me.isOnFloor, me.getCurrentActionContextStateName hits = 0
        me.isOnFloor = function() return shoved ~= nil and NOW - shoved > 400 and NOW - shoved < 1000 end
        me.getCurrentActionContextStateName = function() local t = shoved and NOW - shoved or 9999 return t < 1000 and "bumped" or t < 3000 and "getup" or "idle" end
        -- and the fall takes me 1.25 tiles backwards, away from it (measured in the hosted run of 2026-12-30)
        local fell, far, worst, stood, began = shoved, 2, 0, 0, false          -- counted from its next shove on
        for _ = 1, 900 do
            if shoved and shoved ~= fell then if not began then began, logs, hp, hits = true, {}, 100, 0 end fell, far = shoved, 0 local l = math.max(0.01, T.dist(me.x, me.y, zed.x, zed.y)) me.fx, me.fy = (zed.x - me.x) / l, (zed.y - me.y) / l stood = math.max(stood, l < 0.6 and 1 or 0) end
            if fell and far < 1.25 then me.x, me.y, far = me.x - me.fx * 0.05, me.y - me.fy * 0.05, far + 0.05 end
            run(1)
        end
        local feet = 0 for _, l in ipairs(logs) do local d = string.match(tostring(l), "foot comes down ([%d.]+)") if d then feet, worst = feet + 1, math.max(worst, tonumber(d)) end end
        check(hits >= 200, "stomps before I am up again: " .. hits) check(feet >= 2 and worst <= 0.2, "its foot comes down on me: " .. feet .. " times, at most " .. worst .. " off")
        check(stood == 0, "it steps back before it shoves me again") check(math.abs(100 - hp - hits / 10) < 0.01, "a stomp takes 10 of my health: " .. hp .. " after " .. hits / 100)
        hits, shoved = 0, nil me.isOnFloor = function() return false end me.getCurrentActionContextStateName = function() return "idle" end run(200) hits = 0 run(300) check(hits == 0, "on my feet: only shoves, " .. hits)
        me.isOnFloor, me.getCurrentActionContextStateName = always, name end
    for _ = 1, 120 do if not string.find(anim(), "^attack") and not string.find(anim(), "^stomp") and not string.find(anim(), "^strike") then break end run(1) end          -- the blow it is at first
    me.floored = false me.x = me.x + 6 run(20) check(string.find(anim(), "^run_handgun"), "follows, got " .. anim()) run(100) check(T.dist(me.x, me.y, zed.x, zed.y) < 1.4, "and reaches me again")
    -- round a wall
    me.x, me.y = zed.x, zed.y - 6 local wy = math.floor(zed.y) - 3 for x = math.floor(zed.x) - 5, math.floor(zed.x) + 5 do solid[K(x, wy, 0)] = true end
    run(300) check(T.dist(me.x, me.y, zed.x, zed.y) < 1.4, "finds its way round a wall: " .. T.dist(me.x, me.y, zed.x, zed.y)) solid = {}
    -- into a house: a row of walls with one way in (owner, 2026-12-27)
    local doorAt, windowAt
    local realDoor, realWindow = SM.isDoorBlockedTo, SM.isWindowTo
    local function between(a, s, n) return a ~= nil and s.x == a.x and n.x == a.x and ((s.y == a.y and n.y == a.y2) or (s.y == a.y2 and n.y == a.y)) end
    function SM:isDoorBlockedTo(n) return between(doorAt, self, n) and not doorAt.open end function SM:getDoorTo(n) return between(doorAt, self, n) and doorAt or nil end
    function SM:isWindowTo(n) return between(windowAt, self, n) end function SM:getWindowTo(n) return between(windowAt, self, n) and windowAt or nil end
    IsoDoor = { getDoubleDoorIndex = function() return -1 end, getGarageDoorIndex = function() return -1 end, destroyDoubleDoor = function() return false end, destroyGarageDoor = function() return false end }
    local function thing(t) return body(setmetatable(t, nil)) end
    local function house()
        walls, solid, fences, tall = {}, {}, {}, {} me.floored = false
        me.x, me.y = math.floor(zed.x) + 0.5, math.floor(zed.y) - 5.5
        local y, x0 = math.floor(zed.y) - 2, math.floor(zed.x)
        for x = x0 - 40, x0 + 40 do walls[K(x, y, 0) .. ">" .. K(x, y - 1, 0)] = true walls[K(x, y - 1, 0) .. ">" .. K(x, y, 0)] = true end
        return x0 + 2, y
    end
    local function opening(x, y) walls[K(x, y, 0) .. ">" .. K(x, y - 1, 0)] = nil walls[K(x, y - 1, 0) .. ">" .. K(x, y, 0)] = nil end
    local function door(x, y, locked, id)
        opening(x, y)
        doorAt = thing({ x = x, y = y, y2 = y - 1, open = false, broken = false, health = 500, locked = locked, id = id or -1 })
        doorAt.isBarricaded = function() return false end doorAt.getKeyId = function(d) return d.id end doorAt.isLocked = function(d) return d.locked end doorAt.isLockedByKey = function() return false end doorAt.isLockedByPadlock = function() return false end
        doorAt.ToggleDoorSilent = function(d) d.open = true end doorAt.getSquare = function() return { RecalcAllWithNeighbours = function() end } end doorAt.getSoundPrefix = function() return "WoodDoor" end
        doorAt.getHealth = function(d) return d.health end doorAt.setHealth = function(d, h) d.health = h end doorAt.destroy = function(d) d.open, d.broken = true, true end
    end
    local function reaches(ticks) for i = 1, ticks do run(1) if T.dist(me.x, me.y, zed.x, zed.y) < 1.4 then return i * 0.02 end end return nil end
    local hx, hy = house() logs = {} run(100) check(zed.y >= hy, "a house without a way in: it stays outside")
    hx, hy = house() door(hx, hy, false) local took = reaches(500) check(took ~= nil and doorAt.open and not doorAt.broken, "opens an unlocked door and comes in, " .. tostring(took) .. " s")
    hx, hy = house() door(hx, hy, true, 5) logs = {} took = reaches(900) check(took ~= nil and took > 4 and doorAt.broken and said("a locked door"), "breaks a locked one in, " .. tostring(took) .. " s")
    hx, hy = house() door(hx, hy, true, 5) zed.inv.haveThisKeyId = function(_, id) return id == 5 and {} or nil end took = reaches(500) check(took ~= nil and not doorAt.broken, "with the key it just opens it") zed.inv.haveThisKeyId = function() return nil end
    doorAt = nil hx, hy = house() opening(hx, hy) windowAt = thing({ x = hx, y = hy, y2 = hy - 1 })
    windowAt.IsOpen = function() return false end windowAt.isSmashed = function(w) return w.broken == true end windowAt.isBarricaded = function(w) return (w.boards or 0) > 0 end windowAt.isInvincible = function() return false end windowAt.smashWindow = function(w) w.broken = true end
    windowAt.boards = 2 windowAt.getBarricadeOnSameSquare = function(w) local b b = { Damage = function() w.hits = (rawget(w, "hits") or 0) + 1 end, isDestroyed = function() return w.hits >= 3 end, getSquare = function() return { RemoveTileObject = function(_, o) if o == b then w.boards, w.hits = w.boards - 1, 0 end end } end } return b end windowAt.broken = false
    local vaulted = false for _ = 1, 700 do run(1) if string.find(anim(), "^vaultstart_") then vaulted = true end if T.dist(me.x, me.y, zed.x, zed.y) < 1.4 then break end end
    check(T.dist(me.x, me.y, zed.x, zed.y) < 1.4 and windowAt.broken and vaulted, "boards off, window in, climbs through")
    windowAt = nil hx, hy = house() opening(hx, hy) fences[K(hx, hy, 0) .. ">" .. K(hx, hy - 1, 0)] = "low" vaulted = false
    for _ = 1, 500 do run(1) if string.find(anim(), "^vaultrun_") then vaulted = true end if T.dist(me.x, me.y, zed.x, zed.y) < 1.4 then break end end check(vaulted and T.dist(me.x, me.y, zed.x, zed.y) < 1.4, "over a low fence")
    walls, solid, fences, doorAt = {}, {}, {}, nil
    -- it gives you half a second (owner, 2026-12-27)
    me.floored = false me.x, me.y = zed.x + 5, zed.y local since, first = nil, nil
    for _ = 1, 300 do run(1) if T.dist(me.x, me.y, zed.x, zed.y) <= 1.2 then since = since or NOW end if since and string.find(anim(), "^attack") then first = NOW - since break end end
    check(first and first >= 480, "half a second in reach before it strikes: " .. tostring(first)) run(80)
    -- batch 20: beside somebody who walks away it slid, standing and running by turns
    do
        local was, ammoWas = gun.isRanged, gun.ammo local flips, last, strikes, lo, hi, runs, hitsWas = 0, nil, 0, 9, 0, 0, hits
        me.floored = false run(100)
        local calm = 0 for i = 1, 500 do local bx, t0 = zed.x, NOW run(1, 0.044, 0) calm = NOW - t0 > 20 and 0 or calm + 1      -- a sound costs 70 ms here: not its fault, and with a shove (35 frames) in between it is back at its distance only after that
            me.floored = false local k = string.match(anim(), "^%a+") if last and k ~= last then flips = flips + 1 if k == "strike" then strikes = strikes + 1 end end last = k
            if i > 150 then if calm > 60 then lo, hi = math.min(lo, zed.x - bx), math.max(hi, zed.x - bx) end if k == "run" or k == "idle" then runs = runs + 1 end end end
        check(flips <= 14 and runs == 0, "I walk away: no stop and go, " .. flips .. " changes, " .. runs .. " frames of running or standing") check(strikes >= 3, "swings as it goes: " .. strikes)
        check(lo > 0.03 and hi < 0.07, "at my pace all the time: " .. lo .. " to " .. hi) check(T.dist(me.x, me.y, zed.x, zed.y) < 1.7, "at my side: " .. T.dist(me.x, me.y, zed.x, zed.y))
        for i = 1, 200 do run(1, 0.098, 0) end check(string.find(anim(), "^run_") or string.find(anim(), "^strike"), "I run: it runs, got " .. anim()) me.moving = false run(100)
        check(string.find(anim(), "^aim_") or string.find(anim(), "^attack") or string.find(anim(), "^stomp"), "I stop: a fighting stance, got " .. anim()) me.floored = false
    end
    zed.state = "hitreaction" run(20) zed.state = nil local calm = NOW for _ = 1, 100 do run(1) if string.find(anim(), "^attack") or string.find(anim(), "^stomp") then break end end check(NOW - calm >= 480, "and half a second after a blow: " .. NOW - calm)
    check(zed.silent and zed.silent > 100, "its zombie voice is cut all the time")
    -- hit with a weapon it flinches like a player (test TB1)
    me.x, me.y, me.floored = zed.x + 1, zed.y, false run(60) health = 2 zed.avoid = nil logs = {} fire("OnWeaponHitCharacter", me, zed, body({ kind = "HandWeapon", isRanged = function() return false end }), 0.7) run(2)
    check(zed.avoid and near(health, 1.3) and string.find(anim(), "^hurt[12]_"), "a blow from the front: " .. anim() .. ", health " .. health) run(60) check(string.find(anim(), "^hurt"), "the whole move") run(25) check(not string.find(anim(), "^hurt"), "then on again")
    zed.avoid = nil fire("OnWeaponHitCharacter", me, zed, gun, 5) check(rawget(zed, "avoid") == nil and health == 0.01, "the last blow is the game's own") health = 2
    -- its bag: the game empties it, everything comes back
    local soup = { getFullType = function() return "Base.TinnedSoup" end, getType = function() return "TinnedSoup" end, t = "TinnedSoup" }
    zed.data.fmgTitDHusk = zed.data.fmgTitDHusk or 77 P.savedProbe() do local z = zed listed[z] = nil run(60) z.inv:AddItem(soup) listed[z] = true run(60) for i = #z.inv.items, 1, -1 do z.inv.items[i] = nil end zed = z end
    logs = {} P.xpOn = false zed.dead = true fire("OnZombieDead", zed) check(zed.inv:contains(soup) and zed.inv:contains(gun), "dead: all it carried is on the body again")
    SM.isDoorBlockedTo, SM.isWindowTo = realDoor, realWindow check(said("dead for good, no reward") and zed.data.fmgTitDHusk == nil and P.xpOn ~= true, "anyone can kill it, no reward, it stays dead") listed[zed] = nil
    check(P.huskKilled[FMGThingsInTheDark.playerKey(me)] ~= nil and #P.takenBodies() == 0, "the add-on hears that my body was killed") P.huskKilled = {}
    run(100) woken = nil run(200) check(woken == nil, "and doesn't get up again")
    -- with a loaded gun
    local lay = addZombiesInOutfit
    addZombiesInOutfit = function(x, y) local l = lay(x, y) local z = zed z.getWornItems = function() return { setFromItemVisuals = function() end } end
        z.die = function(s) s.dead = true listed[s] = nil bodies[{ x = s.x, y = s.y, getModData = function() return s.data end, reanimateNow = function(b) bodies[b] = nil lay(math.floor(b.x), math.floor(b.y)) woken = zed zed.data = s.data end }] = true end
        z.getCurrentSquare = function(s) return cell:getGridSquare(math.floor(s.x), math.floor(s.y), 0) end return l end
    gun.ammo = 3 gunId = 78 me.x, me.y, me.hand, me.floored, hits = 50.5, 60.5, gun, false, 0
    P.toServer("husktest", { armed = true, x = me.x, y = me.y - 14 }) check(said("a body at"), "the menu's test body lies there")
    addZombiesInOutfit = lay me.y = me.y - 5 run(260) check(woken ~= nil and said("it takes the Pistol"), "and gets up when I come") zed = woken
    check(#P.takenBodies() == 1 and P.takenBodies()[1].of == FMGThingsInTheDark.playerKey(me) and P.takenBodies()[1].x ~= nil and P.takenUp()[P.takenBodies()[1].key].zed == zed, "the add-on hears whose body it is and where")
    -- I back away from it, aiming, about a tile a second (owner, 2026-12-30, test HCH9): at the edge of its reach it ran and aimed by turns, slid along and didn't shoot for 7 s
    do
        run(120) gun.ammo = 9 local l = math.max(0.01, T.dist(me.x, me.y, zed.x, zed.y)) local ux, uy = (me.x - zed.x) / l, (me.y - zed.y) / l
        me.x, me.y = zed.x + ux * 9.5, zed.y + uy * 9.5 me.floored = false
        local t0, first, slid, flips, was, shots, had = NOW, nil, 0, 0, nil, 0, gun.ammo
        for _ = 1, 500 do
            local bx, by = zed.x, zed.y run(1, ux * 0.02, uy * 0.02)
            local k = string.match(anim(), "^%a+") if k ~= "run" then slid = slid + T.dist(bx, by, zed.x, zed.y) end
            if (k == "run") ~= was then flips, was = flips + 1, k == "run" end
            if gun.ammo < had then shots, had = shots + had - gun.ammo, gun.ammo first = first or NOW - t0 end
        end
        check(first and first < 1500, "I back away: its first shot comes at once, after " .. tostring(first) .. " ms") check(shots >= 4, "and it goes on shooting: " .. shots .. " in 10 s")
        check(slid < 0.05, "it doesn't slide while it aims or shoots: " .. slid .. " tiles") check(flips <= 7, "no running and stopping by turns: " .. flips) me.moving = false gun.ammo = 3 P.toServer("huskpick", { key = P.takenBodies()[1].key }) run(60)
    end
    logs = {} local realRand = ZombRand ZombRand = function() return 0 end run(900)
    check(said("it hits P1 %(shot%)") and said("its gun is empty") and gun.ammo == 0, "shoots until its gun is empty") check(hits > 3 and me.floored, "then shoves and stomps")
    listed, bodies, floor = {}, {}, {} ZombRand = realRand run(60)
    fresh() run(5) P.toServer("set", { mode = "pin" }) for i = 1, 200 do run(1) if me.vars.fmgTitDPinned then break end end
    check(me.blocked, "pinned once more") P.toServer("remove", {}) check(not me.blocked and me.vars.fmgTitDPinned == nil, "removed while on me: I am free")

    -- double XP: the game's own multiplier, a read book kept
    Perks = { None = {}, MAX = {} }
    local wood, groups = { getParent = function() return Perks end, getId = function() return "Woodwork" end }, { getParent = function() return Perks.None end, getId = function() return "Crafting" end }
    PerkFactory = { PerkList = list({ groups, wood }) }
    addXpMultiplier = function(p, perk, m, low, high) p.mult[perk] = m p.low, p.high = low, high end
    local seen = 0
    FMG_RNGesus = { Registry = { xpMult = function() return 1.5 end }, Core = {} }
    FMG_RNGesus.Core.addXP = function(item, track, n) seen = n * FMG_RNGesus.Registry.xpMult(item, track) return "ok" end
    fire("OnServerStarted") fire("OnGameStart")
    fresh() P.toServer("xp", { on = true }) check(me.mult[wood] == 2 and me.mult[groups] == nil and me.low == 1 and me.high == 10, "double XP: x2 on every skill")
    check(FMG_RNGesus.Core.addXP({}, "melee", 10, me) == "ok" and seen == 30, "and on an FMG-RNGesus item: " .. seen)
    me.mult[wood] = 3 run(60) check(me.mult[wood] == 6 and me.low == 3 and me.high == 4, "a book read meanwhile counts double: " .. me.mult[wood])
    P.toServer("xp", { on = false }) check(me.mult[wood] == 3, "off: the book's own again: " .. me.mult[wood])
    FMG_RNGesus.Core.addXP({}, "melee", 10, me) check(seen == 15, "off for FMG-RNGesus too: " .. seen)
    me.mult[wood] = 0 P.toServer("xp", { on = true }) P.toServer("xp", { on = false }) check(me.mult[wood] == 0, "without a book: back to nothing")
    -- the settings (owner, 2026-12-26)
    local V = SandboxVars.FMGThingsInTheDark
    V.MimicSkillXp, V.MimicItemXp = 16, 3 me.mult[wood] = 0 P.toServer("xp", { on = true }) FMG_RNGesus.Core.addXP({}, "melee", 10, me)
    check(me.mult[wood] == 16 and seen == 45, "skills x16, FMG-RNGesus x3: " .. me.mult[wood] .. ", " .. seen)
    V.MimicSkillXp = 4 run(60) check(me.mult[wood] == 4, "changed while it runs: " .. me.mult[wood])
    P.toServer("xp", { on = false }) check(me.mult[wood] == 0, "and off again") V.MimicSkillXp, V.MimicItemXp = nil, nil
    FMG_RNGesus.Skills = { equipped = function() return { { lvl = 2 } } end }
    FMG_RNGesus.Core.isEligible = function() return true end FMG_RNGesus.Core.getData = function(i) return i end FMG_RNGesus.Core.xpForNextLevel = function(l) return l * 100 end
    -- the kill switches it on, for 5 days (test MP13)
    me.mult[wood] = 0 run(3) P.toServer("set", { kill = true }) check(me.mult[wood] == 2 and P.xpOn == true and said("Fought off Death: 2x XP"), "killing it doubles my XP: " .. me.mult[wood]) check(seen == 225, "and gives 75% of its level to the item in hand, not doubled: " .. seen / 1.5)
    run(200) HOURS = HOURS + 118 run(60) check(me.mult[wood] == 2, "still after 118 hours") HOURS = HOURS + 3 run(60) check(me.mult[wood] == 0 and P.xpOn == false, "over after 5 days: " .. me.mult[wood])
    fresh()
    FMG_RNGesus = nil
    P.toServer("bodyitem", {}) check(#me.inv.items == 1, "body item in my bag") run(60) check(#me.inv.items == 0 and said("took the Mimic's body item"), "taken away within a second")

    fresh() run(60) local first = zed
    me.x = me.x + 200 run(60) check(not listed[first], "200 tiles away: taken out")
    local plain = zed listed[plain] = true run(60) check(not listed[plain] and said("leftover plain zombie"), "a leftover plain zombie is removed")
    local taken = { getModData = function() return {} end, getEmitter = function() return { stopAll = function() end } end, kind = "IsoZombie", getPersistentOutfitID = function() return 0 end, isDead = function() return false end, getX = function() return 50 end, getY = function() return 52 end, getZ = function() return 0 end, isUseless = function() return true end }
    P.savedProbe().pids = { ["0"] = true, ["5"] = true } P.savedProbe().left["0"] = { x = 50, y = 52 }
    listed[taken] = true run(60) check(listed[taken], "a taken body (look number 0) stays (tests CH8 to CH10)") listed[taken] = nil
    local far = { kind = "IsoZombie", getZ = function() return 0 end, getPersistentOutfitID = function() return first.pid end, isDead = function() return false end, getX = function() return 250 end, getY = function() return 52 end, getModData = function() return {} end }
    P.savedProbe().left[tostring(first.pid)] = { x = 50, y = 52 } listed[far] = true run(60) check(listed[far], "an ordinary zombie 200 tiles off with the same look stays") listed[far] = nil
    me.x = me.x - 200 run(300) check(zed ~= first and listed[zed] and near(zed.x, first.x), "I am back, so is it")
    local count = 0 for _ in pairs(listed) do count = count + 1 end check(count == 1, "one of them: " .. count)
    P.toServer("remove", {}) run(300) check(not listed[zed], "removed from the menu: stays away")
    fresh()
    check(not said("mimic probe: error"), "no errors")
    P.toServer("remove", {}) check(not listed[zed], "removed from the menu")
    -- the copy runs at me while I don't see it (owner, 2026-12-27)
    local function runsAtMe()
        local was = me
        fresh() P.toServer("set", { fight = true }) run(5) me.fy = 1 run(10) check(near(zed.y, 52.5), "I turn my back: not at once") run(20)
        check(string.find(zed.vars.fmgTitDMimicAnim, "^sprint_handgun") and zed.y > 53, "then it sprints at me, got " .. zed.vars.fmgTitDMimicAnim .. " " .. zed.y)
        local a, t0 = zed.y, NOW run(10) check(math.abs((zed.y - a) / (NOW - t0) * 1000 - 6) < 0.3, "6 tiles a second: " .. (zed.y - a) / (NOW - t0) * 1000)
        me.fy = -1 run(3) local at = zed.y run(20) check(near(zed.y, at) and near(zed.fy, 1) and zed.vars.fmgTitDMimicAnim == "idle_handgun", "I look: it stops and copies again: " .. zed.vars.fmgTitDMimicAnim)
        run(20, 0.04, 0) check(near(zed.x, 51.3), "step for step: " .. zed.x)
        me.fy = 1 run(150) check(P.isTrue(zed) or string.find(zed.vars.fmgTitDMimicAnim, "change"), "not looking any more: it reaches me and changes, got " .. zed.vars.fmgTitDMimicAnim)
        P.toServer("remove", {}) run(5)
        fresh() P.toServer("set", { fight = true }) me.isGodMod = function() return true end me.fy = 1 run(300) check(not P.isTrue(zed) and T.dist(me.x, me.y, zed.x, zed.y) > 2.4 and T.dist(me.x, me.y, zed.x, zed.y) < 4, "god mode: comes after me, never leaps: " .. T.dist(me.x, me.y, zed.x, zed.y))
        P.toServer("remove", {}) run(5)
        fresh() P.toServer("set", { fight = true }) run(5) for _ = 1, 400 do run(1, 0, 0.05) if math.abs(me.y - zed.y) > 23 then break end end
        local far = me.y - zed.y run(150) check(far > 21.5 and me.y - zed.y < 18, "too far off to make out: it comes closer, " .. far .. " to " .. me.y - zed.y) P.toServer("remove", {}) run(5)
        fresh() P.toServer("set", { fight = true }) for x = 20, 80 do fences[K(x, 55, 0) .. ">" .. K(x, 56, 0)] = "low" end me.fy = 1 local over, seenAt = false, 0
        for _ = 1, 250 do run(1) if string.find(zed.vars.fmgTitDMimicAnim, "^vaultrun_handgun") then over = true end end
        check(over and (P.isTrue(zed) or zed.y > 57), "over a fence with a player's moves: " .. tostring(over) .. " " .. zed.y) P.toServer("remove", {}) run(5) fences = {}
        fresh() for x = 20, 80 do if x ~= 58 then solid[K(x, 56, 0)] = true end end P.toServer("set", { fight = true }) me.fy = 1 local moved = 0 for _ = 1, 400 do run(1) moved = math.max(moved, zed.x) end check(moved > 57.5 and (P.isTrue(zed) or string.find(zed.vars.fmgTitDMimicAnim, "change") or me.vars.fmgTitDPinned), "round a row of furniture: " .. moved .. " " .. zed.vars.fmgTitDMimicAnim)
        solid = {} P.toServer("remove", {}) run(5)
        -- a counter between us, close by (test BD1): round it, not standing there for good; the search is spread over frames (test CA5)
        for _, d in ipairs({ 1.8, 2.05 }) do
            fresh() for x = 46, 54 do solid[K(x, 56, 0)] = true end me.fy = 1 me.x, me.y = 50.5, 55.9 zed.x, zed.y = 50.5, 55.9 + d P.toServer("set", { mode = "pin" }) local leapt = false
            for _ = 1, 500 do run(1) if zed.vars.fmgTitDMimicAnim == "mv_leap" then leapt = true break end end check(leapt, "a counter between us, " .. d .. " tiles: it comes round it and leaps, at " .. zed.x .. "," .. zed.y) solid = {} P.toServer("remove", {}) run(5)
        end
        do
            local s, slices = P.search(cell, 50.5, 60.5, 50.5, 40.5, 0, {}), 0 for x = 30, 70 do solid[K(x, 50, 0)] = true end
            s = P.search(cell, 50.5, 60.5, 50.5, 40.5, 0, {}, 2000) while not s.step(P.SEEK.SLICE) do slices = slices + 1 end local way, whole = P.wayThrough(cell, 50.5, 60.5, 50.5, 40.5, 0, {}, 2000)
            check(slices > 5 and s.whole and whole and #way == #s.way and way[#way].x == s.way[#s.way].x, "the same way in slices as all at once: " .. slices .. ", " .. #way)
            local w, most, real, looked = {}, 0, P.canStep, 0 P.canStep = function(...) looked = looked + 1 return real(...) end
            for i = 1, 100 do looked = 0 P.seek(w, cell, 50.5, 60.5, 50.5, 40.5, 0, {}, 1000 + i * 20) most = math.max(most, looked) if w.way then break end end P.canStep = real check(w.way and w.whole and most <= 8 * 2 * P.SEEK.SLICE + 40, "never more than a slice in one frame: " .. most)
            -- running away: a shut room of 9 x 9 with me in it, then the open field (0.7.0 on the dedicated server: 66 to 83 ms at once)
            local real2 = P.canStep P.canStep = function(c, ax, ay, bx, by, ...) return bx >= 46 and bx < 55 and by >= 56 and by < 65 and real2(c, ax, ay, bx, by, ...) end
            local r, n = P.runFrom(cell, 50.5, 60.5, 0, { { x = 50.5, y = 61.5 } }, 50.5, 61.5, {}), 1 while not r.step(7) do n = n + 1 end
            local r2 = P.runFrom(cell, 50.5, 60.5, 0, { { x = 50.5, y = 61.5 } }, 50.5, 61.5, {}) r2.step()
            check(n > 5 and #r.way > 2 and #r.way == #r2.way and r.cornered == r2.cornered, "away in a shut room, the same in slices: " .. n .. ", " .. #r.way)
            local corner = P.runFrom(cell, 46.5, 56.5, 0, { { x = 54.5, y = 64.5 } }, 54.5, 64.5, {}) corner.step() check(corner.cornered == true and corner.way ~= nil, "in the far corner: cornered, and still an answer")
            P.canStep = real2 local w2, got = {}, false for i = 1, 60 do if P.seekAway(w2, cell, 50.5, 60.5, 0, { { x = 50.5, y = 61.5 } }, 50.5, 61.5, {}, 1000 + i * 20) then got = i break end end
            check(got and got > 3 and #w2.way > 5 and not w2.cornered, "in the open: a way after a few frames, " .. tostring(got))
            -- it walked on meanwhile: no way through the furniture back to where the search began
            w = {} for i = 1, 100 do P.seek(w, cell, 50.5, 60.5 - math.min(3, i * 0.12), 50.5, 40.5, 0, {}, 5000 + i * 20) if w.way then break end end check(w.way and P.freeWay(cell, 50.5, 57.5, w.way[1].x, w.way[1].y, 0), "the way begins where it is by then") solid = {}
        end
        -- a low panel in front of a house wall, on the same edge (test CA5): the wall counts; a porch's low wall alone is jumped
        do
            local function piece(...) local on = { ... } return { name = "mirror", getProperties = function() return { has = function(_, f) for _, o in ipairs(on) do if o == f then return true end end return false end } end } end
            local F, a, b = IsoFlagType, K(50, 56, 0), K(50, 55, 0) fences[a .. ">" .. b] = "low" fences[b .. ">" .. a] = "low" local sq = cell:getGridSquare(50, 56, 0) local objs = sq.objs
            sq.objs = { piece(F.HoppableN, F.WallN) } check(P.fence(cell, 50.5, 56.5, 50.5, 55.5, 0) == "low" and P.fence(cell, 50.5, 55.5, 50.5, 56.5, 0) == "low", "a low wall alone: jumped")
            sq.objs = { piece(F.WallN), piece(F.HoppableN, F.WallN) } walls[a .. ">" .. b] = true walls[b .. ">" .. a] = true
            check(P.fence(cell, 50.5, 56.5, 50.5, 55.5, 0) == nil and P.crossing(cell, 50, 55, 50, 56, 0) == "wall" and P.crossing(cell, 50, 56, 50, 55, 0) == "wall", "a panel on a house wall is a wall, from both sides")
            sq.objs = { piece(F.WallW), piece(F.HoppableN) } check(P.fence(cell, 50.5, 56.5, 50.5, 55.5, 0) == "low", "a wall on the other side of the square doesn't matter") sq.objs = objs fences, walls = {}, {}
            solid[K(51, 55, 0)] = true check(not P.canStep(cell, 50.5, 55.5, 51.5, 54.5, 0) and not P.canStep(cell, 51.5, 54.5, 50.5, 55.5, 0), "not slantwise past a counter's corner") solid = {} check(P.canStep(cell, 50.5, 55.5, 51.5, 54.5, 0), "slantwise in the open")
            -- in a counter with a house wall on one side: out on the free side, copy and true form
            for _, m in ipairs({ "copy", "pin" }) do
                fresh() solid[K(50, 54, 0)] = true for x = 45, 55 do walls[K(x, 54, 0) .. ">" .. K(x, 55, 0)] = true walls[K(x, 55, 0) .. ">" .. K(x, 54, 0)] = true end
                P.toServer("set", m == "pin" and { mode = "pin" } or { fight = true }) me.x, me.y, me.fy = 50.5, 57.5, -1 zed.x, zed.y = 50.5, 54.8 logs = {} local through, out = false, false
                for _ = 1, 60 do run(1) if not out and zed.y >= 55 then through = true end if cell:getGridSquare(math.floor(zed.x), math.floor(zed.y), 0):isFree(false) then out = true end end
                check(out and not through and said("steps out"), m .. " in a counter: it steps out on its own side, " .. zed.x .. "," .. zed.y) solid, walls = {}, {} P.toServer("remove", {}) run(5)
            end
        end
        -- a tall fence or a window between us: seen all the same (test RU2)
        fresh() P.toServer("set", { fight = true }) for x = 20, 80 do walls[K(x, 56, 0) .. ">" .. K(x, 55, 0)] = true walls[K(x, 55, 0) .. ">" .. K(x, 56, 0)] = true end
        SM.isCouldSee = function() return true end run(60) check(near(zed.y, 52.5) and zed.vars.fmgTitDMimicAnim == "idle_handgun", "I see it over a fence: it copies me, " .. zed.vars.fmgTitDMimicAnim) run(20, 0.04, 0) check(near(zed.x, 51.3), "step for step there too: " .. zed.x)
        SM.isCouldSee = function() return false end walls[K(54, 56, 0) .. ">" .. K(54, 55, 0)] = nil walls[K(54, 55, 0) .. ">" .. K(54, 56, 0)] = nil me.x, me.y = 51.5, 60.5 local ran = false
        for _ = 1, 200 do run(1) if string.find(zed.vars.fmgTitDMimicAnim, "^sprint_handgun") then ran = true end end
        check(ran and (zed.y > 56 or P.isTrue(zed)), "a house wall between: it sprints round it, " .. tostring(ran) .. " " .. zed.x .. " " .. zed.y) SM.isCouldSee = nil walls = {} P.toServer("remove", {}) run(5)
    end
    runsAtMe()
    -- the haunting, stages 0 and 1 (RM-25)
    local function haunting()
        local V, H = SandboxVars.FMGThingsInTheDark, P.HAUNT
        local realDoor, realOutside, realThings, realRand = SM.isDoorBlockedTo, rawget(SM, "isOutside"), instanceof, ZombRand
        local doors, home, told, bang, drops = {}, { id = 1 }, {}, 0, {}
        function SM:isOutside() return houses[K(self.x, self.y, 0)] == nil end
        function SM:isDoorBlockedTo(n) for _, d in ipairs(doors) do if not d.open and d.gone == nil and self.x == d.x and n.x == d.x and ((self.y == d.y and n.y == d.y - 1) or (self.y == d.y - 1 and n.y == d.y)) then return true end end return false end
        local realWall = SM.isWallTo
        function SM:isWallTo(n)     -- slantwise too, as the game does
            if self.x ~= n.x and self.y ~= n.y then return realWall(self, { x = self.x, y = n.y }) or realWall({ x = n.x, y = self.y }, n) end return realWall(self, n) end
        local realBoo, realClient = P.onHaunt, P.onClient
        P.onClient = function(c, a) told[#told + 1] = { c = c, a = a } return realClient(c, a) end
        local function count(c) local n = 0 for _, t in ipairs(told) do if t.c == c then n = n + 1 end end return n end
        -- a house 11 x 6 with me in it; its north wall is between y and y - 1
        local function opening(kind, x, clear)
            local sq = cell:getGridSquare(x, 58, 0)
            local d = { kind = kind, x = x, y = 58, name = "door", open = false, sq = sq }
            d.getSquare = function() return sq end d.isNorth = function() return true end d.IsOpen = function() return d.open end d.isBarricaded = function() return d.boards == true end
            d.isSmashed = function() return d.broken == true end d.isPermaLocked = function() return false end d.getObjectIndex = function() return d.gone and -1 or 0 end d.getHealth = function() return 500 end
            d.getSprite = function() return { getProperties = function() return { has = function(_, k) return k == "doorTrans" and clear == true end, get = function() end } end, getName = function() return "door" end } end
            d.forceStruggleEffects = function() bang = bang + 1 end
            table.insert(sq.objs, d) if kind == "IsoDoor" then doors[#doors + 1] = d end
            walls[K(x, 58, 0) .. ">" .. K(x, 57, 0)] = nil walls[K(x, 57, 0) .. ">" .. K(x, 58, 0)] = nil
            return d
        end
        local function house()
            fresh() P.toServer("remove", {}) doors, houses, walls, solid, fences, told, bang = {}, {}, {}, {}, {}, {}, 0
            P.savedProbe().haunt = nil
            for x = 45, 55 do
                for y = 58, 63 do houses[K(x, y, 0)] = home cell:getGridSquare(x, y, 0).objs = {} end
                walls[K(x, 58, 0) .. ">" .. K(x, 57, 0)] = true walls[K(x, 57, 0) .. ">" .. K(x, 58, 0)] = true
            end
            me.sent = {} me.transmitPlayerVoiceSound = function(_, n) me.sent[#me.sent + 1] = n end me.isAsleep = function() return me.sleeps == true end me.forceAwake = function() me.sleeps, me.woke = false, true end
            me.stats.add = function(s, k, v) s[k] = (s[k] or 0) + v end CharacterStat.FATIGUE = CharacterStat.FATIGUE or {}
            me.Say = function(_, t) me.line = t end
            run(3)
        end
        local function rec() return P.savedProbe().haunt and P.savedProbe().haunt.P1 or {} end
        -- the first door
        house() opening("IsoWindow", 49) opening("IsoDoor", 51, true) P.toServer("hauntmenu", { visit = 1 }) check(me.line and string.find(me.line, "without a window") and count("knock") == 0, "only a window and a glass door: it doesn't come")
        local glass = opening("IsoDoor", 52) local win everPlayed, lowPitch = {}, nil me.sleeps = true
        P.toServer("hauntmenu", { visit = 1 }) run(200)
        check(bang == 3 and me.woke and me.stats:get(CharacterStat.FATIGUE) > 0.05, "3 knocks, they wake me and tire me: " .. bang) check(glass.open == false and count("knock") == 1, "at the door you can't see through") check(lowPitch == P.LOW.PITCH and everPlayed.KnockLaugh == 1 and not everPlayed.VoiceMaleWhisperPsst and not everPlayed.VoiceMaleWhisperHey, "a deeper laugh, no whisper")
        for _ = 1, 2 do NOW = NOW + 16000 run(250) end check(bang == 9 and count("knock") == 3, "three times over: " .. bang) NOW = NOW + 30000 run(20) check(rec().stage == nil and said("nobody opened"), "I leave it shut: nothing happens")
        P.toServer("hauntmenu", { visit = 1 }) run(100) local n = #clouds glass.open = true run(3)
        check(rec().stage == 0 and P.hauntStage == 0 and #clouds == n + 1 and me.stats:get(CharacterStat.PANIC) == 100, "opened (nobody asks by whom): stage 0, smoke, panic") local ghosts, g = P.ghostCount() check(ghosts == 1, "something runs off") run(30) check(P.ghostCount() == 1 and T.dist(g.x, g.y, 52.5, 57.5) > 2 and g.y < 57.5, "away from the door: " .. g.x .. "," .. g.y) check(heard("Run") == 1, "heard running")
        for _ = 1, 400 do run(1) if g.endAt then break end end local away, puffs = T.dist(g.x, g.y, 52.5, 57.5), #clouds - n check(away > 27 and away <= 30.1 and puffs > 25, "on and on, up to 30 tiles, in a trail of smoke: " .. away .. ", " .. puffs .. " puffs")
        run(125) check(P.ghostCount() == 1 and g.strength > 0.4 and g.strength < 0.6, "there it fades: half gone after 2.5 s, " .. g.strength) run(300) check(P.ghostCount() == 0, "then its trail is gone: " .. P.ghostCount())
        P.ghostRun({ { x = 50.5, y = 50.5 }, { x = 50.5, y = 48.5 } }, 0, 50.5, 58.5) for x = 40, 60 do solid[K(x, 46, 0)] = true end for y = 46, 58 do solid[K(40, y, 0)], solid[K(60, y, 0)] = true, true end _, g = P.ghostCount()
        for _ = 1, 400 do run(1) if g.endAt then break end end check(g.endAt and g.y > 47 and g.len < 30, "walled in: it fades in a corner, " .. g.x .. "," .. g.y) run(500) check(P.ghostCount() == 0, "and is gone") solid = {}
        check(P.shareOf(1) == 1 and math.abs(1 - (1 - P.shareOf(0.4)) ^ 8 - 0.4) < 0.001, "eight pictures over each other: 40% solid together")
        check(#me.sent == 2 and me.sent[1] == "Cough" and not listed[zed], "I cough twice, and nobody is there: " .. #me.sent) check(P.STAGE_ICONS[P.hauntStage] ~= nil, "it has an icon")
        -- two days without a door: free again
        HOURS = HOURS + 47 run(60) check(rec().stage == 0, "47 hours: still") local realPlayers = T.players T.players = function() return {} end HOURS = HOURS + 30 run(60) T.players = realPlayers run(60)
        check(rec().stage == 0, "away from the game: doesn't count") HOURS = HOURS + 1.1 run(60) check(rec().stage == nil and P.hauntStage == -1, "48 hours in the game: free, stage " .. tostring(rec().stage) .. " / " .. P.hauntStage .. ", quiet " .. tostring(rec().quiet))
        -- the second door: solid ones first
        house() glass = opening("IsoDoor", 50, true) local door = opening("IsoDoor", 54) opening("IsoWindow", 49)
        me.fx, me.fy = 0.6, -0.8 P.toServer("hauntmenu", { stage = 0 }) everPlayed = {} P.toServer("hauntmenu", { visit = 2 }) run(20)
        check(zed and listed[zed] and near(zed.x, 54.5) and near(zed.y, 57.5), "it stands outside the door you can't see through: " .. zed.x .. "," .. zed.y)
        check(P.isTrue(zed) and zed.vars.fmgTitDMimicAnim == "mv_knockdoor" and near(zed.fy, 1), "in its true form, knocking, got " .. zed.vars.fmgTitDMimicAnim) check(P.nearMimic() == nil, "no M.A.D. from that")
        run(300) check(zed.vars.fmgTitDMimicAnim == "mv_stand" and heard("Idle") == 0, "waits without a sound") me.x = 54.5 me.fx, me.fy = 0, -1 check(P.nearMimic() == nil and P.madAt(P.nearMimic()) == 0, "the shut door gives nothing away")
        me.stats[CharacterStat.PANIC], me.stats[CharacterStat.STRESS] = 0, 0 local z = zed door.open = true run(10)
        check(rec().stage == 1 and me.stats:get(CharacterStat.PANIC) == 100 and me.stats:get(CharacterStat.STRESS) == 1, "opened and seen: stage 1, panic and stress in full")
        run(60) check(z.vars.fmgTitDMimicAnim == "mv_laugh" and everPlayed.Laugh == 1, "it laughs, got " .. z.vars.fmgTitDMimicAnim) check(P.nearMimic() ~= nil and P.madAt(P.nearMimic()) > 0.5, "M.A.D. now, it is close") local x0, y0, t0 = z.x, z.y, NOW for _ = 1, 400 do run(1) if z.vars.fmgTitDMimicAnim ~= "mv_laugh" then break end end check(NOW - t0 > 2800 and NOW - t0 < 4400, "the whole laugh: " .. NOW - t0) run(40) check(z.vars.fmgTitDMimicAnim == "true_flee" and T.dist(x0, y0, z.x, z.y) > 1, "and runs, got " .. z.vars.fmgTitDMimicAnim)
        me.fy = 1 local far = 0 for _ = 1, 900 do if listed[z] then far = T.dist(me.x, me.y, z.x, z.y) end run(1) if not listed[z] then break end end check(not listed[z] and far >= 29.5 and P.xpOn ~= true, "gone 30 tiles away, and that is no win: " .. far) check(rec().stage == 1, "stage 1 stays")
        check(rec().wake and rec().wake > HOURS and rec().wake - HOURS <= 24 and rec().wake % 24 == 15, "the mirrors begin the next night at 22:00") local s0, w0 = HOURS, rec().wake HOURS = w0 - 0.1 run(60) check(math.abs(rec().quiet - (w0 - 0.1 - s0)) < 0.1 and not P.mirrorsAwake(rec()), "the 2 days run from the start, the mirrors are quiet: " .. rec().quiet) HOURS = w0 + 0.1 check(P.mirrorsAwake(rec()), "22:06: they wail") HOURS = w0 + 5.9 check(P.mirrorsAwake(rec()), "03:54: still") HOURS = w0 + 6.1 check(not P.mirrorsAwake(rec()), "04:06: quiet") HOURS = s0 + 47.9 run(60) check(rec().stage == 1, "not quite 2 days") HOURS = s0 + 48.4 run(60) check(rec().stage == 0 and rec().quiet < 1, "2 days: back to stage 0") HOURS = HOURS + 48 run(60) check(rec().stage == nil, "2 more: free")
        -- shot at: aside, nothing more
        house() door = opening("IsoDoor", 50) P.toServer("hauntmenu", { stage = 0 }) P.toServer("hauntmenu", { visit = 2 }) run(20) z = zed door.open = true run(30) hit() fire("OnWeaponSwingHitPoint", me, gun) run(3)
        check(string.find(z.vars.fmgTitDMimicAnim, "^mv_dodge") , "a shot: it steps aside, got " .. z.vars.fmgTitDMimicAnim) run(45) check(z.vars.fmgTitDMimicAnim == "true_flee", "then runs, got " .. z.vars.fmgTitDMimicAnim)
        me.fy = 1 local stay = false for _ = 1, 60 do run(1) end check(listed[z], "still running") run(800) check(not listed[z] and not said("KILLED"), "not hurt")
        -- somebody sees it before the door is opened (test HA3)
        house() door = opening("IsoDoor", 50) P.toServer("hauntmenu", { stage = 0 }) P.toServer("hauntmenu", { visit = 2 }) run(60) z = zed check(rec().stage == 0, "behind the shut door: not seen") me.x, me.y, me.fx, me.fy = 46.5, 52.5, 0.6, 0.8 run(40)
        check(rec().stage == 1 and not door.open and said("seen by P1"), "seen from outside: that counts") run(60) check(z.vars.fmgTitDMimicAnim == "mv_laugh", "it laughs, got " .. z.vars.fmgTitDMimicAnim) me.fx, me.fy = 0, -1 run(1000) check(not listed[z], "and runs all the same")
        -- somebody else sees it, and hears the knocks (owner, 2026-12-27)
        house() door = opening("IsoDoor", 50) local p2 = body(player("P2", 48.5, 50.5)) for k, v in pairs(me) do if type(v) == "function" and rawget(p2, k) == nil then p2[k] = v end end p2.fx, p2.fy, p2.worn, p2.inv, p2.data, p2.str, p2.bool, p2.vars, p2.mult, p2.says = 0, 1, {}, bag(), {}, {}, {}, {}, {}, {}
        local near2 = T.players T.players = function() return { me, p2 } end
        P.toServer("hauntmenu", { stage = 0 }) told = {} P.toServer("hauntmenu", { visit = 2 }) run(20) check(count("knock") == 2 and told[1] ~= nil, "both of us hear the knocks: " .. count("knock")) z = zed
        local h = P.savedProbe().haunt P.onServer(p2, "lurknoticed", {}) run(3)
        check(rec().stage == 1 and h.P2 and h.P2.stage == 1 and h.P2.wake and not P.mirrorsAwake(h.P2), "the other one, who had none, sees it: stage 1, their mirrors next night") P.onServer(p2, "lurknoticed", {}) check(h.P2.stage == 1, "and no further") check(p2.stats:get(CharacterStat.PANIC) == 100 and p2.stats:get(CharacterStat.STRESS) == 1, "and panic for them")
        h.P2.stage, h.P2.quiet = 0, 5 P.onServer(p2, "lurknoticed", {}) check(h.P2.stage == 1 and h.P2.quiet == 0, "from stage 0 to 1, the 2 days begin") h.P2.stage = 0 p2.stats[CharacterStat.PANIC] = 0 P.onServer(p2, "xp", { on = true }) P.onServer(p2, "lurknoticed", {}) check(P.buffed("P2") and h.P2.stage == 0 and p2.stats:get(CharacterStat.PANIC) == 0, "Fought off Death: nothing happens to them") P.onServer(p2, "xp", { on = false }) h.P2.stage = nil p2.isGodMod = function() return true end P.onServer(p2, "lurknoticed", {}) check(h.P2.stage == nil, "god mode: nothing")
        p2.x = 110 told = {} P.toServer("remove", {}) P.toServer("hauntmenu", { stage = 0 }) P.toServer("hauntmenu", { visit = 1 }) run(20) check(count("knock") == 1, "too far off to hear them") h.P2 = nil T.players = near2
        check(P.whyDark() and string.find(me.line, "M.A.D."), "why is it dark: " .. tostring(me.line))
        -- I never look: it goes all the same; and somebody else's Mimic keeps this one away
        house() door = opening("IsoDoor", 50) me.fy = 1 P.toServer("hauntmenu", { stage = 0 }) P.toServer("hauntmenu", { visit = 2 }) run(20) z = zed me.stats[CharacterStat.STRESS] = 0 door.open = true run(180) check(listed[z] and z.vars.fmgTitDMimicAnim == "mv_stand", "my back to it: it waits")
        run(1100) check(not listed[z] and me.stats:get(CharacterStat.STRESS) == 0, "and is gone after its laugh")
        P.toServer("spawn", { x = 50.5, y = 52.5 }) door.open = false me.line = nil P.toServer("hauntmenu", { visit = 2 }) check(me.line and string.find(me.line, "out already"), "one is out already: not now") P.toServer("remove", {})
        P.toServer("hauntmenu", { visit = 2 }) run(20) z = zed run(200) NOW = NOW + 70000 run(20) check(not listed[z] and said("nobody opened"), "left shut: gone")
        -- nights
        house() win = opening("IsoDoor", 47) V = SandboxVars.FMGThingsInTheDark V.MimicStartDay, V.MimicNightChance = 5, 100 HOURS = 24 * 3 + 16 local h0 = HOURS run(60) check(rec().due == nil and rec().night == nil, "day 4: too early " .. tostring(me.line) .. tostring(rec().due) .. " " .. tostring(rec().night) .. " at " .. HOURS)
        P.toServer("hauntmenu", {}) check(string.find(me.line, "Day 4, 23:%d%d, no stage. Not again tonight") or string.find(me.line, "It starts on day 5"), "it says why: " .. me.line) HOURS = 24 * 4 + 14 P.toServer("hauntmenu", {}) check(string.find(me.line, "100%%, decided at 22:00"), "and when: " .. me.line)
        me.isGodMod = function() return true end P.toServer("hauntmenu", {}) check(string.find(me.line, "god mode"), "god mode: it says so (tests HA8, HA9)") me.isGodMod = function() return false end run(60) check(rec().night == nil, "day 5, 21:00: not yet") HOURS = 24 * 4 + 15.1 me.y = 70.5 run(60) check(rec().night == nil, "out in the open: not picked")
        me.y = 60.5 run(60) check(rec().due and rec().due < 24 * 4 + 21, "in the house: it comes tonight") HOURS = rec().due + 0.01 run(60) check(count("knock") == 1, "and knocks") win.open = true run(3) check(rec().stage == 0, "stage 0") win.open = false
        run(60) HOURS = 24 * 4 + 20.5 run(60) check(rec().due == nil, "once a night") V.MimicNightChance = 0 HOURS = 24 * 5 + 15.2 run(60) check(rec().due ~= nil, "at stage 0 it comes every night, whatever the chance")
        rec().stage = nil rec().night = nil rec().due = nil run(60) check(rec().due == nil, "chance 0: nobody new") V.MimicNightChance = 30 local picked = 0 local s2 = 11 ZombRand = function(n) s2 = s2 * 48271 % 2147483647 return s2 % n end      -- the pretend one above repeats too soon for counting
        for i = 1, 400 do rec().night = nil rec().due = nil rec().stage = nil P.hauntTick(NOW + i * 1000) if rec().due then picked = picked + 1 end end check(picked > 70 and picked < 170, "30%: " .. picked .. " of 400 nights")
        ZombRand = realRand V.Mimics = false rec().due = HOURS told = {} run(60) check(count("knock") == 0, "Mimics off: no visits") V.Mimics = nil V.MimicStartDay, V.MimicNightChance = nil, nil
        -- a house a player built: the game knows no building there
        house() win = opening("IsoDoor", 47) SM.isOutside = function(s) return s.y < 58 or s.y > 63 or s.x < 45 or s.x > 55 end houses = {} P.toServer("hauntmenu", { visit = 1 }) run(20) check(count("knock") == 1, "a house a player built counts too")
        P.toServer("hauntmenu", { stage = -1 }) run(10)
        SM.isWallTo = realWall SM.isDoorBlockedTo, SM.isOutside, P.onClient = realDoor, realOutside, realClient houses, walls, solid = {}, {}, {}
        for x = 45, 55 do cell:getGridSquare(x, 58, 0).objs = {} end
        fresh() P.toServer("remove", {})
    end
    haunting()
    end
    if PART == nil or PART == "doors" or PART == "roofs" then
    ISWorldObjectContextMenu, Keyboard = ISWorldObjectContextMenu or {}, Keyboard or { KEY_SPACE = 57 }
    isKeyDown, isMouseButtonDown = isKeyDown or function() return false end, isMouseButtonDown or function() return false end
    IsoDoor = { getDoubleDoorIndex = function() return -1 end, getGarageDoorIndex = function() return -1 end, destroyDoubleDoor = function() return false end, destroyGarageDoor = function() return false end }
    -- a locked door holds the Mimic up: 125 a blow, one a second (owner, 2026-12-27)
    local function beatsDoors()
        local realBlocked, realTo = SM.isDoorBlockedTo, rawget(SM, "getDoorTo")
        local d
        local function wall(locked, health)
            solid, fences, walls = {}, {}, {}
            for x = 10, 100 do if x ~= 51 then walls[K(x, 56, 0) .. ">" .. K(x, 55, 0)] = true walls[K(x, 55, 0) .. ">" .. K(x, 56, 0)] = true end end
            d = { kind = "IsoDoor", locked = locked, health = health, open = false, blows = {} }
            d.isBarricaded = function() return false end d.getKeyId = function() return -1 end d.isLocked = function(s) return s.locked end d.isLockedByKey = function() return false end
            d.ToggleDoorSilent = function(s) s.open = true end d.getSquare = function() return { RecalcAllWithNeighbours = function() end } end d.getSoundPrefix = function() return "WoodDoor" end
            d.getHealth = function(s) return s.health end d.setHealth = function(s, h) s.blows[#s.blows + 1] = { NOW, s.health - h } s.health = h end d.destroy = function(s) s.open, s.broken = true, true end
        end
        SM.isDoorBlockedTo = function(s, n) return d ~= nil and not d.open and s.x == 51 and n.x == 51 and ((s.y == 55 and n.y == 56) or (s.y == 56 and n.y == 55)) end
        SM.getDoorTo = function() return d end
        local function beaten(what, clip)
            local swung, voice = false, everPlayed.KnockLaugh or 0
            for _ = 1, 900 do run(1) if string.find(zed.vars.fmgTitDMimicAnim, clip) then swung = true end if d.open then break end end
            check(d.broken and #d.blows == math.ceil(d.health0 / 125), what .. ": broken in after " .. #d.blows .. " blows")
            local slow = true for i = 2, #d.blows do if d.blows[i][1] - d.blows[i - 1][1] < 930 or d.blows[i][1] - d.blows[i - 1][1] > 1200 then slow = false end end
            check(slow and #d.blows > 1 and d.blows[1][2] == 125, what .. ": one a second") check(swung, what .. ": it strikes at the door") check((everPlayed.KnockLaugh or 0) == voice, what .. ": no laugh with it")
        end
        everPlayed = everPlayed or {}
        -- a copy that had to break something is the copy again afterwards, and goes on after me (owner, 2026-12-28)
        local function backAgain(what)
            check(P.isTrue(zed) and P.mimicOut and true, what .. ": in its true form for it") local seen, x0 = {}, zed.y
            for _ = 1, 260 do run(1) seen[zed.vars.fmgTitDMimicAnim] = true if not P.isTrue(zed) and string.find(zed.vars.fmgTitDMimicAnim, "^sprint_") then break end end
            check(seen.mv_changeback and seen.mv_copy_changeback and not seen.mv_leap and not P.isTrue(zed), what .. ": a copy again") check(string.find(zed.vars.fmgTitDMimicAnim, "^sprint_") or string.find(zed.vars.fmgTitDMimicAnim, "^run_"), what .. ": and after me, " .. zed.vars.fmgTitDMimicAnim)
        end
        T.backAgain = backAgain
        fresh() wall(true, 500) d.health0 = 500 P.toServer("set", { fight = true }) me.fy = 1 beaten("the copy at a normal door", "^mv_headdoor") backAgain("the copy at a door") P.toServer("remove", {}) run(5)
        fresh() wall(true, 800) d.health0 = 800 P.toServer("set", { fight = true }) me.fy = 1 beaten("at a sturdy one", "^mv_headdoor") P.toServer("remove", {}) run(5)
        fresh() wall(false, 500) P.toServer("set", { fight = true }) me.fy = 1 run(120) check(d.open and not d.broken, "not locked: it just opens it") P.toServer("remove", {}) run(5)
        fresh() wall(true, 500) d.health0 = 500 P.toServer("set", { mode = "run" }) local C = T.MimicProbeClips local had = { C.mv_swipeboth, C.mv_strikehead } check(#had == 2 and C.mv_swipeleft and C.mv_swiperight, "its own blows are there") C.mv_swipeboth, C.mv_strikehead = nil, nil local real = { C.mv_headdoor_1_on, C.mv_headdoor_2_bang, C.mv_headdoor_3_off } check(#real == 3 and real[1].ms == 600 and real[2].ms == 1000 and real[2].loop, "the head at the door is in the game, in three parts") C.mv_headdoor_1_on = nil
        beaten("its true form without the new blows", "^mv_knockdoor") P.toServer("remove", {}) run(5)
        -- a door: its head, once a second, landing after half of it (owner, 2026-12-28)
        C.mv_swipeboth, C.mv_strikehead = had[1], had[2]
        local function blows(n) local order, last, late, off, there = {}, nil, {}, {}, {}
            for _ = 1, n do run(1) local k, m = zed.vars.fmgTitDMimicAnim, #d.blows if k ~= last and (string.find(k, "^mv_str") or string.find(k, "^mv_sw")) then order[#order + 1] = { k, NOW, math.abs(zed.y - 56) } end last = k if d.open then break end end
            return order, last end
        fresh() wall(true, 1500) P.toServer("set", { mode = "run" }) local order, last = blows(1200) local others, late = 0, {} for i, o in ipairs(order) do if o[1] ~= "mv_strikehead" then others = others + 1 end late[i] = d.blows[i] and d.blows[i][1] - o[2] or 0 end
        check(d.broken and #d.blows == 12 and #order >= 1 and others == 0, "its true form at a door: 12 blows, all with its head, got " .. #d.blows .. ", others " .. others)
        check(late[1] and late[1] >= 460 and late[1] <= 540, "it lands after half of it: " .. tostring(late[1])) check(last == "mv_strikehead", "the last one isn't cut off when the door goes") run(60) check(zed.y > 56, "then it comes through") P.toServer("remove", {}) run(5)
        -- every blow is shown from its beginning, the same one again as well (test BD2): its clock goes back to 0 each time
        fresh() wall(true, 800) P.toServer("set", { mode = "run" }) local starts, was, shown = 0, 1, {} for _ = 1, 900 do run(1) if zed.vars.fmgTitDMimicAnim == "mv_strikehead" then local f = zed.vars.fmgTitDMv_strikehead or 0 if f < was - 0.3 then starts = starts + 1 end was = f end if d.open then break end end
        check(#d.blows == 7 and starts >= 7, "7 blows, each shown from its beginning: " .. #d.blows .. ", " .. starts) P.toServer("remove", {}) run(5)
        -- boards on both sides (tests S24, S25): the game only counts their health down, they are up until somebody takes them away
        local sides, taken local function board() d.health0, sides, taken = 500, { 1000, 700 }, 0
        for i = 1, 2 do local b b = { Damage = function(_, n) sides[i] = sides[i] - n end, isDestroyed = function() return sides[i] <= 0 end, getSquare = function() return { RemoveTileObject = function(_, o) if o == b then sides[i] = nil taken = taken + 1 end end } end }
            d[i == 1 and "getBarricadeOnSameSquare" or "getBarricadeOnOppositeSquare"] = function() return sides[i] and b or nil end end
        d.isBarricaded = function() return sides[1] ~= nil or sides[2] ~= nil end end fresh() wall(true, 500) board()
        P.toServer("set", { fight = true }) me.fy = 1 beaten("a boarded door", "^mv_swipeboth") check(taken == 2, "both sides' boards are taken down: " .. taken) P.toServer("remove", {}) run(5)
        -- its true form at boards: a step back and both arms, then up to the door and its head (owner, 2026-12-28); no room behind it: its head
        for _, room in ipairs({ true, false }) do
            fresh() wall(true, 500) board() if not room then for x = 50, 52 do for y = 54, 54 do solid[K(x, y, 0)] = true end end end
            P.toServer("set", { mode = "run" }) run(3)
            local seen, near, headAt, jump, px, py = {}, 9, nil, 0, zed.x, zed.y for _ = 1, 1500 do run(1) local k = zed.vars.fmgTitDMimicAnim jump = math.max(jump, T.dist(px, py, zed.x, zed.y)) px, py = zed.x, zed.y seen[k] = (seen[k] or 0) + 1 if k == "mv_swipeboth" then near = math.min(near, 56 - zed.y) end if k == "mv_strikehead" and not headAt then headAt = { sides[1] == nil and sides[2] == nil, 56 - zed.y } end if d.open then break end end
            check(d.broken and taken == 2, "boards, " .. (room and "room" or "no room") .. " behind it: it gets through, " .. taken)
            if room then check(seen.mv_swipeboth and near > 1.15 and near < 1.3, "both arms, 1.2 tiles from the boards: " .. near) check(headAt and headAt[1] and near and headAt[2] < 0.7, "its head only once the boards are gone, back at the door: " .. tostring(headAt and headAt[2])) check(jump < 0.25, "it walks there and back, no jumps: " .. jump)
            else check(seen.mv_swipeboth == nil and headAt ~= nil, "no both arms without room: its head") end
            run(60) check(zed.y > 56, "then it comes in") P.toServer("remove", {}) run(5)
        end
        fresh() wall(false, 500) d.isBarricaded = function() return true end walls[K(58, 56, 0) .. ">" .. K(58, 55, 0)] = nil walls[K(58, 55, 0) .. ">" .. K(58, 56, 0)] = nil local node = nil
        local w = P.wayThrough(cell, 51.5, 60.5, 51.5, 50.5, 0, { door = true }) for _, q in ipairs(w) do if q.cross then node = q end end check(node == nil, "boards cost more than a way round 7 tiles off") P.toServer("remove", {}) run(5)
        -- the head at a door in three parts (test BD2): on, bang after bang, off; its place never changes meanwhile
        C.mv_headdoor_1_on = real[1] or { ms = 600, kind = "full", var = "fmgTitDMv_headdoor_1_on" } C.mv_headdoor_2_bang = real[2] or { ms = 1000, kind = "full", loop = true, var = "fmgTitDMv_headdoor_2_bang" } C.mv_headdoor_3_off = real[3] or { ms = 333, kind = "full", var = "fmgTitDMv_headdoor_3_off" }
        local function heads(n, during) local list, prev, px, py, moved = {}, nil, nil, nil, 0 for i = 1, n do run(1) local k = zed.vars.fmgTitDMimicAnim if k ~= prev then list[#list + 1] = k end prev = k
            if string.find(k, "headdoor") then if px then moved = math.max(moved, T.dist(px, py, zed.x, zed.y)) end px, py = zed.x, zed.y elseif px then break end if during then during(i, k) end end
            local s = "" for _, k in ipairs(list) do if string.find(k, "headdoor") then s = s .. string.sub(k, 13, 13) else s = s .. "." end end return s, moved end
        fresh() wall(true, 1500) P.toServer("set", { mode = "run" }) local s, moved = heads(1500)
        check(string.find(s, "^%.+123%.?$") and moved < 0.001, "hands on, bangs without a break, lets go: " .. s .. " " .. moved) check(d.broken and #d.blows == 12, "12 blows: " .. #d.blows)
        local even = true for i = 2, #d.blows do local g = d.blows[i][1] - d.blows[i - 1][1] if g < 930 or g > 1050 then even = false end end check(even, "one a second") run(60) check(zed.y > 56, "then it comes through") P.toServer("remove", {}) run(5)
        fresh() wall(true, 5000) P.toServer("set", { mode = "run" }) local bangs = 0 s = heads(900, function(i, k) if k == "mv_headdoor_2_bang" then bangs = bangs + 1 end if bangs == 100 then for _, a in ipairs({ 54 }) do walls[K(a, 56, 0) .. ">" .. K(a, 55, 0)] = nil walls[K(a, 55, 0) .. ">" .. K(a, 56, 0)] = nil end end end)
        check(string.find(s, "23%.?$") and not d.open and said("another way"), "a gap opens beside it: it lets go for the other way, " .. s) run(150) check(zed.y > 56 and not d.open, "and takes it") P.toServer("remove", {}) run(5)
        C.mv_headdoor_1_on, C.mv_headdoor_2_bang, C.mv_headdoor_3_off = real[1], real[2], real[3]
        -- what it breaks to get to me (owner, 2026-12-28): right arm, left arm, both, and round again
        do
            d = nil local realInst, realFree, realThump = instanceof, SM.isFree, IsoThumpable
            IsoThumpable = { GetBreakFurnitureSound = function() return "BreakObject" end }
            IsoFlagType.solid, IsoFlagType.solidtrans = "solid", "solidtrans" SM.RecalcAllWithNeighbours = SM.RecalcAllWithNeighbours or function() end
            local blowsAt, gone = {}, {}
            local function thing(kind, x, y, more) local sq = cell:getGridSquare(x, y, 0) local o = { kind = kind, name = "mirror", sq = sq, dumped = false }
                local on = { solid = true, IsMoveAble = true } for k, v in pairs(more or {}) do if k == "flags" then on = v else o[k] = v end end
                o.getProperties = function() return { has = function(_, f) return on[f] == true end } end o.getSquare = function() return sq end o.getObjectIndex = function() return 1 end o.getContainer = function() return nil end o.getModData = function() return o.md or {} end
                o.getSprite = function() return { getName = function() return o.name end } end o.getSpriteName = function() return o.name end o.dumpContentsInSquare = function() o.dumped = true end o.isDoor = function() return false end o.isBlockAllTheSquare = function() return more and more.north == nil end o.isNorth = function() return o.north end
                o.getHealth = function() return o.hp end o.setHealth = function(_, h) o.hp = h end
                o.away = function() for i, q in ipairs(sq.objs) do if q == o then table.remove(sq.objs, i) break end end gone[#gone + 1] = o solid[K(x, y, 0)] = nil end o.destroy = function() o.away() if o.onGone then o.onGone() end end
                table.insert(sq.objs, o) if on.solid then solid[K(x, y, 0)] = true end return o end
            local realRemove = SM.transmitRemoveItemFromSquare SM.transmitRemoveItemFromSquare = function(s, o) if o.away then return o.away() end return realRemove(s, o) end
            local realBreach = P.breach P.breach = function(...) blowsAt[#blowsAt + 1] = NOW return realBreach(...) end
            local function clean() P.toServer("remove", {}) run(5) fresh() for x = 40, 62 do for y = 48, 66 do cell:getGridSquare(x, y, 0).objs = {} end end solid, walls, fences, blowsAt, gone = {}, {}, {}, {}, {} end
            local function cage(open) for x = 46, 55 do for _, y in ipairs({ 57, 64 }) do walls[K(x, y, 0) .. ">" .. K(x, y - 1, 0)] = true walls[K(x, y - 1, 0) .. ">" .. K(x, y, 0)] = true end end
                for y = 57, 63 do for _, x in ipairs({ 46, 56 }) do walls[K(x, y, 0) .. ">" .. K(x - 1, y, 0)] = true walls[K(x - 1, y, 0) .. ">" .. K(x, y, 0)] = true end end
                walls[K(open, 57, 0) .. ">" .. K(open, 56, 0)] = nil walls[K(open, 56, 0) .. ">" .. K(open, 57, 0)] = nil end
            local function watch(n, mode) me.x, me.y, me.fy = 51.5, 61.5, 1 P.toServer("set", mode or { mode = "pin" }) zed.x, zed.y = 51.5, 52.5 local order, last, near = {}, nil, 9 for _ = 1, n do run(1) local k = zed.vars.fmgTitDMimicAnim if k ~= last and string.find(k, "^mv_swipe") then order[#order + 1] = string.sub(k, 9) near = math.min(near, 57 - zed.y) end last = k if k == "mv_leap" then break end end return table.concat(order, ","), last, near end
            clean() cage(51) local shelf = thing("IsoObject", 51, 57) local order, last, near = watch(1200)
            check(order == "right,left,both,right", "a shelf in the only way in: right, left, both, right: " .. order) check(#gone == 1 and gone[1] == shelf and shelf.dumped, "it is broken, what was in it falls out") check(near > 1.1 and near < 1.3, "from 1.2 tiles away: " .. near) check(last == "mv_leap", "then it comes through and leaps: " .. last)
            clean() cage(51) thing("IsoObject", 51, 57) blowsAt = {} order, last = watch(1200, { fight = true }) check(#gone == 1 and order == "right,left,both,right", "the copy takes its true form for it, the same blows: " .. order)
            clean() cage(51) thing("IsoObject", 51, 57) watch(5, { fight = true }) me.y = 63.5 local bare = false for _ = 1, 700 do run(1) if not P.isTrue(zed) and #gone == 0 and string.find(zed.vars.fmgTitDMimicAnim, "^attack") then bare = true end if #gone == 1 then break end end check(#gone == 1 and not bare, "never as the copy") T.backAgain("furniture")
            -- nothing open leads to me (owner, 2026-12-28, v0.5.49): it stands and watches while I see it; I look away: its true form on the spot, and so it stays
            do
                local function same(p, q) return math.abs(p - q) < 0.05 end local sees = true SM.isCouldSee = function() return sees end
                local function k() return zed.vars.fmgTitDMimicAnim end
                local function begin(locked) clean() wall(locked, 500) if locked then d.health0 = 500 end P.toServer("set", { fight = true }) me.fy = -1 logs = {} run(60) end
                begin(true) local x0 = zed.x check(same(zed.y, 52.5) and k() == "idle_handgun" and said("it waits"), "a locked door, I see it: it waits, " .. zed.y .. " " .. k())
                run(20, 0.04, 0) check(same(zed.x, x0 + 0.8) and string.find(k(), "_handgun$"), "and copies my steps from there (test HI2): " .. zed.x .. " " .. k())
                do local shot = false fire("OnWeaponSwingHitPoint", me, gun) for _ = 1, 60 do run(1) if string.find(k(), "^attack") then shot = true end end check(shot and wounds == 0 and not P.isTrue(zed), "and my shot, stopped by the door") end run(20, -0.04, 0) me.x = 50.5
                me.fy = 1 run(10) check(not P.isTrue(zed) and k() == "idle_handgun", "I look away: not at once") run(8) check(string.find(k(), "^sprint") and zed.y > 52.6, "then it runs up to the door as the copy (test HWA2): " .. k() .. " " .. zed.y) for _ = 1, 200 do run(1) if k() == "mv_copy_change" then break end end check(k() == "mv_copy_change" and zed.y > 55 and zed.y < 56 and not d.open, "and changes there: " .. k() .. " " .. zed.y)
                me.fy = -1 local seen = {} for _ = 1, 700 do run(1) seen[k()] = true if d.open then break end end check(d.broken and seen.mv_headdoor_2_bang and P.isTrue(zed) and not seen.mv_changeback, "I look back: it stays in its true form and breaks in")
                seen = {} for _ = 1, 260 do run(1) seen[k()] = true if not P.isTrue(zed) and seen.mv_copy_changeback and k() == "idle_handgun" then break end end check(seen.mv_changeback and not P.isTrue(zed), "the way is open: the copy again")
                x0 = zed.x run(20, 0.04, 0) check(zed.x - x0 > 0.6, "and copies my steps: " .. zed.x - x0)
                begin(true) d.open = true run(60) x0 = zed.x run(20, 0.04, 0) check(same(zed.x, x0 + 0.8) and not P.isTrue(zed), "I open the door while it waits: it copies me again")
                begin(false) x0 = zed.x run(20, 0.04, 0) check(same(zed.x, x0 + 0.8), "a door that isn't locked: it doesn't wait") me.x = 50.5 me.fy = 1 local changed = false for _ = 1, 100 do run(1) if P.isTrue(zed) and not d.open then changed = true end end check(d.open and not changed, "and opens it as the copy")
                begin(true) sees = false for _ = 1, 200 do run(1) if k() == "mv_copy_change" then break end end check(k() == "mv_copy_change" and zed.y > 55, "something hides it from me: that is looking away too, " .. k() .. " " .. zed.y) sees = true
                begin(true) me.fy = 1 for _ = 1, 100 do run(1) if zed.y > 53.5 then break end end me.fy = -1 run(3) local y0 = zed.y run(60) check(not P.isTrue(zed) and k() == "idle_handgun" and math.abs(zed.y - y0) < 0.2 and zed.y < 55, "I look back while it runs up to the door: it stops there and copies me, " .. zed.y .. " " .. k())
                -- more than one thing in its way: its true form until the last of them
                begin(true) d.locked = true d.health = 250 local shelf2 = thing("IsoObject", 50, 57) for x = 10, 100 do if x ~= 50 and x ~= 51 then for _, y in ipairs({ 58 }) do walls[K(x, y, 0) .. ">" .. K(x, y - 1, 0)] = true walls[K(x, y - 1, 0) .. ">" .. K(x, y, 0)] = true end end end local second = thing("IsoObject", 51, 58) thing("IsoObject", 50, 58)
                me.fy = 1 for _ = 1, 200 do run(1) if k() == "mv_copy_change" then break end end me.fy = -1 local early = false for _ = 1, 1500 do run(1) if k() == "mv_changeback" and #gone == 0 then early = true end if #gone > 0 then break end end check(d.broken and #gone == 1 and not early, "a door and then furniture: it stays in its true form until both are gone, " .. #gone)
                -- a house wall and nothing else
                clean() d = nil for x = 10, 100 do walls[K(x, 56, 0) .. ">" .. K(x, 55, 0)] = true walls[K(x, 55, 0) .. ">" .. K(x, 56, 0)] = true end P.toServer("set", { fight = true }) me.fy = -1 run(150) check(same(zed.y, 52.5) and k() == "idle_handgun", "no way at all: it waits")
                me.fy = 1 changed = false for _ = 1, 400 do run(1) if P.isTrue(zed) or k() == "mv_copy_change" then changed = true end end check(not changed, "and never changes for that")
                -- me on a sofa in the open: not something to break
                clean() d = nil thing("IsoObject", 50, 60) P.toServer("set", { fight = true }) me.fy = 1 changed = false for _ = 1, 200 do run(1) if k() == "mv_copy_change" and T.dist(me.x, me.y, zed.x, zed.y) > 4 then changed = true end end check(not changed and zed.y > 55, "I sit on a sofa: no change for that, " .. zed.y)
                SM.isCouldSee = nil clean() d = nil
            end
            -- god mode: it only follows, so it can't change: the old way
            clean() cage(51) thing("IsoObject", 51, 57) me.isGodMod = function() return true end watch(900, { fight = true }) check(#gone == 1 and not P.isTrue(zed), "god mode: no change, it gets through all the same") me.isGodMod = nil
            -- I come within reach while it works: it leaps
            clean() cage(51) thing("IsoObject", 51, 57) watch(5, { fight = true }) me.y = 63.5 for _ = 1, 400 do run(1) if string.find(zed.vars.fmgTitDMimicAnim, "^mv_swipe") then break end end check(string.find(zed.vars.fmgTitDMimicAnim, "^mv_swipe"), "at work") me.x, me.y = 53.5, 55.5 local leapt = false for _ = 1, 60 do run(1) if zed.vars.fmgTitDMimicAnim == "mv_leap" then leapt = true break end end check(leapt, "I come within reach while it works: it leaps")
            clean() cage(51) thing("IsoObject", 51, 57) walls[K(47, 57, 0) .. ">" .. K(47, 56, 0)] = nil walls[K(47, 56, 0) .. ">" .. K(47, 57, 0)] = nil order, last = watch(1200) check(#gone == 0 and order == "" and last == "mv_leap", "an open way 4 tiles off: round it, nothing broken " .. order)
            clean() cage(51) thing("IsoObject", 51, 57, { flags = { solid = true } }) order = watch(400) check(#gone == 0 and order == "", "what isn't furniture stays") clean() cage(51) thing("IsoTree", 51, 57) order = watch(400) check(#gone == 0 and order == "", "a tree stays")
            clean() cage(51) thing("IsoObject", 51, 57, { name = T.GRAVE and T.GRAVE.S or "location_community_cemetary_01_11" }) check(P.inTheWay(cell:getGridSquare(51, 57, 0)) == nil, "an Angel's gravestone is never broken")
            clean() cage(51) local a, b = K(51, 57, 0), K(51, 56, 0) walls[a .. ">" .. b], walls[b .. ">" .. a] = true, true local built = thing("IsoThumpable", 51, 57, { north = true, hp = 700, flags = {}, onGone = function() walls[a .. ">" .. b], walls[b .. ">" .. a] = nil, nil end })
            order, last = watch(1500) check(#gone == 1 and order == "right,left,both,right,left,both" and last == "mv_leap", "a wall a player built, 700: six blows: " .. order .. " " .. last)
            clean() cage(51) walls[a .. ">" .. b], walls[b .. ">" .. a] = true, true order = watch(400) check(#gone == 0 and order == "", "a house wall stays")
            -- a window: one blow, then through it
            local rw, rg = SM.isWindowTo, rawget(SM, "getWindowTo") local win = { broken = false } win.IsOpen = function() return false end win.isSmashed = function() return win.broken end win.isBarricaded = function() return false end win.isInvincible = function() return false end win.smashWindow = function() win.broken = true return true end
            SM.isWindowTo = function(s, n) return s.x == 51 and n.x == 51 and ((s.y == 56 and n.y == 57) or (s.y == 57 and n.y == 56)) end SM.getWindowTo = function() return win end
            clean() cage(51) order, last = watch(900) check(win.broken and order == "right" and last == "mv_leap" and said("through a window"), "a window: one blow, then it jumps in: " .. order .. " " .. last)
            win.broken = false clean() cage(51) order = watch(900, { fight = true }) check(win.broken and zed.y > 57, "the copy too: " .. zed.y) SM.isWindowTo, SM.getWindowTo = rw, rg
            clean() SM.transmitRemoveItemFromSquare, P.breach, instanceof, IsoThumpable = realRemove, realBreach, realInst, realThump
        end
        -- I throw a molotov, it throws one back (owner, 2026-12-28)
        local thrown, real, got = {}, instanceItem, nil IsoMolotovCocktail = { new = function(_, x, y, z, vx, vy, item, who) thrown[#thrown + 1] = { x = x, y = y, z = z, vx = vx, vy = vy, item = item, who = who, t = NOW } end }
        local function bomb(flies) local b = body({ kind = "HandWeapon", data = {} }) function b:getPhysicsObject() return flies end function b:getFullType() return "Base.Molotov" end function b:getMaxRange() return 10 end function b:getModData() return self.data end function b:getExplosionTimer() return 7 end function b:setExplosionTimer(v) self.timer = v end function b:getSwingSound() return "Throw" end return b end
        instanceItem = function(n) if n == "Base.Molotov" then return bomb("Base.Molotov") end return real(n) end
        solid, fences, walls, d = {}, {}, {}, nil fresh() me.getJoypadBind = function() return -1 end me.str.Weapon = "throwing" run(5) me.hand = bomb("Base.Molotov") local t0 = NOW fire("OnWeaponSwingHitPoint", me, me.hand) me.hand = nil
        local showed = false for _ = 1, 60 do run(1) if string.find(zed.vars.fmgTitDMimicAnim, "^attack._throw$") then showed = true end end got = thrown[1]
        check(#thrown == 1 and showed, "it throws once, with the throw's own move: " .. #thrown) check(got and near(got.x, zed.x) and got.vy > 3.9 and got.vy < 4.1 and near(got.vx, 0) and near(got.z, 0.6), "as far as I did, towards me") check(got and got.t - t0 >= 500 and got.t - t0 <= 620, "after the shot delay: " .. tostring(got and got.t - t0))
        check(got and got.who == me and got.item.data.fmgTitDThrown and got.item.timer == 7, "it counts as mine, with my timer") me.str.Weapon = "handgun" me.hand = gun
        zed.avoid = nil logs = {} fire("OnWeaponHitCharacter", me, zed, got and got.item, 3) check(not said("of 20 left"), "its own bomb takes nothing off it") hit(bomb("Base.Molotov")) check(said("of 20 left"), "mine does")
        me.hand = bomb("Base.Ball") fire("OnWeaponSwingHitPoint", me, me.hand) me.hand = gun run(60) check(#thrown == 1, "a ball: none back") P.toServer("threw", { n = 99 }) P.toServer("throw", { n = 99, x = zed.x, y = zed.y, dx = 0, dy = 1, far = 5 }) me.hand = gun P.toServer("threw", { n = 98 }) P.toServer("throw", { n = 98, x = zed.x, y = zed.y, dx = 0, dy = 1, far = 5 }) check(#thrown == 1, "nor for something I never had")
        instanceItem = real P.toServer("remove", {}) run(5)
        fresh() wall(true, 500) walls[K(58, 56, 0) .. ">" .. K(58, 55, 0)] = nil walls[K(58, 55, 0) .. ">" .. K(58, 56, 0)] = nil P.toServer("set", { fight = true }) me.fy = 1 run(200) check(not d.open and zed.y > 56, "a gap 7 tiles off: it goes round rather than beat the door") P.toServer("remove", {}) run(5)
        SM.isDoorBlockedTo = realBlocked SM.getDoorTo = realTo walls = {}
    end
    if PART ~= "roofs" then beatsDoors() end
    -- up and down the stairs after me (test RU2)
    local function stairs()
        fresh() P.toServer("set", { fight = true }) solid, walls, fences = {}, {}, {}
        local flat, above = cell.getGridSquare, {}
        cell.getGridSquare = function(c, x, y, z)
            if z ~= 1 then return flat(c, x, y, z) end
            local k = x .. "," .. y
            above[k] = above[k] or setmetatable({ x = x, y = y, z = 1, objs = {} }, SM)
            return above[k]
        end
        local steps = {}
        local function build() for y = 57, 59 do
            local s = flat(cell, 55, y, 0) steps[y] = s
            s.HasStairs = function() return true end s.HasStairTopNorth = function() return y == 57 end
            s.getApparentZ = function(_, _, fy) return (59 - y + 1 - fy) / 3 end
        end end
        build()
        me.z = 1 me.getZ = function(s) return s.z end me.getCurrentSquare = function(s) return cell:getGridSquare(math.floor(s.x), math.floor(s.y), math.floor(s.z)) end
        zed.zz = 0 zed.getZ = function(s) return s.zz end zed.setZ = function(s, v) s.zz = v end
        me.x, me.y, me.fy = 50.5, 50.5, -1
        local last, jump, half, off = 0, 0, false, 0
        for _ = 1, 250 do
            run(1) jump = math.max(jump, math.abs(zed.zz - last)) last = zed.zz
            if zed.zz > 0.2 and zed.zz < 0.8 then half = true off = math.max(off, math.abs(zed.x - 55.5)) end
            if zed.zz == 1 then break end
        end
        check(zed.zz == 1 and near(zed.x, 55.5) and zed.y < 57, "it comes up the stairs: floor " .. zed.zz .. " at " .. zed.x .. "," .. zed.y)
        check(half and jump < 0.1 and off < 0.05, "step by step, on the steps: " .. jump .. " " .. off) check(said("takes the stairs up"), "and says so")
        run(200) check(zed.zz == 1 and (P.isTrue(zed) or string.find(zed.vars.fmgTitDMimicAnim, "change") or me.vars.fmgTitDPinned), "and gets me there, got " .. zed.vars.fmgTitDMimicAnim)
        P.toServer("remove", {}) run(5)
        -- down again, and I stand on the steps: it waits
        fresh() P.toServer("set", { fight = true }) me.getZ = function(s) return s.z end me.z = 0
        build() zed.zz = 1 zed.getZ = function(s) return s.zz end zed.setZ = function(s, v) s.zz = v end me.fy = 1 me.x, me.y = 55.5, 58.5 run(200)
        check(zed.zz == 1 and T.dist(zed.x, zed.y, 55.5, 56.5) < 0.5 and string.find(zed.vars.fmgTitDMimicAnim, "^idle"), "I am on the stairs: it waits at the top, " .. zed.x .. "," .. zed.y .. " " .. zed.vars.fmgTitDMimicAnim)
        me.x, me.y = 50.5, 66.5 run(100) check(zed.zz == 0 and said("takes the stairs down"), "I am off them: down it comes, floor " .. zed.zz)
        P.toServer("remove", {}) run(5)
        -- its true form takes them as well, up and down, a cellar included (test CA5)
        local function trueStairs(from, to, sx, sy, tx, ty, name)
            fresh() build() me.getZ = function(s) return s.z end me.z = to zed.zz = from zed.getZ = function(s) return s.zz end zed.setZ = function(s, v) s.zz = v end
            me.x, me.y = tx, ty zed.x, zed.y = sx, sy P.toServer("set", { mode = "pin" }) local last, jump, half, off, ran, leapt = from, 0, false, 0, false, false
            for _ = 1, 500 do run(1) jump = math.max(jump, math.abs(zed.zz - last)) last = zed.zz if zed.zz > 0.2 and zed.zz < 0.8 then half = true off = math.max(off, math.abs(zed.x - 55.5)) if zed.vars.fmgTitDMimicAnim == "true_run" then ran = true end end if zed.vars.fmgTitDMimicAnim == "mv_leap" then leapt = true break end end
            check(half and ran and jump < 0.1 and off < 0.05, name .. ": on the steps, running: " .. tostring(half) .. " " .. jump .. " " .. off) check(zed.zz == to and leapt, name .. ": it gets to my floor and leaps, floor " .. zed.zz .. " " .. zed.vars.fmgTitDMimicAnim) P.toServer("remove", {}) run(5)
        end
        trueStairs(0, 1, 50.5, 63.5, 50.5, 50.5, "its true form up") trueStairs(1, 0, 50.5, 50.5, 50.5, 66.5, "and down")
        fresh() build() check(not P.canStep(cell, 54.5, 58.5, 55.5, 58.5, 0) and P.canStep(cell, 55.5, 58.5, 55.5, 57.5, 0) and P.canStep(cell, 55.5, 59.5, 55.5, 60.5, 0), "steps aren't floor to walk onto, but off them it may")
        me.getZ = function(s) return s.z end me.z = 0 me.x, me.y, zed.x, zed.y = 58.5, 58.5, 52.5, 58.5 P.toServer("set", { mode = "pin" }) local on = false for _ = 1, 300 do run(1) if math.floor(zed.x) == 55 and zed.y >= 57 and zed.y < 60 then on = true end if zed.vars.fmgTitDMimicAnim == "mv_leap" then break end end
        check(not on and zed.vars.fmgTitDMimicAnim == "mv_leap", "a flight between us on one floor: round it, " .. zed.x .. "," .. zed.y) P.toServer("remove", {}) run(5)
        -- no stairs: it waits
        for y = 57, 59 do steps[y].HasStairs, steps[y].HasStairTopNorth, steps[y].getApparentZ = nil, nil, nil end
        fresh() P.toServer("set", { fight = true }) me.getZ = function() return 1 end run(100) check(near(zed.x, 50.5) and near(zed.y, 52.5) and string.find(zed.vars.fmgTitDMimicAnim, "^idle"), "no stairs: it waits")
        P.toServer("remove", {}) run(5) cell.getGridSquare = flat
    end
    if PART ~= "roofs" then stairs() end
    -- me on a roof without stairs (owner, 2026-12-28, v0.5.48)
    local function roofs()
        local flat, realRoom = cell.getGridSquare, SM.isFree
        local up, made, upWalls = {}, 0, {}
        cell.getGridSquare = function(c, x, y, z) if z == 0 then return flat(c, x, y, z) end return up[K(x, y, z)] end
        cell.createNewGridSquare = function(_, x, y, z) made = made + 1 local s = setmetatable({ x = x, y = y, z = z, objs = {} }, SM) s.TreatAsSolidFloor = function() return false end s.isFree = s.TreatAsSolidFloor up[K(x, y, z)] = s return s end
        local function thing(sq, ...)
            local has = {} for _, f in ipairs({ ... }) do has[f] = true end
            table.insert(sq.objs, setmetatable({ name = "mirror", getSprite = function() return nil end, getProperties = function() return { has = function(_, k) return has[k] == true end } end }, OM))
        end
        -- a block x1..x2, y1..y2 of n floors, its flat roof on floor n; edge = the flags of what stands on the roof's edge
        local touched = {}
        local function block(x1, y1, x2, y2, n, edgeN, edgeW)
            local function wallAt(x, y, z, north, f1)
                local s = z == 0 and flat(cell, x, y, 0) or up[K(x, y, z)]
                if s == nil then s = cell:createNewGridSquare(x, y, z) end
                touched[#touched + 1] = s thing(s, f1)
            end
            for x = x1, x2 do for y = y1, y2 do for z = 1, n do up[K(x, y, z)] = setmetatable({ x = x, y = y, z = z, objs = {} }, SM) end end end
            for z = 0, n do
                local N, W = z < n and "WN" or edgeN, z < n and "WW" or edgeW
                if N then for x = x1, x2 do wallAt(x, y1, z, true, N) wallAt(x, y2 + 1, z, true, N) end end
                if W then for y = y1, y2 do wallAt(x1, y, z, false, W) wallAt(x2 + 1, y, z, false, W) end end
            end
            for x = x1, x2 do for _, y in ipairs({ y1, y2 + 1 }) do walls[K(x, y, 0) .. ">" .. K(x, y - 1, 0)] = true walls[K(x, y - 1, 0) .. ">" .. K(x, y, 0)] = true end end
            for y = y1, y2 do for _, x in ipairs({ x1, x2 + 1 }) do walls[K(x, y, 0) .. ">" .. K(x - 1, y, 0)] = true walls[K(x - 1, y, 0) .. ">" .. K(x, y, 0)] = true end end
        end
        local function begin(zx, zy, zz, mx, my, mz)
            fresh() for _, s in ipairs(touched) do s.objs = {} end touched = {} solid, walls, fences, up, made = {}, {}, {}, {}, 0
            me.getZ = function(s) return s.z end me.getCurrentSquare = function(s) return cell:getGridSquare(math.floor(s.x), math.floor(s.y), math.floor(s.z)) end
            zed.zz = zz zed.getZ = function(s) return s.zz end zed.setZ = function(s, v) s.zz = v end zed.setbClimbing = function(s, v) s.hangs = v end
            zed.x, zed.y, me.x, me.y, me.z = zx, zy, mx, my, mz
        end
        -- until done() or so many frames; what was seen on the way
        local function watch(frames, done)
            local s = { jump = 0, hop = 0, held = true, anims = {}, inside = true, order = {} }
            run(1) local lz, lx, ly = zed.zz, zed.x, zed.y         -- the first frame covers 0.2 s
            for _ = 1, frames do
                run(1)
                local k = zed.vars.fmgTitDMimicAnim or ""
                if s.order[#s.order] ~= k then s.order[#s.order + 1] = k end
                s.anims[k] = (s.anims[k] or 0) + 1
                if T.dist(zed.x, zed.y, lx, ly) > s.hop then s.where = string.format(" %s %.2f,%.2f,%.2f from %.2f,%.2f,%.2f", k, zed.x, zed.y, zed.zz, lx, ly, lz) end s.jump, s.hop = math.max(s.jump, math.abs(zed.zz - lz)), math.max(s.hop, T.dist(zed.x, zed.y, lx, ly))
                local sq = cell:getGridSquare(math.floor(zed.x), math.floor(zed.y), math.floor(zed.zz))
                if sq == nil then s.inside = false end
                if zed.zz % 1 > 0 and (rawget(zed, "hangs") ~= true or (sq and math.floor(zed.zz) > 0 and sq:TreatAsSolidFloor() and not string.find(k, "^mv_climbcrawl"))) then s.held = false end
                lz, lx, ly = zed.zz, zed.x, zed.y
                if done(k) then s.done = true break end
            end
            return s
        end
        local function leaps(k) return k == "mv_leap" end
        local function has(s, what) for k in pairs(s.anims) do if string.find(k, what) then return true end end return false end
        local function trueUp(name, n, edgeN, edgeW, kind)
            begin(45.5, 55.5, 0, 54.5, 55.5, n) block(52, 52, 57, 58, n, edgeN, edgeW) P.toServer("set", { mode = "pin" })
            local s = watch(1500, leaps)
            check(s.done and zed.zz == n and s.anims["mv_climbup_" .. n .. "_" .. kind], name .. ": up and at me, floor " .. zed.zz .. " " .. zed.vars.fmgTitDMimicAnim .. " at " .. zed.x .. "," .. zed.y)
            check(s.jump < 0.12 and s.hop < 0.6 and s.held and s.inside, name .. ": no jump, held all the way, never under the roof: " .. s.jump .. " " .. s.hop .. " " .. tostring(s.held) .. tostring(s.inside))
            run(40) check(rawget(zed, "hangs") == false, name .. ": the game has it back") check(not said("error"), name .. ": no error")
            P.toServer("remove", {}) run(5)
        end
        trueUp("flat, 1 floor", 1, nil, nil, "flat") trueUp("low fence", 1, "hN", "hW", "low") trueUp("tall fence", 1, "tN", "tW", "tall") trueUp("a wall as fence", 1, "WN", "WW", "tall")
        -- in Project Viewpoint the wall takes its pool with another body, and gives it back (RM-35)
        for _, on in ipairs({ true, false }) do
            Viewpoint = { Loot = { viewOn = function() return on end }, Addons = { viewState = function() return nil end } }
            begin(45.5, 55.5, 0, 54.5, 55.5, 3) block(52, 52, 57, 58, 3) P.toServer("set", { mode = "pin" })
            local worn, lost = { wall = {}, ground = {} }, 0
            for _ = 1, 1500 do
                run(1) local k = zed.vars.fmgTitDMimicAnim or ""
                local body = P.isTrue(zed, P.DEAD) and "dead" or P.isTrue(zed) and "whole" or "none"
                local where = worn[string.find(k, "^mv_climb") and "wall" or "ground"] where[body] = (where[body] or 0) + 1
                if P.trueBody() == nil then lost = lost + 1 end
                if k == "mv_leap" then break end
            end
            check(zed.zz == 3 and lost <= 1, "Viewpoint " .. tostring(on) .. ": up the wall, always known as its true form, lost " .. lost)
            check(on and (worn.wall.dead or 0) > 20 and (worn.wall.whole or 0) <= 1 or not on and worn.wall.dead == nil and (worn.wall.whole or 0) > 20, "its body on the wall: " .. tostring(worn.wall.dead) .. " without the pool, " .. tostring(worn.wall.whole) .. " with")
            run(5) check(P.isTrue(zed), "and whole again on the roof") P.toServer("remove", {}) run(5)
        end
        Viewpoint = nil
        trueUp("3 floors", 3, nil, nil, "flat") trueUp("4 floors, tall", 4, "tN", "tW", "tall")
        begin(45.5, 55.5, 0, 54.5, 55.5, 5) block(52, 52, 57, 58, 5) P.toServer("remove", {}) run(5)
        -- higher than there are clips: the middle of one again and again (owner, 2026-12-29)
        local s
        for _, h in ipairs({ { 5, "flat" }, { 7, "low", "hN", "hW" }, { 12, "tall", "tN", "tW" } }) do
            local n, base, laps, rise = h[1], P.laps(h[1], h[2])
            check(laps > 0 and math.abs(base + laps * rise - n) / (laps + 1) / rise < 0.12, n .. " floors: hands and feet slip a little at most: " .. base .. " + " .. laps .. " x " .. rise)
            begin(45.5, 55.5, 0, 54.5, 55.5, n) block(52, 52, 57, 58, n, h[3], h[4]) P.toServer("set", { mode = "pin" })
            local clip, back, was, wasZ, slow = "mv_climbup_" .. base .. "_" .. h[2], 0, 0, 0, 0
            s = watch(2500, function(k) local v = zed.vars["fmgTitDMv_climbup_" .. base .. "_" .. h[2]] or 0 if k == clip then if v < was - 0.02 then back = back + 1 end if v > was and zed.zz < wasZ - 0.001 then slow = slow + 1 end was, wasZ = v, zed.zz end return leaps(k) end)
            check(s.done and zed.zz == n and s.anims[clip], n .. " floors: up and at me, floor " .. zed.zz .. " " .. zed.vars.fmgTitDMimicAnim)
            check(back == laps and slow == 0, n .. " floors: its middle " .. back .. " times more, of " .. laps .. ", never down: " .. slow) check(s.jump < 0.12 and s.hop < 0.6 and s.held and s.inside, n .. " floors: smooth: " .. s.jump .. " " .. s.hop .. tostring(s.held) .. tostring(s.inside))
            P.toServer("remove", {}) run(5)
        end
        begin(54.5, 55.5, 7, 40.5, 55.5, 0) block(52, 52, 57, 58, 7) P.toServer("set", { mode = "pin" }) s = watch(2500, leaps)
        check(s.done and zed.zz == 0 and s.held and s.inside and s.jump < 0.12 and s.hop < 0.6, "down 7 floors after me: " .. zed.zz .. " " .. s.jump .. " " .. s.hop) P.toServer("remove", {}) run(5)
        -- a tower with stairs, me at the other end of floor 5: one flight after the other. On the way it never sets out for me on a lower floor (test LA6:
        -- from there it went out of a window and began again on the ground)
        local function tower(form)
            begin(48.5, 63.5, 0, 74.5, 55.5, 5) block(52, 52, 76, 62, 5)
            for z = 0, 4 do for y = 57, 59 do
                local q = z == 0 and flat(cell, 54, y, 0) or up[K(54, y, z)] q.HasStairs = function() return true end q.HasStairTopNorth = function() return y == 57 end q.getApparentZ = function(_, _, fy) return z + (59 - y + 1 - fy) / 3 end
            end end
            for y = 57, 59 do up[K(54, y, 5)].TreatAsSolidFloor = function() return false end up[K(54, y, 5)].isFree = function() return false end end
            walls[K(52, 60, 0) .. ">" .. K(51, 60, 0)], walls[K(51, 60, 0) .. ">" .. K(52, 60, 0)] = nil, nil          -- the way in
            local far, steps, last, falls, free = 0, 0, 0, 0, true
            P.toServer("set", form == "copy" and { fight = true } or { mode = "pin" })
            s = watch(1500, function() if zed.zz >= 1 and zed.zz < 5 then far = math.max(far, zed.x) end if zed.zz < last - 0.01 then falls = falls + 1 end last = zed.zz if zed.zz % 1 > 0.05 then steps = steps + 1 if rawget(zed, "hangs") ~= true then free = false end end return zed.zz == 5 and T.dist(zed.x, zed.y, me.x, me.y) < 8 end)
            check(s.done, form .. " in a tower: up to me on floor 5, got to " .. zed.zz .. " at " .. zed.x .. "," .. zed.y) check(far < 58 and falls == 0, form .. " in a tower: never towards me on a lower floor: " .. far .. ", down " .. falls) check(steps > 60 and free, form .. " in a tower: the game doesn't let it fall on the steps, " .. steps)
            for y = 57, 59 do local q = flat(cell, 54, y, 0) q.HasStairs, q.HasStairTopNorth, q.getApparentZ = nil, nil, nil end P.toServer("remove", {}) run(5)
        end
        tower("copy") tower("true form")
        -- beside an edge upstairs the game would drop it: held while its own tile has a floor, let go where there is none (test HCL10)
        begin(45.5, 55.5, 0, 54.5, 55.5, 1) block(52, 52, 57, 58, 1)
        do
            local c = {}
            check(P.keepUp(c, 52.4, 55.5, 1) == 1, "beside the edge: held") check(P.keepUp(c, 52.3, 55.5, 0.7) == 1, "the game drops it: back up")
            check(P.keepUp(c, 51.6, 55.5, 1) == nil, "past the edge: let go") check(P.keepUp(c, 51.6, 55.5, 0.6) == nil, "and it may fall")
            check(P.keepUp(c, 54.9, 55.5, 1) == nil, "in the middle: the game has it") check(P.keepUp(c, 54.9, 55.5, 0.7) == 1, "but it isn't dropped there either")
            check(P.keepUp(c, 60.5, 55.5, 0) == nil and P.keepUp(c, 60.5, 55.5, 0) == nil, "on the ground: never")
        end
        P.toServer("remove", {}) run(5)
        -- from every side
        for _, p in ipairs({ { 54.5, 46.5 }, { 54.5, 66.5 }, { 64.5, 55.5 } }) do begin(p[1], p[2], 0, 54.5, 55.5, 2) block(52, 52, 57, 58, 2, "hN", "hW") P.toServer("set", { mode = "pin" }) s = watch(1500, leaps) check(s.done and s.held and s.inside and s.jump < 0.12 and s.anims.mv_climbup_2_low, "from " .. p[1] .. "," .. p[2] .. ": floor " .. zed.zz .. " " .. s.jump .. tostring(s.held) .. tostring(s.inside)) P.toServer("remove", {}) run(5) end
        -- the copy at a bare wall: its true form for it, and the copy again up there
        begin(45.5, 55.5, 0, 70.5, 55.5, 1) block(52, 50, 72, 60, 1) P.toServer("set", { fight = true })
        s = watch(3000, function(k) return zed.zz == 1 and not P.isTrue(zed) and k == "idle_handgun" end)
        check(s.done and has(s, "^mv_copy_change$") and s.anims.mv_climbup_1_flat and has(s, "^mv_changeback") and s.held and s.inside, "the copy: true form, up, a copy again: " .. table.concat(s.order, " ")) P.toServer("remove", {}) run(5)
        -- I look down at it: it waits; I look away: its true form where it stands (owner, 2026-12-28, v0.5.49)
        SM.isCouldSee = function() return true end
        begin(45.5, 55.5, 0, 55.5, 55.5, 1) block(52, 50, 72, 60, 1) me.fx, me.fy = -1, 0 P.toServer("set", { fight = true }) s = watch(200, function() return P.isTrue(zed) end)
        check(not s.done and zed.zz == 0 and zed.x < 48 and zed.vars.fmgTitDMimicAnim == "idle_handgun", "me on a roof, watching: it waits down there, " .. zed.x .. " " .. zed.vars.fmgTitDMimicAnim)
        -- meanwhile it copies me from down there, shots too, and doesn't change right under me (owner, 2026-12-29, test HI2)
        do local x0, shot = zed.x, false run(20, 0, 0.04) check(math.abs(zed.y - 56.3) < 0.1 and math.abs(zed.x - x0) < 0.1, "me on a roof: it copies my steps, " .. zed.x .. "," .. zed.y) fire("OnWeaponSwingHitPoint", me, gun) for _ = 1, 60 do run(1) if string.find(zed.vars.fmgTitDMimicAnim, "^attack") then shot = true end end check(shot and wounds == 1, "and my shot, which hits me up there: " .. wounds) run(20, 0, -0.04)
        local mx = me.x me.x = 53 zed.x = 51.2 run(5) check(not P.isTrue(zed), "close under me on the ground: it doesn't change for that") me.x = mx zed.x = x0 run(5) end
        local at = zed.x me.x = 70.5 me.fx = 1 s = watch(400, function(k) return k == "mv_copy_change" end) check(s.done and zed.x - at > 4 and zed.x < 52 and zed.zz == 0, "I look away: to the foot of the wall as the copy, it changes there, " .. zed.x) me.fx = -1
        s = watch(3000, function(k) return zed.zz == 1 and not P.isTrue(zed) and string.find(k, "^idle_") end) check(s.done and s.anims.mv_climbup_1_flat, "I look back: up the wall all the same, a copy again up there: " .. table.concat(s.order, " ")) P.toServer("remove", {}) run(5)
        begin(45.5, 55.5, 0, 54.5, 55.5, 6) block(52, 52, 72, 58, 6) me.x, me.fx, me.fy = 70.5, 1, 0 P.toServer("set", { fight = true }) s = watch(3000, function(k) return zed.zz == 6 and not P.isTrue(zed) and string.find(k, "^idle_") end) check(s.done, "6 floors, the copy: up as its true form, a copy again up there: " .. table.concat(s.order, " ")) P.toServer("remove", {}) run(5)
        -- halfway to the wall I look back: it stops there; away again: on
        begin(40.5, 55.5, 0, 70.5, 55.5, 1) block(52, 50, 72, 60, 1) me.fx, me.fy = 1, 0 P.toServer("set", { fight = true }) watch(400, function() return zed.x > 44 end) me.fx = -1 run(20) local stop = zed.x me.x = 55.5 run(60) check(near(zed.x, stop) and zed.x < 50 and not P.isTrue(zed) and string.find(zed.vars.fmgTitDMimicAnim, "^idle_"), "I look back on its way to the wall: it stands still, " .. stop .. " " .. zed.x)
        me.x, me.fx = 70.5, 1 s = watch(400, function(k) return k == "mv_copy_change" end) check(s.done, "and on when I look away") P.toServer("remove", {}) run(5)
        -- god mode: it says why it only follows, and one click switches it off
        begin(45.5, 55.5, 0, 70.5, 55.5, 1) block(52, 50, 72, 60, 1) local god, halo = true, nil local wasGod, wasHalo = me.isGodMod, me.setHaloNote me.isGodMod = function() return god end me.setGodMod = function(_, v) god = v end me.setInvisible = function() end me.setHaloNote = function(_, x) halo = x end me.fx, me.fy = 1, 0
        P.toServer("set", { fight = true }) s = watch(300, function() return P.isTrue(zed) end) check(not s.done and halo and string.find(halo, "god mode is on") and said("can't change"), "god mode: no change, and it says why: " .. tostring(halo)) P.cheatsOff(me) s = watch(600, function() return P.isTrue(zed) end) check(not god and s.done and P.cheats(me) == nil, "switched off: it changes") me.isGodMod, me.setGodMod, me.setInvisible, me.setHaloNote = wasGod, nil, nil, wasHalo P.toServer("remove", {}) run(5)
        begin(45.5, 55.5, 0, 55.5, 55.5, 1) block(52, 52, 70, 58, 1) me.fx, me.fy = -1, 0 flat(cell, 51, 56, 0).getLadder = function() return { getProperties = function() return { has = function(_, k) return k == "lE" end } end } end P.toServer("set", { fight = true })
        s = watch(400, function() return zed.zz > 0 end) check(not s.done and not P.isTrue(zed) and zed.vars.fmgTitDMimicAnim == "idle_handgun" and said("from another floor"), "a ladder, I watch from the roof: it stays down there (test HFL1), " .. zed.x .. " " .. zed.vars.fmgTitDMimicAnim)
        do local y0 = zed.y run(20, 0, 0.04) check(math.abs(zed.y - y0) > 0.5 and zed.zz == 0, "and copies my steps, " .. y0 .. " " .. zed.y) run(20, 0, -0.04) end
        me.fx = 1 s = watch(900, function() return zed.zz == 1 end) check(s.done and s.anims.ladder_up and not P.isTrue(zed), "I look away: up the ladder as the copy") flat(cell, 51, 56, 0).getLadder = nil SM.isCouldSee = nil P.toServer("remove", {}) run(5)
        -- a ladder: as a player would, no change
        local function ladder(n, from, to, mx, name)
            begin(from == 0 and 45.5 or 53.5, 55.5, from, mx, 55.5, to) block(52, 52, 70, 58, n)
            for z = 0, n - 1 do local q = z == 0 and flat(cell, 51, 56, 0) or cell:createNewGridSquare(51, 56, z) q.getLadder = function() return { getProperties = function() return { has = function(_, k) return k == "lE" end } end } end end
            if to < from then me.fx, me.fy = -1, 0 end          -- watched from below it would stay up there and copy me (test HFL1)
            P.toServer("set", { fight = true }) s = watch(2500, function(k) return zed.zz == to and string.find(k, to > from and "^sprint_" or "^sprint_") and not said("nothing") and said("off the ladder") end)
            flat(cell, 51, 56, 0).getLadder = nil
            local all = table.concat(s.order, " ") local a, b, c = string.find(all, to > from and "ladder_on" or "ladder_down_off"), string.find(all, to > from and "ladder_up" or "ladder_down_up"), string.find(all, to > from and "ladder_off" or "ladder_down_on")
            check(s.done and a and b and c and a < b and b < c and not has(s, "^mv_"), name .. ": on, up, off, still the copy: floor " .. zed.zz .. " " .. all) check(s.jump < 0.12 and s.hop < 0.6 and s.held and s.inside, name .. ": smooth " .. s.where .. s.jump .. " " .. s.hop .. tostring(s.held) .. tostring(s.inside)) P.toServer("remove", {}) run(5)
        end
        ladder(1, 0, 1, 66.5, "a ladder") ladder(3, 0, 3, 66.5, "a tall ladder") ladder(2, 2, 0, 35.5, "down a ladder")
        -- I am down again: so is it
        begin(54.5, 55.5, 2, 40.5, 55.5, 0) block(52, 52, 57, 58, 2, "hN", "hW") P.toServer("set", { mode = "pin" }) s = watch(1500, leaps)
        check(s.done and zed.zz == 0 and s.anims.mv_climbdown_2_low and s.held and s.inside and s.jump < 0.12, "down the wall after me: " .. zed.zz .. " " .. s.jump .. tostring(s.held) .. tostring(s.inside)) P.toServer("remove", {}) run(5)
        -- on the roof next door, the same floor
        begin(54.5, 55.5, 1, 68.5, 55.5, 1) block(52, 52, 57, 58, 1) block(65, 52, 70, 58, 1) P.toServer("set", { mode = "pin" }) s = watch(3000, leaps)
        check(s.done and s.anims.mv_climbdown_1_flat and s.anims.mv_climbup_1_flat and zed.zz == 1 and zed.x > 65, "from roof to roof: down and up: " .. zed.x .. " " .. zed.zz) P.toServer("remove", {}) run(5)
        -- off a roof 2 floors up when I stand on one of 1 floor
        begin(54.5, 55.5, 2, 68.5, 55.5, 1) block(52, 52, 57, 58, 2) block(65, 52, 70, 58, 1) P.toServer("set", { mode = "pin" }) s = watch(3000, leaps)
        check(s.done and s.anims.mv_climbdown_2_flat and s.anims.mv_climbup_1_flat and zed.zz == 1, "from a high roof to a low one: " .. zed.zz) P.toServer("remove", {}) run(5)
        -- the game holds it halfway (a hit): no fall, no jump, the clip goes on where it was
        begin(45.5, 55.5, 0, 54.5, 55.5, 2) block(52, 52, 57, 58, 2) P.toServer("set", { mode = "pin" }) watch(1500, function() return zed.zz > 0.8 end) do local b = P.trueBodies()[1] check(b and b[6] == true, "on the wall it says so, for its shadow") end local h, kk = zed.zz, "fmgTitDMv_climbup_2_flat" local f0 = zed.vars[kk]
        zed.state = "hitreaction" run(20) check(zed.zz == h and rawget(zed, "hangs") == true, "held by the game: it hangs there") zed.state = nil run(2) check(zed.zz - h < 0.1 and zed.vars[kk] - f0 < 0.05, "and goes on from there: " .. zed.zz - h .. " " .. zed.vars[kk] - f0)
        s = watch(1500, leaps) check(s.done and zed.zz == 2, "up in the end") P.toServer("remove", {}) run(5)
        -- it runs away from up there (I get into a vehicle): down the wall, not stuck in a corner of the roof
        for _, n in ipairs({ 1, 3 }) do
            begin(54.5, 55.5, n, 72.5, 55.5, 0) block(52, 52, 57, 58, n) me.getVehicle = function() return {} end P.toServer("set", { mode = "pin" })
            s = watch(900, function(k) return zed.zz == 0 and T.dist(zed.x, zed.y, me.x, me.y) > 30 end) me.getVehicle = nil
            check(s.done and s.anims["mv_climbdown_" .. n .. "_flat"] and s.held and s.inside and s.jump < 0.12 and s.hop < 0.6, "runs away from a roof of " .. n .. ": floor " .. zed.zz .. " at " .. zed.x .. "," .. zed.y .. " " .. s.jump .. tostring(s.held) .. tostring(s.inside) .. s.hop .. tostring(s.where)) P.toServer("remove", {}) run(5)
        end
        -- upstairs windows (owner, 2026-12-29, test BR3): a house of n floors, me on floor n behind walls, its only window up there on the west side at y 55
        do
            local realInst, realBreach, realFlag = instanceof, P.breach, IsoFlagType.WindowW
            instanceof = function(o, c) return type(o) == "table" and (o.kind == c or realInst(o, c)) end
            local win, kicks
            local function house(n, x2, boards, form, pre)
                block(52, 52, x2, 58, n, "WN", "WW")
                kicks, win = 0, { kind = "IsoWindow", name = "mirror", boards = boards or 0 }
                for x = 52, x2 do for y = 52, 62 do houses[K(x, y, 0)] = houses end end
                setmetatable(win, OM) win.isNorth = function() return false end win.isInvincible = function() return win.safe == true end win.isBarricaded = function() return win.boards > 0 end
                win.IsOpen = function() return false end win.isSmashed = function() return win.broken == true end win.getProperties = function() return nil end win.getAttachedAnimSprite = function() return nil end win.getSprite = function() return nil end
                win.getBarricadeOnSameSquare = function() return { Damage = function() win.boards, kicks = win.boards - 1, kicks + 1 end, isDestroyed = function() return false end } end win.smashWindow = function() win.broken, win.zAt, win.xAt = true, zed.zz, zed.x return true end
                table.insert(up[K(52, 55, n)].objs, 1, win)
                for _, o in ipairs(up[K(52, 55, n)].objs) do if o ~= win then local p = o.getProperties() local has = p.has if has(p, "WW") then o.getProperties = function() return { has = function(_, k) return k == "WiW" end } end end end end
                if pre then pre() end
                P.toServer("set", form == "copy" and { fight = true } or { mode = "pin" })
            end
            local function inside(k) return zed.zz == me.z and (k == "mv_leap" or T.dist(zed.x, zed.y, me.x, me.y) < 3) end
            for _, n in ipairs({ 1, 2, 5 }) do
                begin(45.5, 55.5, 0, 55.5, 55.5, n) house(n, 60) s = watch(1500, inside)
                local base = P.laps(n, "window")
                check(s.done and win.broken and s.anims["mv_climbup_" .. base .. "_window"] and not s.anims.mv_climbkick, "a window on floor " .. n .. ": in through it, floor " .. zed.zz .. " " .. table.concat(s.order, " "))
                check(win.xAt and win.xAt < 52 and win.zAt > n - 0.1, "floor " .. n .. ": the glass breaks as its feet hit it, still outside: " .. tostring(win.xAt) .. " " .. tostring(win.zAt))
                check(s.jump < 0.12 and s.hop < 0.6 and s.held and s.inside, "floor " .. n .. ": smooth, never falls: " .. s.jump .. " " .. s.hop .. tostring(s.held) .. tostring(s.inside)) check(not said("error"), "no error") P.toServer("remove", {}) run(5)
            end
            begin(45.5, 55.5, 0, 55.5, 55.5, 1) house(1, 60, 3) local v = "fmgTitDMv_climbup_1_window" local before, back, lastV = 0, 0, 0
            s = watch(1500, function(k) if k == "mv_climbup_1_window" then local f = zed.vars[v] or 0 if f < lastV - 0.02 then back = back + 1 end lastV = f end return inside(k) end)
            check(s.done and kicks == 3 and win.broken and s.anims.mv_climbkick and back == 0, "boards: three kicks, then in, the climb goes on where it was: " .. kicks .. " " .. back .. " " .. table.concat(s.order, " ")) check(s.jump < 0.12 and s.hop < 0.6 and s.held and s.inside, "boards: smooth: " .. s.jump .. " " .. s.hop .. tostring(s.held)) P.toServer("remove", {}) run(5)
            begin(45.5, 55.5, 0, 55.5, 55.5, 1) house(1, 60) win.safe = true s = watch(500, inside) check(not s.done and zed.zz == 0 and not win.broken, "a window nothing can break: it stays down") P.toServer("remove", {}) run(5)
            begin(45.5, 55.5, 0, 55.5, 55.5, 1) house(1, 60) up[K(52, 55, 1)].isFree = function() return false end s = watch(500, inside) check(not s.done and zed.zz == 0, "furniture right behind the window: it stays down") P.toServer("remove", {}) run(5)
            -- something low behind the window: over it on all fours (owner, 2026-12-29)
            local function crate(x, top, n) local q = up[K(x, 55, n)] q.isFree = function() return false end table.insert(q.objs, { getProperties = function() return { has = function(_, k) return k == IsoFlagType.solidtrans end } end, getSurfaceOffsetNoTable = function() return top end,
                getSprite = function() return nil end, getObjectIndex = function() return 1 end, isDoor = function() return false end, getSpriteName = function() return nil end, getContainer = function() return nil end }) end
            local function crawl(name, n, mex, tops, boards, form, copyAtEnd, pre)
                begin(45.5, 55.5, 0, mex, 55.5, n) house(n, 60, boards, form, function() for i, h in ipairs(tops) do crate(51 + i, h, n) end if pre then pre() end end) if form then me.fx, me.fy = 1, 0 end
                local rounds, lastX, back, inAir, landedAt, trueUp, copyUp, high = 0, nil, 0, false, nil, false, false, 0
                s = watch(2500, function(k)
                    if string.find(k, "^mv_climbcrawl") then if lastX and zed.x < lastX - 0.02 then back = back + 1 end lastX = zed.x high = math.max(high, zed.zz - n) elseif lastX and not landedAt then landedAt = zed.x end
                    if landedAt or string.find(k, "^mv_climbcrawl_down") then if P.isTrue(zed) and string.find(k, "^mv_leap") then trueUp = true end if not P.isTrue(zed) then copyUp = true end end return trueUp or copyUp end)
                local order = table.concat(s.order, " ")
                check(s.done and zed.zz >= n - 0.01 and win.broken, name .. ": in, floor " .. zed.zz .. " at " .. zed.x .. " " .. order) check(copyUp == copyAtEnd and trueUp ~= copyAtEnd, name .. ": then " .. (copyAtEnd and "the copy" or "its true form and a leap") .. ", " .. tostring(copyUp) .. tostring(trueUp))
                check((string.find(order, "mv_climbcrawl_over") ~= nil) == (#tops > 1) and string.find(order, "mv_climbcrawl_in") and string.find(order, "mv_climbcrawl_down"), name .. ": the right pieces: " .. order)
                check(back == 0 and s.jump < 0.12 and s.hop < 0.6 and s.held and s.inside, name .. ": smooth, never back, never falls: " .. back .. " " .. s.jump .. " " .. s.hop .. tostring(s.held) .. tostring(s.inside) .. tostring(s.where)) check(not said("error"), name .. ": no error")
                check(high < 0.25, name .. ": not into the ceiling: " .. high) if boards then check(kicks == boards, name .. ": the boards first, " .. kicks) end
                P.toServer("remove", {}) run(5) return order
            end
            crawl("one crate, I am near", 1, 55.5, { 32 }, nil, "copy", false)
            crawl("one crate, I am far", 1, 59.5, { 32 }, nil, "copy", true)
            crawl("three in a row, counter and tables", 1, 59.5, { 34, 24, 40 }, nil, "copy", true)
            crawl("three in a row, I am near", 1, 57.5, { 34, 24, 40 }, nil, "copy", false)
            crawl("boards and a crate", 1, 59.5, { 32 }, 2, "copy", true)
            crawl("floor 2, two in a row", 2, 59.5, { 32, 32 }, nil, "copy", true)
            check(string.find(crawl("after a leap along the wall", 1, 59.5, { 32, 32 }, nil, "copy", true, function() for y = 54, 60 do solid[K(51, y, 0)] = true end end), "mv_climbcrawl_in_r"), "after a leap the other arm")
            for name, h in pairs({ ["two crates high"] = 64, ["a thing without a top"] = 0 }) do begin(45.5, 55.5, 0, 57.5, 55.5, 1) house(1, 60, 0, nil, function() crate(52, 32, 1) crate(53, h, 1) end) s = watch(500, inside) check(not s.done and zed.zz == 0, name .. " behind the first: it stays down") P.toServer("remove", {}) run(5) end
            -- seen from another floor (owner, 2026-12-29, tests HWA1, HDF1, HDF3)
            begin(45.5, 55.5, 0, 55.5, 55.5, 1) house(1, 60) local c = getCell()
            check(P.viewAcross(c, 52.6, 55.5, 1, 47.5, 55.5, 0), "out of the upstairs window down to it: seen") check(P.viewAcross(c, 47.5, 55.5, 0, 52.6, 55.5, 1), "and the other way round")
            check(not P.viewAcross(c, 52.6, 57.5, 1, 47.5, 57.5, 0), "a wall between: not seen") check(not P.viewAcross(c, 57.5, 55.5, 1, 51.5, 55.5, 0), "deep in the room the floor hides it")
            P.toServer("remove", {}) run(5)
            -- nothing to stand on under the window: it leaps along the wall (owner, 2026-12-29, batch 35). y1..y2 = that much of the ground is shut
            local function gap(name, n, y1, y2, want, never, opt)
                opt = opt or {}
                begin(45.5, opt.zy or 55.5, 0, 55.5, 55.5, n)
                house(n, 60, opt.boards, opt.form, function() for y = y1, y2 do solid[K(51, y, 0)] = true end if opt.pre then opt.pre(n) end end)
                if opt.form then me.fx, me.fy = 1, 0 end
                local y0 = nil
                s = watch(2500, function(k) if zed.zz > 0.1 and y0 == nil then y0 = zed.y end return inside(k) end)
                local order = table.concat(s.order, " ")
                check(s.done and zed.zz == n and win.broken, name .. ": in through the window, floor " .. zed.zz .. " at " .. zed.x .. "," .. zed.y .. " " .. order)
                for _, k in ipairs(want) do check(s.anims[k], name .. ": " .. k .. " in " .. order) end
                for _, k in ipairs(never or {}) do check(not s.anims[k], name .. ": no " .. k .. " in " .. order) end
                check(s.jump < 0.12 and s.hop < 0.6 and s.held and s.inside, name .. ": smooth, never falls: " .. s.jump .. " " .. s.hop .. tostring(s.held) .. tostring(s.inside) .. tostring(s.where)) check(not said("error"), name .. ": no error")
                P.toServer("remove", {}) run(5)
                return y0
            end
            local from = gap("floor 1, a leap to its right", 1, 54, 60, { "mv_climbleap_r", "mv_climbup_1_window_r" }) check(from and from < 54, "from the left: " .. tostring(from))
            from = gap("floor 1, a leap to its left", 1, 50, 56, { "mv_climbleap", "mv_climbup_1_window" }) check(from and from > 56, "from the right: " .. tostring(from))
            from = gap("floor 2, across and up", 2, 54, 60, { "mv_climbleapup_r" }, { "mv_climbleap", "mv_climbleapup" }) check(from and from < 54, "from the left: " .. tostring(from))
            gap("floor 5, across and up", 5, 50, 56, { "mv_climbleapup", "mv_climbround" })
            gap("boards", 2, 54, 60, { "mv_climbleapup_r", "mv_climbkick" }, nil, { boards = 2 }) check(kicks == 2, "boards after a leap: " .. kicks .. " kicks")
            gap("the copy", 2, 54, 60, { "mv_copy_change", "mv_climbleapup_r" }, nil, { form = "copy" })
            from = gap("one tile off", 1, 55, 60, { "mv_climbside_r" }, { "mv_climbleap_r" }) check(from and near(from, 54.5), "one tile, no leap: " .. tostring(from))
            -- the lowest floor of that side is open: it jumps past it
            local function open() for y = 52, 58 do flat(cell, 52, y, 0).objs = {} end end
            for _, n in ipairs({ 2, 3, 6 }) do from = gap("open below, floor " .. n, n, 0, -1, { "mv_climbup_1_window" }, { "mv_climbleap", "mv_climbleapup" }, { pre = open }) check(from and math.abs(from - 55.5) < 0.6, "straight up: " .. tostring(from)) end
            -- the wall beside it stands 3 tiles farther out: across the corner
            from = gap("a wall farther out", 2, 48, 56, { "mv_climbleapup" }, nil, { zy = 60.5, pre = function(n) block(49, 57, 51, 64, n, "WN", "WW") end }) check(from and from > 57, "it began on the other wall: " .. tostring(from))
            -- as the Havisham Hotel: it stands on a terrace, the tower's lowest floor there is set back
            begin(48.5, 55.5, 2, 55.5, 55.5, 4) house(4, 60, 0, nil, function() block(46, 52, 51, 58, 2) for y = 52, 58 do up[K(52, y, 2)].objs = {} end end)
            local free = false s = watch(1500, function(k) if zed.zz % 1 > 0 and rawget(zed, "hangs") ~= true then free = true end return inside(k) end) check(s.done and win.broken and s.anims.mv_climbup_1_window and s.jump < 0.12 and s.hop < 0.6 and not free, "from a terrace past an open floor: floor " .. zed.zz .. " " .. s.jump .. " " .. s.hop .. tostring(free) .. " " .. table.concat(s.order, " ")) P.toServer("remove", {}) run(5)
            -- the work of one frame: a window high up with nowhere to begin
            do
                begin(45.5, 55.5, 0, 55.5, 55.5, 20) house(20, 60, 0, nil, function() block(52, 30, 60, 80, 20, "WN", "WW") for y = 30, 80 do solid[K(51, y, 0)] = true end end) P.toServer("remove", {})
                local get, n = cell.getGridSquare, 0 cell.getGridSquare = function(...) n = n + 1 return get(...) end
                local ways = P.leapWays(cell, { rx = 52, ry = 55, dx = -1, dy = 0, tz = 20, edge = "window" }, 0) cell.getGridSquare = get
                check(#ways == 0 and n < 6000, "20 floors up, nowhere to begin: " .. #ways .. " ways, squares read: " .. n) run(5)
            end
            -- nothing to begin on at all: it stays down
            begin(45.5, 55.5, 0, 55.5, 55.5, 2) house(2, 60, 0, nil, function() for y = 40, 70 do solid[K(51, y, 0)] = true end for x = 51, 62 do solid[K(x, 51, 0)] = true solid[K(x, 59, 0)] = true end for y = 51, 59 do solid[K(61, y, 0)] = true end end) s = watch(500, inside) check(not s.done and zed.zz == 0 and not said("error"), "no wall it can get to: it stays down") P.toServer("remove", {}) run(5)
            begin(45.5, 55.5, 0, 55.5, 55.5, 2) house(2, 60) s = watch(1500, inside) check(s.done and not has(s, "climbleap") and s.anims.mv_climbup_2_window, "ground under the window: straight up, no leaps") P.toServer("remove", {}) run(5)
            -- the test menu's "run to a point" (owner, 2026-12-29): I stay outside, in god mode, it goes to the square I marked. The menu: only in debug mode, inside the game's own
            do
                local marks, halos, shown = 0, {}, 0 P.madMenu = P.madMenu or function() end
                getWorldMarkers = function() return { addGridSquareMarker = function() marks = marks + 1 return { remove = function() marks = marks - 1 end } end } end
                begin(45.5, 55.5, 0, 38.5, 55.5, 0) house(2, 60) P.toServer("remove", {}) run(5)
                local god, halo, texts = me.isGodMod, me.setHaloNote, getText me.isGodMod = function() return true end me.setHaloNote = function(_, x) halos[#halos + 1] = x end getText = function(x) return x end
                local sq = cell:getGridSquare(57, 55, 2)
                local function menuOf(debug)
                    local all = {}
                    local function menu(name) local m = { name = name, options = {} } all[#all + 1] = m
                        function m:addOption(n, target, fn, a) local o = { name = n, target = target, fn = fn, a = a, on = m } m.options[#m.options + 1] = o return o end
                        function m:addSubMenu(o, sub) o.subOption = sub end function m:getSubMenu(x) return x end
                        function m:getOptionFromName(n) for _, o in ipairs(m.options) do if o.name == n then return o end end end return m end
                    ISContextMenu = { getNew = function() return menu("sub") end }
                    isDebugEnabled = function() return debug end getMouseX, getMouseY = function() return 57.5 end, function() return 55.5 end screenToIsoX, screenToIsoY = function(_, x) return x end, function(_, _, y) return y end
                    local top = menu("top") if debug then top:addSubMenu(top:addOption("ContextMenu_Debug"), menu("debug")) end
                    fire("OnFillWorldObjectContextMenu", 0, top, {}, false)
                    return top, all
                end
                local function pick(all, what) for _, m in ipairs(all) do for _, o in ipairs(m.options) do if string.find(o.name, what, 1, true) then return o end end end end
                local top = menuOf(false) check(#top.options == 0, "not in debug mode: no Mimic test menu")
                local top2, all = menuOf(true) check(#top2.options == 1 and pick(all, "Mimic test") and pick(all, "Mimic test").on.name == "debug", "debug mode: inside the Debug menu")
                local mark = pick(all, "Mark here on floor 2") check(mark and mark.target == sq and pick(all, "Mark here on floor 0") and not pick(all, "Mark here on floor 3") and not pick(all, "runs to the point"), "the floors under the mouse, none in the air")
                mark.fn(mark.target, mark.a) check(marks == 1 and P.point ~= nil, "marked")
                local _, all2 = menuOf(true) local go = pick(all2, "A new one 8 tiles ahead") me.fx, me.fy = 1, 0
                local make = addZombiesInOutfit addZombiesInOutfit = function(...) local l = make(...) zed.zz = 0 zed.getZ = function(s) return s.zz end zed.setZ = function(s, v) s.zz = v end zed.setbClimbing = function(s, v) s.hangs = v end return l end
                go.fn(go.target, go.a) addZombiesInOutfit = make
                zed.setAlphaAndTarget = function(_, n, a) if n == 0 and a == 1 then shown = shown + 1 end end
                s = watch(2500, function() return halos[#halos] == "Mimic: it is at the point" end)
                local order = table.concat(s.order, " ") check(s.done and zed.zz == 2 and T.dist(zed.x, zed.y, 57.5, 55.5) < 2 and win.broken and s.anims.mv_climbup_2_window and me.x == 38.5, "to the point through the window, I stay outside: floor " .. zed.zz .. " " .. order)
                check(s.jump < 0.12 and s.hop < 0.6 and s.held and s.inside and shown > 50, "smooth, and shown all the way: " .. s.jump .. " " .. s.hop .. " " .. shown) run(100) check(T.dist(zed.x, zed.y, 57.5, 55.5) < 2 and not said("error"), "it stays there")
                P.markPoint(cell:getGridSquare(44, 55, 0)) P.runToPoint(false) check(marks == 1, "the old mark is gone") s = watch(800, function() return halos[#halos] == "Mimic: no way up or down to it" end) check(s.done and zed.zz == 2, "no stairs down from there: it says so, " .. tostring(halos[#halos]))
                zed.x, zed.y, zed.zz = 46.5, 60.5, 0 P.runToPoint(false) s = watch(800, function() return halos[#halos] == "Mimic: it is at the point" end) check(s.done, "a point on the ground")
                local _, all3 = menuOf(true) local after = pick(all3, "True form: run at me") after.fn() s = watch(600, function() return T.dist(zed.x, zed.y, 38.5, 55.5) < 2 end) check(s.done, "run at me: to me again, not the point")
                me.isGodMod, me.setHaloNote, getText = god, halo, texts P.toServer("remove", {}) run(5)
            end
            -- stairs as well: whatever is shorter. Their foot is at (sx, 60), the way in beside it
            local function stairsAt(sx) for y = 57, 59 do local q = flat(cell, sx, y, 0) q.HasStairs = function() return true end q.HasStairTopNorth = function() return y == 57 end q.getApparentZ = function(_, _, fy) return (59 - y + 1 - fy) / 3 end local u = up[K(sx, y, 1)] u.TreatAsSolidFloor = function() return false end u.isFree = u.TreatAsSolidFloor end end
            local function noStairs(sx) for y = 57, 59 do local q = flat(cell, sx, y, 0) q.HasStairs, q.HasStairTopNorth, q.getApparentZ = nil, nil, nil end end
            local function both(form, sx, zx, x2, watching)
                begin(zx, 55.5, 0, 55.5, 55.5, 1) block(52, 59, x2, 62, 1) house(1, x2, 0, form) stairsAt(sx)
                for y = 58, 59 do for x = 52, x2 do walls[K(x, y, 0) .. ">" .. K(x, y - 1, 0)], walls[K(x, y - 1, 0) .. ">" .. K(x, y, 0)] = nil, nil end end
                for x = 52, x2 do up[K(x, 59, 1)].objs = {} end
                walls[K(x2, 60, 0) .. ">" .. K(x2 + 1, 60, 0)], walls[K(x2 + 1, 60, 0) .. ">" .. K(x2, 60, 0)] = nil, nil          -- the door is on the far side
                if watching then SM.isCouldSee = function() return true end me.fx, me.fy = -1, 0 else me.fx, me.fy = 1, 0 end
                s = watch(2500, function(k) if watching then local d = math.max(0.1, T.dist(zed.x, zed.y, me.x, me.y)) me.fx, me.fy = (zed.x - me.x) / d, (zed.y - me.y) / d end return zed.zz == 1 end) SM.isCouldSee = nil noStairs(sx) P.toServer("remove", {}) run(5)
                return table.concat(s.order, " ")
            end
            local order = both("true", 75, 45.5, 80) check(s.done and win.broken and s.anims.mv_climbup_1_window, "the stairs on the far side of a big house: in through the window, " .. order)
            order = both("true", 60, 68.5, 62) check(s.done and not win.broken and not has(s, "window"), "the stairs near, the window round the house: the stairs, " .. order)
            order = both("copy", 75, 45.5, 80) check(s.done and win.broken and s.anims.mv_copy_change and not has(s, "mv_changeback"), "the copy, unseen: its true form at the wall and in through the window, though there are stairs, " .. order)
            order = both("copy", 60, 45.5, 64) check(s.done and win.broken, "a smaller house, unseen: the window, " .. order)
            order = both("copy", 60, 45.5, 64, true) check(not s.done and not win.broken and not s.anims.mv_copy_change and not has(s, "^sprint_"), "the copy while I watch from upstairs: it stays where it is, stairs or not (test HFL1), " .. order)
            instanceof = realInst for x = 52, 80 do for y = 52, 62 do houses[K(x, y, 0)] = nil end end
        end
        cell.getGridSquare, cell.createNewGridSquare = flat, nil for _, q in ipairs(touched) do q.objs = {} end solid, walls, fences = {}, {}, {} me.getZ, me.getCurrentSquare = function() return 0 end, nil fresh() P.toServer("remove", {}) run(5)
    end
    if PART ~= "doors" then roofs() end
    end
    -- stage 2 (RM-26): a mirror sees me, it comes from 100 tiles away, and how it ends
    local function hunting()
        local V, realProps = SandboxVars.FMGThingsInTheDark, rawget(SM, "getProperties")
        ISWorldObjectContextMenu, Keyboard = ISWorldObjectContextMenu or {}, Keyboard or { KEY_SPACE = 57 }
        isKeyDown, isMouseButtonDown = isKeyDown or function() return false end, isMouseButtonDown or function() return false end
        local ghosts, realGhost = {}, P.ghostRun P.GHOST = P.GHOST or {} P.ghostRun = function(way, z, fx, fy) ghosts[#ghosts + 1] = { way = way, fx = fx, fy = fy } end
        local water = false NOW = NOW + 500000      -- the test before this one called the haunting's clock with later times
        function SM:isOutside() return true end function SM:getProperties() return { has = function() return water end } end
        area = { -100, -100, 300, 300 }
        local function rec() return P.savedProbe().haunt.P1 end
        local function begin(stage, x, y)
            fresh() P.toServer("remove", {}) P.savedProbe().haunt, P.savedProbe().recs, walls, solid = nil, nil, {}, {} T.forgetMirrors()
            me.x, me.y, me.fx, me.fy = x or 50.5, y or 60.5, 0, 1 me.Say = function(_, s) me.line = s end
            me.stats[CharacterStat.PANIC], me.stats[CharacterStat.STRESS] = 0, 0 zed = nil logs = {} everPlayed = {} V = SandboxVars.FMGThingsInTheDark
            local hour = HOURS % 24 if hour < 15.5 or hour > 19 then HOURS = HOURS + (39.5 - hour) % 24 end          -- half past ten in the evening
            P.toServer("hauntmenu", { stage = stage }) run(1)
        end
        local function out() local m = P.mimicOut() return m ~= nil and m.hunt == true end
        local function untilOut(n) for i = 1, n do run(1) if out() then return i end end return nil end
        -- the mirror
        local cues, C0 = {}, T.Client local realCue = C0.playCue C0.playCue = function(a) cues[#cues + 1] = a.s cues.at = NOW end
        begin(1) local sq = cell:getGridSquare(50, 50, 0) sq:AddTileObject(IsoObject.new(cell, sq, "mirrorS")) T.forgetMirrors()
        me.y = 63.5 run(100) check(heard("Wail") == 0, "13 tiles from a mirror: silent") me.y = 58.5 run(100) local n, w = heard("Wail") check(n == 1 and near(w.x, 50.5) and near(w.y, 50.5) and near(w.vol, 0.3), "8 tiles: it wails, softly: " .. tostring(w and w.vol)) check(rec().stage == 1, "not in its view yet") check(P.wailAt(10.1) == 0 and P.wailAt(9.9) > 0.05 and P.wailAt(9.9) < 0.15 and P.wailAt(1) == 1 and P.wailAt(0.4) == 1 and P.wailAt(1.5) < 1, "from 10 tiles on, in full at 1 tile")
        me.y = 48.5 run(100) check(rec().stage == 1, "behind it: nothing") me.x, me.y = 55.5, 51.5 run(100) check(rec().stage == 1 and P.wailing() > 0.5, "beside it: only louder, " .. P.wailing())
        me.isGodMod = function() return true end me.x, me.y = 50.5, 53.5 run(60) check(rec().stage == 1, "god mode: it doesn't see me") me.isGodMod = function() return false end me.fy = 1 run(60)
        check(rec().stage == 2 and P.hauntStage == 2 and said("the mirror at 50,50 has seen"), "in its view with my back to it: stage 2") check(P.STAGE_ICONS[2] and P.STAGE_ICONS[2].name == "Am I going MAD?!?, is that me?", "its icon")
        check(me.stats:get(CharacterStat.PANIC) == 100 and me.stats:get(CharacterStat.STRESS) == 1, "full panic and stress") me.stats[CharacterStat.PANIC], me.stats[CharacterStat.STRESS] = 20, 0.1 run(20) check(me.stats:get(CharacterStat.PANIC) == 100 and me.stats:get(CharacterStat.STRESS) == 1, "and they stay there")
        -- what the mirror does then (owner, 2026-12-28): impact and laugh together, quiet idle for 60 s, the wailing gone after 15 s
        check(#cues == 1 and (cues[1] == "FMGTitD_AngelLostSoul" or cues[1] == "FMGTitD_AngelDuel"), "an Angel's movement sound, once: " .. table.concat(cues, " ")) local at0 = cues.at check(cues[1] == "FMGTitD_AngelLostSoul", "Lost Soul") local laughed, idled, last, up, both, over, full, quiet
        zed = nil for _ = 1, 5000 do
            if P.mimicOut() then P.mimicRemove("sim: not now") end run(1) local ln = heard("MirrorLaugh") local n2, i2 = heard("Idle") local v, el = P.wailing(), NOW - at0
            if last and v > last + 0.001 then up = true end last = v if ln > 0 then laughed = el if n2 > 0 then both = true end end if n2 > 0 then idled = idled or el if i2.vol > 0.351 then both = true end if i2.vol > 0.349 then full = el end elseif idled then quiet = quiet or el end
            if heard("Wail") == 0 then over = over or el end
        end
        local bang = 0 check(laughed and laughed - P.MIRROR.LAUGH >= bang - 60 and laughed - P.MIRROR.LAUGH < bang + 60 and everPlayed.MirrorLaugh == 1, "with its bang the laugh, once: until " .. tostring(laughed)) check(idled and idled - laughed < 100 and not both, "then its idle sound, quieter: after " .. tostring(idled)) check(full and full - idled > 59500 and full - idled < 60500, "for 60 s: until " .. tostring(full)) check(quiet and quiet - full > 9500 and quiet - full < 10500, "then a slow end: " .. tostring(quiet))
        check(over and over > 14800 and over < 15200 and not up, "the wailing only fades, gone after " .. tostring(over)) check(#cues == 1 and heard("Idle") == 0 and heard("MirrorLaugh") == 0, "and then it is quiet")
        -- every mirror, only from the next night on, each player for themselves (owner, 2026-12-28)
        local sqs = {} cues = {}
        begin(1) for i = 1, 5 do sqs[i] = cell:getGridSquare(46 + i, 50, 0) sqs[i]:AddTileObject(IsoObject.new(cell, sqs[i], "mirrorS")) end T.forgetMirrors() me.x, me.y = 49.5, 47.5 run(120) check(heard("Wail") == 4 and rec().stage == 1, "five mirrors near: the nearest four wail, " .. heard("Wail"))
        rec().wake = HOURS - HOURS % 24 + 39 P.toServer("hauntmenu", {}) check(string.find(me.line, string.format("quiet for %.1f more hours", rec().wake - HOURS), 1, true), "it says when: " .. me.line) P.onClient("haunt", { stage = 1, wail = P.mirrorsAwake(rec()) }) run(150) check(heard("Wail") == 0, "before their night: silent") me.y = 53.5 run(60) check(rec().stage == 1 and #cues == 0, "and they don't see me") me.y = 47.5 rec().wake = nil
        local h0 = HOURS HOURS = HOURS - HOURS % 24 + 24 + 5 me.y = 53.5 run(60) check(rec().stage == 1 and not P.mirrorsAwake(rec()), "at noon: they don't see me") HOURS = HOURS + 10.5 P.toServer("xp", { on = true }) run(60) check(P.mirrorsAwake(rec()) and rec().stage == 1, "at night, but Fought off Death: neither") P.toServer("xp", { on = false }) HOURS = h0 rec().quiet = 0 me.y = 47.5 run(60)
        local p2 = body(player("P2", 49.5, 53.5)) for k, v in pairs(me) do if type(v) == "function" and rawget(p2, k) == nil then p2[k] = v end end p2.fx, p2.fy, p2.worn, p2.inv, p2.data, p2.str, p2.bool, p2.vars, p2.mult, p2.says = 0, 1, {}, bag(), {}, {}, {}, {}, {}, {}
        local h, oneOnly = P.savedProbe().haunt, T.players T.players = function() return { me, p2 } end h.P2 = { stage = 1, quiet = 0 } run(60) check(h.P2.stage == 2 and rec().stage == 1, "P2 steps in front: stage 2 for P2 alone") me.y = 53.5 run(60) check(rec().stage == 2 and h.P2.stage == 2, "then I do: my own stage 2")
        for i = 1, 5 do sqs[i].objs = {} end T.forgetMirrors()
        -- whoever sees the Mimic, copy or true form
        begin(-1) P.toServer("spawn", { x = 50.5, y = 55.5 }) run(20) h = P.savedProbe().haunt h.P2 = nil p2.x, p2.y = 48.5, 52.5 P.onServer(p2, "sighted", {}) check(h.P2 and h.P2.stage == 1, "P2 sees my copy: stage 1") h.P2.stage = 0 P.onServer(p2, "sighted", {}) check(h.P2.stage == 1, "from stage 0 too") P.onServer(p2, "sighted", {}) check(h.P2.stage == 1, "stage 1 stays 1") h.P2.stage = 2 P.onServer(p2, "sighted", {}) check(h.P2.stage == 2, "stage 2 stays 2")
        h.P2.stage = nil P.onServer(p2, "xp", { on = true }) P.onServer(p2, "sighted", {}) check(h.P2.stage == nil, "Fought off Death: nothing") P.onServer(p2, "xp", { on = false }) P.onServer(me, "sighted", {}) check(rec() == nil or rec().stage == nil, "nothing for its victim") P.toServer("remove", {}) P.onServer(p2, "sighted", {}) check(h.P2.stage == nil, "none out: nothing")
        begin(-1) p2.x, p2.y = 48.5, 70.5 P.onServer(p2, "spawn", { x = 50.5, y = 52.5 }) run(60) check(P.mimicOut() and P.mimicOut().victim == "P2" and (rec() == nil or rec().stage == nil), "P2's Mimic behind my back: nothing") me.fx, me.fy = 0, -1 run(60) check(rec() and rec().stage == 1 and said("I see somebody's Mimic"), "I turn round and see it: stage 1") P.toServer("remove", {}) P.savedProbe().recs = nil
        -- both at stage 2 at the same time: one each, and each only after its own victim (owner, 2026-12-28)
        begin(2) p2.x, p2.y, p2.fx, p2.fy = 110.5, 60.5, 0, 1 P.savedProbe().haunt.P2 = { stage = 2, quiet = 0 }
        local a, b for _ = 1, 1300 do run(1) a, b = P.mimicOf("P1"), P.mimicOf("P2") if a and b then break end end
        check(a and b and a.zed ~= b.zed and select(2, P.mimicOut()) == 2, "two Mimics out at once")
        if a and b then
            local za, zb, sa, sb = a.zed, b.zed, false, false local da, db = T.dist(za.x, za.y, me.x, me.y), T.dist(zb.x, zb.y, p2.x, p2.y)
            check(da < 40 and db < 40, "each 36 tiles from its own: " .. da .. " / " .. db)
            local realMe = getSpecificPlayer      -- each player's own game moves their Mimic: the two take turns
            for i = 1, 1000 do getSpecificPlayer = function(n) if (n or 0) == 0 then return i % 2 == 0 and p2 or me end return nil end run(1) sa, sb = sa or T.dist(za.x, za.y, me.x, me.y) < 11, sb or T.dist(zb.x, zb.y, p2.x, p2.y) < 11 if sa and sb then break end end getSpecificPlayer = realMe
            check(sa and sb, "each runs up to its own victim: " .. T.dist(za.x, za.y, me.x, me.y) .. " / " .. T.dist(zb.x, zb.y, p2.x, p2.y))
            check(T.dist(zb.x, zb.y, me.x, me.y) > 40 and T.dist(za.x, za.y, p2.x, p2.y) > 40, "and to nobody else") check(P.isMimic(za) and P.isMimic(zb), "both are known as Mimics")
            local hp = b.hp P.mimicRemove("sim", "P1") run(3) check(not listed[za] and listed[zb] and P.mimicOf("P2") == b and b.hp == hp, "mine goes, the other one stays")
            P.setStage("P1", nil, "sim") run(3) check(rec().stage == nil and P.savedProbe().haunt.P2.stage == 2 and P.mimicOf("P2") == b, "my stage 2 over: P2's goes on")
            P.setStage("P2", nil, "sim") run(3) check(not listed[zb] and P.mimicOut() == nil, "then P2's too")
        end
        T.players = oneOnly C0.playCue = realCue sq.objs = {} T.forgetMirrors()
        -- its way
        begin(2) check(not out() and T.dist(rec().hunt.x, rec().hunt.y, me.x, me.y) > 98, "sets out 100 tiles away") local t0 = NOW local took = untilOut(1200)
        local d = took and T.dist(zed.x, zed.y, me.x, me.y) or 0 check(took and d > 34 and d < 40, "gets its body 36 tiles away: " .. d) check(NOW - t0 > 9500 and NOW - t0 < 12500, "after 64 tiles at 6 a second: " .. NOW - t0) check(took and not P.inSight(zed.x, zed.y, 0), "where I don't look")
        check(P.mimicOut().hp == 20 and P.mimicOut().delay == 0.5, "health and delay from the settings") local seen = {} for _ = 1, 700 do run(1) seen[zed.vars.fmgTitDMimicAnim or ""] = true if P.isTrue(zed) then break end end
        check(seen.sprint_handgun and P.isTrue(zed), "sprints all the way to me and changes")
        P.toServer("remove", {}) check(rec().stage == nil and not out(), "the menu's remove ends it") run(50)
        -- killed: over, Fought off Death
        begin(2) V.MimicHealth, V.MimicDelay = 3, 1.5 rec().hunt = nil untilOut(1200) check(P.mimicOut().hp == 6 and P.mimicOut().delay == 1.5, "other settings") V.MimicHealth, V.MimicDelay = nil, nil
        zed.x, zed.y, me.fy = me.x, me.y - 14, -1 run(3) V.MimicDamageTiles = 16 for _ = 1, 10 do if listed[zed] then zed.x, zed.y = me.x, me.y - 14 hit() end end V.MimicDamageTiles = nil
        check(said("KILLED") and said("of 6 left") and rec().stage == nil and listed[zed], "14 tiles away with the reach set to 16: killed, stage 2 is over") run(90) check(not listed[zed] and deaths > 0, "and it still dies properly") check(P.buffed("P1") and P.xpOn == true, "Fought off Death")
        me.stats[CharacterStat.PANIC] = 30 run(30) check(me.stats:get(CharacterStat.PANIC) == 30, "panic may fall") P.toServer("hauntmenu", {}) check(string.find(me.line, "no Mimic can touch you for 5.0 days"), "it says so: " .. me.line) P.toServer("xp", { on = false })
        -- left behind: on paper again, with its wounds, and after me
        begin(2) untilOut(1200) P.mimicOut().hp, P.mimicOut().kicks = 7, 2 me.x = me.x + 150 run(3) check(not out() and rec().stage == 2 and rec().hunt.hp == 7, "I am 150 tiles off: it is left behind") check(P.savedProbe().recs.P1 == nil, "and doesn't wait there")
        took = untilOut(1500) check(took and P.mimicOut().hp == 7 and P.mimicOut().kicks == 2, "it comes after me, wounds and kicks kept") me.x = me.x + 150 run(3) rec().hunt.kicks = 3 run(3) check(rec().stage == nil and said("drove it off"), "after the third kick: it is gone for good")
        -- a vehicle (owner, 2026-12-28, tests CA1, CA3)
        begin(2) me.getVehicle = function() return {} end run(900) check(not out() and T.dist(rec().hunt.x, rec().hunt.y, me.x, me.y) < 37, "in a car: it waits near") P.toServer("hauntmenu", {}) check(string.find(me.line, "in a vehicle"), "says why: " .. me.line)
        me.getVehicle = function() return nil end run(60) check(out(), "I get out: there it is")
        do
            local car = function() return {} end local none = function() return nil end local function anim() return zed.vars.fmgTitDMimicAnim end
            local function face(back) local d = math.max(0.1, T.dist(me.x, me.y, zed.x, zed.y)) me.fx, me.fy = (zed.x - me.x) / d * (back and -1 or 1), (zed.y - me.y) / d * (back and -1 or 1) end
            local function laughs() for e in pairs(playing) do if e.name == "Laugh" then return true end end return false end
            local function near8(d) begin(2) untilOut(1200) zed.x, zed.y = me.x, me.y - (d or 8) face() run(3) end
            -- farther than 10 tiles: it runs away, as the copy it is
            begin(2) untilOut(1200) zed.x, zed.y = me.x, me.y - 15 face() run(3) logs, ghosts, everPlayed = {}, {}, {} me.getVehicle = car local x0, y0, seen, far, laughed = zed.x, zed.y, {}, 0, false
            local real, steps, mostSteps = P.canStep, 0, 0 P.canStep = function(...) steps = steps + 1 return real(...) end
            for _ = 1, 900 do steps = 0 run(1) mostSteps = math.max(mostSteps, steps) if not out() then break end seen[anim()] = true far = T.dist(zed.x, zed.y, me.x, me.y) laughed = laughed or P.isTrue(zed) end P.canStep = real
            check(mostSteps <= 9 * P.SEEK.SLICE, "the way it runs is looked for a few squares a frame, most steps asked in one: " .. mostSteps)
            check(said("it runs off") and not out() and far >= 39, "15 tiles off when I get in: it runs away until it is 40 tiles off, " .. far) check(seen.sprint_handgun and not laughed and not seen.mv_laugh and not everPlayed.Laugh, "as the copy it is, without a laugh")
            check(rec().stage == 2 and rec().away and rec().away >= 60000 and rec().away <= 180000 and #ghosts == 0 and not said("drove it off"), "the stage stays, the wait begins, no smoke, and I didn't drive it off")
            me.getVehicle = none
            -- within 10: it changes where it stands, laughs twice, then watches; it never follows
            near8() me.getVehicle = car x0, y0 = zed.x, zed.y local t0, laugh, stand = nil, 0, false
            for _ = 1, 700 do run(1) if anim() == "mv_laugh" then t0 = t0 or NOW laugh = NOW - t0 end if t0 and anim() == "mv_stand" then stand = true end end
            check(P.isTrue(zed) and T.dist(x0, y0, zed.x, zed.y) < 0.1, "8 tiles off: it changes on the spot") check(math.abs(laugh - 2 * P.LAUGH_MS) < 200 and stand, "laughs twice, then only watches: " .. laugh)
            me.x = me.x + 4 face() run(200) check(out() and T.dist(x0, y0, zed.x, zed.y) < 0.1, "I drive on a little: it stays where it is")
            local hp = P.mimicOut().hp logs = {} for _ = 1, 5 do hit() end check(P.mimicOut().hp == hp and said("sits in a vehicle"), "nothing hurts it meanwhile")
            local did = {} zed.setVehicle4TestCollision = function(_, v) did.v = v == nil end health = 6 run(1) check(did.v and health == P.BODY_HP, "no car can hit it") me.getVehicle = none did.v = nil run(1) check(did.v, "whoever drives, I needn't sit in it")
            check(P.busy({ getCurrentActionContextStateName = function() return "vehicleCollision-onground" end }) ~= nil, "a body a car threw down isn't moved about")
            -- I keep looking: after the minute it leaves in smoke
            near8() me.getVehicle = car ghosts, clouds = {}, {} run(2300) check(out(), "I keep looking: still there after 46 seconds") run(900) local r = rec() check(not out() and P.mimicOut() == nil and r.stage == 2, "after a minute it is gone, the stage stays")
            check(#ghosts == 1 and near(ghosts[1].fx, me.x) and #clouds > 0 and #ghosts[1].way > 1 and T.dist(ghosts[1].way[#ghosts[1].way].x, ghosts[1].way[#ghosts[1].way].y, me.x, me.y) > 12, "in smoke that races off, away from me")
            check(r.away >= 60000 and r.away <= 180000, "1 to 3 minutes: " .. r.away) local w0 = r.away run(100) check(r.away == w0, "they don't begin before I am out") me.getVehicle = none r.away = 300000 run(500) check(r.away > 289000 and r.away < 291000, "now they run: " .. r.away) P.toServer("hauntmenu", {}) check(string.find(me.line, "after 4.8 more minutes"), "it says so: " .. me.line)
            local V, rr = SandboxVars.FMGThingsInTheDark, ZombRand
            V.MimicWaitMin, V.MimicWaitMax = 2, 2 me.getVehicle = car run(2) check(r.away == 120000, "back in: it begins again, by the sandbox: " .. tostring(r.away)) V.MimicWaitMin, V.MimicWaitMax = 5, 4 run(200) check(r.away == 120000, "one time per sitting") me.getVehicle = none run(2) me.getVehicle = car
            ZombRand = function(n) return n - 1 end run(2) check(r.away == 300000, "the boxes the wrong way round work too: " .. r.away) ZombRand = rr V.MimicWaitMin, V.MimicWaitMax = nil, nil
            local lo, hi = 1e9, 0 for _ = 1, 300 do local t = P.huntWait() lo, hi = math.min(lo, t), math.max(hi, t) end check(lo >= 60000 and hi <= 180000 and hi - lo > 60000, "random between 1 and 3 minutes: " .. lo .. " to " .. hi) me.getVehicle = none r.away = 1000 r.hunt.hp, r.hunt.kicks = 9, 1 local day = HOURS HOURS = HOURS + 12 run(1500) check(r.away <= 0 and not out(), "by day none sets out") P.toServer("hauntmenu", {}) check(string.find(me.line, "from 22:00 on"), "it says when: " .. me.line)
            HOURS = day + 24 local most = 0 took = nil for i = 1, 1500 do run(1) local _, n = P.mimicOut() most = math.max(most, n) if out() and took == nil then took = i end if took and i > took + 100 then break end end check(took and took > 400 and P.mimicOut().hp == 9 and P.mimicOut().kicks == 1 and most == 1, "at night one comes again from 100 tiles away, its wounds kept: " .. tostring(took))
            -- I look at it and get out within the minute: it leaps
            near8() me.getVehicle = car for _ = 1, 700 do run(1) if anim() == "mv_laugh" then break end end check(P.isTrue(zed), "in the car again") local leapt = false me.getVehicle = none for _ = 1, 200 do run(1) if anim() == "mv_leap" then leapt = true break end end check(leapt, "I get out: it leaps at once") P.toServer("remove", {}) run(200)
            -- I look away: gone, its laugh goes on where it stood and dies away; out within the minute: from behind, 40 tiles off
            near8() P.mimicOut().hp = 7 me.getVehicle = car for _ = 1, 700 do run(1) if anim() == "mv_laugh" then break end end run(20) ghosts, everPlayed, logs = {}, {}, {} local laughed = NOW face(true) run(40)
            check(not out() and rec().hid and rec().stage == 2 and #ghosts == 1, "I look away: gone at once, a shadow runs off") check(said("laugh goes on") and not everPlayed.Laugh and laughs(), "the laugh it was at goes on") face() for _ = 1, 600 do if not laughs() then break end run(1) end laughed = NOW - laughed check(not laughs() and laughed > 7500 and laughed < 9800, "to its end, though I look back, and no longer: " .. laughed)
            P.toServer("hauntmenu", {}) check(string.find(me.line, "waits for you to get out"), "it says so: " .. me.line) run(250) check(not out(), "it stays away while I sit there")
            me.getVehicle = none face() local came = nil for i = 1, 200 do run(1) if out() then came = i break end end d = came and T.dist(zed.x, zed.y, me.x, me.y) or 0 local ahead = came and (zed.x - me.x) * me.fx + (zed.y - me.y) * me.fy or 1
            check(came and d > 37 and d < 42 and ahead < 0, "I get out: there it is, behind me, " .. d) check(came and P.mimicOut().hp == 7 and rec().hid == nil and rec().away == nil, "its wounds kept") run(100) check(came and T.dist(zed.x, zed.y, me.x, me.y) < d - 5, "and it comes running")
            -- it only watches by now: no laugh when I look away
            near8() me.getVehicle = car local was = false for _ = 1, 900 do run(1) if anim() == "mv_laugh" then was = true elseif was then break end end run(60) logs, ghosts = {}, {} face(true) run(40) check(was and not out() and #ghosts == 1 and not said("laugh goes on") and not laughs(), "looked away after its laughs: a shadow, no laugh")
            -- looked away and stayed in: after the minute the 5 minutes, as ever
            near8() me.getVehicle = car for _ = 1, 700 do run(1) if anim() == "mv_laugh" then break end end run(20) face(true) run(40) check(rec().hid, "looked away again") run(2900) check(rec().hid == nil and rec().away ~= nil, "a minute in the car: it has left") me.getVehicle = none run(200) check(not out(), "and doesn't come when I get out then")
            -- driving about before it ever got near; god mode: it waits
            begin(2) me.getVehicle = car run(3100) check(rec().away ~= nil and not out(), "a minute in the car with it still on its way: gone too") P.toServer("hauntmenu", { away = true }) check(rec().away == 0, "the menu's shortcut") me.getVehicle = none check(untilOut(1200), "the next one comes")
            me.isGodMod = function() return true end me.getVehicle = car run(400) check(out() and not P.isTrue(zed), "god mode: no change at the car, and it doesn't run off") me.isGodMod = function() return false end me.getVehicle = none
            -- 04:00: it runs off, and the next one comes at 22:00 (owner, 2027-01-01)
            local function dawn() HOURS = HOURS - HOURS % 24 + 21.01 end
            begin(2) untilOut(1200) local hp0, far2 = P.mimicOut().hp, 0 P.mimicOut().hp, P.mimicOut().kicks = hp0 - 3, 1 logs = {} dawn()
            for _ = 1, 3000 do run(1) if out() then far2 = math.max(far2, T.dist(zed.x, zed.y, me.x, me.y)) else break end end
            check(not out() and said("04:00: it runs off") and said("the night is over") and far2 >= 39, "04:00: it runs until it is 40 tiles off, " .. far2)
            check(rec().stage == 2 and rec().hunt and rec().hunt.hp == hp0 - 3 and rec().hunt.kicks == 1, "the stage, its wounds and its kicks stay")
            run(4000) HOURS = HOURS + 9 run(4000) check(not out() and rec().stage == 2, "by day none comes") check(string.find(P.huntPlan(me, rec()), "from 22:00 on", 1, true), "the menu says so: " .. P.huntPlan(me, rec()))
            HOURS = HOURS - HOURS % 24 + 15.05 rec().quiet = 0 check(untilOut(2500) ~= nil and P.mimicOut().hp == hp0 - 3, "22:00: it is back, with its wounds")
            begin(2) run(20) check(not out(), "still on its way") dawn() run(3000) check(not out() and rec().away ~= nil, "on its way at 04:00: it turns round")
            -- in the middle of a fight, in its true form
            begin(2) untilOut(1200) zed.x, zed.y = me.x + 12, me.y P.toServer("turn", { to = "true" }) run(15) check(P.mimicOut() and P.mimicOut().form == "true", "it has changed") logs = {} dawn()
            local held2 = 0 for _ = 1, 4000 do run(1) if not out() then break end held2 = held2 + 1 end check(not out() and rec() and rec().stage == 2 and said("the night is over"), "while it charges at me: it turns and runs off, after " .. held2 * 0.02 .. " s")
            -- nothing from the victim's game for a minute
            begin(2) untilOut(1200) local realRun = P.runOff P.runOff = function() end dawn() run(2900) check(out(), "its victim's game is silent") run(200) check(not out() and rec().stage == 2, "a minute later it is gone in smoke") P.runOff = realRun
        end
        -- no way from there
        begin(2) untilOut(1200) local zx, zy = zed.x, zed.y for x = -1, 1 do for y = -1, 1 do if x ~= 0 or y ~= 0 then solid[K(math.floor(zx) + x, math.floor(zy) + y, 0)] = true end end end
        local realBreach = P.breach P.breach = function() return true end for _ = 1, 26 do run(50) P.toServer("cross", { x = 0, y = 0, x2 = 0, y2 = 0, z = 0 }) end check(not said("comes from another side") and out(), "beating on something for 26 s: it isn't stuck") P.breach = realBreach
        local t1 = NOW for _ = 1, 1100 do run(1) if said("comes from another side") then break end end check(said("comes from another side") and NOW - t1 < 12500, "walled in for 10 s: from another side, " .. NOW - t1) check(said("no way to you: it stands at") and said("no; ") , "the log says where it stood and what is round it") run(100) check(out() and T.dist(zed.x, zed.y, zx, zy) > 15, "there it is") solid = {}
        local dice = ZombRand for i = 0, 7 do ZombRand = function(n) return (i * 45 + 10) % n end begin(2) untilOut(1200) local ax, ay = zed.x, zed.y for x = -1, 1 do for y = -1, 1 do if x ~= 0 or y ~= 0 then solid[K(math.floor(ax) + x, math.floor(ay) + y, 0)] = true end end end
            run(900) local back = nil for _ = 1, 400 do run(1) if said("comes from another side") and out() then back = T.dist(zed.x, zed.y, ax, ay) break end end check(back and back > 25, "walled in, coming from " .. i * 45 + 10 .. " degrees: well away from there, " .. tostring(back)) solid = {} end ZombRand = dice
        -- no room, water all round; another one is out; switched off; 2 days
        begin(2) water = true run(1500) check(not out() and said("no room for it"), "water everywhere: it waits") water = false run(100) check(out(), "then it comes")
        begin(2) P.toServer("spawn", { x = 50.5, y = 52.5 }) P.toServer("set", { fight = false }) run(900) check(not out(), "another one is out: it waits its turn") P.toServer("remove", {}) run(100) check(out(), "now")
        V.Mimics = false run(80) check(not out() and P.mimicOut() == nil, "Mimics off: gone") me.stats[CharacterStat.PANIC] = 10 run(30) check(me.stats:get(CharacterStat.PANIC) == 10, "no panic from it either") V.Mimics = nil
        begin(2) untilOut(1200) ghosts, clouds = {}, {} HOURS = HOURS + 48.1 run(60) check(rec().stage == 1 and not out(), "2 days: back to stage 1, it leaves ") check(#ghosts == 1 and #clouds > 0, "in smoke, not just gone (test S31)")
        begin(1) check(P.mirrorsAwake(rec()), "stage 1 from the menu at night: the mirrors are awake") HOURS = HOURS + 12 check(not P.mirrorsAwake(rec()), "by day they are quiet (test S21)") HOURS = HOURS + 12 check(P.mirrorsAwake(rec()), "and awake again the next night")
        -- I die of something else; its shot kills me; it takes me over
        begin(2) untilOut(1200) me.isDead = function() return true end run(3) check(rec().stage == 2 and rec().hunt == nil and not out(), "I die another way: the stage stays") me.isDead = function() return false end run(3) check(rec().hunt and T.dist(rec().hunt.x, rec().hunt.y, me.x, me.y) > 98, "it sets out again for the next one")
        untilOut(1200) P.mimicOut().shotAt = NOW me.isDead = function() return true end run(3) check(rec().stage == nil and P.afraid("P1"), "its shot: over, and the next one fears reflections") P.setFear(me, false)
        -- another floor, from far off: first to me, no search for stairs in every frame
        begin(2) untilOut(1200) me.getZ = function() return 1 end local scans, real = 0, P.stairsTo P.stairsTo = function(...) scans = scans + 1 return real(...) end run(450) d = T.dist(zed.x, zed.y, me.x, me.y) check(d < 10.5 and d > 2 and not P.isTrue(zed), "I am upstairs with no stairs near: it comes up to me and waits, " .. d) check(scans <= 6, "looks for stairs every 3 s only: " .. scans) P.stairsTo = real
        -- I am upstairs, nothing leads to me and I look at it: it stands there for good, nobody takes it to another side (v0.5.49)
        begin(2) untilOut(1200) me.getZ = function() return 1 end SM.isCouldSee = function() return true end zed.x, zed.y = me.x, me.y - 15 me.fx, me.fy = 0, -1 run(100) logs = {} local same, sx, sy = zed, zed.x, zed.y
        run(math.ceil(P.HUNT.STUCK / 20) + 200) check(zed == same and listed[zed] and P.mimicOf("P1") ~= nil and T.dist(zed.x, zed.y, sx, sy) < 0.1 and not said("comes from another side"), "it waits while I watch from upstairs, for " .. P.HUNT.STUCK / 1000 .. " s and more: " .. T.dist(zed.x, zed.y, sx, sy)) SM.isCouldSee = nil
        -- the Mimic's zones (RM-31)
        do
            local S, rooms, realWorld = T.Server, {}, getWorld
            local grid = { getRoomsIntersecting = function(_, x, y, w, h, out)
                for _, r in ipairs(rooms) do if r.x < x + w and r.x + r.w > x and r.y < y + h and r.y + r.h > y then
                    table.insert(out.l, { getName = function() return r.name or "room" end, getZ = function() return r.z end, getRects = function() return list({ { getX = function() return r.x end, getY = function() return r.y end, getW = function() return r.w end, getH = function() return r.h end } }) end })
                end end
            end }
            local base = realWorld and realWorld() or {}
            getWorld = function() return setmetatable({ getMetaGrid = function() return grid end }, { __index = base }) end
            ArrayList = { new = function() local l = {} return { l = l, size = function() return #l end, get = function(_, i) return l[i + 1] end } end }
            S.data = S.data or S.getData()
            local waits = function() return P.savedProbe().zoneMimics or {} end
            local function floor(z) me.getZ = function() return z end end
            local function zone(set, purpose, x1, y1, x2, y2) S.data.zones = { Z1 = { name = "test", purpose = purpose, x1 = x1 or 40, y1 = y1 or 40, x2 = x2 or 80, y2 = y2 or 80, settings = set } } end
            local function new(set, stage)
                begin(stage or -1, 120.5, 60.5) P.savedProbe().zoneMimics = nil floor(0) me.getVehicle = function() return nil end me.isGodMod = function() return false end
                for k in pairs(upper) do upper[k] = nil end map = {}
                for x = 50, 57 do for y = 50, 57 do upper[K(x, y, 1)] = true end end
                rooms = { { x = 50, y = 50, w = 8, h = 8, z = 1 }, { x = 50, y = 50, w = 8, h = 8, z = 0 }, { x = 60, y = 50, w = 8, h = 8, z = -1 } }
                zone(set, "mimicSpawn")
            end
            local function wait(ms) run(math.ceil(ms / 20)) end

            -- restarts
            new({ chance = 100, max = 2, copies = 0 }) wait(3000) check(#waits() == 0, "nothing during play")
            for i = 1, 4 do P.zoneStart() check(#waits() == math.min(i, 2), "restart " .. i .. ": one more, at most 2, got " .. #waits()) end
            for _, r in ipairs(waits()) do check(r.z == 1 and r.x >= 50 and r.x <= 57 and r.y >= 50 and r.y <= 57, "upstairs, in a room") end
            wait(3000) check(P.mimicOut() == nil, "nobody near: no body")
            S.data.zones.Z1.settings.max = 1 S.zoneKinds.mimicSpawn.tidy() check(#waits() == 1, "a lower maximum: extra ones go")
            zone({ chance = 100, max = 2, copies = 0 }, "mimicSpawn", 70, 70, 80, 80) S.zoneKinds.mimicSpawn.tidy() check(#waits() == 0, "redrawn elsewhere: gone")
            P.zoneStart() check(#waits() == 0 and said("no rooms upstairs"), "no upstairs in it: none, and the log says so")
            check(string.find(S.zoneKinds.mimicSpawn.saved("Z1", S.data.zones.Z1), "no rooms upstairs"), "the window says so too")
            new({ chance = 100, max = 20, copies = 0 }) table.insert(rooms, { x = 60, y = 60, w = 16, h = 16, z = 1, name = "emptyoutside" }) for _ = 1, 20 do P.zoneStart() end
            local roof = 0 for _, r in ipairs(waits()) do if r.x >= 60 then roof = roof + 1 end end check(#waits() == 20 and roof == 0, "never on a roof or balcony, got " .. roof .. " of " .. #waits())
            new({ chance = 0, max = 2, copies = 0 }) P.zoneStart() check(#waits() == 0, "chance 0: none")
            new({ chance = 50, max = 20, copies = 0 }) local realRand, s2, n = ZombRand, 11, 0 ZombRand = function(m) s2 = s2 * 48271 % 2147483647 return s2 % m end
            for _ = 1, 200 do P.savedProbe().zoneMimics = nil P.zoneStart() n = n + #waits() end ZombRand = realRand check(n > 70 and n < 130, "chance 50%: " .. n .. " of 200 restarts")

            -- copies off: it stands there till somebody sees it
            local function standing(stage)
                new({ chance = 100, max = 1, copies = 0 }, stage) P.zoneStart() me.x, me.y = 53.5, 75.5 me.fx, me.fy = 0, 1 floor(0) wait(1500)
                if P.mimicOut() then zed.getZ = function() return 1 end end
                return P.mimicOut()
            end
            local m = standing() check(m and m.lurk and m.form == "true" and zed and listed[zed] and P.hauntStage ~= 1, "I am near: it stands there, nothing happened yet")
            check(math.floor(zed.x) == waits()[1].x and math.floor(zed.y) == waits()[1].y, "on its tile") check(#waits() == 1 and S.zoneKinds.mimicSpawn.spots("Z1")[1].w == nil, "still the zone's, a full square on the map")
            wait(3000) check(rec().stage == nil and heard("Idle") == 0, "from below I don't see it")
            me.x = 150.5 wait(2000) check(P.mimicOut() == nil and #waits() == 1, "I leave: no body, but it waits on") me.x = 53.5 me.y = 75.5 wait(2500) check(P.mimicOut() ~= nil, "back again: there it is") zed.getZ = function() return 1 end me.fy = -1 wait(1000) check(rec().stage == nil and not P.mimicOut().lurk.open, "facing it from the floor below: not seen")
            -- god mode: it doesn't stir
            local function meet() floor(1) me.x, me.y = zed.x, zed.y + (zed.y < 54 and 3 or -3) me.fx, me.fy = 0, zed.y > me.y and 1 or -1 end
            me.isGodMod = function() return true end meet() wait(1500) check(rec().stage == nil and P.mimicOut() and not P.mimicOut().lurk.open and #waits() == 1, "god mode: seen, it doesn't stir") P.toServer("lurknoticed", { of = "P1" }) check(rec().stage == nil and not P.mimicOut().lurk.open, "nor when told so: the server refuses")
            me.isGodMod = function() return false end me.stats[CharacterStat.PANIC] = 0 local z = zed wait(700)
            check(rec().stage == 1 and me.stats:get(CharacterStat.PANIC) == 100 and me.stats:get(CharacterStat.STRESS) == 1, "I see it: stage 1, panic and stress, got " .. tostring(rec().stage)) check(#waits() == 0, "met: no longer the zone's")
            wait(1200) check(z.vars.fmgTitDMimicAnim == "mv_laugh" and everPlayed.Laugh == 1, "it laughs, got " .. tostring(z.vars.fmgTitDMimicAnim)) wait(5000) check(not listed[z] or T.dist(z.x, z.y, me.x, me.y) > 3.5, "and runs")
            P.zoneStart() check(#waits() == 1, "the next restart adds another")
            -- hosted the game's height for it can be a hair below its floor (test HZS3)
            m = standing() zed.getZ = function() return 0.98 end meet() wait(800) check(rec().stage == 1 and #waits() == 0, "a hair below its floor: noticed all the same, got " .. tostring(rec().stage))
            logs = {} m = standing() zed.getAlpha = function() return 0.1 end meet() wait(2500) check(rec().stage == nil and said("too faint"), "too faint: not noticed, and the log says why")
            -- stages 1 and 2, the buff, a vehicle
            m = standing(1) check(m ~= nil, "at stage 1 it stands there too") meet() wait(800) check(rec().stage == 1 and #waits() == 0, "seen at stage 1: stays 1")
            m = standing() m.zed.x = m.zed.x P.setStage("P1", 2, "test") rec().hunt = nil wait(1500) check(P.mimicOf("P1") == nil or P.mimicOf("P1").hunt, "at stage 2: it makes room for my own") check(#waits() == 1, "and waits for others")
            local realBuff = P.buffed P.buffed = function() return true end m = standing() check(m == nil and #waits() == 1, "Fought off Death: none for me") P.buffed = realBuff
            -- hit at it without seeing
            m = standing() P.toServer("vanish", {}) check(m.lurk.open and rec().stage == 1 and #waits() == 0, "struck at: as if seen")
            -- somebody else sees it first
            m = standing() p2.x, p2.y = 53.5, 53.5 p2.getAccessLevel = p2.getAccessLevel or function() return "" end P.onServer(p2, "lurknoticed", { of = "P1" }) check(P.savedProbe().haunt.P2 and P.savedProbe().haunt.P2.stage == 1 and rec().stage == nil and m.lurk.open, "somebody else sees it first: stage 1 for them, not for me") P.savedProbe().haunt.P2 = nil

            -- by day it is only a line (owner, 2027-01-01)
            m = standing() local night = HOURS HOURS = HOURS - HOURS % 24 + 21.01 wait(1500) check(P.mimicOut() == nil and not listed[z] and #waits() == 1 and rec().stage == nil, "04:00: it is gone, and waits on") wait(5000) check(P.mimicOut() == nil, "nobody there by day")
            check(string.find(S.zoneKinds.mimicSpawn.note(me), "22:00 to 04:00", 1, true), "the window says why") HOURS = night + 24 wait(2500) check(P.mimicOut() ~= nil, "the next night it stands there again")
            new({ chance = 100, max = 1, copies = 1 }) P.zoneStart() HOURS = HOURS - HOURS % 24 + 21.01 me.x, me.y = 53.5, 80.5 wait(3000) check(P.mimicOut() == nil and rec().stage == nil and #waits() == 1, "one that may copy: nothing by day either") HOURS = night + 48
            -- copies on
            new({ chance = 100, max = 1, copies = 1 }) P.zoneStart() me.x, me.y = 53.5, 98.5 wait(1500) check(P.mimicOut() == nil and rec().stage == nil, "40 tiles and more: nothing")
            me.getVehicle = function() return {} end me.x, me.y = 53.5, 80.5 wait(1500) check(P.mimicOut() == nil and rec().stage == nil, "driving by: nothing") me.getVehicle = function() return nil end
            me.isGodMod = function() return true end wait(1500) check(P.mimicOut() == nil, "god mode: nothing") me.isGodMod = function() return false end
            wait(1100) m = P.mimicOut() check(rec().stage == 2 and m and m.hunt and m.form == "copy" and #waits() == 0, "within 40 tiles, another floor: stage 2, a copy of me") check(m and T.dist(m.zed.x, m.zed.y, 53.5, 53.5) < 8, "from where it waited")
            new({ chance = 100, max = 1, copies = 1 }) P.zoneStart() me.x, me.y = 53.5, 85.5 p2.x, p2.y = 53.5, 62.5 P.savedProbe().haunt.P2 = nil local both = T.players T.players = function() return { me, p2 } end wait(1100) T.players = both check(P.savedProbe().haunt.P2 and P.savedProbe().haunt.P2.stage == 2 and rec().stage == nil, "the nearest player") P.setStage("P2", nil, "test") p2.x, p2.y = 48.5, 70.5
            m = standing() S.data.zones.Z1.settings.copies = 1 wait(2500) check(rec().stage == 2 and P.mimicOf("P1") and P.mimicOf("P1").hunt, "switched on while it stands there: it copies")

            -- the haunt zone: where the first visit may come
            new() S.data.zones = {} me.x, me.y = 60.5, 60.5 check(P.mayBegin(me), "no haunt zone: anywhere") zone({ chance = 100 }, "mimicHaunt", 40, 40, 80, 80) check(P.mayBegin(me), "inside it") me.x = 81.5 check(not P.mayBegin(me), "outside: no first visit") me.x = 80.9 check(P.mayBegin(me), "its last tile counts")
            local inHouse, realCfg = P.isInside, T.cfg P.isInside = function() return true end T.cfg = function(k) if k == "MimicNightChance" then return 100 elseif k == "MimicStartDay" then return 1 end return realCfg(k) end
            local r = P.hauntOf("P1") r.night, r.due, r.stage = nil, nil, nil me.x = 100.5 wait(1200) check(r.night == nil and r.due == nil, "a night outside it: not picked, and nothing used up")
            P.toServer("hauntmenu", {}) check(string.find(me.line, "outside every Mimic Haunt Zone"), "the menu says so: " .. me.line)
            me.x = 60.5 wait(1200) check(r.due ~= nil, "I walk in later that night: it comes") r.due = HOURS me.x = 100.5 logs = {} wait(1200) check(r.due > HOURS - 0.2 and not said("the door at") and r.stage == nil, "I left again: it doesn't come to me there")
            r.stage, r.night, r.due = 0, nil, nil wait(1200) check(r.due ~= nil, "at stage 0 it comes anywhere") r.stage, r.due = nil, nil
            -- its own chance instead of the sandbox setting (owner, 2026-12-31), at once
            local function set(c, box) me.x = 60.5 S.data.zones = { MHZ1 = { name = "t", purpose = "mimicHaunt", x1 = 40, y1 = 40, x2 = 80, y2 = 80, settings = c and { chance = c } } } if box then S.data.zones.MHZ2 = { name = "u", purpose = "mimicHaunt", x1 = 50, y1 = 50, x2 = 70, y2 = 70, settings = { chance = box } } end r.night, r.due, r.stage = nil, nil, nil end
            local cfg, day = 100, 1 T.cfg = function(k) if k == "MimicNightChance" then return cfg elseif k == "MimicStartDay" then return day end return realCfg(k) end
            set(0) wait(1200) check(r.due == nil and r.night == nil, "sandbox 100%, zone 0%: nothing, and the night isn't used up")
            cfg = 0 set(100) wait(1200) check(r.due ~= nil, "sandbox 0%, zone 100%: it comes")
            set(0, 100) wait(1200) check(r.due ~= nil, "two zones over each other: the higher chance")
            S.data.zones = {} r.night, r.due = nil, nil wait(1200) check(r.due == nil, "no zone: the sandbox chance (0%)")
            local n2, rr, s3 = 0, ZombRand, 7 ZombRand = function(m) s3 = s3 * 48271 % 2147483647 return s3 % m end set() cfg = 100
            for k = 1, 400 do r.night, r.due = nil, nil P.hauntTick(NOW + k * 1000) if r.due then n2 = n2 + 1 end end ZombRand = rr NOW = NOW + 401000 check(n2 > 15 and n2 < 75, "a zone without a value: 10%, got " .. n2 .. " of 400")
            set(100) r.night = math.floor(HOURS / 24) wait(1200) check(r.due == nil, "not picked tonight") local text = S.zoneKinds.mimicHaunt.saved("MHZ1", S.data.zones.MHZ1, me) wait(1200) check(r.due ~= nil, "a zone is saved: picked anew the same night") check(string.find(text, "from now on") and not string.find(text, "Fought"), "the window says so: " .. text)
            -- why nothing comes: the window and the log say it (test ZS3)
            local note = S.zoneKinds.mimicHaunt.note check(note(me) == nil, "nothing in the way") day = 90 set(100) wait(1200) check(r.due == nil and string.find(note(me), "start on day 90") and S.zoneKinds.mimicSpawn.note(me) == nil, "the first day of the sandbox settings still counts, and it says so") day = 1
            me.isGodMod = function() return true end check(string.find(note(me), "God mode"), "god mode") me.isGodMod = function() return false end
            local buff = P.buffed P.buffed = function() return true, 60 end check(string.find(note(me), "Fought off Death.*2.5 more days"), "the buff: " .. tostring(note(me)))
            new({ chance = 100, max = 1, copies = 0 }) P.zoneStart() me.x, me.y = 53.5, 75.5 logs = {} wait(2500) local lines = 0 for _, l in ipairs(logs) do if string.find(l, "doesn't come for P1: Fought off Death", 1, true) then lines = lines + 1 end end check(lines == 1 and P.mimicOut() == nil, "the log says why, once, got " .. lines) P.buffed = buff
            wait(1500) check(P.mimicOut() ~= nil, "without the buff it stands there")
            P.savedProbe().zoneMimics = { { zone = "Z7", x = 1, y = 1, z = 1 } } S.zoneKinds.mimicSpawn.renamed(function(id) return id == "Z7" and "MSZ1" or id end) check(waits()[1].zone == "MSZ1", "its Mimics follow a new id")
            P.isInside, T.cfg = inHouse, realCfg

            S.data.zones, P.savedProbe().zoneMimics = {}, nil for k in pairs(upper) do upper[k] = nil end getWorld = realWorld P.toServer("remove", {})
        end
        P.ghostRun = realGhost begin(-1) SM.getProperties = realProps area = { 0, 0, 120, 120 } P.savedProbe().haunt = nil fresh() P.toServer("remove", {}) run(5)
    end
    if PART ~= "mimic" and PART ~= "doors" and PART ~= "roofs" then hunting() end
    -- multiplayer: the wait for a dead Mimic must not count against the next one (test MP14)
    local asked, realSend = 0, sendClientCommand
    isClient = function() return true end
    sendClientCommand = function(_, _, command) if command == "noshow" then asked = asked + 1 end end
    local function told(id) P.onClient("state", { id = id, victim = T.playerKey(me), form = "copy", copying = true, delay = 0.5, hp = 20 }) end
    told(7) run(100) P.onClient("gone") run(200) told(8) run(20) check(asked == 0, "a new Mimic gets its own 3 seconds to arrive")
    run(150) check(asked == 1, "one that never comes is asked for again: " .. asked)
    -- a busy server's zombie ids run past 32767 into negative numbers; only -1 means "no id" (Thunderdome, 2027-01-01)
    P.onClient("gone") asked = 0
    local far = addZombiesInOutfit(50, 52):get(0)
    function far:getOnlineID() return -31865 end function far:isRemoteZombie() return true end
    told(-31865) check(P.isMimic(far), "a Mimic with a negative id is known as one")
    run(200) check(asked == 0, "a Mimic with a negative id is found, not asked for again: " .. asked)
    P.onClient("gone") function far:getOnlineID() return -1 end
    told(-1) check(not P.isMimic(far), "-1 is no id") run(200) check(asked == 1, "without an id it is asked for again: " .. asked)
    listed[far] = nil
    P.onClient("gone") isClient = function() return false end sendClientCommand = realSend
    instanceof, getWorld = realInstance, oldWorld
end
end

for _, l in ipairs(errors) do check(false, "log: " .. l) end
for _, l in ipairs(logs) do if string.find(l, "error") or string.find(l, "failed") then check(false, "log: " .. l) end end
realPrint(checks .. " checks, " .. fails .. " failed")
return fails
