-- RM-33: plays the test mod's join screens and every test against stand-ins, in the game's own Lua engine (tools/hosted/check.sh).
local now, handlers, clientSide = 1000000, {}, false
getTimestampMs = function() return now end
isServer = function() return false end
isClient = function() return clientSide end
getAccessLevel = function() return "admin" end
sendPlayerExtraInfo = function() end
instanceof = function(o, k) return o.kind == k end
Events = setmetatable({}, { __index = function(t, k) local e = { Add = function(f) handlers[k] = handlers[k] or {} table.insert(handlers[k], f) end } rawset(t, k, e) return e end })
local function fire(k, ...) for _, f in ipairs(handlers[k] or {}) do f(...) end end
local stats = { PANIC = 0, STRESS = 0, HUNGER = 50, THIRST = 50, FATIGUE = 50 }
local function stat(k) return { k = k, getMaximumValue = function() return 100 end } end
CharacterStat, Perks = { PANIC = stat("PANIC"), STRESS = stat("STRESS"), HUNGER = stat("HUNGER"), THIRST = stat("THIRST"), FATIGUE = stat("FATIGUE") }, { Woodwork = "Woodwork" }
local out, later = {}, {}
local function after(ms, f) table.insert(later, { now + ms, f }) end
local function srv(l) table.insert(out, "[FMGTitDHosted] server " .. string.format(l, now)) end
-- the world: open ground, and one house whose door is at 200,200; inside is y >= 200
local panic, px, py, quit, mx, buff, stage, fleeing, visit = 0, 100, 100, false, nil, false, -1, false, false
-- the crowd, the switches, the clock, the second visit
local zeds, switch, sent, hours, fast, lurk, godOn, quiet, comes = {}, { Mimics = true, MimicKeepAway = true }, nil, 2, 1, nil, false, 0, nil
addSound = function() end
getSandboxOptions = function() return { newCopy = function()
    local copy = { Mimics = switch.Mimics, MimicKeepAway = switch.MimicKeepAway }
    return { getOptionByName = function(_, n) return { setValue = function(_, v) copy[string.gsub(n, "^.*%.", "")] = v end } end,
        sendToServer = function() after(200, function() switch = copy end) end }
end } end
SendCommandToServer = function(c) fast = tonumber(string.sub(c, 15)) end
getGameTime = function() return { getWorldAgeHours = function() return hours + 9 end, getTimeOfDay = function() return (hours + 7) % 24 end } end
local doorIs = { hp = 500, open = false, locked = true, gone = false }
local function tellDoor() srv("door t=%.0f hp=" .. doorIs.hp .. ".000 open=" .. tostring(doorIs.open) .. " locked=" .. tostring(doorIs.locked) .. " gone=" .. tostring(doorIs.gone)) end
local theDoor = { kind = "IsoDoor", isNorth = function() return true end, IsOpen = function() return doorIs.open end }
local function sq(x, y)
    return { x = x, y = y, isFree = function() return x ~= 110 end, isOutside = function() return true end, HasStairs = function() return false end, isBlockedTo = function() return false end,
        getObjects = function() local has = x == 200 and y == 200 and not doorIs.gone return { size = function() return has and 1 or 0 end, get = function() return theDoor end } end }
