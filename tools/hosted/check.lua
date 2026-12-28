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
CharacterStat, Perks = { PANIC = { getMaximumValue = function() return 100 end } }, { Woodwork = "Woodwork" }
local out, later = {}, {}
local function after(ms, f) table.insert(later, { now + ms, f }) end
local function srv(l) table.insert(out, "[FMGTitDHosted] server " .. string.format(l, now)) end
-- the world: open ground, and one house whose door is at 200,200; inside is y >= 200
local panic, px, py, quit, mx, buff, stage, fleeing, visit = 0, 100, 100, false, nil, false, -1, false, false
local doorIs = { hp = 500, open = false, locked = true, gone = false }
local function tellDoor() srv("door t=%.0f hp=" .. doorIs.hp .. ".000 open=" .. tostring(doorIs.open) .. " locked=" .. tostring(doorIs.locked) .. " gone=" .. tostring(doorIs.gone)) end
local theDoor = { kind = "IsoDoor", isNorth = function() return true end, IsOpen = function() return doorIs.open end }
local function sq(x, y)
    return { x = x, y = y, isFree = function() return x ~= 110 end, isOutside = function() return true end, HasStairs = function() return false end, isBlockedTo = function() return false end,
        getObjects = function() local has = x == 200 and y == 200 and not doorIs.gone return { size = function() return has and 1 or 0 end, get = function() return theDoor end } end }
end
getCell = function() return { getGridSquare = function(_, x, y) return sq(x, y) end } end
getCore = function() return { quitToDesktop = function() quit = true end } end
local me = { getX = function() return px end, getY = function() return py end, getStats = function() return { get = function() return panic end } end,
    getXp = function() return { getMultiplier = function() return buff and 2 or 0 end } end,
    teleportTo = function(_, x, y) px, py = x, y end, faceLocation = function() end, isDead = function() return false end, getUsername = function() return "hosttest" end,
    setGodMod = function() end, setInvisible = function() end, setGhostMode = function() end }
getSpecificPlayer = function() return me end
local goal
ISWalkToTimedAction = { new = function(_, _, s) return function() goal = s end end }
ISOpenCloseDoor = { new = function() return function()
    doorIs.open, doorIs.locked = not doorIs.open, false
    tellDoor()
    if visit and doorIs.open then visit, stage, panic = false, 0, 100 end
end end }
ISLockDoor = { new = function(_, _, _, lock) return function() doorIs.locked = lock tellDoor() end end }
ISTimedActionQueue = { add = function(f) f() end }
sendClientCommand = function() after(200, function()
    local ok = px > 10600 and px < 10700
    if ok then doorIs = { hp = 500, open = false, locked = true, gone = false } tellDoor() end
    fire("OnServerCommand", "FMGTitDHosted", "house", ok and { ok = true, x = 200, y = 200, z = 0, north = true, ix = 200, iy = 200, ox = 200, oy = 199, deep = 3, far = 3 } or { ok = false, why = "x" })
end) end
local dist = function() return mx and math.sqrt((mx[1] - px) ^ 2 + (mx[2] - py) ^ 2) or nil end
local level = function() local d = dist() return d and d <= 10 and 0.5 or 0 end
local function blow()
    if mx == nil then return end
    doorIs.hp = doorIs.hp - 125
    if doorIs.hp <= 0 then doorIs.gone, doorIs.hp = true, 0 end
    tellDoor()
    if not doorIs.gone then after(1000, blow) end
end
FMGThingsInTheDark = { counts = function() return true end, MimicProbe = { nearMimic = dist, madLevel = level, hauntStage = -1, xpOn = false,
    iconsShown = function() return buff and { { id = "death" } } or {} end, toServer = function(c, a)
    if c == "spawn" then
        mx = { a.x + 0.5, a.y + 0.5 }
        if a.x == 200 then after(1500, doorIs.locked and blow or function() doorIs.open = true tellDoor() end) end
    elseif c == "remove" then mx, fleeing = nil, false
    elseif c == "hauntmenu" and a.visit then visit = true after(300, function() fire("OnServerCommand", "FMGTitDMimicProbe", "knock", {}) end)
    elseif c == "hauntmenu" then stage = a.stage if a.stage >= 0 then buff = false end
    elseif c == "set" and a.kill then after(3000, function() mx, buff, fleeing = nil, true, false end)
    elseif c == "pinover" then fleeing = true end end } }
local real = print
print = function(l) table.insert(out, l) end
for _, f in ipairs({ "shared/FMGTitDHosted.lua", "client/FMGTitDHostedJoin.lua", "client/FMGTitDHostedTests.lua" }) do runFile(f) end
FMGTitDHosted.RUN = { user = "hosttest", pass = "x", tests = { "HHA12", "HDO1", "HED2", "HMD5" } }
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
for i = 1, 6000 do
    now = now + 100
    local due = later
    later = {}
    for _, l in ipairs(due) do if now >= l[1] then l[2]() else table.insert(later, l) end end
    if goal then
        px = px + math.max(-0.2, math.min(0.2, goal.x + 0.5 - px)) py = py + math.max(-0.2, math.min(0.2, goal.y + 0.5 - py))
        if math.abs(goal.x + 0.5 - px) + math.abs(goal.y + 0.5 - py) < 0.01 then goal = nil end
    end
    if fleeing and mx then mx[2] = mx[2] + (mx[2] > py and 0.8 or -0.8) end
    if level() > 0 then panic = 100 else panic = math.max(0, panic - 0.15) end
    FMGThingsInTheDark.MimicProbe.hauntStage, FMGThingsInTheDark.MimicProbe.xpOn = stage, buff
    fire("OnTick")
    if i % 5 == 0 then srv("sample t=%.0f" .. string.format(" hp=100.000 panic=%.3f counts=true buff=%s mult=%d.000 out=%d.000", panic / 100, tostring(buff), buff and 2 or 0, mx and 1 or 0)) end
    if quit then break end
end
print = real
for _, l in ipairs(out) do print(l) end
print((ok and quit) and "FLOW OK" or "FLOW BAD " .. table.concat(order, " ") .. " quit " .. tostring(quit))
return 0
