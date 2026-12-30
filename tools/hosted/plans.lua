-- Run by plans.js: PROPS (tile properties) and HostedPlans.lua stand before this file.
local realPrint = print
print = function() end
Events = setmetatable({}, { __index = function(t, k) local e = { Add = function() end } rawset(t, k, e) return e end })
isServer, isClient, getTimestampMs = function() return false end, function() return false end, function() return 0 end
ZombRand = function() return 0 end
CharacterTrait, CharacterStat, SandboxVars, MapObjects = {}, {}, {}, { OnLoadWithSprite = function() end, OnNewWithSprite = function() end }
IsoFlagType, IsoObjectType, IsoPropertyType = {}, {}, {}
for _, t in ipairs({ IsoFlagType, IsoObjectType }) do setmetatable(t, { __index = function(_, k) return k end }) end
for _, d in ipairs({ "N", "S", "E", "W" }) do IsoPropertyType["LADDER_" .. d] = "ladder" .. d end
instanceof = function(o, k) return o ~= nil and o.kind == k end
for _, f in ipairs({ "", "MimicProbe", "MimicProbe2", "MimicProbeActions", "MimicProbeClimb", "MimicProbeLeaps", "MimicProbeMoves", "MimicProbeScene", "MimicProbe3" }) do runFile("shared/FMGThingsInTheDark" .. f .. ".lua") end
local T, P, H = FMGThingsInTheDark, FMGThingsInTheDark.MimicProbe, FMGHosted

