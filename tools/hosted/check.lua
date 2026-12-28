-- RM-33: plays the test mod's join screens and the HMD5 steps against stand-ins, in the game's own Lua engine (tools/hosted/check.sh).
local now, handlers, clientSide, access = 1000000, {}, false, "admin"
getTimestampMs = function() return now end
isServer = function() return false end
isClient = function() return clientSide end
getAccessLevel = function() return access end
sendPlayerExtraInfo = function() end
Events = setmetatable({}, { __index = function(t, k) local e = { Add = function(f) handlers[k] = handlers[k] or {} table.insert(handlers[k], f) end } rawset(t, k, e) return e end })
local function fire(k) for _, f in ipairs(handlers[k] or {}) do f() end end
CharacterStat = { PANIC = { getMaximumValue = function() return 100 end } }
local panic, px, py, quit, mx, sent = 0, 100, 100, false, nil, {}
local sq = function(x, y) return { x = x, y = y, isFree = function() return x ~= 110 end, isOutside = function() return true end, HasStairs = function() return false end, isBlockedTo = function() return false end } end
getCell = function() return { getGridSquare = function(_, x, y) return sq(x, y) end } end
getCore = function() return { quitToDesktop = function() quit = true end } end
local me = { getX = function() return px end, getY = function() return py end, getStats = function() return { get = function() return panic end } end,
    teleportTo = function(_, x, y) px, py = x, y end, faceLocation = function() end, isDead = function() return false end, getUsername = function() return "hosttest" end,
    setGodMod = function() end, setInvisible = function() end, setGhostMode = function() end }
getSpecificPlayer = function() return me end
ISWalkToTimedAction = { new = function(_, _, s) return s end }
local goal
ISTimedActionQueue = { add = function(s) goal = s end }
local dist = function() return mx and math.sqrt((mx[1] - px) ^ 2 + (mx[2] - py) ^ 2) or nil end
local level = function() local d = dist() return d and d <= 10 and 0.5 or 0 end
FMGThingsInTheDark = { counts = function() return true end, MimicProbe = { nearMimic = dist, madLevel = level, toServer = function(c, a)
    table.insert(sent, c)
    if c == "spawn" then mx = { a.x + 0.5, a.y + 0.5 } elseif c == "remove" then mx = nil end end } }
local out = {}
local real = print
print = function(l) table.insert(out, l) end
for _, f in ipairs({ "shared/FMGTitDHosted.lua", "client/FMGTitDHostedJoin.lua", "client/FMGTitDHostedTests.lua" }) do runFile(f) end
FMGTitDHosted.RUN = { user = "hosttest", pass = "x", test = "HMD5" }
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
for i = 1, 1500 do
    now = now + 100
    if goal then px = px + math.max(-0.2, math.min(0.2, goal.x + 0.5 - px)) py = py + math.max(-0.2, math.min(0.2, goal.y + 0.5 - py)) end
    if level() > 0 then panic = 100 else panic = math.max(0, panic - 0.15) end
    fire("OnTick")
    if i % 5 == 0 then table.insert(out, "[FMGTitDHosted] server sample t=" .. string.format("%.0f", now) .. string.format(" panic=%.3f", panic / 100)) end
    if quit then break end
end
print = real
for _, l in ipairs(out) do print(l) end
print((ok and quit and table.concat(sent, " ") == "spawn set remove") and "FLOW OK" or "FLOW BAD " .. table.concat(order, " ") .. " / " .. table.concat(sent, " ") .. " quit " .. tostring(quit))
return 0
