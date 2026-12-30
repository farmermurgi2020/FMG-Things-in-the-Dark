-- RM-33: stand-ins for the scenes on the test site (lua/client/HostedPlay.lua). For each phase a little play: what a good mod would do and log there, so the
-- flow and the judges can be checked without the game. The mod itself isn't in it. A play runs beside the game: wait() and to() let time pass.
local P = FMGThingsInTheDark.MimicProbe
function FMGThingsInTheDark.log() end
local X0, Y0 = 0, 0
local plays, now, m, husk, angels, things, gear, pin = {}, nil, nil, nil, {}, {}, {}, nil
local function fire(command, args) W.fire("OnServerCommand", "FMGHosted", command, args) end
local function lx() return W.px - X0 end
local function ly() return W.py - Y0 end

-- what a play can do ----------------------------------------------------------------------------------
local yield = coroutine.yield
local function wait(ms) local t = W.now + ms while W.now < t do yield() end end
local function say(text) FMGThingsInTheDark.log("mimic probe: " .. text) end
local function srv(text)
    W.server("log", { text = (string.gsub(text, " ", "_")) })
    fire("log", { t = text })
end
local function thing(tag, change)
    local t = things[tag]
    for k, v in pairs(change or {}) do t[k] = v end
    local s = { tag = tag }
    for k, v in pairs(t) do if not t.gone or k == "gone" then s[k] = v end end
    W.server("thing", s)
    fire("thing", s)
end
local function mv(k) m.move = k end
-- to the middle of a square, at speed tiles a second
local function to(x, y, z, speed)
    x, y, z = x + 0.5, y + 0.5, z or m.z
    while true do
        local dx, dy, dz = x - m.x, y - m.y, z - m.z
        local d, step = math.sqrt(dx * dx + dy * dy + dz * dz), (speed or 4) / 10
        if d <= step then m.x, m.y, m.z = x, y, z yield() return end
        m.x, m.y, m.z = m.x + dx / d * step, m.y + dy / d * step, m.z + dz / d * step
        yield()
    end
