-- TEST ONLY (RM-33). The scenes on the test site: buildings from HostedPlans.lua, the Mimic outside, the player inside. A scene is a row of rounds; a round
-- is: build, stand, spawn, put (the player goes to their place), then what is judged, then off. tools/hosted/tests.js decides from the log.
local H = FMGHosted
local me, tell = H.me, H.tell
local T = FMGThingsInTheDark
local function mimic() return T.MimicProbe end
local function send(command, args) mimic().toServer(command, args or {}) end

-- The mod's own lines, this game's and the server's ---------------------------------------------------
local lines, mark = {}, 1
local log = T.log
function T.log(msg)
    log(msg)
    H.emit("log", { text = msg })
    lines[#lines + 1] = tostring(msg)
end
local function seen(text)
    for i = mark, #lines do if string.find(lines[i], text, 1, true) then return true end end
    return false
end
local site, reply, things, now, given = nil, {}, {}, { angels = {} }, {}
Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "FMGHosted" then return end
    if command == "log" then lines[#lines + 1] = args.t
    elseif command == "thing" then things[args.tag] = args
    elseif command == "now" then now = args if now.angels == nil then now.angels = {} end
    elseif command == "gave" then given[args.key] = args.id
    elseif command == "site" or command == "built" or command == "wiped" then reply[command] = args end
end)

-- Where things are, in squares of the site ------------------------------------------------------------
local function wx(x) return site.x + x + 0.5 end
local function wy(y) return site.y + y + 0.5 end
local function at(x, y, z)
    me():teleportTo(wx(x), wy(y), z or 0)
end
local function square(x, y, z) return getCell():getGridSquare(site.x + x, site.y + y, z or 0) end
-- The Mimic: x, y, z, form, mode, move, rush and d, how far it is from the player on the same floor (99 on another one).
local function M()
    local r = site and mimic().readings()[1]
    if r == nil then return nil end
    r = r[2]
    local p = me()
    local d = H.dist(r.x, r.y, p:getX(), p:getY())
    return { x = r.x - site.x, y = r.y - site.y, z = r.z, form = r.form, mode = r.mode, move = r.move, rush = r.rush, wx = r.x, wy = r.y, flat = d, d = math.abs(r.z - p:getZ()) < 0.2 and d or 99 }
end
-- With nothing between them, or it could be on the other side of a wall.
local function by(tiles)
    return function()
        local m, p = M(), me()
        return m ~= nil and m.d <= tiles and mimic().freeWay(getCell(), m.wx, m.wy, p:getX(), p:getY(), math.floor(p:getZ())) == true
    end
end
local function angel(n) return now.angels[n or 1] end

-- Which way the player looks, every frame: a square, "away" from the Mimic, or "angel", at the nearest one.
local face = nil
local function look()
    if face == nil or site == nil then return end
    local p = me()
    if face == "away" then
        local m = M()
        if m then p:faceLocationF(2 * p:getX() - m.wx, 2 * p:getY() - m.wy) end
    elseif face == "angel" then
        local best, bd = nil, 1e9
        for _, a in ipairs(now.angels) do
            local d = H.dist(site.x + a.x, site.y + a.y, p:getX(), p:getY())
            if a.state ~= "dormant" and d < bd then best, bd = a, d end
        end
        if best then p:faceLocationF(site.x + best.x + 0.5, site.y + best.y + 0.5) end
    else p:faceLocationF(wx(face[1]), wy(face[2])) end
end

-- What only a look at every frame can show: jumps in height or place, standing in things, standing still. One line for each phase.
local track, last = nil, nil
local function flush()
    if track and track.n > 0 then H.emit("track", track) end
    track = nil
end
local function follow()
    local m = M()
    if track == nil then return end
    if m == nil then last = nil return end
    local t = getTimestampMs()
    local tr = track
    if tr.n == 0 then tr.zmin, tr.zmax, tr.x0, tr.y0, tr.ymin, tr.ymax, tr.dmin = m.z, m.z, m.x, m.y, m.y, m.y, 99 end
    tr.n = tr.n + 1
    tr.zmin, tr.zmax, tr.ymin, tr.ymax, tr.dmin = math.min(tr.zmin, m.z), math.max(tr.zmax, m.z), math.min(tr.ymin, m.y), math.max(tr.ymax, m.y), math.min(tr.dmin, m.d)
    tr.x, tr.y, tr.z, tr.d, tr.form = m.x, m.y, m.z, m.d, m.form
    if m.form == "true" and tr.changed == nil then tr.changed, tr.cx, tr.cy, tr.cz = t, m.x, m.y, m.z end
    if last and t - last.t < 200 then
        local dz, dxy = math.abs(m.z - last.z), H.dist(m.x, m.y, last.x, last.y)
        tr.dz, tr.dxy = math.max(tr.dz, dz), math.max(tr.dxy, dxy)
        if m.move ~= last.move then
            H.emit("anim", { k = m.move, phase = tr.phase, x = m.x, y = m.y, z = m.z, form = m.form })
        end
        if dxy < 0.02 and dz < 0.005 then last.still = last.still + t - last.t else last.still = 0 end
        tr.still = math.max(tr.still, last.still)
        local sq = getCell():getGridSquare(math.floor(m.wx), math.floor(m.wy), math.floor(m.z + 0.05))
        local moves = string.sub(m.move, 1, 8) == "mv_climb" or string.sub(m.move, 1, 7) == "ladder_" or string.sub(m.move, 1, 8) == "mv_fence" or string.sub(m.move, 1, 5) == "climb"
        if sq and not moves and not sq:isFree(false) then last.solid = last.solid + t - last.t else last.solid = 0 end
        tr.solid = math.max(tr.solid, last.solid)
    else last = { still = 0, solid = 0 } end
    last.t, last.x, last.y, last.z, last.move = t, m.x, m.y, m.z, m.move
end
-- It dropped through floors about half a second after stairs or a wall (runs of 2026-12-29): the ten frames before such a drop, and what the game thinks of it.
local ring, told = {}, 0
local function drops()
    local list, zed = getCell():getZombieList(), nil
    for i = 0, list:size() - 1 do if mimic().isMimic(list:get(i)) then zed = list:get(i) break end end
    if zed == nil then ring = {} return end
    local sq, z = zed:getCurrentSquare(), zed:getZ()
    local own = getCell():getGridSquare(math.floor(zed:getX()), math.floor(zed:getY()), math.floor(z + 0.05))
    local one = string.format("%d:%.2f,%.2f,%.3f:sq=%s:own=%s:%s%s%s", getTimestampMs() % 100000, zed:getX(), zed:getY(), z, sq and sq:getX() - site.x .. "/" .. sq:getY() - site.y .. "/" .. sq:getZ() or "nil",
        own and tostring(own:TreatAsSolidFloor()) or "nil", zed:isClimbing() and "climbing" or "-", zed:isRemoteZombie() and ",remote" or "", ",f" .. string.format("%.3f", zed:getFallTime()))
    local lastZ = ring.z
    ring[#ring + 1], ring.z = one, z
    if #ring > 10 then table.remove(ring, 1) end
    if lastZ and lastZ - z > 0.02 and told < 40 and not zed:isClimbing() then
        told = told + 1
        H.emit("drop", { from = lastZ, to = z, frames = table.concat(ring, "|") })
    end
end
Events.OnTick.Add(function()
    if site == nil or H.RUN == nil then return end
    local ok, err = pcall(function() look() follow() drops() end)
    if not ok and lines.err ~= err then lines.err = err H.emit("trouble", { text = err }) end
end)

-- Phases --------------------------------------------------------------------------------------------
-- What is judged is always soft: not getting there is for the judge, and the next round goes on.
-- Once done it goes on for LINGER ms: the line or the frame that ended it has to be in the log of this phase, and in a reading of both sides.
local LINGER = 600
local function phase(n, s, start, done, why)
    local met = nil
    return { n = n, s = s, why = why, soft = why == nil, done = done and function()
        if met == nil and done() then met = getTimestampMs() end
        return met ~= nil and getTimestampMs() - met >= LINGER
    end, start = function()
        met = nil
        flush()
        mark, last = #lines + 1, nil
        track = { phase = n, n = 0, dz = 0, dxy = 0, still = 0, solid = 0 }
        return start and start()
    end }
end
-- Forest round the first test spawn; the server says which one has no building or water.
local SPOTS = { { 11200, 10050 }, { 11160, 9960 }, { 11270, 10120 }, { 11240, 10650 }, { 10900, 10560 }, { 10950, 10590 }, { 10880, 10720 }, { 10390, 10330 } }
local looking = nil
local function objects()
    local n = 0
    for z = 0, 8 do for x = 0, H.SITE - 1 do for y = 0, H.SITE - 1 do
        local sq = square(x, y, z)
        if sq then n = n + sq:getObjects():size() end
    end end end
    return n
end
-- What the server took away but this game still shows, or the numbers of the objects would differ from then on.
local function clean()
    local left = 0
    for z = 0, 8 do for x = 0, H.SITE - 1 do for y = 0, H.SITE - 1 do
        local sq = square(x, y, z)
        local list = sq and sq:getObjects()
        for i = (list and list:size() or 0) - 1, 0, -1 do
            local o = list:get(i)
            if z > 0 or not o:isFloor() then sq:RemoveTileObject(o) left = left + 1 end
        end
        if sq and z > 0 then sq:RecalcAllWithNeighbours(true) end
    end end end
    H.emit("cleaned", { left = left })
end
-- Floors that stand there but don't carry in this game: the Mimic sank through a roof (first run, 2026-12-29). Counted, then worked out anew.
local function floors()
    local n, first, all = 0, "-", 0
    for z = 1, 8 do for x = 0, H.SITE - 1 do for y = 0, H.SITE - 1 do
        local sq = square(x, y, z)
        local list = sq and sq:getObjects()
        for i = 0, (list and list:size() or 0) - 1 do
            if list:get(i):isFloor() then
                all = all + 1
                if not sq:TreatAsSolidFloor() then
                    n = n + 1
                    if first == "-" then first = x .. "," .. y .. "," .. z end
                    sq:RecalcAllWithNeighbours(true)
                end
                break
            end
        end
    end end end
    H.emit("floors", { all = all, hollow = n, first = first })
end
local function build(key, plan, args)
    return phase(key .. "_build", 160, function()
        send("remove")
        face, things, looking = nil, {}, { i = 0, at = 0, step = site and "go" or "find" }
    end, function()
        local t, l = getTimestampMs(), looking
        if l.step == "find" then
            if reply.site and reply.site.ok then site, l.step, l.at = reply.site, "go", 0 return false end
            if l.i == 0 or reply.site or t - l.at > 12000 then
                l.i, l.at, l.asked, reply.site = l.i + 1, t, nil, nil
                if SPOTS[l.i] then H.goTo(SPOTS[l.i][1], SPOTS[l.i][2]) end
            elseif not l.asked and t - l.at > 6000 and SPOTS[l.i] then
                l.asked = true
                tell("site", { x = SPOTS[l.i][1], y = SPOTS[l.i][2] })
            end
        elseif l.step == "go" then
            l.far = H.dist(me():getX(), me():getY(), wx(16), wy(16)) > 40
            at(30, 30)
            l.step, l.at = "ask", t
        elseif l.step == "ask" and t - l.at > (l.far and 7000 or 1500) then
            local a = { plan = plan }
            for k, v in pairs(args or {}) do a[k] = v end
            reply.built, reply.wiped = nil, nil
            tell("build", a)
            l.step = "wait"
        elseif l.step == "wait" then
            if reply.wiped then reply.wiped = nil clean() end
            if reply.built and t - (l.counted or 0) > 1000 then
                l.counted = t
                local n = objects()
                if n >= reply.built.n then
                    H.emit("stands", { plan = plan, here = n, server = reply.built.n })
                    floors()
                    return true
                end
                H.emit("short", { plan = plan, here = n, server = reply.built.n })
            end
        end
        return false
    end, "the building never stood in the player's game")
end
local SET = { run = { mode = "run" }, pin = { mode = "pin" }, copy = { form = "copy", copying = true, fight = true } }
-- o: plan, args, mimic = { x, y, "true" | "copy" }, from = where the player stands meanwhile, to = { x, y, z }, face, set, s, done, more = further phases { name, s, start, done }
local function round(key, o)
    local list = {}
    local function add(p) list[#list + 1] = p end
    if o.plan then add(build(key, o.plan, o.args)) end
    if o.mimic then
        local mx, my, form = o.mimic[1], o.mimic[2], o.mimic[3]
        local fx, fy = (o.from or { 26, 28 })[1], (o.from or { 26, 28 })[2]
        add(phase(key .. "_stand", 3, function() at(fx, fy) face = { mx, my } end))
        add(phase(key .. "_spawn", 15, function()
            send("spawn", { form = form, x = wx(mx), y = wy(my) })
            send("set", { copying = false, fight = false })
        end, function() return M() ~= nil end, "the Mimic never appeared for the player"))
    end
    add(phase(key .. "_put", 3, function() if o.to then at(o.to[1], o.to[2], o.to[3]) end face = o.face end))
    add(phase(key, o.s, function()
        if o.set then send("set", SET[o.set]) end
        return o.start and o.start()
    end, o.done))
    for _, m in ipairs(o.more or {}) do add(phase(key .. "_" .. m[1], m[2], m[3], m[4])) end
    add(phase(key .. "_off", 3, function() face = nil send("remove") return o.stop and o.stop() end))
    return list
end
local function scene(...)
    local list = {}
    for _, r in ipairs({ ... }) do for _, p in ipairs(r) do list[#list + 1] = p end end
    return list
end
local function put(x, y, z, f) return function() at(x, y, z) face = f end end
local function turn(f) return function() face = f end end
local function form(what) return function() local m = M() return m ~= nil and m.form == what end end
local function both(a, b) return function() return a() and b() end end
local function either(a, b) return function() return a() or b() end end
local function line(text) return function() return seen(text) end end
local function up(z) return function() local m = M() return m ~= nil and m.z >= z - 0.02 end end
local function ground() local m = M() return m ~= nil and m.z <= 0.02 end

-- Doors, furniture, walls in its way ------------------------------------------------------------------
H.tests.COURSE = scene(
    round("course", { plan = "course", mimic = { 11, 2, "true" }, to = { 11, 27 }, face = { 11, 0 }, set = "run", s = 110, done = by(2.6), stop = function() tell("lies", { x = 11, y = 13 }) end }),
    round("copy", { plan = "copycourse", mimic = { 11, 2, "copy" }, to = { 11, 18 }, face = { 11, 30 }, set = "copy", s = 70, done = function() return things.fridge1 ~= nil and things.fridge1.gone == true and form("copy")() end }),
    round("close", { plan = "thick", mimic = { 11, 3, "copy" }, to = { 11, 14 }, face = { 11, 30 }, set = "copy", s = 25, done = both(line("breaks what is in its way"), form("true")),
        more = { { "up", 10, put(11, 4, 0, { 11, 8 }), line("leaps at you") } } }))
H.tests.ROOMS = scene(
    round("two", { plan = "twodoors", mimic = { 11, 22, "true" }, to = { 13, 11 }, face = { 11, 16 }, set = "run", s = 25, done = function() return things.door1 ~= nil and things.door1.hp ~= nil and things.door1.hp <= 3750 end,
        more = { { "open", 20, function() tell("toggle", { tag = "door2" }) end, by(2.6) } } }),
    round("way", { plan = "openway", mimic = { 11, 21, "true" }, to = { 11, 11 }, face = { 11, 16 }, set = "run", s = 25, done = by(2.6) }),
    round("never", { plan = "never", mimic = { 11, 22, "true" }, to = { 13, 11 }, face = { 13, 5 }, set = "run", s = 25 }),
    round("wait", { plan = "look", mimic = { 13, 21, "copy" }, to = { 13, 13 }, face = { 13, 21 }, set = "copy", s = 7,
        more = { { "door", 4, function() tell("toggle", { tag = "door1" }) end } } }),
    round("shut", { plan = "shutin", mimic = { 13, 23, "copy" }, to = { 13, 11 }, face = { 13, 23 }, set = "copy", s = 6,
        more = { { "away", 0.8, turn({ 13, 5 }) }, { "back", 4, turn({ 13, 23 }) }, { "away2", 15, turn({ 13, 5 }), form("true") },
            { "in", 20, turn({ 13, 23 }), either(line("leaps at you"), line("copies you again")) } } }))
H.tests.PANELS = scene(
    round("panel", { plan = "panels", mimic = { 12, 4, "true" }, to = { 12, 11 }, face = { 12, 16 }, set = "run", s = 20, done = by(2.6), more = { { "out", 20, put(12, 6, 0, { 12, 12 }), by(2.6) } } }),
    round("panelcopy", { mimic = { 12, 4, "copy" }, to = { 12, 11 }, face = { 12, 0 }, set = "copy", s = 20, done = by(3.6), more = { { "out", 20, put(12, 5, 0, { 12, 0 }), by(3.6) } } }),
    round("corner", { plan = "counters", mimic = { 8, 8, "true" }, to = { 14, 11 }, face = { 11, 16 }, set = "run", s = 20, done = by(2.6),
        more = { { "b", 20, put(7, 13), by(2.6) }, { "c", 20, put(11, 13), by(2.6) }, { "d", 20, put(13, 7), by(2.6) } } }),
    round("cornercopy", { mimic = { 8, 8, "copy" }, to = { 14, 11 }, face = "away", set = "copy", s = 20, done = by(3.6),
        more = { { "b", 20, put(7, 13, 0, "away"), by(3.6) }, { "c", 20, put(11, 13, 0, "away"), by(3.6) }, { "d", 20, put(13, 7, 0, "away"), by(3.6) } } }))

-- The taken body --------------------------------------------------------------------------------------
local function husk(x, y, armed) return function() send("husktest", { armed = armed, x = wx(x), y = wy(y) }) end end
local function inHand(key)
    return function()
        local it = given[key] and me():getInventory():getItemById(given[key])
        if it == nil then return false end
        if me():getPrimaryHandItem() ~= it then me():setPrimaryHandItem(it) sendEquip(me()) end
        return true
    end
end
local function give(key, kind, rounds)
    return phase("give_" .. key, 8, function() given[key] = nil tell("give", { key = key, kind = kind, rounds = rounds, clip = rounds ~= nil }) end, inHand(key), "the player never got the " .. key)
end
local function body(key, armed, s, done)
    return { phase(key .. "_put", 3, put(15, 20, 0, { 15, 11 })), phase(key, s, husk(15, 11, armed), done), phase(key .. "_off", 3, function() tell("nohusk") at(26, 28) end) }
end
local function hits() local n = 0 for i = mark, #lines do if string.find(lines[i], "it hits ", 1, true) then n = n + 1 end end return n end
local function healing(on) return phase(on and "heal" or "healed", on and 1 or 4, function() tell("heal", { on = on }) end) end
H.tests.BODY = scene({ build("body", "shelter"), healing(true), give("bat", "Base.BaseballBat") }, body("bat", true, 45, function() return hits() >= 2 end),
    { give("pistol", "Base.Pistol", 4) }, body("pistol", true, 90, both(line("its gun is empty"), line("(stomp)"))), body("bare", false, 60, line("(stomp)")), { healing(false) })
local function past(y) return function() return now.hy ~= nil and now.hy >= y end end
H.tests.BODYRUN = scene({ build("run", "bodycourse"), healing(true), phase("run_put", 2, put(11, 12, 0, { 11, 3 })), phase("run", 45, husk(11, 3, false), past(6.3)),
    phase("run_locked", 45, put(11, 16, 0, { 11, 3 }), past(10.3)), phase("run_window", 40, put(11, 20, 0, { 11, 3 }), past(14.3)), phase("run_low", 30, put(11, 25, 0, { 11, 3 }), past(18.3)),
    phase("run_tall", 30, put(11, 27, 0, { 11, 3 }), past(22.3)), phase("run_off", 3, function() tell("nohusk") at(26, 28) end), healing(false) })

-- Roofs and ladders -----------------------------------------------------------------------------------
-- The struggle is won by the test, not with keys, in every scene (a lost one ends the scene: LADDERS, 2026-12-29): its ring is filled half a second after it begins.
local winAt = nil
Events.OnTick.Add(function()
    if site == nil then return end
    local pin = mimic().pinState()
    if pin == nil or pin.step ~= "choke" then winAt = nil return end
    winAt = winAt or getTimestampMs()
    if getTimestampMs() - winAt > 500 then pin.meter = 1000 end
end)
local function kicks() local n = 0 for i = 1, #lines do if string.find(lines[i], "kicked it ", 1, true) then n = n + 1 end end return n end
local kicked = 0
H.tests.ROOF = scene(round("roof", { plan = "roof", mimic = { 15, 23, "true" }, to = { 15, 15, 1 }, face = { 15, 23 }, set = "pin", s = 30, start = function() kicked = kicks() end, done = line("leaps at you"),
    more = { { "kicks", 75, function() face = "away" send("set", { copying = true, fight = true }) end, function() return kicks() >= kicked + 3 end }, { "flee", 25, nil, function() local m = M() return m == nil or (m.z <= 0.02 and m.flat >= 14) end } } }))
local shot = false
Events.OnTick.Add(function()          -- once, while it hangs on the wall
    if H.scene ~= "ROOFS" or track == nil or track.phase ~= "roofs_high" then shot = false return end
    local m = M()
    if shot or m == nil or m.z < 1.2 or m.z > 2.4 then return end
    shot = true
    send("hit", { d = 3, dmg = 1, w = "shot", floor = false })
    H.emit("shot", { z = m.z })
end)
local function on(z, x1, x2, tiles) return function() local m = M() return m ~= nil and m.z >= z - 0.02 and m.x >= x1 and m.x < x2 + 1 and by(tiles)() end end
H.tests.ROOFS = scene(round("roofs", { plan = "roofs", mimic = { 10, 11, "true" }, to = { 16, 5, 1 }, set = "run", s = 30, done = on(1, 14, 18, 2.6),
    more = { { "other", 45, put(5, 5, 1), on(1, 3, 7, 2.6) } } }),
    round("roofs_high", { mimic = { 10, 11, "true" }, to = { 5, 16, 3 }, set = "run", s = 45, done = on(3, 3, 7, 2.6) }),
    round("roofs_six", { mimic = { 10, 19, "true" }, to = { 16, 16, 6 }, set = "run", s = 50, done = on(6, 14, 18, 2.6) }))
H.tests.LADDERS = scene(
    round("beside", { plan = "ladders", mimic = { 5, 18, "true" }, from = { 12, 20 }, to = { 5, 8, 2 }, set = "run", s = 30, done = both(up(2), by(2.6)),
        more = { { "down", 30, put(5, 22), both(ground, by(2.6)) } } }),
    round("rungs", { mimic = { 5, 18, "copy" }, from = { 12, 20 }, to = { 5, 7, 2 }, face = { 5, 0 }, set = "copy", s = 20, done = line("up the ladder"),
        more = { { "watch", 20, turn({ 5, 20 }), up(2) }, { "down", 30, put(5, 22, 0, { 5, 31 }), both(line("down the ladder"), ground) } } }),
    round("glance", { mimic = { 20, 21, "copy" }, from = { 12, 20 }, to = { 20, 10, 2 }, face = { 20, 21 }, set = "copy", s = 5,
        more = { { "away", 0.9, turn({ 20, 0 }) }, { "back", 4, turn({ 20, 21 }) }, { "away2", 20, turn({ 20, 0 }), form("true") }, { "watch", 20, turn({ 20, 21 }), up(2) } } }))

-- A house with stairs ---------------------------------------------------------------------------------
H.tests.HOUSE = scene(
    round("window", { plan = "house", mimic = { 15, 18, "true" }, to = { 15, 12, 1 }, set = "run", s = 25, done = both(up(1), by(2.6)) }),
    round("stairs", { plan = "house", mimic = { 7, 17, "true" }, to = { 7, 10, 1 }, set = "run", s = 25, done = both(up(1), by(2.6)),
        more = { { "down", 25, put(8, 18), both(ground, by(2.6)) }, { "again", 25, put(7, 10, 1), both(up(1), by(2.6)) }, { "leap", 12, function() send("set", SET.pin) end, line("leaps at you") } } }),
    round("copy", { mimic = { 7, 17, "copy" }, to = { 7, 10, 1 }, face = "away", set = "copy", s = 20, done = line("takes the stairs up"), more = { { "watch", 10, turn({ 5, 11 }), up(1) } } }),
    round("steps", { mimic = { 8, 20, "true" }, to = { 5, 11, 0 }, set = "run", s = 12, more = { { "leave", 20, put(8, 10, 1), both(up(1), by(2.6)) } } }),
    round("watched", { mimic = { 15, 20, "copy" }, to = { 15, 14, 1 }, face = { 15, 20 }, set = "copy", s = 10 }),
    round("fridge", { plan = "house", args = { fridge = true }, mimic = { 15, 18, "true" }, to = { 15, 11, 1 }, set = "run", s = 30, done = both(up(1), by(2.6)) }))
H.tests.HIGH = scene(round("high", { plan = "high", mimic = { 13, 20, "true" }, to = { 14, 12, 5 }, set = "run", s = 75, done = both(up(5), by(2.6)) }))

-- Upstairs windows ------------------------------------------------------------------------------------
local function facade(key, args, form_, to, done, set)
    return round(key, { plan = "facade", args = args, mimic = { 14, 20, form_ or "true" }, to = to or { 14, 11, args.n }, face = { 14, 0 }, set = set or (form_ == "copy" and "copy" or "run"), s = 35,
        done = done or both(up(args.n), by(form_ == "copy" and 3.6 or 2.6)) })
end
H.tests.WINDOWS = scene(facade("win1", { n = 1 }), facade("boards", { n = 1, boards = 2 }), facade("win3", { n = 3 }),
    facade("crate", { n = 1, crawl = 1 }, "true", { 14, 12, 1 }, line("leaps at you"), "pin"), facade("row", { n = 1, crawl = 3 }, "copy", { 14, 6, 1 }, line("up as the copy")))
H.tests.LEAPS = scene(facade("left", { n = 1, block = "right" }), facade("right", { n = 1, block = "left" }), facade("slant", { n = 2, block = "right" }), facade("porch", { n = 3, porch = true }),
    facade("leapboards", { n = 1, block = "right", boards = 2 }), facade("leapcopy", { n = 1, block = "right" }, "copy"))

local function near(x, y) return function() local m = M() return m ~= nil and H.dist(m.x, m.y, x + 0.5, y + 0.5) <= 1.9 end end
local function toPoint(x, y) return function() mimic().markPoint(square(x, y)) mimic().runToPoint(false) end end
H.tests.POINT = scene(round("point", { plan = "field", mimic = { 5, 5, "true" }, from = { 15, 15 }, to = { 26, 15 }, start = toPoint(5, 26), s = 15, done = near(5, 26),
    more = { { "second", 15, toPoint(16, 3), near(16, 3) }, { "me", 15, function() mimic().pointOn = false mimic().chaseAnew() send("set", SET.run) end, by(2.6) } } }))

-- Angels ----------------------------------------------------------------------------------------------
local function put2(x, y, f, looks, ms) tell("angel", { x = x, y = y, f = f, look = looks, hold = ms }) end
local function trapped(n) return function() local a = angel(n) return a ~= nil and a.trap ~= "no" end end
local function count(label) return function() tell("count", { label = label }) end end
H.tests.FEAR = scene({ build("fear", "graves", { graves = "16,12,N", roof = true }), phase("fear_put", 2, function() at(26, 28) face = { 31, 31 } me():getStats():set(CharacterStat.STRESS, 0) end), H.calm(),
    phase("asleep", 8, put(16, 15, 0, { 16, 25 })), phase("look", 8, turn({ 16, 12 }), function() return H.panic(me()) >= 0.95 end),
    phase("stay", 140, nil), phase("leave", 80, put(16, 23, 0, { 16, 12 })), phase("roof", 14, function() put2(16, 12, "N", "calm", 16000) at(16, 8, 1) face = { 16, 12 } end),
    phase("behind", 25, put(16, 25, 0, { 16, 31 }), function() return H.panic(me()) >= 0.95 end), phase("freeze", 3, turn("angel")) })
H.tests.MIRROR = scene(
    { build("beside", "mirror"), phase("beside_put", 2, put(18, 12, 0, { 8, 12 })), phase("beside", 14, function() put2(24, 12, "W", "calm", 800) end, function() local a = angel() return a ~= nil and a.x <= 21.3 end), phase("beside_look", 5, turn("angel")) },
    { build("front", "mirror"), phase("front_put", 2, put(18, 13, 0, { 18, 5 })), phase("front", 16, function() put2(19, 23, "N", "calm", 800) end, trapped()), phase("front_after", 2) },
    { build("past", "mirror"), phase("past_put", 2, put(8, 12, 0, { 2, 12 })), phase("past", 16, function() put2(24, 12, "W", "calm", 800) end, trapped()), phase("past_after", 2) },
    { build("behind", "mirror"), phase("behind_put", 2, put(8, 11, 0, { 2, 11 })), phase("behind", 16, function() put2(24, 11, "W", "calm", 800) end, function() local a = angel() return a ~= nil and (a.x <= 13 or a.trap ~= "no") end),
        phase("behind_look", 3, turn("angel")) })
local function two(x1, y1, f1, x2, y2, f2, ms) return function() put2(x1, y1, f1, "grab", ms or 3000) put2(x2, y2, f2, "kneel", ms or 3000) end end
-- One of them a tile or more from where it stood when the phase began: less is still the same square for a statue.
local stood = nil
local function moved()
    if stood == nil or stood.phase ~= track then stood = { phase = track } for _, a in ipairs(now.angels) do stood[a.id] = { a.x, a.y } end end
    for _, a in ipairs(now.angels) do if stood[a.id] and a.state == "out" and H.dist(a.x, a.y, stood[a.id][1], stood[a.id][2]) >= 1 then return true end end
    return false
end
local days = { last = nil, sum = 0 }
local function passed(hours)          -- the server's clock only tells the time of day
    return function()
        local h = H.hour()
        if days.last then days.sum = days.sum + (h - days.last) % 24 end
        days.last = h
        return days.sum >= hours
    end
end
local function fast() days = { last = nil, sum = 0 } H.speed(200) end
H.tests.PAIRS = scene(
    { build("pair", "graves"), phase("pair_put", 2, put(16, 20, 0, { 16, 16 })), phase("pair", 6, two(14, 16, "E", 18, 16, "W")), phase("pair_walk", 7, put(16, 29, 0, { 16, 31 })) },
    { build("side", "graves"), phase("side_put", 2, put(16, 20, 0, { 16, 14 })), phase("side", 6, two(15, 14, "S", 17, 14, "S")), phase("side_away", 9, turn({ 16, 31 }), moved), phase("side_look", 2, turn("angel")) },
    { build("line", "graves"), phase("line_put", 2, put(16, 21, 0, { 16, 12 })), phase("line", 6, two(16, 12, "S", 16, 14, "S")), phase("line_away", 9, turn({ 16, 31 }), moved), phase("line_look", 2, turn("angel")) })
H.tests.HOLD = scene({ build("held", "graves"), phase("held_put", 3, function() at(16, 20) face = { 16, 16 } H.option("FMGThingsInTheDark.AngelTrapDays", 0) end),
    phase("held", 6, two(14, 16, "E", 18, 16, "W")), phase("held_days", 150, fast, passed(49)), phase("held_still", 4, function() H.speed(1) end),
    phase("held_change", 6, function() H.option("FMGThingsInTheDark.AngelTrapDays", 1) end), phase("held_day", 90, fast, function() return passed(30)() or not trapped()() end),
    phase("held_free", 4, function() H.speed(1) tell("holdall", { ms = 6000 }) end) })
H.tests.FAR = scene({ build("far", "graves", { graves = "16,10,S" }), phase("far_put", 3, put(7, 19, 0, { 7, 24 }), nil),
    phase("far_pair", 6, two(5, 24, "E", 9, 24, "W", 6000)), phase("far_count", 2, count("before")),
    phase("far_away", 14, function() face = nil H.goTo(site.x - 380, site.y) end), phase("far_back", 10, function() at(7, 19) face = { 7, 24 } tell("holdall", { ms = 12000 }) end),
    phase("far_count2", 2, count("after")),
    phase("home_wake", 6, put(16, 19, 0, { 16, 10 }), function() local n = 0 for _, a in ipairs(now.angels) do if a.awake then n = n + 1 end end return n >= 3 end),
    phase("home_out", 8, turn({ 16, 31 }), function() for _, a in ipairs(now.angels) do if a.form == "ghost" and a.trap == "no" and a.y >= 11.5 then return true end end return false end),
    phase("home_look", 2, turn("angel")), phase("home_count", 2, count("out")), phase("home_away", 12, function() face = nil H.goTo(site.x - 380, site.y) end),
    phase("home_day", 90, fast, passed(27)), phase("home_slow", 3, function() H.speed(1) end), phase("home_back", 12, function() at(16, 22) face = { 16, 10 } tell("holdall", { ms = 14000 }) end), phase("home_count2", 2, count("home")) })
H.tests.GRAB = scene({ build("grab", "graves"), phase("grab_put", 2, function() tell("grid") at(16, 20) face = { 16, 31 } end),
    phase("grab", 25, function() put2(4, 4, "S", "calm", 90000) put2(16, 10, "S", "calm", 800) end, line(" sent to ")),
    phase("landed", 14, function() face = nil end), phase("return", 9, function() at(9, 12) end),
    phase("walk", 16, function() tell("holdall", { ms = 100 }) H.act(ISWalkToTimedAction:new(me(), square(9, 26))) end, line("protection ended")),
    phase("hunted", 8, nil, moved), phase("hunted_look", 2, turn("angel")) })

-- Item XP, with FMG-RNGesus -----------------------------------------------------------------------------
local function worn() local it = given.jacket and me():getInventory():getItemById(given.jacket) return it ~= nil and me():isEquippedClothing(it) end
local function xp(label) return phase("xp_" .. label, 2, function() tell("itemxp", { label = label }) end) end
local function free() local a = angel() return a ~= nil and a.trap == "no" end
H.tests.ITEMXP = scene({ build("items", "mirror"), give("bat", "Base.BaseballBat"),
    phase("give_jacket", 8, function() given.jacket = nil tell("give", { key = "jacket", kind = "Base.Jacket_Leather" }) end, function() return given.jacket ~= nil and me():getInventory():getItemById(given.jacket) ~= nil end, "the player never got the jacket"),
    phase("wear", 15, function() H.act(ISWearClothing:new(me(), me():getInventory():getItemById(given.jacket))) end, worn, "the jacket wasn't put on"),
    phase("level", 4, function() tell("level") end), xp("start") },
    round("kill", { mimic = { 16, 20, "copy" }, to = { 16, 26 }, face = { 16, 20 }, s = 9, start = function() send("set", { kill = true }) end, done = line("Mimic killed") }), { xp("killed"),
    phase("trap_put", 2, put(8, 12, 0, { 2, 12 })), phase("trap", 16, function() put2(24, 12, "W", "calm", 800) end, trapped()), phase("trap_after", 2), xp("trapped"),
    phase("take", 6, function() tell("holdall", { ms = 60000 }) tell("take", { tag = "mirror" }) tell("mirrors") end, free),
    phase("trap2", 8, function() tell("mirror") tell("mirrors") end, trapped()), phase("trap2_after", 2), xp("again"),
    phase("take2", 6, function() tell("holdall", { ms = 200000 }) tell("take", { tag = "mirror" }) tell("mirrors") end, free),
    phase("nextday", 90, fast, passed(25)), phase("slow", 2, function() H.speed(1) end),
    phase("trap3", 8, function() tell("mirror") tell("mirrors") end, trapped()), phase("trap3_after", 2), xp("nextday") })

-- For the log: the Mimic beside the other readings.
local before = H.onSample
function H.onSample(p)
    local s = before(p)
    local m = M()
    if site then s.lx, s.ly, s.pz = p:getX() - site.x, p:getY() - site.y, p:getZ() end
    if m then s.mx, s.my, s.mz, s.form, s.mode, s.rush, s.move, s.md = m.x, m.y, m.z, m.form, m.mode, m.rush, m.move, m.flat end
    return s
end
