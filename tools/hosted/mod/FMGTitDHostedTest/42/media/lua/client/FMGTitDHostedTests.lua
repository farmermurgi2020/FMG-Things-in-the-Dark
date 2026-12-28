-- TEST ONLY (RM-33). Runs tests in the world, one after the other. It only does things and writes down what it sees;
-- tools/hosted/tests.js decides pass or fail from the numbers.
-- A test = list of phases: n = name, s = seconds at most, start(), done() = true ends it early; why = with done(): not reaching it ends the test.
local H = FMGTitDHosted
H.tests = {}

local me = function() return getSpecificPlayer(0) end
local mimic = function() return FMGThingsInTheDark.MimicProbe end
local send = function(command, args) mimic().toServer(command, args or {}) end
local near = function() return mimic().nearMimic() end
local act = function(action) ISTimedActionQueue.add(action) end

-- A straight, free, open-air line of n + 1 squares near the player: x, y, dx, dy.
local function line(n)
    local px, py = math.floor(me():getX()), math.floor(me():getY())
    local function free(x, y)
        local sq = getCell():getGridSquare(x, y, 0)
        return sq ~= nil and sq:isFree(false) and sq:isOutside() and not sq:HasStairs()
    end
    for r = 0, 28 do
        for ox = -r, r do for oy = -r, r do
            if math.max(math.abs(ox), math.abs(oy)) == r then
                for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
                    local ok, x, y = true, px + ox, py + oy
                    for i = 0, n do
                        if not free(x + i * d[1], y + i * d[2]) then ok = false break end
                        if i > 0 and getCell():getGridSquare(x + (i - 1) * d[1], y + (i - 1) * d[2], 0):isBlockedTo(getCell():getGridSquare(x + i * d[1], y + i * d[2], 0)) then ok = false break end
                    end
                    if ok then return x, y, d[1], d[2] end
                end
            end
        end end
    end
end

-- Shared phases -------------------------------------------------------------------------------------
local X, Y, DX, DY
local function goTo(x, y) me():teleportTo(x + 0.5, y + 0.5, 0) end
local function place()
    X, Y, DX, DY = line(16)
    if X == nil then return "no open line of 17 squares near the player" end
    goTo(X, Y)
    H.emit("placed", { x = X, y = Y, dx = DX, dy = DY })
end
-- The game's clock, as the admin's chat command sets it.
local function speed(n) SendCommandToServer("/setTimeSpeed " .. n) H.emit("speed", { x = n }) end
local function calm() return { n = "calm", s = 90, start = function() if H.panic(me()) >= 0.05 then speed(20) end end, done = function()
    if H.panic(me()) >= 0.05 then return false end
    speed(1)
    return true
end, why = "the player didn't calm down" } end
local function spawn(form, tiles)
    me():faceLocation(X + tiles * DX, Y + tiles * DY)
    send("spawn", { form = form, x = X + tiles * DX, y = Y + tiles * DY })
    send("set", { copying = false, fight = false })
end
local appeared = function() return near() ~= nil end
local NEVER = "the Mimic never appeared for the player"

-- HMD5 = the owner's MD5: M.A.D. from 10 tiles, panic full as long as it lasts, falling after it.
-- The Mimic stands still and the player walks up to it, so the choke can't come in between.
H.tests.HMD5 = {
    { n = "place", s = 6, start = place },
    calm(),
    { n = "spawn", s = 12, start = function() spawn("copy", 15) end, done = appeared, why = NEVER },
    { n = "far", s = 6 },
    { n = "walk", s = 20, start = function() act(ISWalkToTimedAction:new(me(), getCell():getGridSquare(X + 7 * DX, Y + 7 * DY, 0))) end,
        done = function() local d = near() return d ~= nil and d <= 8.7 end, why = "the player didn't get within 9 tiles" },
    { n = "near", s = 20 },
    { n = "after", s = 35, start = function() send("remove") end },
}