local OM, SM, map, tags = {}, {}, {}, {}
OM.__index, SM.__index = OM, SM
function OM:getProperties() local o = self return { has = function(_, k) return o.is[k] ~= nil end, get = function(_, k) return o.is[k] end } end
function OM:getSprite() local o = self return { getName = function() return o.name end, getProperties = function() return o:getProperties() end } end
function OM:getAttachedAnimSprite() return nil end
function OM:getSurfaceOffsetNoTable() return tonumber(self.is.Surface or 0) end
function OM:getModData() return {} end
function OM:getContainer() return self.is.container and {} or nil end
function OM:isNorth() return self.edge == "N" end
function OM:isDoor() return false end
function OM:isBlockAllTheSquare() return false end
function OM:isLocked() return self.locked == true end
function OM:isLockedByKey() return false end
function OM:isBarricaded() return self.boards ~= nil end
function OM:isInvincible() return false end
function OM:isHoppable() return self.is.HoppableN ~= nil or self.is.HoppableW ~= nil end
function OM:isTallHoppable() return false end
function SM:getX() return self.x end
function SM:getY() return self.y end
function SM:getZ() return self.z end
function SM:getObjects() local o = self.objs return { size = function() return #o end, get = function(_, i) return o[i + 1] end } end
local COLLIDE = { collideN = { "WallN", "WallNW", "WallNTrans", "WindowN" }, collideW = { "WallW", "WallNW", "WallWTrans", "WindowW" } }
function SM:has(k)
    for _, o in ipairs(self.objs) do
        if o.is[k] ~= nil then return true end
        for _, w in ipairs(COLLIDE[k] or {}) do if o.is[w] ~= nil then return true end end
    end
    return false
end
function SM:HasStairs() return self:has("stairsBN") or self:has("stairsMN") or self:has("stairsTN") end
function SM:HasStairTopNorth() return self:has("stairsTN") end
function SM:HasStairTopWest() return false end
function SM:isFree() return self:HasStairs() or (self:has("solidfloor") and not (self:has("solid") or self:has("solidtrans") or self:has("tree"))) end
function SM:TreatAsSolidFloor() return self:has("solidfloor") or self:HasStairs() end
function SM:isVehicleIntersecting() return false end
function SM:getBuilding() return nil end
function SM:getLadder() for _, o in ipairs(self.objs) do if o.kind == "ladder" then return o end end end
local cell = { getGridSquare = function(_, x, y, z) return map[x .. "," .. y .. "," .. z] end }
getCell = function() return cell end
-- what of that kind stands on the edge between two neighbours
local function on(a, b, test)
    if math.abs(a.x - b.x) + math.abs(a.y - b.y) ~= 1 then return nil end
    local north, sq = a.x == b.x, (a.x > b.x or a.y > b.y) and a or b
    for _, o in ipairs(sq.objs) do if test(o, north) then return o end end
end
local function wall(o, n) return o.is[n and "WallN" or "WallW"] ~= nil or o.is[n and "WallNTrans" or "WallWTrans"] ~= nil end
local function straight(a, b, test)          -- slantwise too, as the game does
    if a.x == b.x or a.y == b.y then return on(a, b, test) ~= nil end
    local c, d = map[a.x .. "," .. b.y .. "," .. a.z], map[b.x .. "," .. a.y .. "," .. a.z]
    return (c == nil or on(a, c, test) or on(c, b, test)) ~= nil and (d == nil or on(a, d, test) or on(d, b, test)) ~= nil
end
function SM:isWallTo(b) return straight(self, b, wall) end
function SM:getWindowTo(b) return on(self, b, function(o, n) return o.kind == "IsoWindow" and (o.edge == "N") == n end) end
function SM:isWindowTo(b) return self:getWindowTo(b) ~= nil end
function SM:getDoorTo(b) return on(self, b, function(o, n) return o.kind == "IsoDoor" and (o.edge == "N") == n end) end
function SM:isDoorBlockedTo(b) return self:getDoorTo(b) ~= nil end
function SM:getHoppableTo(b) return on(self, b, function(o, n) return o.is[n and "HoppableN" or "HoppableW"] ~= nil or o.is[n and "WindowN" or "WindowW"] ~= nil end) end

local function at(x, y, z)
    local k = x .. "," .. y .. "," .. z
    map[k] = map[k] or setmetatable({ x = x, y = y, z = z, objs = {} }, SM)
    return map[k]
end
local KIND = { door = "IsoDoor", window = "IsoWindow", built = "IsoThumpable", tree = "IsoTree", ladder = "ladder" }
local WAY = { fence = function(m) return H.TILE[m.sprite][m.edge] end, stairs = function(m) return m.sprite end, grave = function(m) return H.TILE.grave[m.sprite] end }
local function build(plan, args)
    map, tags = {}, {}
    for x = -2, H.SITE + 1 do for y = -2, H.SITE + 1 do table.insert(at(x, y, 0).objs, setmetatable({ name = "grass", is = { solidfloor = "" } }, OM)) end end
    H.PLANS[plan]({ put = function(kind, x, y, z, m)
        m = m or {}
        if x < 0 or y < 0 or x >= H.SITE or y >= H.SITE then error(plan .. ": " .. kind .. " outside the site") end
        local function add(name, k)
            if type(name) ~= "string" then error(plan .. ": no tile for " .. kind) end
            local is = {}
            for n, v in pairs(PROPS[name] or error("no properties for " .. name)) do is[n] = v end
            if is.windowN or is.windowW then is = {} end
            if is.doorN or is.doorW then is = {} end
            local o = setmetatable({ name = name, is = is, kind = k, edge = m.edge, locked = m.locked, boards = m.boards }, OM)
            table.insert(at(x, y, z).objs, o)
            if m.tag then tags[m.tag] = o end
        end
        if kind == "door" then add(H.TILE.doorway[m.edge]) elseif kind == "window" then add(H.TILE.frame[m.edge]) end
        local t = H.TILE[kind]
        add(WAY[kind] and WAY[kind](m) or type(t) == "table" and t[m.edge] or t, KIND[kind])
    end }, args or {})
end

-- The whole way from a to b as words: "wall", "wall window", "leaps 2 window", "jump", "crawl", "ladder", "stairs", then what it goes through on its last floor.
local CAN = { door = true, window = true, low = true, tall = true, smash = true }
local function way(from, to, copy)
    local x, y, z, words = from[1] + 0.5, from[2] + 0.5, from[3] or 0, {}
    local tx, ty, tz = to[1] + 0.5, to[2] + 0.5, to[3] or 0
    local function through(ax, ay)
        local w, whole = P.wayThrough(cell, x, y, ax, ay, z, CAN, P.SEEK.MOST)
        for _, n in ipairs(w) do if n.cross then words[#words + 1] = n.cross end end
        return whole
    end
    for _ = 1, 12 do
        if z == tz and through(tx, ty) then return table.concat(words, ", ") end
        if z == tz and z == 0 then return table.concat(words, ", ") .. " NO WAY" end
        local s, n = P.wayUp(cell, x, y, z, tx, ty, tz, copy == true, copy ~= "seen" and CAN or nil), 0
        while not s.step() do n = n + 1 if n > 20000 then return "never done" end end
        local g = s.g
        if g == nil then return table.concat(words, ", ") .. " NOTHING" end
        if not through(g.ax, g.ay) then return table.concat(words, ", ") .. " CAN'T REACH ITS FOOT" end
        words[#words + 1] = (g.to < g.z and "down " or "") .. (g.kind or "stairs") .. (g.kind == "wall" and " " .. g.edge .. (g.jump and " jump" or "") .. ((g.leaps or 0) > 0 and " " .. g.leaps .. " leaps" .. (g.lx * g.c + g.ly * g.c > 0 and " east" or " west") or "") .. (g.crawl and " crawl " .. g.crawl.n or "") or "")
            .. (g.n > 1 and " x" .. g.n or "")
        x, y, z = g.bx, g.by, g.to
        x, y = math.floor(x) + 0.5, math.floor(y) + 0.5
    end
    return table.concat(words, ", ") .. " ..."
end

local bad, count = 0, 0
local function expect(plan, args, from, to, want, copy)
    count = count + 1
    build(plan, args)
    local ok, is = pcall(way, from, to, copy)
    is = tostring(is)
    local good = ok and (is == want or (string.sub(want, 1, 1) == "~" and string.find(is, string.sub(want, 2)) ~= nil))
    if not good then bad = bad + 1 end
    if VERBOSE or not good then realPrint((good and "ok  " or "BAD ") .. plan .. (copy and " (copy)" or "") .. " " .. table.concat(from, ",") .. " > " .. table.concat(to, ",") .. ": " .. is .. (good and "" or "   WANTED: " .. want)) end
end
expect("field", {}, { 11, 2 }, { 11, 20 }, "")
expect("course", {}, { 11, 2 }, { 11, 27 }, "low, door, smash, smash, smash, smash")
expect("copycourse", {}, { 11, 2 }, { 11, 18 }, "door, smash")
expect("thick", {}, { 11, 3 }, { 11, 14 }, "smash")
expect("bodycourse", {}, { 11, 2 }, { 11, 26 }, "door, door, window, low, tall")
expect("twodoors", {}, { 11, 22 }, { 13, 11 }, "door")
expect("openway", {}, { 11, 20 }, { 11, 11 }, "")
expect("never", {}, { 11, 20 }, { 13, 11 }, "~NO WAY")
expect("look", {}, { 13, 21 }, { 13, 13 }, "window")
expect("shutin", {}, { 13, 22 }, { 13, 11 }, "window")
expect("panels", {}, { 12, 4 }, { 12, 11 }, "")
expect("panels", {}, { 12, 11 }, { 12, 5 }, "")
expect("counters", {}, { 8, 8 }, { 14, 11 }, "")
expect("shelter", {}, { 15, 11 }, { 15, 20 }, "")
for _, form in ipairs({ false, true }) do expect("roof", {}, { 15, 23 }, { 15, 15, 1 }, "wall flat", form) end
expect("roofs", {}, { 10, 11 }, { 16, 5, 1 }, "wall low")
expect("roofs", {}, { 16, 5, 1 }, { 5, 5, 1 }, "down wall low, wall flat")
expect("roofs", {}, { 5, 5, 1 }, { 5, 16, 3 }, "~wall flat x3$")
expect("roofs", {}, { 5, 16, 3 }, { 10, 11 }, "down wall flat x3")
expect("roofs", {}, { 10, 11 }, { 16, 16, 6 }, "wall flat x6")
expect("ladders", {}, { 5, 18 }, { 5, 8, 2 }, "wall flat x2")
expect("ladders", {}, { 5, 18 }, { 5, 8, 2 }, "ladder x2", true)
expect("ladders", {}, { 5, 10, 2 }, { 5, 18 }, "down ladder x2", true)
expect("ladders", {}, { 20, 18 }, { 20, 8, 2 }, "wall flat x2", true)
expect("house", {}, { 15, 18 }, { 15, 12, 1 }, "wall window")
expect("house", {}, { 7, 17 }, { 7, 10, 1 }, "stairs")
expect("house", {}, { 7, 17 }, { 7, 10, 1 }, "stairs", true)
expect("house", {}, { 7, 10, 1 }, { 8, 18 }, "down stairs")
expect("house", { fridge = true }, { 15, 18 }, { 15, 11, 1 }, "stairs")
expect("house", { nowindow = true }, { 8, 17 }, { 12, 10, 1 }, "stairs")
expect("high", {}, { 13, 20 }, { 14, 12, 5 }, "stairs, stairs, stairs, stairs, stairs")
for n = 1, 3 do expect("facade", { n = n }, { 14, 20 }, { 14, 11, n }, "wall window" .. (n > 1 and " x" .. n or "")) end
expect("facade", { n = 1, boards = 2 }, { 14, 20 }, { 14, 11, 1 }, "wall window")
expect("facade", { n = 1, block = "right" }, { 14, 20 }, { 14, 11, 1 }, "~leaps")
expect("facade", { n = 1, block = "left" }, { 14, 20 }, { 14, 11, 1 }, "~leaps")
expect("facade", { n = 2, block = "right" }, { 14, 20 }, { 14, 11, 2 }, "~leaps")
expect("facade", { n = 1, block = "right", boards = 2 }, { 14, 20 }, { 14, 11, 1 }, "~leaps")
expect("facade", { n = 1, block = "right" }, { 14, 20 }, { 14, 11, 1 }, "~leaps", true)
expect("facade", { n = 3, porch = true }, { 14, 20 }, { 14, 11, 3 }, "~jump")
expect("facade", { n = 1, crawl = 1 }, { 14, 20 }, { 14, 12, 1 }, "wall window crawl 1")
expect("facade", { n = 1, crawl = 3 }, { 14, 20 }, { 14, 6, 1 }, "wall window crawl 3", true)
-- the mirrors, by the mod's own rule: is an Angel at x, y held when it looks at lx, ly?
if T.isTrapped then
    local function trap(x, y, lx, ly, want)
        count = count + 1
        build("mirror", {})
        if T.forgetMirrors then T.forgetMirrors() end
        local ok, is = pcall(T.isTrapped, x, y, 0, lx, ly)
        if not ok or (is == true) ~= want then bad = bad + 1 realPrint("BAD mirror " .. x .. "," .. y .. ": " .. tostring(is)) end
    end
    trap(20, 12, 18.5, 12.5, false) trap(18, 16, 18.5, 13.5, true) trap(17, 12, 8.5, 12.5, true) trap(16, 11, 8.5, 11.5, false)
end
realPrint(bad == 0 and "PLANS OK, " .. count .. " ways" or "PLANS BAD: " .. bad .. " of " .. count)