end
local dist, theMimic
getCell = function() return { getZombieList = function()
    local l = {}
    for _, z in ipairs(zeds) do table.insert(l, { getX = function() return z.x end, getY = function() return z.y end, isDead = function() return false end, getOnlineID = function() return 1 end, isRemoteZombie = function() return false end, isUseless = function() return true end,
        getCurrentActionContextStateName = function() return "idle" end, getTarget = function() return nil end, getCurrentSquare = function() return nil end }) end
    if mx then table.insert(l, theMimic) end
    return { size = function() return #l end, get = function(_, i) return l[i + 1] end }
end, getGridSquare = function(_, x, y) return sq(x, y) end } end
getCore = function() return { quitToDesktop = function() quit = true end } end
local me = { getX = function() return px end, getY = function() return py end, getStats = function() return { get = function(_, s) if s.k == "PANIC" then return panic end return stats[s.k] end, set = function(_, s, v) stats[s.k] = v end } end,
    getXp = function() return { getMultiplier = function() return buff and 2 or 0 end } end,
    teleportTo = function(_, x, y) px, py = x, y end, faceLocation = function() end, isDead = function() return false end, getUsername = function() return "hosttest" end,
    setGodMod = function(_, on) godOn = on end, setInvisible = function() end, setGhostMode = function() end }
getSpecificPlayer = function() return me end
local goal
ISWalkToTimedAction = { new = function(_, _, s) return function() goal = s end end }
ISOpenCloseDoor = { new = function() return function()
    doorIs.open, doorIs.locked = not doorIs.open, false
    tellDoor()
    if visit and doorIs.open then visit, stage, panic = false, 0, 100 end
    if lurk and doorIs.open and not lurk.open then lurk.open, lurk.at, stage, quiet, panic, stats.STRESS = true, now, 1, 0, 100, 100 end
end end }
ISLockDoor = { new = function(_, _, _, lock) return function() doorIs.locked = lock tellDoor() end end }
ISTimedActionQueue = { add = function(f) f() end }
sendClientCommand = function(_, _, command) after(200, function()
    if command == "crowd" then
        for i = 0, 7 do table.insert(zeds, { x = px + math.cos(i) * (6 + i % 4), y = py + math.sin(i) * (6 + i % 4) }) end
        return
    elseif command == "clear" then zeds = {} return
    elseif command == "strike" then return srv("strike t=%.0f there=" .. tostring(mx ~= nil) .. " lost=0.000 hplost=0.000 dead=false") end
    local ok = px > 10600 and px < 10700
    if ok then doorIs = { hp = 500, open = false, locked = true, gone = false } tellDoor() end
    fire("OnServerCommand", "FMGTitDHosted", "house", ok and { ok = true, x = 200, y = 200, z = 0, north = true, ix = 200, iy = 200, ox = 200, oy = 199, deep = 3, far = 3 } or { ok = false, why = "x" })
end) end
theMimic = { getX = function() return mx[1] end, getY = function() return mx[2] end, isDead = function() return false end }
dist = function() return mx and math.sqrt((mx[1] - px) ^ 2 + (mx[2] - py) ^ 2) or nil end
local level = function() local d = dist() return d and d <= 10 and 0.5 or 0 end
local function blow()
    if mx == nil then return end
    doorIs.hp = doorIs.hp - 125
    if doorIs.hp <= 0 then doorIs.gone, doorIs.hp = true, 0 end
    tellDoor()
    if not doorIs.gone then after(1000, blow) end
end
local T = { dist = function(a, b, c, d) return math.sqrt((a - c) ^ 2 + (b - d) ^ 2) end }
FMGThingsInTheDark = { dist = T.dist, counts = function() return not godOn end, MimicProbe = { busy = function() return nil end, crowdHeld = function() return 0 end, isMimic = function(z) return z == theMimic end, nearMimic = function() if lurk and not lurk.open then return nil end return dist() end, madLevel = level, hauntStage = -1, xpOn = false,
    iconsShown = function() return buff and { { id = "death" } } or {} end, toServer = function(c, a)
    if c == "spawn" and not switch.Mimics then return
    elseif c == "spawn" then
        mx = { a.x + 0.5, a.y + 0.5 }
        if a.x == 200 then after(1500, doorIs.locked and blow or function() doorIs.open = true tellDoor() end) end
    elseif c == "remove" then mx, fleeing = nil, false
    elseif c == "hauntmenu" and not (a.stage or a.visit or a.skip) then after(300, function() fire("OnServerCommand", "FMGTitDMimicProbe", "hauntsay", { t = godOn and "It never comes while god mode is on." or "x" }) end)
    elseif c == "hauntmenu" and a.skip then quiet = quiet + 24
    elseif c == "hauntmenu" and a.visit then
        if a.visit == 2 then mx, lurk = { 200.5, 199.5 }, {} else visit = true end
        after(300, function() fire("OnServerCommand", "FMGTitDMimicProbe", "knock", {}) end)
    elseif c == "hauntmenu" then stage, quiet = a.stage, 0 if a.stage >= 0 then buff = false end
    elseif c == "set" and a.kill then after(3000, function() mx, buff, fleeing = nil, true, false end)
    elseif c == "pinover" then fleeing = true end end } }
local real = print
print = function(l) table.insert(out, l) end
for _, f in ipairs({ "shared/FMGTitDHosted.lua", "client/FMGTitDHostedJoin.lua", "client/FMGTitDHostedTests.lua" }) do runFile(f) end
FMGTitDHosted.RUN = { user = "hosttest", pass = "x", tests = { "HHA12", "HDO1", "HED2", "HMD5", "CROWD", "NIGHTS" } }
-- the menu
local screen, order = "login", {}
local function ui(name, t) t.getIsVisible = function() return screen == name end return t end
local entry = function() return { setText = function(s, v) s.v = v end } end
local press = function(name, want, next) return function(_, b) if b.internal ~= want then error("wrong button") end table.insert(order, name) screen = next end end
ServerConnectPopup = { instance = ui("login", { usernameEntry = entry(), passwordEntry = entry(), onOptionMouseDown = function(s, b) press("login", "CONNECT", "prof")(s, b) clientSide = true end }) }
MapSpawnSelect = { instance = ui("map", {}) }
MainScreen = { instance = { charCreationProfession = ui("prof", { onOptionMouseDown = press("prof", "NEXT", "char") }), charCreationMain = ui("char", { onOptionMouseDown = press("char", "NEXT", "world") }) } }
for i = 1, 20 do now = now + 1000 fire("OnFETick") end
local ok = table.concat(order, " ") == "login prof char"
-- the world, 10 ticks a second; panic as the mod makes it
fire("OnGameStart")
for i = 1, 12000 do
    now = now + 100
    local due = later
    later = {}
    for _, l in ipairs(due) do if now >= l[1] then l[2]() else table.insert(later, l) end end
    if goal then
        px = px + math.max(-0.2, math.min(0.2, goal.x + 0.5 - px)) py = py + math.max(-0.2, math.min(0.2, goal.y + 0.5 - py))
        if math.abs(goal.x + 0.5 - px) + math.abs(goal.y + 0.5 - py) < 0.01 then goal = nil end
    end
    if fleeing and mx then mx[2] = mx[2] + (mx[2] > py and 0.8 or -0.8) end
    if not switch.Mimics then mx, lurk = nil, nil end
    -- zombies: 1 tile a second, towards the player or out to 11 tiles
    for _, z in ipairs(zeds) do
        local d, held = T.dist(z.x, z.y, px, py), mx and switch.MimicKeepAway
        local dm = mx and T.dist(z.x, z.y, mx[1], mx[2]) or 99
        local cx, cy, step = px, py, held and ((d < 11 or dm < 11) and 0.2 or 0) or (d > 1 and -0.1 or 0)
        if held then cx, cy = (px + mx[1]) / 2, (py + mx[2]) / 2 d = T.dist(z.x, z.y, cx, cy) end
        if d > 0.1 then z.x, z.y = z.x + (z.x - cx) / d * step, z.y + (z.y - cy) / d * step end
    end
    -- the second visit: 5.2 s, then off
    if lurk and lurk.open and now - lurk.at > 5200 then mx[2] = mx[2] - 0.8 if dist() > 34 then mx, lurk = nil, nil end end
    -- the clock and the stages
    hours = hours + 0.1 / 3600 * 16 * fast
    quiet = quiet + 0.1 / 3600 * 16 * fast
    if stage >= 0 and quiet >= 48 then stage, quiet = stage - 1, 0 end
    if stage == -1 and not godOn and hours % 24 >= 15 and px == 200.5 then
        comes = comes or hours + 2
        if hours >= comes then comes = hours + 99 fire("OnServerCommand", "FMGTitDMimicProbe", "knock", {}) end
    end
    if level() > 0 and not lurk then panic = 100 else panic = math.max(0, panic - 0.15) end
    FMGThingsInTheDark.MimicProbe.hauntStage, FMGThingsInTheDark.MimicProbe.xpOn = stage, buff
    fire("OnTick")
    if i % 5 == 0 then srv("sample t=%.0f" .. string.format(" hp=100.000 panic=%.3f counts=%s buff=%s mult=%d.000 out=%d.000", panic / 100, tostring(not godOn), tostring(buff), buff and 2 or 0, mx and 1 or 0)
        .. string.format(" md=%.3f hours=%.3f stage=%d.000 stress=%.3f zn=%d.000 zd=%.3f zdm=%.3f zclose=%d.000 mimics=%s away=%s", dist() or -1, hours, stage, stats.STRESS / 100,
            FMGTitDHosted.crowd(me).n, FMGTitDHosted.crowd(me).d, FMGTitDHosted.crowd(me).dm, FMGTitDHosted.crowd(me).close, tostring(switch.Mimics), tostring(switch.MimicKeepAway))) end
    if i % 5 == 0 then fire("OnServerCommand", "FMGTitDHosted", "clock", { h = (hours + 7) % 24 }) end
    if quit then break end
end
print = real
for _, l in ipairs(out) do print(l) end
print((ok and quit) and "FLOW OK" or "FLOW BAD " .. table.concat(order, " ") .. " quit " .. tostring(quit))
return 0