-- A house with a door a visit can come to: the vanilla spawn houses one by one, until the server says it has room.
local HOUSES = { { 10919, 10137 }, { 10770, 10271 }, { 10637, 10267 }, { 10720, 10195 }, { 10776, 9764 }, { 10911, 10037 }, { 10721, 10630 }, { 10718, 9989 }, { 10810, 10037 },
    { 10656, 10137 }, { 10754, 10214 }, { 10997, 9699 } }
local place2, search = nil, nil        -- place2 = the server's answer { x, y, north, ix, iy (inside), ox, oy (outside), deep, far }
local function door()
    local sq = place2 and getCell():getGridSquare(place2.x, place2.y, place2.z)
    local objects = sq and sq:getObjects()
    for i = 0, (objects and objects:size() or 0) - 1 do
        local o = objects:get(i)
        if instanceof(o, "IsoDoor") and o:isNorth() == place2.north then return o end
    end
end
Events.OnServerCommand.Add(function(module, command, args)
    if module == "FMGTitDHosted" and command == "house" and search then search.answer = args end
end)
local function house()
    return { n = "house", s = 100, start = function() search = { i = 0, at = 0 } end, why = "no house with a fitting door found", done = function()
        local now = getTimestampMs()
        if search.answer and search.answer.ok then place2, search = search.answer, nil return true end
        if search.i == 0 or search.answer or now - search.at > 9000 then
            search.i, search.at, search.answer, search.asked = search.i + 1, now, nil, nil
            local h = HOUSES[search.i]
            if h then goTo(h[1], h[2]) end
        elseif not search.asked and now - search.at > 4500 then
            search.asked = true
            sendClientCommand(me(), "FMGTitDHosted", "house", {})
        end
    end }
end
local function inward(n) return place2.ix + n * (place2.ix - place2.ox), place2.iy + n * (place2.iy - place2.oy) end
local function toDoor() goTo(place2.ix, place2.iy) end
local isOpen = function() local d = door() return d ~= nil and d:IsOpen() end
local isShut = function() local d = door() return d ~= nil and not d:IsOpen() end

-- HHA12 = the owner's HA12: the first visit, the door is opened: full panic at once, falling from then on.
local knocks = 0
Events.OnServerCommand.Add(function(module, command)
    if module == "FMGTitDMimicProbe" and command == "knock" then knocks = knocks + 1 H.emit("knock", { n = knocks }) end
end)
H.tests.HHA12 = {
    house(),
    { n = "todoor", s = 3, start = toDoor },
    calm(),
    { n = "visit", s = 15, start = function() knocks = 0 send("hauntmenu", { visit = 1 }) end, done = function() return knocks > 0 end, why = "no visit came" },
    { n = "listen", s = 5 },
    { n = "open", s = 6, start = function()
        if door() == nil then return "the door is missing in the player's game" end
        act(ISOpenCloseDoor:new(me(), door()))
    end, done = isOpen, why = "the player couldn't open the door" },
    { n = "after", s = 35 },
    { n = "shut", s = 4, start = function() act(ISOpenCloseDoor:new(me(), door())) end },        -- for the next test in the same house
}

-- HDO1 = the owner's DO1: the copy comes after a player inside. Unlocked door: it opens it. Locked: one blow a second until it breaks.
-- It is removed as soon as the door is out of its way, or it would go on to the choke.
local function hide() goTo(inward(2)) end
local function comes()
    me():faceLocation(inward(6))
    local f = math.min(place2.far, 3)
    send("spawn", { form = "copy", x = place2.ox - f * (place2.ix - place2.ox), y = place2.oy - f * (place2.iy - place2.oy) })