end
local function near(dx, dy) to(lx() - 0.5 + dx, ly() - 0.5 + dy, W.pz) end
local SWIPES, HEAD = { "mv_swiperight", "mv_swipeleft", "mv_swipeboth", "mv_swiperight" }, { "mv_headdoor_a", "mv_headdoor_b" }
local function beat(tag, moves, most)
    for i = 1, most or 99 do
        mv(moves[(i - 1) % #moves + 1])
        wait(1000)
        local t = things[tag]
        if t.hp then t.hp = t.hp - 125 end
        if t.hp and t.hp <= 0 or t.hp == nil and i == 4 then thing(tag, { gone = true }) break end
        thing(tag)
    end
    mv("true_run")
end
local function way(what, up, x, y, n, more) say((up and "up" or "down") .. " the " .. what .. " at " .. x .. "," .. y .. ", " .. n .. " floors, " .. (more or "flat")) end
local function stairs(up, z) say("takes the stairs " .. (up and "up" or "down") .. " after you") to(5, up and 12 or 9, up and z - 1 or z + 1) to(5, up and 9 or 12.4, z, 3) say("off the stairs on floor " .. z) end
local LEAP = "leaps at you: you have nothing, it chokes with both"
local SEE = "you see it from another floor: it stays there and copies you"
local SHUT = "you see it and nothing open leads to you: it waits and copies you from there"
local COMES = "you don't see it: it runs at you"
local function trueForm() m.form = "true" mv("true_run") say("takes its true form") end

-- doors, furniture, walls -----------------------------------------------------------------------------
plays.COURSE = {
    course = function()
        to(11, 4.2) say("jumps a low fence") to(11, 8.2) say("beats on a locked door") beat("door1", HEAD) to(11, 12.2) say("breaks what is in its way") beat("fridge1", SWIPES)
        to(11, 16.4) beat("weak", SWIPES) to(11, 19.4) beat("strong", SWIPES) to(11, 23.4) beat("door2", HEAD) wait(700) beat("fridge2", SWIPES) near(0, -2)
    end,
    copy = function() mv("run_b") to(11, 5.6) trueForm() beat("door1", HEAD) to(11, 12.2) beat("fridge1", SWIPES) wait(300) say("nothing in its way any more: the copy again") wait(1500) m.form = "copy" say("copies you again") near(0, -3) end,
    close = function() to(11, 6.6) trueForm() wait(1200) say("breaks what is in its way") end,
    close_up = function() mv("mv_swiperight") wait(900) say(LEAP) end,
}
plays.ROOMS = {
    two = function() to(11, 16) say("beats on a locked door") beat("door1", HEAD) end,
    two_open = function() wait(400) say("leaves the door: another way") to(17, 16) to(17, 12) near(1, 1) end,
    way = function() to(18, 20) to(18, 12) near(1, 1) end,
    never = function() to(11, 17.4) to(17, 17) to(17, 12) wait(3000) to(17, 18) end,
    wait = function() say(SHUT) m.rush = "waits" end,
    wait_door = function() while not things.door1.open do yield() end wait(600) m.rush = "-" say("you see it: it copies you again") to(12, 17) end,
    shut = function() say(SHUT) m.rush = "waits" end,
    shut_away = function() wait(300) say(COMES) to(13, 21.5) end,
    shut_back = function() m.rush = "waits" say(SHUT) end,
    shut_away2 = function() wait(300) say(COMES) to(13, 17) trueForm() end,
    shut_in = function() say("beats on a window") wait(1500) thing("window", { smashed = true }) say("jumps through a window") to(13, 14.6) say("nothing in its way any more: the copy again") wait(1500) m.form = "copy" say("copies you again") end,
}
local function round1() to(17, 6) to(17, 15) to(12, 15) near(0, 2) end
local function round2() to(12, 15) to(17, 15) to(17, 6) near(1, 1) end
plays.PANELS = { panel = round1, panel_out = round2, panelcopy = round1, panelcopy_out = round2 }
for _, n in ipairs({ "corner", "cornercopy" }) do
    plays.PANELS[n] = function() to(8, 17) to(11, 17) to(11.4, 12) near(-1, 0) end
    plays.PANELS[n .. "_b"] = function() to(11, 12) to(11, 17) to(8, 17) near(0, 2) end
    plays.PANELS[n .. "_c"] = function() to(8, 17) to(11, 17) near(0, 2) end
    plays.PANELS[n .. "_d"] = function() to(11, 17) to(17, 17) to(17, 8) near(2, 1) end
end

-- the taken body --------------------------------------------------------------------------------------
local function hit(how)
    if how == "stomp" then say("its foot comes down 0.08 tiles from your hips") end
    srv("mimic probe: it hits hosttest (" .. how .. ")" .. (how == "stomp" and ", health 100 to 90" or ""))
end
local function gotUp() wait(400) srv("mimic probe: the body gets up, hosttest is 9.0 tiles away") W.server("husk", { items = "Base.Hammer,Base.TinnedSoup," }) wait(3000) end
local function walk(y, f) while husk.y < y do husk.y = husk.y + 0.3 yield() end if f then f() end end
plays.BODY = {
    bat = function() gotUp() srv("mimic probe: it takes the Baseball Bat") for _ = 1, 3 do wait(1500) hit("melee") end end,
    pistol = function() gotUp() srv("mimic probe: it takes the Pistol") for _ = 1, 4 do wait(1500) hit("shot") end srv("mimic probe: its gun is empty") wait(3000) hit("stomp") end,
    bare = function() gotUp() wait(2000) hit("stomp") end,
}
plays.BODYRUN = {
    run = function() gotUp() walk(5.6, function() thing("door1", { open = true, locked = false }) srv("mimic probe: a door is opened") end) walk(9.4) end,
    run_locked = function() srv("mimic probe: a locked door") for _ = 1, 4 do wait(1000) things.door2.hp = things.door2.hp - 125 if things.door2.hp > 0 then thing("door2") end end thing("door2", { gone = true }) srv("mimic probe: a door is broken in") walk(13.4) end,
    run_window = function() wait(1000) thing("window", { smashed = true }) srv("mimic probe: a window is smashed in") wait(500) say("the taken body climbs: window") walk(17.4) end,
    run_low = function() say("the taken body climbs: low") walk(21.4) end,
    run_tall = function() say("the taken body climbs: tall") walk(24) end,
}

-- roofs and ladders -----------------------------------------------------------------------------------
local function climb(x, y, z, more, speed) way("wall", true, x, y, z, more) mv("mv_climbup_a_flat") to(x, y - 0.4, z, speed or 0.95) mv("true_run") say("off the wall on floor " .. z) end
local function down(x, y, z) way("wall", false, x, y, z) mv("mv_climbdown_a_flat") to(x, y, 0, 2) mv("true_run") say("off the wall on floor 0") end
plays.ROOF = {
    roof = function() to(15, 19) climb(15, 19, 1) near(0, 2) wait(500) say(LEAP) end,
    roof_kicks = function()
        for i = 1, 3 do
            pin = { step = "choke", meter = 50 }
            while pin.meter < 1000 do yield() end
            pin = nil
            say("struggle WON after 0.5 s, 0 right keys") say("kicked it 3.0 tiles away")
            wait(2500)
            if i < 3 then say(LEAP) end
        end
        say("runs away, 14 tiles")
    end,
    roof_flee = function() say("runs away, 14 tiles") to(12, 18) say("down from here by the wall") down(12, 20, 1) to(12, 31.5) end,
}
plays.ROOFS = {
    roofs = function() to(16, 8.4) climb(16, 8.4, 1, "low") near(0, 2) end,
    roofs_other = function() to(16, 7) down(16, 9, 1) to(6, 8.4) climb(6, 8.4, 1) near(1, 1) end,
    roofs_high = function() to(1, 11) to(1, 19) to(5, 19) climb(5, 19, 3) near(0, 2) end,
    roofs_six = function() to(10, 19) to(16, 19) climb(16, 19, 6) near(0, 2) end,
}
plays.LADDERS = {
    beside = function() to(4, 11) climb(4, 11, 2) near(0, 1) end,
    beside_down = function() to(4, 10) down(4, 12, 2) near(0, -2) end,
    rungs = function() wait(300) say(COMES) mv("sprint_b") to(5, 11.4) way("ladder", true, 5, 11, 2, "ladder") end,
    rungs_watch = function() mv("ladder_up_a") to(5, 11, 2, 1) mv("run_b") say("off the ladder on floor 2") to(5, 10) end,
    rungs_down = function() wait(300) say(COMES) to(5, 11) way("ladder", false, 5, 11, 2, "ladder") mv("ladder_down_a") to(5, 11.4, 0, 1) end,
    glance = function() say(SEE) m.rush = "waits" end,
    glance_away = function() wait(300) say(COMES) to(20, 19.5) end,
    glance_back = function() say(SEE) end,
    glance_away2 = function() wait(300) say(COMES) to(20, 12) trueForm() end,
    glance_watch = function() climb(20, 11.4, 2) end,
}

-- the house with stairs -------------------------------------------------------------------------------
local function atWindow(x, y, z, more) climb(x, y, z, "window" .. (more or "")) end
local function upTo() to(5, 13) stairs(true, 1) near(0, 2) end
plays.HOUSE = {
    window = function() to(15, 15.4) atWindow(15, 15.4, 1) thing("window", { smashed = true }) near(0, 2) end,
    stairs = upTo, stairs_down = function() to(5, 9) stairs(false, 0) to(7, 15) near(0, -2) end, stairs_again = upTo, stairs_leap = function() wait(800) say(LEAP) end,
    copy = function() wait(300) say(COMES) mv("sprint_b") to(5, 13) say("takes the stairs up after you") end,
    copy_watch = function() to(5, 12) to(5, 9, 1, 3) say("off the stairs on floor 1") end,
    steps = function() to(5, 13) end, steps_leave = upTo,
    watched = function() say(SEE) m.rush = "waits" end,
    fridge = upTo,
}
plays.HIGH = { high = function() for z = 1, 5 do stairs(true, z) end near(0, 2) end }

-- upstairs windows ------------------------------------------------------------------------------------
local function glass() thing("window", { smashed = true }) end
local function byLeaps(x, z, boards, k)
    to(x, 16) if m.form == "copy" then trueForm() end
    way("wall", true, x, 15, z, "window, 5 leaps") mv("mv_climbup_a_window") to(x, 15, z == 2 and 1 or z, 1) mv(k or "mv_climbleap_l") to(14, 15, z, 4)
    if boards then say("boards on the window: it kicks them in") wait(1000) thing("window", { boards = false }) end
    glass() mv("true_run") say("off the wall on floor " .. z)
end
local function crawl(n) mv("mv_climbcrawl_over") to(14, 14.6 - n, 1, 2) mv("mv_climbcrawl_down") to(14, 13.6 - n, 1, 2) end
plays.WINDOWS = {
    win1 = function() to(14, 15) atWindow(14, 15, 1) glass() near(0, 2) end,
    boards = function() to(14, 15) atWindow(14, 15, 1) say("boards on the window: it kicks them in") wait(1200) thing("window", { boards = false }) wait(300) glass() near(0, 2) end,
    win3 = function() to(14, 15) atWindow(14, 15, 3) glass() near(0, 2) end,
    crate = function() to(14, 15) atWindow(14, 15, 1, ", over 1 behind it") glass() crawl(1) say("over it and down on all fours, you 1.0 tiles away: up in its true form") wait(700) say(LEAP) end,
    row = function() to(14, 16) trueForm() to(14, 15) atWindow(14, 15, 1, ", over 3 behind it") glass() crawl(3) say("over it and down on all fours, you 5.0 tiles away: up as the copy") end,
}
plays.LEAPS = {
    left = function() byLeaps(9, 1) near(0, 2) end, right = function() byLeaps(19, 1) near(0, 2) end, slant = function() byLeaps(11, 2, false, "mv_climbleapup_l") near(0, 2) end,
    porch = function() to(14, 15) atWindow(14, 15, 3, ", a jump past the open floor") glass() near(0, 2) end,
    leapboards = function() byLeaps(9, 1, true) near(0, 2) end, leapcopy = function() byLeaps(9, 1) near(0, 2) end,
}
plays.POINT = { point = function() to(5, 25) end, point_second = function() to(16, 4) end, point_me = function() near(-2, 0) end }
P.markPoint, P.runToPoint, P.chaseAnew = function(sq) if sq == nil then error("no square") end end, function() end, function() end

-- Angels ----------------------------------------------------------------------------------------------
local function goes(a, x, y, ms) a.form = "ghost" local fx, fy, n = a.x, a.y, ms / 100 for i = 1, n do a.x, a.y = fx + (x - fx) * i / n, fy + (y - fy) * i / n yield() end a.form = "tile" end
local function panics(tiles) if W.dist(angels[1].x + 0.5, angels[1].y + 0.5, lx(), ly()) <= tiles then W.stats.PANIC = 100 end end
plays.FEAR = {
    look = function() wait(200) srv("Angel 1 woke at 16,12; 0 s countdown") angels[1].awake, angels[1].state = true, "out" while true do W.stats.PANIC, W.stats.STRESS = 100, math.min(100, W.stats.STRESS + 1 / 12) yield() end end,
    leave = function() while true do W.stats.STRESS = math.max(0, W.stats.STRESS - 0.02) yield() end end,
    behind = function() local a = angels[1] a.form = "ghost" while true do a.y = a.y + 0.2 panics(5) yield() end end,
    freeze = function() angels[1].form, angels[1].y = "tile", math.floor(angels[1].y) end,
}
plays.FEAR.stay = plays.FEAR.look
local function byMirror(x, y) return function() while #angels == 0 do yield() end wait(800) goes(angels[1], x, y, 5000) angels[1].trap = "mirror" srv("Angel 7 trapped by a mirror at " .. x .. "," .. y .. ": 1 in front, 0 to the side") end end
plays.MIRROR = {
    beside = function() while #angels == 0 do yield() end wait(800) srv("Angel 7 at 20,12 sees mirror at 16,12 (x): 0 in front, 4 to the side (at most 1)") goes(angels[1], 20, 12, 5000) end,
    front = byMirror(18, 16), past = byMirror(17, 12), behind = function() while #angels == 0 do yield() end wait(800) goes(angels[1], 11, 11, 5000) end,
}
local function awake() local n = 0 for _, a in ipairs(angels) do if a.awake then n = n + 1 end end return n end
local function pair(more) return function() while awake() < 2 do yield() end wait(1000) for _, a in ipairs(angels) do if a.awake then a.trap = "angel" end end
    srv("Angels 1 (14,16) and 2 (18,16) face each other (E and W) 3 tile(s) apart and hold each other" .. (more or " for 1 in-game day(s)")) end end
local function both() for i = 1, 20 do for _, a in ipairs(angels) do a.form, a.y = "ghost", a.y + 0.2 end yield() end end
local function stop() for _, a in ipairs(angels) do a.form, a.y = "tile", math.floor(a.y) end end
plays.PAIRS = { pair = pair(), side_away = both, side_look = stop, line_away = both, line_look = stop }
local since = 0
plays.HOLD = { held = pair(" (never break free)"), held_change = function() since = W.hours end,
    held_day = function() while W.hours < since + 24 do yield() end for _, a in ipairs(angels) do a.trap = "no" end srv("Angels 1 and 2 no longer hold each other (1 in-game day(s) are over)") end }
local function loaded() wait(1500) for i = 1, 2 do srv("Angel " .. i .. " statue loaded at 5,24 (still trapped)") end end
local statues, graves = 0, 0
local function third() for _, a in ipairs(angels) do if a.trap == "no" then return a end end end
plays.FAR = {
    far_put = function() statues, graves = 2, 1 end, far_pair = pair(), far_back = loaded,
    home_wake = function() wait(300) local a = third() a.awake, a.state = true, "waking" end,
    home_out = function() local a = third() a.state = "out" goes(a, 16, 11, 900) a.form = "ghost" a.y = 12 graves, statues = 0, 3 end,
    home_look = function() third().form = "tile" end,
    home_day = function() local t = W.hours while W.hours < t + 24 do yield() end local a = third() a.state, a.awake, a.x, a.y, a.form = "dormant", false, 16, 10, "-" graves, statues = 1, 2 srv("Angel 3 going home (alone for 1 in-game day(s)); home not loaded, will finish there") end,
}
plays.GRAB = {
    grab = function() while #angels < 2 do yield() end wait(3000) W.px, W.py = W.px + 300, W.py + 50 srv("grab: hosttest sent to 11500,10100 (try 1)") end,
    ["return"] = function() table.remove(angels, 2) end,
    walk = function() wait(4000) srv("grab: protection ended for hosttest (moved); Angels hunt them again") end,
    hunted = function() goes(angels[1], 6, 9, 3000) end, hunted_look = stop,
}

-- item XP ---------------------------------------------------------------------------------------------
local function gain(n) for _, g in pairs(gear) do g.xp = g.xp + n * g.need if g.xp >= g.need then g.xp, g.lvl, g.need = g.xp - g.need, g.lvl + 1, 1100 end end end
local function reward() srv("Angel trapped: +20% XP on 8 item(s) of hosttest") gain(0.2) end
plays.ITEMXP = {
    trap = function() byMirror(17, 12)() reward() end, take = function() wait(700) angels[1].trap = "no" end,
    trap2 = function() wait(900) angels[1].trap = "mirror" srv("Angel 7 trapped by a mirror at 17,12: 1 in front, 1 to the side") end,
}
plays.ITEMXP.take2 = plays.ITEMXP.take
plays.ITEMXP.trap3 = function() plays.ITEMXP.trap2() reward() end

-- the server's answers --------------------------------------------------------------------------------
local C = W.commands
function C.site(a) X0, Y0 = math.floor(a.x) - 16, math.floor(a.y) - 16 W.server("site", { x = X0, y = Y0, ok = true }) fire("site", { ok = true, x = X0, y = Y0 }) end
function C.build(a)
    things, angels, husk = {}, {}, nil
    W.after(300, function() fire("wiped", {}) end)
    W.after(2300, function()
        local n = 0
        FMGHosted.PLANS[a.plan]({ put = function(kind, x, y, z, o)
            n, o = n + 1, o or {}
            if kind == "grave" then table.insert(angels, { id = #angels + 1, state = "dormant", form = "-", x = x, y = y, look = "-", f = o.sprite, trap = "no", awake = false }) end
            if not o.tag then return end
            things[o.tag] = kind == "door" and { gone = false, hp = o.health or 500, open = false, locked = o.locked == true } or kind == "window" and { gone = false, smashed = false, boards = o.boards ~= nil } or { gone = false, hp = o.health }
            thing(o.tag)
        end }, a)
        W.server("built", { plan = a.plan, objects = n, put = n })
        fire("built", { plan = a.plan, n = 0 })          -- the pretend squares are empty
    end)
end
function C.toggle(a) thing(a.tag, { open = not things[a.tag].open, locked = false }) end
function C.take(a) thing(a.tag, { gone = true }) end
function C.mirror() things.mirror = { gone = false } thing("mirror") end
function C.lies() W.server("lies", { n = 1, names = "Base.Hammer" }) end
function C.heal() end
function C.mirrors() end
function C.grid() end
function C.holdall() end
function C.nohusk() husk = nil end
function C.angel(a) table.insert(angels, { id = #angels + 1, state = "out", form = "tile", x = a.x, y = a.y, look = a.look, f = a.f, trap = "no", awake = true }) end
function C.count(a) W.server("count", { label = a.label, statues = statues, graves = graves, looks = "grab_e@5,24;kneel_w@9,24;" }) end
function C.give(a) gear[a.key] = { lvl = 1, xp = 0, need = 100 } fire("gave", { key = a.key, id = a.key }) end
function C.level() for _, g in pairs(gear) do g.lvl, g.xp, g.need = 20, 0, 1000 end end
function C.itemxp(a) for k, g in pairs(gear) do W.server("itemxp", { label = a.label, item = k, there = true, lvl = g.lvl, xp = g.xp, need = g.need }) end end

-- the player, the squares, the mod --------------------------------------------------------------------
W.pz = 0
local hand, worn = nil, false
function W.me.teleportTo(_, x, y, z) W.px, W.py, W.pz = x, y, z or 0 end
function W.me.getZ() return W.pz end
function W.me.faceLocationF() end
function W.me.getInventory() return { getItemById = function(_, id) return gear[id] end } end
function W.me.getPrimaryHandItem() return hand end
function W.me.setPrimaryHandItem(_, it) hand = it end
function W.me.isEquippedClothing() return worn end
sendEquip = function() end
ISWearClothing = { new = function(_, _, it) if it == nil then error("nothing to wear") end return function() W.after(1500, function() worn = true end) end end }
local cell = getCell
getCell = function()
    local c = cell()
    return { getZombieList = c.getZombieList, getGridSquare = function(_, x, y, z) if z and z > 0 then return nil end return c.getGridSquare(c, x, y) end }
end
P.freeWay = function() return true end
P.pinState = function() return pin end
P.readings = function() return m and { { "hosttest", { x = X0 + m.x, y = Y0 + m.y, z = m.z, form = m.form, mode = m.mode, move = m.move, rush = m.rush } } } or {} end
local playing = function() return FMGHosted.scene ~= nil and plays[FMGHosted.scene] ~= nil end
local toServer = P.toServer
function P.toServer(c, a)
    if not playing() then return toServer(c, a) end
    if c == "spawn" then W.after(700, function() m = { x = a.x - X0, y = a.y - Y0, z = 0, form = a.form, mode = "stand", move = "idle_one", rush = "-" } end)
    elseif c == "remove" then m, pin = nil, nil
    elseif c == "husktest" then husk = { x = a.x - X0, y = a.y - Y0, z = 0 }
    elseif c == "hit" then srv("mimic probe: body: -1.00 (another floor), 5.0 of 6 left")
    elseif c == "set" and a.kill then W.after(3000, function() m = nil srv("Mimic killed: +75% XP on 8 item(s) of hosttest") gain(0.75) end)
    elseif c == "set" and m then m.mode, m.form = a.mode or m.mode, a.form or m.form end
end

local wrapped, sayAngels = false, nil
local tick, sample = W.tick, W.sample
function W.tick()
    tick()
    if not wrapped then
        wrapped = true
        local emit = FMGHosted.emit
        function FMGHosted.emit(ev, v)
            emit(ev, v)
            if ev ~= "phase" then return end
            local play = plays[v.test] and plays[v.test][v.name]
            now = play and coroutine.create(play) or nil
        end
    end
    if now then
        if coroutine.status(now) == "dead" then now = nil
        else
            local ok, err = coroutine.resume(now)
            if not ok then now = nil print("[FMGHosted] server error t=" .. W.now .. " text=stand-in_" .. (string.gsub(tostring(err), "%s", "_"))) end
        end
    end
    if playing() then
        local list = {}
        for i, a in ipairs(angels) do list[i] = a end
        fire("now", { angels = list, hx = husk and husk.x, hy = husk and husk.y })
    end
end
function W.sample()
    local s = sample()
    if not playing() then return s end
    s.angels = ""
    for _, a in ipairs(angels) do s.angels = s.angels .. string.format("%d:%s:%s:%.1f:%.1f:%s:%s:%s;", a.id, a.state, a.form, a.x, a.y, a.look, a.f, a.trap) end
    if s.angels == "" then s.angels = "-" end
    if husk then s.hx, s.hy, s.hz = husk.x, husk.y, 0 end
    return s
end
for _, n in ipairs({ "COURSE", "ROOMS", "PANELS", "BODY", "BODYRUN", "ROOF", "ROOFS", "LADDERS", "HOUSE", "HIGH", "WINDOWS", "LEAPS", "POINT" }) do table.insert(W.scenes, n) end
-- One login of the pretend world lasts 2000 seconds, not enough for all: the Angels come after a second login. No real run logs in twice for them.
W.scenes2 = { "FEAR", "MIRROR", "PAIRS", "HOLD", "FAR", "GRAB", "ITEMXP" }
function W.relog()
    wrapped, now, m, husk, angels, things = false, nil, nil, nil, {}, {}
    FMGThingsInTheDark.log = function() end
end
