-- RM-33: stand-ins for the zone scenes (lua/client/HostedZones.lua): what a good mod would do, over the six parts of the run.
local P, T = FMGThingsInTheDark.MimicProbe, FMGThingsInTheDark
local Z, max, serial, stones, moved, bag = {}, { graves = 2, ground = 1, mimics = 2 }, 0, {}, nil, nil
local function key(x, y, z) return x .. "," .. y .. "," .. z end
local function fire(command, args) W.fire("OnServerCommand", "FMGHosted", command, args) end
T.isGrave = function(o) return o.grave == true end
T.isPiece = function() return false end
local ORDER = { "graves", "ground", "mimics", "haunt" }
local function tell(label, part)
    local all = {}
    for _, name in ipairs(ORDER) do if Z[name] then
        local full, waits, text = 0, 0, ""
        for _, s in ipairs(Z[name]) do if s.w then waits = waits + 1 else full = full + 1 end text = text .. s.x .. "," .. s.y .. "," .. s.z .. ";" end
        W.server("zone", { label = label, part = part or 0, id = name, name = name, full = full, waits = waits, spots = text == "" and "-" or text })
        all[name] = { id = name, spots = Z[name] }
    end end
    return all
end
local PLACE = { graves = { 10700, 10200, -1 }, ground = { 10650, 10560, 0 }, mimics = { 10800, 9600, 1 } }
local function boot(n)
    for name, m in pairs(max) do
        if Z[name] and #Z[name] < m then serial = serial + 1 local p = PLACE[name] table.insert(Z[name], { x = p[1] + 60 * (serial % 5), y = p[2], z = p[3], w = true }) end
    end
    tell("start", n)
end
function T.toServer(c, a)
    if c == "zoneSave" then Z[a.name] = {}
    elseif c == "angelDelete" then
        stones[key(a.x, a.y, a.z)] = nil
        for i, s in ipairs(Z.ground) do if s.x == a.x and s.y == a.y then table.remove(Z.ground, i) break end end
    end
end
function W.commands.zones(a) fire("zones", { label = a.label, zones = tell(a.label) }) end
function W.commands.spot(a) fire("spot", { tag = a.tag, ok = true, x = a.x + (a.kind == "near" and 3 or 8), y = a.y, z = a.kind == "near" and a.z or 0 }) end
local function listed(x, y) for _, l in pairs(Z) do for _, s in ipairs(l) do if s.x == x and s.y == y and not s.w then return true end end end return moved ~= nil and moved.x == x and moved.y == y end
function W.commands.look(a) W.server("look", { label = a.label, loaded = true, grave = stones[key(a.x, a.y, a.z)] == true, listed = listed(a.x, a.y), out = 0 }) end
function W.commands.pickup(a)
    stones[key(a.x, a.y, a.z)], bag = nil, true
    for i, s in ipairs(Z.graves) do if s.x == a.x and s.y == a.y then table.remove(Z.graves, i) break end end
    W.server("pickup", { got = true, grave = false })
end
local spot = nil
function W.commands.putdown(a) stones[key(a.x, a.y, a.z)] = true moved, spot = { x = a.x, y = a.y }, { x = a.x, y = a.y, z = 0 } W.server("putdown", { x = a.x, y = a.y, z = a.z, grave = true }) end
function W.commands.moved() fire("moved", spot) end

-- gravestones are put down once the player is near; the Mimic stands there, and runs once it is seen
local it, met, angel = nil, nil, nil
function W.commands.watch(a) angel = { x = a.x, y = a.y, z = a.z, a = "dormant", at = W.now } end
local pz = 0
local go = W.me.teleportTo
W.me.teleportTo = function(s, x, y, z) go(s, x, y, z) pz = z or 0 end
W.me.getZ = W.me.getZ or function() return pz end
W.me.setGodMod = function(_, on) W.god = on end
local readings = P.readings
function P.readings() if it then return { { "hosttest", { x = it.x, y = it.y, z = it.z } } } end return readings and readings() or {} end
local square = W.square
function W.square(x, y, z)
    local g = stones[key(x, y, 0)]
    if not g then return square(x, y, z) end
    return { x = x, y = y, isFree = function() return false end, isOutside = function() return true end, HasStairs = function() return false end, isBlockedTo = function() return false end,
        getObjects = function() return { size = function() return 1 end, get = function() return { grave = true } end } end }
end
local toServer, stage = P.toServer, -1
function P.toServer(c, a)
    if c == "remove" then it, met = nil, nil end
    if c == "hauntmenu" and Z.haunt and a.stage == nil and a.visit == nil and a.skip == nil then return W.after(300, function() W.fire("OnServerCommand", "FMGTitDMimicProbe", "hauntsay", { t = "You are outside every Mimic Haunt Zone: no first visit here." }) end) end
    return toServer(c, a)
end
local tick = W.tick
function W.tick()
    W.noVisit = Z.haunt ~= nil
    tick()
    for _, name in ipairs({ "graves", "ground" }) do for _, s in ipairs(Z[name] or {}) do
        local d = W.dist(s.x, s.y, W.px, W.py)
        if s.w and d < 30 and d > 10 then s.w = nil stones[key(s.x, s.y, s.z)] = true end
    end end
    local m = Z.mimics and Z.mimics[1]
    if m and not W.movedOnce and FMGHosted.scene == "ZMEET" and W.dist(m.x, m.y, W.px, W.py) < 34 then W.movedOnce = true m = { x = m.x - 200, y = m.y, z = m.z, w = true } Z.mimics[1] = m end      -- no room there: the zone gives it another place
    if m and it == nil and not W.god and FMGHosted.scene == "ZMEET" and W.dist(m.x, m.y, W.px, W.py) < 34 and not met then it = { x = m.x + 0.5, y = m.y + 0.5, z = m.z } end
    if it and not met and not W.god and pz == 1 then met = W.now table.remove(Z.mimics, 1) toServer("hauntmenu", { stage = 1 }) W.stats.PANIC = 100 end
    if it and met and W.now - met > 5000 then it.x = it.x + 0.6 if it.x - W.px > 34 then it = nil end end
    if angel then
        local t = W.now - angel.at
        if t > 2000 and angel.a == "dormant" then angel.a = "waking" elseif t > 32000 and angel.a == "waking" then angel.a = "out" end
        if angel.a == "out" and t > 45000 then angel.z = 0 angel.x = angel.x + math.max(-0.3, math.min(0.3, W.px - angel.x)) angel.y = angel.y + math.max(-0.3, math.min(0.3, W.py - angel.y)) end
    end
end
local sample = W.sample
function W.sample()
    local s = sample()
    if angel then s.a, s.az, s.ad = angel.a, angel.z, W.dist(angel.x, angel.y, W.px, W.py) end
    return s
end

-- side by side: ours in six parts, the older scenes in three groups
local relog = W.relog
local one, two = {}, {}
for i, n in ipairs(W.scenes) do table.insert(i <= 9 and one or two, n) end
W.groups = { { { "ZDRAW" }, { "ZFIRST" }, {}, { "ZMEET" }, {}, { "ZRESET", "ZNIGHT" } }, { one }, { two }, { W.scenes2 } }
function W.relog(n)
    relog()
    it, met, angel, W.god = nil, nil, nil, false
    if n == 6 then
        stones, moved = {}, nil
        for _, name in ipairs({ "graves", "ground" }) do local keep = {} for _, s in ipairs(Z[name] or {}) do if s.w then keep[#keep + 1] = s end end Z[name] = keep end      -- planned ones stay
    end
    boot(n)
end