end
-- Opened and shut by the player first: that takes any lock off, house doors are often locked.
H.tests.HDO1 = {
    house(),
    { n = "todoor", s = 3, start = toDoor },
    { n = "open", s = 6, start = function() act(ISOpenCloseDoor:new(me(), door())) end, done = isOpen, why = "the player couldn't open the door" },
    { n = "pause", s = 2 },
    { n = "close", s = 6, start = function() act(ISOpenCloseDoor:new(me(), door())) end, done = isShut, why = "the player couldn't shut the door" },
    { n = "hide", s = 3, start = hide },
    { n = "unlocked", s = 25, start = comes, done = isOpen, why = "it never opened the unlocked door" },
    { n = "opened", s = 4, start = function() send("remove") end },
    { n = "back", s = 3, start = toDoor },
    { n = "shut", s = 6, start = function() act(ISOpenCloseDoor:new(me(), door())) end, done = isShut, why = "the player couldn't shut the door" },
    { n = "lock", s = 3, start = function() act(ISLockDoor:new(me(), door(), true)) end },
    { n = "hide2", s = 3, start = hide },
    { n = "locked", s = 35, start = comes, done = function() return door() == nil or isOpen() end, why = "it never got through the locked door" },
    { n = "broken", s = 3, start = function() send("remove") end },
}

-- HED2 = the owner's ED2: killed as a copy, and killed while it runs away: "Fought off Death" both times. The kill itself comes from the test
-- menu's command, and so do the three won struggles before the flight.
local from
local buffed = function() return mimic().xpOn == true end
H.tests.HED2 = {
    { n = "place", s = 6, start = place },
    { n = "none", s = 8, start = function() send("hauntmenu", { stage = -1 }) end },
    { n = "spawn", s = 12, start = function() spawn("copy", 8) end, done = appeared, why = NEVER },
    { n = "stand", s = 3 },
    { n = "kill1", s = 8, start = function() send("set", { kill = true }) end },
    { n = "takeoff", s = 8, start = function() send("hauntmenu", { stage = 0 }) end,        -- giving a stage takes the effect away, "none" keeps it
        done = function() return not buffed() end, why = "Fought off Death couldn't be taken away again" },
    { n = "none2", s = 3, start = function() send("hauntmenu", { stage = -1 }) end },
    { n = "spawn2", s = 12, start = function() spawn("true", 8) end, done = appeared, why = NEVER },
    { n = "stand2", s = 2 },
    { n = "flee", s = 12, start = function()
        from = near()
        for _ = 1, 3 do send("set", { mode = "pin" }) send("pinover", { won = true }) end
    end, done = function() local d = near() return d ~= nil and from ~= nil and d >= from + 12 end,        -- the kick alone throws it 5 tiles
        why = "it didn't run away" },
    { n = "kill2", s = 8, start = function() send("set", { kill = true }) end },
}

-- Several tests in one scene (owner, 2026-12-28: more tests in one run). tools/hosted/tests.js says which tests a scene holds.
-- soft = not reaching done() isn't the end: the judge decides and the rest goes on.
local tell = function(command) sendClientCommand(me(), "FMGTitDHosted", command, {}) end
-- As the admin's sandbox panel does it.
local function option(name, value)
    local all = getSandboxOptions():newCopy()
    all:getOptionByName("FMGThingsInTheDark." .. name):setValue(value)
    all:sendToServer()
end
local function god(on)
    me():setGodMod(on)
    sendPlayerExtraInfo(me())
end

