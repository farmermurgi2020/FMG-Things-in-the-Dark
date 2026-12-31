-- TEST ONLY (RM-33). This mod's scenes for the pz-hosted-test skill; FMGHostedCore.lua (skill) runs them and says what a phase is.
-- tools/hosted/tests.js decides pass or fail from the numbers.
local H = FMGHosted
local me, act, goTo, place, ahead, tell, speed, god, hour, calm = H.me, H.act, H.goTo, H.place, H.ahead, H.tell, H.speed, H.god, H.hour, H.calm
local mimic = function() return FMGThingsInTheDark.MimicProbe end
local send = function(command, args) mimic().toServer(command, args or {}) end
local near = function() return mimic().nearMimic() end
local function option(name, value) H.option("FMGThingsInTheDark." .. name, value) end

-- Shared phases -------------------------------------------------------------------------------------
local function spawn(form, tiles)
    local x, y = ahead(tiles)
    me():faceLocation(x, y)
    send("spawn", { form = form, x = x, y = y })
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
    { n = "walk", s = 20, start = function() act(ISWalkToTimedAction:new(me(), getCell():getGridSquare(H.X + 7 * H.DX, H.Y + 7 * H.DY, 0))) end,
        done = function() local d = near() return d ~= nil and d <= 8.7 end, why = "the player didn't get within 9 tiles" },
    { n = "near", s = 20 },
    { n = "after", s = 35, start = function() send("remove") end },
}

-- The readings come twice a second, in which a player can cover 3 tiles (run of 2026-12-29): so the distance at which M.A.D. starts is
-- noted in the very frame, and every fifth of a second of the walk with it, to see how fast the player really is.
local madOn, stepAt = false, 0
Events.OnTick.Add(function()
    if H.scene ~= "HMD5" or me() == nil then madOn = false return end
    local on, d, now = mimic().madLevel() > 0, near(), getTimestampMs()
    if on and not madOn then H.emit("madstart", { d = d or -1 }) end
    madOn = on
    if d and d < 14 and d > 7.9 and now - stepAt >= 200 then
        stepAt = now
        H.emit("step", { d = d, run = me():isRunning(), sprint = me():isSprinting(), speed = getGameSpeed() })
    end
end)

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
    if module == "FMGHosted" and command == "house" and search then search.answer = args end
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
            tell("house")
        end
    end }
end
local function inward(n) return place2.ix + n * (place2.ix - place2.ox), place2.iy + n * (place2.iy - place2.oy) end
local function toDoor() goTo(place2.ix, place2.iy) end
H.house, H.toDoor = house, toDoor          -- HostedZones.lua too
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
        if getTimestampMs() - lastNoise > 2000 then lastNoise = getTimestampMs() addSound(me(), H.X, H.Y, 0, 30, 30) end
        return nearest() <= 4
    end },
    { n = "again", s = 18, start = function() option("MimicKeepAway", true) end },
    { n = "wait2", s = 6 },
}

-- NIGHTS = HA3, HA11, HA7, HA8 on one clock: the second visit gives stage 1, two days without a step take it away again, and with no stage
-- left the first night visit can come. Time runs 200 times as fast while there is nothing to measure.
local FAST = 200
local stageIs = function(n) return function() return mimic().hauntStage == n end end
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

-- What the skill's part asks this mod for ------------------------------------------------------------
function H.onEnd()
    send("remove")
    send("hauntmenu", { stage = -1 })
end

local function iconShown()
    for _, i in ipairs(mimic().iconsShown()) do if i.id == "death" then return true end end
    return false
end
-- One line for each ordinary zombie, every 4 s.
local zedsAt = 0
local function zeds(p)
    local now = getTimestampMs()
    if H.scene ~= "CROWD" or now - zedsAt <= 4000 then return end
    zedsAt = now
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if not mimic().isMimic(z) then
            local sq = z:getCurrentSquare()
            H.emit("zed", { id = z:getOnlineID(), x = z:getX(), y = z:getY(), d = H.dist(z:getX(), z:getY(), p:getX(), p:getY()), remote = z:isRemoteZombie(), off = z:isUseless(),
                state = z:getCurrentActionContextStateName(), target = z:getTarget() ~= nil, outside = sq ~= nil and sq:isOutside(), busy = tostring(mimic().busy(z)), held = mimic().crowdHeld() })
        end
    end
end
function H.onSample(p)
    zeds(p)
    return { d = near() or -1, mad = mimic().madLevel(), counts = FMGThingsInTheDark.counts(p), stage = mimic().hauntStage, xp = buffed(), icon = iconShown(), mult = H.multiplier(p) }
end
