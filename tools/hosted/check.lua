-- RM-33: stand-ins for this mod, so every scene can be played without the game (pz-hosted-test skill, sim/base.lua makes the rest of the world).
W.scenes = { "HHA12", "HDO1", "HED2", "HMD5", "CROWD", "NIGHTS" }
W.options = { Mimics = true, MimicKeepAway = true }
local dist = W.dist
local buff, stage, quiet, fleeing, visit, lurk, comes = false, -1, 0, false, false, nil, nil
local mx = nil                          -- where the Mimic is
Perks = { Woodwork = "Woodwork" }
W.me.getXp = function() return { getMultiplier = function() return buff and 2 or 0 end } end

W.me.isRunning = function() return false end
W.me.isSprinting = function() return false end
getGameSpeed = getGameSpeed or function() return 1 end

-- one house: its door is at 200,200, inside is y >= 200
local door = { hp = 500, open = false, locked = true, gone = false }
local function tellDoor() W.server("door", door) end
local theDoor = { kind = "IsoDoor", isNorth = function() return true end, IsOpen = function() return door.open end }
function W.square(x, y)
    if x ~= 200 or y ~= 200 then return nil end
    return { x = x, y = y, isFree = function() return true end, isOutside = function() return true end, HasStairs = function() return false end, isBlockedTo = function() return false end,
        getObjects = function() return { size = function() return door.gone and 0 or 1 end, get = function() return theDoor end } end }
end
ISOpenCloseDoor = { new = function() return function()
    door.open, door.locked = not door.open, false
    tellDoor()
    if visit and door.open then visit, stage, W.stats.PANIC = false, 0, 100 end
    if lurk and door.open and not lurk.open then lurk.open, lurk.at, stage, quiet, W.stats.PANIC, W.stats.STRESS = true, W.now, 1, 0, 100, 100 end
end end }
ISLockDoor = { new = function(_, _, _, lock) return function() door.locked = lock tellDoor() end end }
function W.commands.house()
    local ok = W.px > 10600 and W.px < 10700
    if ok then door = { hp = 500, open = false, locked = true, gone = false } tellDoor() end
    W.fire("OnServerCommand", "FMGHosted", "house", ok and { ok = true, x = 200, y = 200, z = 0, north = true, ix = 200, iy = 200, ox = 200, oy = 199, deep = 3, far = 3 } or { ok = false, why = "x" })
end
function W.commands.strike() W.server("strike", { there = mx ~= nil, lost = 0, hplost = 0, dead = false }) end

-- the Mimic
local theMimic = { getX = function() return mx[1] end, getY = function() return mx[2] end, isDead = function() return false end }
local far = function() return mx and dist(mx[1], mx[2], W.px, W.py) or nil end
local level = function() local d = far() return d and d <= 10 and 0.5 or 0 end
local function blow()
    if mx == nil then return end
    door.hp = door.hp - 125
    if door.hp <= 0 then door.gone, door.hp = true, 0 end
    tellDoor()
    if not door.gone then W.after(1000, blow) end
end
local function knock() W.fire("OnServerCommand", "FMGTitDMimicProbe", "knock", {}) end
local P = { busy = function() return nil end, crowdHeld = function() return 0 end, isMimic = function(z) return z == theMimic end, madLevel = level, hauntStage = -1, xpOn = false,
    nearMimic = function() if lurk and not lurk.open then return nil end return far() end, iconsShown = function() return buff and { { id = "death" } } or {} end }
function P.toServer(c, a)
    if c == "spawn" and not W.options.Mimics then return
    elseif c == "spawn" then
        mx = { a.x + 0.5, a.y + 0.5 }
        if a.x == 200 then W.after(1500, door.locked and blow or function() door.open = true tellDoor() end) end
    elseif c == "remove" then mx, fleeing = nil, false
    elseif c == "hauntmenu" and a.skip then quiet = quiet + 24
    elseif c == "hauntmenu" and a.visit then
        if a.visit == 2 then mx, lurk = { 200.5, 199.5 }, {} else visit = true end
        W.after(300, knock)
    elseif c == "hauntmenu" and a.stage then
        stage, quiet = a.stage, 0
        if a.stage >= 0 then buff = false end
    elseif c == "hauntmenu" then W.after(300, function() W.fire("OnServerCommand", "FMGTitDMimicProbe", "hauntsay", { t = W.god and "It never comes while god mode is on." or "x" }) end)
    elseif c == "set" and a.kill then W.after(3000, function() mx, buff, fleeing = nil, true, false end)
    elseif c == "pinover" then fleeing = true end
end
FMGThingsInTheDark = { counts = function() return not W.god end, MimicProbe = P }

function W.keepAway(z)                  -- zombies: out to 11 tiles from both, while the switch is on
    if mx == nil or not W.options.MimicKeepAway then return nil end
    if dist(z.x, z.y, W.px, W.py) >= 11 and dist(z.x, z.y, mx[1], mx[2]) >= 11 then return z.x, z.y, 0 end
    return (W.px + mx[1]) / 2, (W.py + mx[2]) / 2, 99
end
function W.tick()
    if fleeing and mx then mx[2] = mx[2] + (mx[2] > W.py and 0.8 or -0.8) end
    if not W.options.Mimics then mx, lurk = nil, nil end
    -- the second visit: 5.2 s, then off
    if lurk and lurk.open and W.now - lurk.at > 5200 then mx[2] = mx[2] - 0.8 if far() > 34 then mx, lurk = nil, nil end end
    quiet = quiet + W.passed
    if stage >= 0 and quiet >= 48 then stage, quiet = stage - 1, 0 end
    if stage == -1 and not W.noVisit and not W.god and W.hours % 24 >= 15 and W.px == 200.5 then
        comes = comes or W.hours + 2
        if W.hours >= comes then comes = W.hours + 99 knock() end
    end
    if level() > 0 and not lurk then W.stats.PANIC = 100 end
    W.own = mx and theMimic or nil
    P.hauntStage, P.xpOn = stage, buff
end
function W.sample()
    return { buff = buff, mult = buff and 2 or 0, out = mx and 1 or 0, md = far() or -1, stage = stage, mimics = W.options.Mimics, away = W.options.MimicKeepAway }
end

runFile((string.gsub(CHECK, "check%.lua$", "check-play.lua")))

runFile((string.gsub(CHECK, "check%.lua$", "check-zones.lua")))