-- CROWD = SB2, ZO1, SB1: the switch for Mimics, then ordinary zombies round the player and a Mimic, then their switch.
local lastNoise = 0
local function nearest() return H.crowd(me()).d end
H.tests.CROWD = {
    { n = "place", s = 6, start = place },
    { n = "spawn", s = 12, start = function() spawn("copy", 8) end, done = appeared, why = NEVER },
    { n = "still", s = 3 },
    { n = "off", s = 5, start = function() option("Mimics", false) end },
    { n = "refused", s = 5, start = function() spawn("copy", 8) end },
    { n = "on", s = 3, start = function() option("Mimics", true) end },
    { n = "back", s = 10, soft = true, start = function() spawn("copy", 8) end, done = appeared },
    { n = "zombies", s = 10, start = function() tell("crowd") end, done = function() return H.crowd(me()).n >= 5 end, why = "the zombies never reached the player's game" },
    { n = "leave", s = 20 },
    { n = "wait", s = 20 },
    { n = "free", s = 40, soft = true, start = function() option("MimicKeepAway", false) end, done = function()
        if getTimestampMs() - lastNoise > 2000 then lastNoise = getTimestampMs() addSound(me(), X, Y, 0, 30, 30) end
        return nearest() <= 4
    end },
    { n = "again", s = 18, start = function() option("MimicKeepAway", true) end },
    { n = "wait2", s = 6 },
}

-- NIGHTS = HA3, HA11, HA7, HA8 on one clock: the second visit gives stage 1, two days without a step take it away again, and with no stage
-- left the first night visit can come. Time runs 200 times as fast while there is nothing to measure.
local FAST = 200
local stageIs = function(n) return function() return mimic().hauntStage == n end end
-- The server's clock, 0 = midnight: the player's game counts from another start, and runs ahead while time is fast.
local serverHour = 0
Events.OnServerCommand.Add(function(module, command, args) if module == "FMGTitDHosted" and command == "clock" then serverHour = args.h end end)
local hour = function() return serverHour end
Events.OnServerCommand.Add(function(module, command, args)
    if module == "FMGTitDMimicProbe" and command == "hauntsay" then H.emit("says", { text = args.t }) end
end)
H.tests.NIGHTS = {
    house(),
    { n = "todoor", s = 3, start = toDoor },
    calm(),
    { n = "stage0", s = 5, start = function() send("hauntmenu", { stage = 0 }) end, done = stageIs(0), why = "stage 0 couldn't be set" },
    { n = "visit", s = 15, start = function() knocks = 0 send("hauntmenu", { visit = 2 }) end, done = function() return knocks > 0 end, why = "no visit came" },
    { n = "listen", s = 3 },
    { n = "open", s = 6, start = function() act(ISOpenCloseDoor:new(me(), door())) end, done = isOpen, why = "the player couldn't open the door" },
    { n = "look", s = 2, start = function() me():faceLocation(inward(-6)) end },
    { n = "strike", s = 14, soft = true, start = function() tell("strike") end, done = function() local d = near() return d == nil or d > 6 end },
    { n = "strike2", s = 75, soft = true, start = function() tell("strike") end, done = function() return near() == nil end },
    { n = "gone", s = 3 },
    { n = "outside", s = 4, start = place },
    { n = "days", s = 260, soft = true, start = function() speed(FAST) end, done = stageIs(0) },
    { n = "slow", s = 3, start = function() speed(1) end },
    { n = "skip", s = 8, soft = true, start = function() send("hauntmenu", { skip = true }) send("hauntmenu", { skip = true }) end, done = stageIs(-1) },
    { n = "inside", s = 4, start = toDoor },
    { n = "shut", s = 4, start = function() if isOpen() then act(ISOpenCloseDoor:new(me(), door())) end end },
    { n = "evening", s = 120, start = function() knocks = 0 god(true) speed(FAST) end, done = function() local h = hour() return h >= 22.5 end, why = "the evening never came" },
    { n = "godmode", s = 4, start = function() speed(1) send("hauntmenu") end },
    { n = "night", s = 60, soft = true, start = function() god(false) speed(30) end, done = function() return knocks > 0 end },
    { n = "knocked", s = 4, start = function() speed(1) end },
}

-- One after the other ---------------------------------------------------------------------------------
local queue, name, phases, at, began, lastSample, ready, over = nil, nil, nil, 0, 0, 0, nil, nil
local pause = 0

local function nextTest()
    name = table.remove(queue, 1)
    if name == nil or me():isDead() then
        over = getTimestampMs()
        return H.emit("alldone", {})
    end
    phases, at = H.tests[name], 0
    pause = getTimestampMs() + 5000
end

local function finish(why)
    H.emit("end", { test = name, why = why or "all phases ran" })
    phases = nil
    speed(1)
    if not me():isDead() then
        send("remove")
        tell("clear")
        send("hauntmenu", { stage = -1 })
    end
    nextTest()
end

local function enter(now)
    at, began = at + 1, now
    local p = phases[at]
    if p == nil then return finish() end
    H.emit("phase", { test = name, name = p.n })
    local problem = p.start and p.start()
    if type(problem) == "string" then finish(problem) end
end

local function iconShown()
    for _, i in ipairs(mimic().iconsShown()) do if i.id == "death" then return true end end
    return false
end

local function tick()
    local now, p = getTimestampMs(), me()
    if over then
        if now - over > 3000 then over = now + 600000 getCore():quitToDesktop() end
        return
    end
    if p == nil or ready == nil then return end
    if now - lastSample >= 500 then
        lastSample = now
        local c = H.crowd(p)
        H.care(p)
        H.emit("sample", { test = name or "none", phase = phases and phases[at] and phases[at].n or "ready", d = near() or -1, mad = mimic().madLevel(),
            panic = H.panic(p), counts = FMGThingsInTheDark.counts(p), dead = p:isDead(), user = p:getUsername(), stage = mimic().hauntStage, xp = buffed(),
            icon = iconShown(), mult = H.multiplier(p), stress = H.stat(p, CharacterStat.STRESS), zn = c.n, zd = c.d, zdm = c.dm, zclose = c.close })
    end
    -- one line for each ordinary zombie, every 4 s
    if name == "CROWD" and now - (H.zedsAt or 0) > 4000 then
        H.zedsAt = now
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if not mimic().isMimic(z) then
                local sq = z:getCurrentSquare()
                H.emit("zed", { id = z:getOnlineID(), x = z:getX(), y = z:getY(), d = FMGThingsInTheDark.dist(z:getX(), z:getY(), p:getX(), p:getY()), remote = z:isRemoteZombie(), off = z:isUseless(),
                    state = z:getCurrentActionContextStateName(), target = z:getTarget() ~= nil, outside = sq ~= nil and sq:isOutside(), busy = tostring(mimic().busy(z)), held = mimic().crowdHeld() })
            end
        end
    end
    if queue == nil then
        if now - ready < 10000 then return end
        queue = {}
        for _, t in ipairs(H.RUN.tests) do if H.tests[t] then table.insert(queue, t) else H.emit("end", { test = t, why = "no such test in the test mod" }) end end
        if getAccessLevel() ~= "admin" then H.emit("notadmin", { level = getAccessLevel() }) queue = {} end
        return nextTest()
    end
    if p:isDead() then return finish("the test player died") end
    if now < pause then return end
    if at == 0 then return enter(now) end
    local ph = phases[at]
    if ph.done and ph.done() then return enter(now) end
    if now - began >= ph.s * 1000 then
        if ph.done and not ph.soft then return finish(ph.why) end
        enter(now)
    end
end

Events.OnGameStart.Add(function()
    if not isClient() or H.RUN == nil then return end
    local p = me()
    p:setGodMod(false)
    p:setInvisible(false)
    p:setGhostMode(false)
    sendPlayerExtraInfo(p)
    ready = getTimestampMs()
    H.emit("joined", { x = p:getX(), y = p:getY() })
end)
Events.OnTick.Add(function()
    if H.RUN == nil then return end
    local ok, err = pcall(tick)
    if ok or over then return end
    if name and phases then ok = pcall(finish, "error in the test itself: " .. tostring(err)) end
    if not ok then over = getTimestampMs() H.emit("alldone", { error = err }) end
end)
