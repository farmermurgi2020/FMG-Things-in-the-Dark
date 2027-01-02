-- FMG Things in the Dark: THE MIMIC, player side.
-- The victim's game works out the copying (it knows the victim's moves first) and sends it on; every game dresses the
-- zombie and plays its moves; the game that runs the zombie also puts it in its place.
-- Every victim has a Mimic of their own (owner, 2026-12-28), and this game shows all of them. The values below are those of the one it is busy
-- with just now; inside() puts them in place for one Mimic and back into its own table afterwards.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local S = nil                    -- last state from the server
local zed, look = nil, nil       -- this game's zombie, and the look it wears
local anchor = nil               -- the mirror: { px, py, mx, my, nx, ny }
local shots, attackUntil, attackKey, attackTurn, attackFrom, attackMoves = {}, 0, nil, 1, 0, false
local pose, lastPoseMs, lastPoseSig = nil, 0, ""
local climb, lastBusy, dressedMs, redress = nil, nil, 0, 0
local call, callUntil = nil, 0   -- hand to its mouth, as you do when you shout or whisper
local lastLookMs, fireLoss, lastFireMs, ownerNote = 0, 0, 0, nil
local holds, lastTickMs, trueKey = "", 0, nil    -- holds: what the player's action put in its hands
local lostSince = nil            -- since when this game can't find the zombie it was told about
local pin = nil                  -- my own struggle: { step, t, meter, key, right }
local scene = nil                -- what the Mimic does up close: { step, t }, from the change to its flight (victim's game only)
local pinned = nil               -- the player this game shows lying down
local dyings = {}                -- zombies the server lets die
local smoked = nil               -- the animation the smoke was last looked up for
local busyAt, busyTold = nil, false      -- since when the game itself moves its true form
local CAN = { door = true, window = true, low = true, tall = true, smash = true }      -- what it goes through or over on its way to you
local AWAY = { door = true, low = true, tall = true }      -- and when it runs away: it breaks nothing then
local chase = {}                 -- its way to you, and the fence it is going over
local lurk = {}                  -- behind the door: see P.lurkNow
local rush = {}                  -- the copy while you don't see it: { unseen = since when, on, way, climb }
local playAnim, playerAnim = nil, nil
local askedAt, shutAt, turnTo = 0, nil, 1

local mimics, current = {}, nil  -- [victim] = its values
local function blank(key)
    return { key = key, shots = {}, attackUntil = 0, attackTurn = 1, attackFrom = 0, attackMoves = false, lastPoseMs = 0, lastPoseSig = "", dressedMs = 0, redress = 0,
        callUntil = 0, lastLookMs = 0, fireLoss = 0, lastFireMs = 0, holds = "", lastTickMs = 0, busyTold = false, chase = {}, lurk = {}, rush = {},
        playAnim = P.animator(), playerAnim = P.animator(), askedAt = 0, turnTo = 1 }
end
local NONE = blank()
local function store(c)
    c.S, c.zed, c.look, c.anchor, c.shots, c.attackUntil, c.attackKey = S, zed, look, anchor, shots, attackUntil, attackKey
    c.attackTurn, c.attackFrom, c.attackMoves, c.pose, c.lastPoseMs, c.lastPoseSig, c.climb = attackTurn, attackFrom, attackMoves, pose, lastPoseMs, lastPoseSig, climb
    c.lastBusy, c.dressedMs, c.redress, c.call, c.callUntil, c.lastLookMs, c.fireLoss = lastBusy, dressedMs, redress, call, callUntil, lastLookMs, fireLoss
    c.lastFireMs, c.ownerNote, c.holds, c.lastTickMs, c.trueKey, c.lostSince, c.pin = lastFireMs, ownerNote, holds, lastTickMs, trueKey, lostSince, pin
    c.scene, c.pinned, c.smoked, c.busyAt, c.busyTold, c.chase, c.lurk = scene, pinned, smoked, busyAt, busyTold, chase, lurk
    c.rush, c.playAnim, c.playerAnim, c.askedAt, c.shutAt, c.turnTo = rush, playAnim, playerAnim, askedAt, shutAt, turnTo
end
local function load(c)
    S, zed, look, anchor, shots, attackUntil, attackKey = c.S, c.zed, c.look, c.anchor, c.shots, c.attackUntil, c.attackKey
    attackTurn, attackFrom, attackMoves, pose, lastPoseMs, lastPoseSig, climb = c.attackTurn, c.attackFrom, c.attackMoves, c.pose, c.lastPoseMs, c.lastPoseSig, c.climb
    lastBusy, dressedMs, redress, call, callUntil, lastLookMs, fireLoss = c.lastBusy, c.dressedMs, c.redress, c.call, c.callUntil, c.lastLookMs, c.fireLoss
    lastFireMs, ownerNote, holds, lastTickMs, trueKey, lostSince, pin = c.lastFireMs, c.ownerNote, c.holds, c.lastTickMs, c.trueKey, c.lostSince, c.pin
    scene, pinned, smoked, busyAt, busyTold, chase, lurk = c.scene, c.pinned, c.smoked, c.busyAt, c.busyTold, c.chase, c.lurk
    rush, playAnim, playerAnim, askedAt, shutAt, turnTo = c.rush, c.playAnim, c.playerAnim, c.askedAt, c.shutAt, c.turnTo
end
load(NONE)
local function inside(c, what, ...)
    if c == current then return what(...) end
    local was = current
    if was then store(was) end
    load(c)
    current = c
    local ok, a, b, d, e, f, g = pcall(what, ...)
    store(c)
    current = was
    load(was or NONE)
    if not ok then error(a, 0) end
    return a, b, d, e, f, g
end
local function keys()            -- changing a table while going through it isn't safe in the game's Lua
    local list = {}
    for key in pairs(mimics) do list[#list + 1] = key end
    return list
end
local function each(what)
    for _, key in ipairs(keys()) do if mimics[key] then inside(mimics[key], what) end end
end
local function myKey() local me = getSpecificPlayer(0) return me and T.playerKey(me) or nil end
local function mine(what, ...)   -- for the one that is after this game's player, if there is one
    local c = mimics[myKey() or ""]
    if c then return inside(c, what, ...) end
end

local function victimPlayer()
    if S == nil then return nil end
    if not isClient() then return getSpecificPlayer(0) end
    local online = getOnlinePlayers()
    for i = 0, (online and online:size() or 0) - 1 do
        if T.playerKey(online:get(i)) == S.victim then return online:get(i) end
    end
    return nil
end

local function iAmVictim()
    local me = getSpecificPlayer(0)
    return S ~= nil and me ~= nil and T.playerKey(me) == S.victim
end

local function forget()
    if zed and current and current.air then zed:setbClimbing(false) current.air = nil end          -- the game uses its zombies again
    zed, look, anchor, pose, shots, attackUntil, fireLoss, ownerNote = nil, nil, nil, nil, {}, 0, 0, nil
    climb, lastBusy, dressedMs, redress = nil, nil, 0, 0
    holds, trueKey, scene, chase, lurk, rush = "", nil, nil, {}, {}, {}
    call, callUntil = nil, 0
    if current then current.gate = nil end
    if P.echoReset and current and current.key == myKey() then P.echoReset() end
    P.endPin()
end

-- Lying down and getting up: a variable on the player, set by every game that shows them.
local function showPinned(player, anim, now)
    if pinned and (pinned ~= player or anim == nil) then
        pinned:clearVariable("fmgTitDPinned")
        pinned:clearVariable("fmgTitDPinAnim")
        pinned = nil
    end
    if player and anim then
        pinned = player
        player:setVariable("fmgTitDPinned", true)
        playerAnim(player, anim, now)
        player:setVariable("fmgTitDPinAnim", anim)
    end
end

-- Always gives you back control, whatever ended it.
function P.endPin()
    if pin then
        local me = getSpecificPlayer(0)
        if me then
            me:setBlockMovement(false)
            me:setBannedAttacking(false)
            ISWorldObjectContextMenu.disableWorldMenu = pin.menuWas
        end
        P.log("pin over, you can move again")
    end
    pin = nil
    showPinned(nil, nil)
end

local function findZed()
    local key = current.key
    local id = P.ids[key]
    if P.alive(zed) and (zed == P.zeds[key] or isClient() and zed:getOnlineID() == id) then return zed end
    forget()
    if not isClient() then zed = P.alive(P.zeds[key]) and P.zeds[key] or nil return zed end
    if id == nil or id == -1 then return nil end        -- other negative ids are real: see P.isMimic
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        if list:get(i):getOnlineID() == id then zed = list:get(i) return zed end
    end
    return nil
end

local function onMimic(command, args)
    if command == "state" then
        if S == nil or P.ids[current.key] ~= args.id then
            forget()
            lostSince = nil      -- or the wait for the last, dead one counts against the new one (test MP14)
        end
        if args.dying and S and S.form == "copy" and pose then P.smoke(pose.x, pose.y, pose.z or 0, 0) end        -- dies as a copy: changes at once
        if S and S.form ~= args.form then
            -- on every game the other half of the change starts at once, on the spot
            local half = args.turned and (args.form == "true" and "mv_change" or "mv_copy_changeback")
            if half and args.form == "copy" and pose and string.sub(tostring(pose.k), 1, 13) == "mv_climbcrawl" then P.smoke(pose.x, pose.y, pose.z or 0, 0) end          -- no smoke before it: it was still crawling
            pose = half and pose and { x = pose.x, y = pose.y, z = pose.z, dx = pose.dx, dy = pose.dy, k = half, v = pose.v, ha = "", hb = "" } or nil
            anchor, climb, shots, look, redress, chase = nil, nil, {}, nil, 0, {}
            if scene and half then scene.step, scene.t = args.form == "true" and "unfold" or "stand", T.now() else scene = nil P.endPin() end
        end
        -- the menu can end it at any time
        if S and S.mode ~= args.mode and (args.mode == "stand" or args.mode == "walk" or args.mode == "run") and not args.turned then scene = nil P.endPin() end
        S = args
        P.ids[current.key] = args.id
        if S.dying then
            local z = findZed()
            if z then dyings[z] = true end
            scene = nil
            P.endPin()
        end
    elseif command == "gone" then
        -- In multiplayer the server's word that a zombie is gone takes seconds, and until then it stood there in its last pose: laughing in front of the car,
        -- thin and half inside your body (owner, 2026-12-29, test HCA3 and the losing scene). So every game takes it away itself. Not one that dies: that leaves a body.
        local z = isClient() and S and not S.dying and (args == nil or args.why ~= "killed") and findZed() or nil
        if z and not z:isDead() then z:removeFromWorld() z:removeFromSquare() P.log("its zombie is taken away here") end
        S = nil
        P.ids[current.key] = nil
        lostSince = nil
        forget()
    elseif command == "note" then
        if args.hurt then P.hurtSound(current.key) end
        local z = S and findZed() or nil
        if z then z:addLineChatElement(args.t, 1, args.bad and 0.3 or 0.9, args.bad and 0.3 or 0.5) end
    elseif command == "pose" then
        pose = args
        if args.snd and type(args.snd) == "string" then P.shotSound(args.snd, args.x, args.y, args.z) end
        if args.say then P.sayAs(args.say, args.pitch, args.x, args.y, args.z or 0) end
    end
end

function P.onClient(command, args)
    if command == "state" then
        mimics[args.victim] = mimics[args.victim] or blank(args.victim)
        inside(mimics[args.victim], onMimic, command, args)
    elseif command == "gone" or command == "note" or command == "pose" then
        if command == "note" then P.log(args.t) end
        local key = args and args.victim or myKey()
        if mimics[key] then inside(mimics[key], onMimic, command, args) end
    elseif string.sub(command, 1, 4) == "husk" or command == "shoved" then
        P.onHusk(command, args)
    elseif command == "flies" then          -- only to be seen: what it does comes from the server, the game's own bottles work the same way
        local item = instanceItem(args.type)
        if item then IsoMolotovCocktail.new(getCell(), args.x, args.y, args.z, args.vx, args.vy, item, getSpecificPlayer(0)) end
    elseif command == "bang" then
        P.shotSound(args.snd, args.x, args.y, args.z)
    elseif command == "laughs" then
        P.laughOn(args.victim, args.x, args.y, args.z, args.left)
        if mimics[args.victim] then inside(mimics[args.victim], onMimic, "gone", { why = "its victim looked away" }) end          -- it is gone now, or it would begin another laugh and break that off
    elseif command == "knock" then
        P.knock(args)
    elseif command == "haunt" or command == "hauntsay" or command == "boo" or command == "mirrored" then P.onHaunt(command, args)
    elseif command == "xp" then
        P.xpOn = args.on == true
        if args.t then getSpecificPlayer(0):Say(args.t) end
    elseif command == "fear" then
        P.fearOn = args.on == true
    elseif command == "undress" then
        P.undress(getSpecificPlayer(0), args)
    end
end

Events.OnServerCommand.Add(function(module, command, args)
    if module == P.MODULE then P.onClient(command, args or {}) end
end)

function P.shotSound(name, x, y, z)
    getSoundManager():PlayWorldSoundImpl(name, false, math.floor(x), math.floor(y), math.floor(z or 0), 0, 60, 1.0, false)
end

-- Where it stands. The victim's game goes by its own last order: when another game runs the zombie, the copy seen here
-- lags behind, and working from that would set the mirror again all the time.
local function spot()
    if pose and T.dist(pose.x, pose.y, zed:getX(), zed:getY()) < 8 then return pose.x, pose.y end
    return zed:getX(), zed:getY()
end

-- While it stands and waits, its floor is the one the server put it on: hosted the game's own height for it may be a hair below that, and then it
-- counted as a floor lower and never noticed anybody upstairs (test HZS3, 2026-12-31; not proven yet, P.lurkWatch writes down what it saw).
local function lurkFloor()
    if S.lurk and S.lurk.z and scene == nil then return S.lurk.z end
    return math.floor(zed:getZ())
end

-- Copying (victim's game only) ----------------------------------------------------------------------
local function setAnchor(me)
    local x, y = spot()
    local dx, dy = x - me:getX(), y - me:getY()
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.1 then dx, dy, len = 1, 0, 1 end
    anchor = { px = me:getX(), py = me:getY(), mx = x, my = y, nx = dx / len, ny = dy / len }
end

local function moveName(me, moving, way)
    if me:isAiming() then return moving and "aim" .. way or "aim" end
    if not moving then return me:isSneaking() and "sneak" or "idle" end
    if me:isSprinting() then return "sprint" end
    if me:isRunning() then return me:isSneaking() and "sneakrun" or "run" end
    return me:isSneaking() and "sneakwalk" or "walk"
end

-- On the move its legs keep walking under the swing or shot (test MP17: it slid along on still legs).
P.THROW_LEAD = 550                -- ms from the start of its throw until the thing leaves its hand
local function fireShot(s, me, fx, fy, moving, sx, sy)
    if s.leaves then
        local x, y = spot()
        return P.toServer("throw", { n = s.n, x = x, y = y, dx = fx, dy = fy, far = s.far })
    end
    attackTurn = 3 - attackTurn
    attackMoves = moving and s.class ~= "barehand" and s.class ~= "knife"
    attackKey = "attack" .. (attackMoves and P.strafe(sx, sy, fx, fy) or "") .. attackTurn .. "_" .. s.class .. (s.class == "handgun" and P.torchArm(me, s.class) or "")
    attackFrom = T.now()
    attackUntil = T.now() + (s.ranged and 450 or 900)
    if s.far then
        if not attackMoves then attackKey, attackUntil = "attack" .. attackTurn .. "_throw", T.now() + P.THROW_MS end      -- on the move: a swing on walking legs
        table.insert(shots, 1, { leaves = true, n = s.n, far = s.far, due = T.now() + P.THROW_LEAD })
    end
    callUntil = 0
    local x, y = spot()
    if s.sound then P.shotSound(s.sound, x, y, zed:getZ()) end
    if not s.ranged then return end
    local hit, why = P.shotHits(getCell(), x, y, zed:getZ(), fx, fy, me:getX(), me:getY(), me:getZ(), s.range,
        P.openView(me, x, y, math.floor(zed:getZ())))
    P.log(string.format("its shot, %d ms after yours: %s, %s", T.now() - s.at, hit and "HIT" or "missed", why))
    if hit then P.toServer("shot", { hit = true, why = why })
    else zed:addLineChatElement("missed: " .. why, 0.7, 0.7, 0.7) end
end

-- Fences: over them the player's way, with the player's clips, moved across by us (owner, 2026-12-26).
local STEP = { N = { 0, -1 }, S = { 0, 1 }, E = { 1, 0 }, W = { -1, 0 } }
local function startClimb(kind, dir, x, y, now, me)
    local d = STEP[dir]
    local gait = kind == "tall" and "tall" or me:isSprinting() and "sprint" or me:isRunning() and "run" or "walk"
    climb = { gait = gait, t = now, x = x, y = y, dx = d[1], dy = d[2],
        tail = kind == "low" and "_" .. P.weaponClass(me:getVariableString("Weapon")) or "",
        tx = d[1] ~= 0 and math.floor(x) + 0.5 + d[1] or x, ty = d[2] ~= 0 and math.floor(y) + 0.5 + d[2] or y }
    P.log("climbs a " .. kind .. " fence to the " .. dir .. ", " .. gait)
end

local function climbing(now)
    local k, f = P.climbAt(climb.gait, now - climb.t)
    local c = climb
    if k == nil then climb = nil return { x = c.tx, y = c.ty, z = zed:getZ(), dx = c.dx, dy = c.dy, k = "idle_one" } end
    return { x = c.x + (c.tx - c.x) * f, y = c.y + (c.ty - c.y) * f, z = zed:getZ(), dx = c.dx, dy = c.dy, k = k .. c.tail }
end

local function sendPose(now, snd, say, pitch)
    if pose and pose.ha == nil and S.form == "copy" then pose.k = P.lit(getSpecificPlayer(0), pose.k) end          -- its own things in hand: the arm with the light
    if not isClient() then return end
    local sig = tostring(pose.fz) .. string.format("%.2f %.2f %.2f %.2f %s %s", pose.x, pose.y, pose.dx, pose.dy, pose.k, tostring(pose.v) .. tostring(pose.ha) .. tostring(pose.hb) .. (pose.r and string.format("%.1f", pose.r) or "") .. (pose.n and "#" .. pose.n or ""))
    if snd or say or (sig ~= lastPoseSig and now - lastPoseMs >= 100) then
        lastPoseSig, lastPoseMs = sig, now
        P.toServer("pose", { x = pose.x, y = pose.y, z = pose.z, dx = pose.dx, dy = pose.dy, k = pose.k, u = pose.u, s = pose.s, ha = pose.ha, hb = pose.hb, v = pose.v, r = pose.r, n = pose.n, fz = pose.fz, snd = snd, say = say, pitch = pitch })
    end
end

local runAfter                   -- further down
function P.lurkKnock() mine(function() lurk.knockAt = T.now() end) end

-- Is it out of your sight? You have your back to it, a wall is between you, or it is too far off to make out (owner,
-- 2026-12-27). Not at once, or a quick turn of the head would set it off and stop it again.
-- You get into a vehicle (owner, 2026-12-28, test CA1). It within so many tiles: it changes on the spot, laughs twice and then only watches you,
-- and is gone the moment you look away. Farther off: it runs away, until it is GONE tiles from everybody.
P.CAR = { NEAR = 10, GONE = 40, LAUGHS = 2 }
P.UNSEEN = { AFTER = 300, FAR = 22, NEAR = 17 }
local function unseen(me, x, y, now)
    local dx, dy = x - me:getX(), y - me:getY()
    local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    local ahead = (dx * me:getForwardDirectionX() + dy * me:getForwardDirectionY()) / len
    local gone = ahead < (rush.on and 0.1 or -0.1) or len > (rush.on and P.UNSEEN.NEAR or P.UNSEEN.FAR)
        or not P.openView(me, x, y, math.floor(zed:getZ()))
    if not gone then rush.unseen = nil return false end
    rush.unseen = rush.unseen or now
    return rush.on or now - rush.unseen >= P.UNSEEN.AFTER
end

-- Can the copy get to you without breaking anything or climbing a bare wall (owner, 2026-12-28)? "open": yes; "shut": something has to be broken; "wall": it can
-- walk to the foot of a wall that leads up (or down) to you, its true form climbs it; "none": nothing leads to you; nil: not known yet, or you are on some stairs. Looked for in slices; until the next answer the last one counts.
local function lockedFor(door)
    if door:isBarricaded() then return true end
    if not (door:isLocked() or door:isLockedByKey() or (door.isLockedByPadlock and door:isLockedByPadlock())) then return false end
    local id, bag = door:getKeyId(), zed.getInventory and zed:getInventory()          -- the same rule as the server's (P.breach)
    return id == -1 or bag == nil or bag:haveThisKeyId(id) == nil
end
local function isShut(ax, ay, bx, by, z, me)
    local kind, thing = P.crossing(getCell(), ax, ay, bx, by, z)
    if kind == "door" then return lockedFor(thing) end
    if kind == "window" then return not P.windowFree(thing) end
    if kind ~= "smash" then return false end
    -- the sofa you sit on isn't in its way
    local yours = bx == math.floor(me:getX()) and by == math.floor(me:getY()) and z == math.floor(me:getZ())
    return not yours or (P.isDoor(thing) and lockedFor(thing))
end
local function leg(w, x, y, tx, ty, z, me, now)
    P.seek(w, getCell(), x, y, tx, ty, z, CAN, now)
    if w.way == nil then return nil end
    if w.read ~= w.at then
        w.read, w.edges = w.at, {}
        local px, py = math.floor(x), math.floor(y)
        for _, n in ipairs(w.way) do
            local nx, ny = math.floor(n.x), math.floor(n.y)
            if n.cross and math.abs(nx - px) + math.abs(ny - py) == 1 then w.edges[#w.edges + 1] = { px, py, nx, ny } end
            px, py = nx, ny
        end
        w.far = not w.whole and T.dist(px + 0.5, py + 0.5, tx, ty) > 1.5
    end
    if w.far then return "none" end
    for _, e in ipairs(w.edges) do if isShut(e[1], e[2], e[3], e[4], z, me) then return "shut" end end
    return "open"
end
-- Off one flight, the next one of the same way is known already.
local function nextFlight(z, tz)
    local g = current and current.next
    return g and g.z == z and g.goal == tz and g or nil
end
local function byFlight(g, now, me, x, y, z, tz, here)
    local cell, key = getCell(), z .. ">" .. tz
    if g.key ~= key then
        g.key, g.plan, g.flight, g.flightAt, g.leg = key, nil, nil, nil, {}
        if nextFlight(z, tz) then g.flight, g.flightAt = nextFlight(z, tz), now end
    end
    local near = T.dist(x, y, me:getX(), me:getY()) <= P.NEAR_STAIRS
    local function found(f, unsure)
        if f and (g.flight == nil or g.flight.ax ~= f.ax or g.flight.ay ~= f.ay) then g.leg = {} end
        g.flight, g.flightAt, g.unsure = f, now, unsure
    end
    local due = g.flightAt == nil or now - g.flightAt > 3000
    if math.max(tz, z) > 0 then
        if g.plan == nil and due then g.plan = P.wayUp(cell, x, y, z, me:getX(), me:getY(), tz, true) end
        if g.plan and g.plan.step() then
            local f, cut = g.plan.g, g.plan.cut
            if f == nil and cut and tz ~= z then
                local far = nil
                f, far = P.stairsTo(cell, x, y, z, tz, me:getX(), me:getY(), here and here:getBuilding())
                if f and far >= 1000 then f = nil end
            end
            g.plan = nil
            found(f, cut and not near)
        end
    elseif due then
        local f, score = P.stairsTo(cell, x, y, z, tz, me:getX(), me:getY(), here and here:getBuilding())
        if f and score >= 1000 and not near then f = nil end
        found(f, not near)
    end
    if g.flightAt == nil then return nil end
    if g.flight == nil then return g.unsure and "open" or "none" end          -- too far off to know: closer first
    local is = leg(g.leg, x, y, g.flight.ax, g.flight.ay, z, me, now)
    return is == "open" and g.flight.kind == "wall" and "wall" or is
end
local function gate(now, me, x, y, z)
    local here, tz = me:getCurrentSquare(), math.floor(me:getZ())
    if here ~= nil and here:HasStairs() then return nil end
    local g = current.gate or { walk = {} }
    current.gate = g
    local is = nil
    if tz ~= z then
        g.walk = {}
        is = byFlight(g, now, me, x, y, z, tz, here)
    elseif P.freeWay(getCell(), x, y, me:getX(), me:getY(), z) then g.walk, is = {}, "open"
    else
        is = leg(g.walk, x, y, me:getX(), me:getY(), z, me, now)
        if is == "none" and z > 0 then is = byFlight(g, now, me, x, y, z, tz, here) end          -- another roof
    end
    g.is = is or g.is
    return g.is
end

local function copyVictim(now, ms)
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() then return end
    P.echoTick(me, now, S.delay * 1000)
    local cell = getCell()
    -- on another floor it comes too, by the stairs (owner, 2026-12-27, test RU2)
    local other = math.floor(me:getZ()) ~= math.floor(zed:getZ())
    if me:getVehicle() == nil then lurk.car = nil end
    if me:getVehicle() ~= nil then              -- a test copy, or god mode: it only waits
        anchor, shots, attackUntil, callUntil = nil, {}, 0, 0
        if P.busy(zed) then pose = nil return end
        if climb ~= nil then                    -- over the fence first
            pose = climbing(now)
            if pose then return sendPose(now) end
        end
        local x, y = spot()
        local dx, dy = me:getX() - x, me:getY() - y
        local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
        if S.fight and (rush.climb or rush.steps) then rush.on = true return runAfter(now, ms, me, x, y) end
        if S.fight and not P.immune(me) then
            if lurk.car == nil and len > P.CAR.NEAR then return P.runOff(now, x, y, -dx / len, -dy / len, len) end
            lurk.car = lurk.car or {}
            return P.startChange("you get into a vehicle near it: it changes")
        end
        rush, trueKey = {}, "idle_" .. P.weaponClass(me:getVariableString("Weapon"))
        pose = { x = x, y = y, z = zed:getZ(), dx = dx / len, dy = dy / len, k = trueKey }
        return sendPose(now)
    end
    if other and not S.fight and rush.steps == nil then anchor, rush = nil, {} return end
    if climb ~= nil then
        anchor = nil
        pose = climbing(now)
        if pose then return sendPose(now) end
    end
    if P.busy(zed) then anchor, pose = nil, nil return end
    if S.fight or rush.climb or rush.steps then
        local x, y = spot()
        local gone, onIt = unseen(me, x, y, now), rush.climb ~= nil or rush.steps ~= nil
        local way = S.fight and not onIt and not P.immune(me) and gate(now, me, x, y, math.floor(zed:getZ())) or nil
        -- nothing open leads to you (owner, 2026-12-28): it stays down there and copies all you do, steps and shots too (owner, 2026-12-29, test HI2). You look away: it runs
        -- up to what is in its way, a window, a door, the foot of a wall, and only there takes its true form (owner, 2026-12-29, test HWA2; getThrough, byStairs)
        -- on another floor it copies you as long as you see it, stairs or a ladder to you or not (owner, 2026-12-29, test HFL1: it came up the ladder though watched)
        local here = me:getCurrentSquare()
        local across = other and not onIt and not (here ~= nil and here:HasStairs())
        local waits = (across or way == "shut" or way == "wall" or way == "none") and not gone
        if waits then
            if not rush.waits then
                P.log(across and "you see it from another floor: it stays there and copies you" or "you see it and nothing open leads to you: it waits and copies you from there")
                anchor, shots, attackUntil, callUntil = nil, {}, 0, 0
                P.echoReset()
                rush = { waits = true, unseen = rush.unseen }
            end
            if now - (rush.said or 0) > 2000 then rush.said = now P.toServer("waits", {}) end          -- or the server takes it for stuck: it doesn't know what you see from a roof
        elseif rush.waits then rush = { unseen = rush.unseen } end
        local away = not waits and (onIt or other or gone)
        if away ~= (rush.on == true) then
            P.log(away and "you don't see it: it runs at you" or "you see it: it copies you again")
            anchor, shots, attackUntil, callUntil = nil, {}, 0, 0
            P.echoReset()
            rush = away and { on = true, unseen = rush.unseen, climb = rush.climb, steps = rush.steps } or {}
        end
        if away then return runAfter(now, ms, me, x, y) end
    elseif rush.on then rush, anchor = {}, nil end
    if anchor == nil then setAnchor(me) end
    -- where it should be: your steps since the mirror was set, turned round
    local rx, ry = P.reflect(me:getX() - anchor.px, me:getY() - anchor.py, anchor.nx, anchor.ny)
    local tx, ty = anchor.mx + rx, anchor.my + ry
    local x, y = spot()
    local ox, oy = P.stepOut(x, y, math.floor(zed:getZ()), ms)
    if ox then
        anchor, trueKey = nil, "run_" .. P.weaponClass(me:getVariableString("Weapon"))
        pose = { x = ox, y = oy, z = zed:getZ(), dx = ox - x, dy = oy - y, k = trueKey }
        return sendPose(now)
    end
    if S.fight and not other and not P.immune(me) and T.dist(x, y, me:getX(), me:getY()) < P.CHANGE_TILES and T.clearLine(cell, math.floor(x), math.floor(y), math.floor(zed:getZ()), math.floor(me:getX()), math.floor(me:getY())) then
        return P.startChange()
    end
    local sx, sy = tx - x, ty - y
    local step = math.sqrt(sx * sx + sy * sy)
    local moving = me:isPlayerMoving() or step > 0.003      -- you also move while you climb
    if step > 0.0005 then
        local tooClose = not other and T.dist(tx, ty, me:getX(), me:getY()) < P.KEEP_OFF and T.dist(tx, ty, me:getX(), me:getY()) < T.dist(x, y, me:getX(), me:getY())
        local kind, dir = nil, nil
        if step > 0.003 and step <= 0.9 and not tooClose then kind, dir = P.fenceAhead(cell, x, y, sx, sy, math.floor(zed:getZ())) end
        if kind then
            startClimb(kind, dir, x, y, now, me)
            anchor, pose = nil, climbing(now)
            return sendPose(now)
        end
        if step > 0.9 or tooClose or not P.canStep(cell, x, y, tx, ty, math.floor(zed:getZ()), true) then
            tx, ty = x, y            -- something is in its way (or you were moved): it stays, the mirror is set again
            setAnchor(me)
        end
    end
    -- the mirror line follows you both, or it would drift away from facing you
    if not moving and step < 0.01 then setAnchor(me) end
    local lx, ly = me:getForwardDirectionX(), me:getForwardDirectionY()
    local fx, fy = P.reflect(lx, ly, anchor.nx, anchor.ny)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy = -anchor.nx, -anchor.ny else fx, fy = fx / len, fy / len end
    local snd, say, pitch = nil, P.callDue(now), nil
    if say and now >= callUntil then
        call = P.gestureOf(say, me:isSneaking())
        callUntil = call and now + P.CALL_MS or 0
    end
    while shots[1] and now >= shots[1].due do
        local s = table.remove(shots, 1)
        fireShot(s, me, fx, fy, moving, sx, sy)
        snd, say = s.sound, s.voice or say
    end
    if say then                      -- your own voice, from where it stands
        say, pitch = P.voiceOf(me, say)
        P.sayAs(say, pitch, x, y, zed:getZ())
    end
    -- a swing begun standing still ends when you start to walk, one begun walking when you stop
    if now < attackUntil and moving ~= attackMoves and now - attackFrom > 150 then attackUntil = 0 end
    local class = P.weaponClass(me:getVariableString("Weapon"))
    current.strafe = moving and P.strafe8(sx, sy, fx, fy, current.strafe) or nil
    local plain = moveName(me, moving, current.strafe) .. "_" .. class .. P.torchArm(me, class)
    local key = now < attackUntil and attackKey or plain
    -- aiming on the move you only shout, without a hand to your mouth (owner, 2026-12-29, test HMP17)
    local act = now >= attackUntil and (now < callUntil and not (moving and me:isAiming()) and { k = call } or P.actionOf(me, moving)) or nil
    local low = act and P.crouchOf(act.k, me, moving)
    local actKey = low or act and act.k
    if act and moving and not low then       -- on walking legs, where there is such an animation (test MP8)
        actKey = act.k .. "_" .. P.wayOf(me:isAiming(), me:isRunning() or me:isSprinting(), P.fourOf(current.strafe))
        if not P.walks(actKey) then actKey = act.k .. "_fwd" end
        if not P.walks(actKey) then actKey = nil end
    end
    if actKey then key = actKey end
    if key ~= trueKey and (actKey or string.sub(trueKey or "", 1, 4) == "act_") then P.log("copies: " .. key) end
    trueKey = key
    local held = P.heldNow(me)       -- also while walking: a burger stays in hand
    pose = { x = tx, y = ty, z = zed:getZ(), dx = fx, dy = fy, k = key, u = actKey and moving and plain or nil, ha = held and held.a, hb = held and held.b,
        r = actKey and act.paced and not moving and math.max(0.3, math.min(3, me:getVariableFloat("ReloadSpeed", 1))) or nil }
    sendPose(now, snd, say, pitch)
end

-- The true form (victim's game only) ---------------------------------------------------------------
-- Stands, or comes at you walking or running, straight and no farther than a wall. Tiles a second.
-- Its legs are 1.35 times yours, and so is its pace: you walk at about 2.2, run at 4.9 and sprint at 6 (owner). A copy keeps your speed.
local SPEED = { walk = 3.0, run = 8.0 }
local down = { false, false, false }
local function pressed()         -- which of the three keys went down since the last look
    local is = { isKeyDown(Keyboard.KEY_SPACE), isMouseButtonDown(0), isMouseButtonDown(1) }
    local new = {}
    for i = 1, 3 do
        if is[i] and not down[i] then new[#new + 1] = i end
        down[i] = is[i]
    end
    return new
end

local HANDS = { "lefthand", "righthand", "bothhands" }
local pickedHand = 0

function P.startChange(why)
    scene = { step = "break", t = T.now() }
    anchor, shots, climb, attackUntil, rush = nil, {}, nil, 0, {}
    P.log(why or "too close: it changes")
end

-- The copy never breaks anything itself (owner, 2026-12-28): its true form does, and is the copy again once an open way leads to you. args: the
-- edge that stopped it, as for "cross", or {}. Server mode "work"; working() below.
function P.startWork(args, why)
    P.startChange(why or "something shut in its way: its true form for that")
    scene.work = args
end

function P.runOff(now, x, y, dx, dy, len, why)
    P.log(string.format("%s, %.0f tiles away: it runs off", why or "you get into a vehicle", len))
    anchor, shots, climb, attackUntil, rush, chase = nil, {}, nil, 0, {}, {}
    scene = { step = "flee", t = now, x = x, y = y, dx = dx, dy = dy, car = true, said = now }
    P.toServer("runoff", {})
end

local function leap(me, now, x, y, ux, uy)
    pickedHand = pickedHand % 3 + 1          -- one after the other, so a test sees all three
    local grip = P.grip(me)
    -- it takes you from the front: you end up facing where it came from
    pin = { step = "leap", t = now, x = x, y = y, px = me:getX(), py = me:getY(), fx = -ux, fy = -uy, m = P.moves(grip, HANDS[pickedHand]),
        menuWas = ISWorldObjectContextMenu.disableWorldMenu }
    ISWorldObjectContextMenu.disableWorldMenu = true      -- a right click is a key now, not the menu
    me:setBlockMovement(true)
    me:setBannedAttacking(true)
    me:setTargetAndCurrentDirection(-ux, -uy)
    scene = { step = "held", t = now }
    P.log("leaps at you: you have " .. grip .. ", it chokes with " .. HANDS[pickedHand])
end

-- The kick: up to 3 tiles from you, as far as there is room.
local function kickOff(me, mx, my, now)
    local fx, fy = pin.fx, pin.fy
    local bx, by = mx, my
    while P.THROW_TILES - T.dist(bx, by, pin.px, pin.py) > 0.001 do
        local step = math.min(0.1, P.THROW_TILES - T.dist(bx, by, pin.px, pin.py))
        local nx, ny = bx + fx * step, by + fy * step
        if not P.canStep(getCell(), bx, by, nx, ny, math.floor(zed:getZ())) then break end
        bx, by = nx, ny
    end
    scene = { step = "off", t = now, x = mx, y = my, bx = bx, by = by, dx = -fx, dy = -fy, k = pin.m.off }
    pin.step, pin.t = "off", now
    P.log(string.format("kicked it %.1f tiles away", T.dist(bx, by, pin.px, pin.py)))
end

local blowN = 0                  -- counts its blows: the number goes with the pose, or the same blow twice in a row was only shown once (test BD2)
local function setPose(x, y, dx, dy, k, v, now, skip, rate, n)      -- rate: how fast its steps go, 1 = as made
    local h = chase.level and now - chase.levelAt < P.STAIRS.SETTLE and chase.level or nil          -- just off the stairs or a wall
    pose = { n = n or P.STRIKE_HIT[k] and blowN or nil, x = x, y = y, z = h or zed:getZ(), fz = h, dx = dx, dy = dy, k = k, v = v, s = skip, r = rate, ha = S.form == "copy" and "" or nil, hb = S.form == "copy" and "" or nil }
    sendPose(now)
end

P.HEAD_MS = 500
-- You under it: leap, landing, struggle, losing, the ending.
local function held(now, ms, me)
    local fx, fy, m = pin.fx, pin.fy, pin.m
    local mx, my, dx, dy = P.pinSpot(pin.px, pin.py, fx, fy)
    local el = now - pin.t
    if pin.step == "leap" or pin.step == "land" then
        local k = pin.step == "leap" and "mv_leap" or m.land
        local f = P.travel(pin.step, el / P.moveMs(k))
        setPose(pin.x + (mx - pin.x) * f, pin.y + (my - pin.y) * f, dx, dy, k, pin.step == "land" and m.pland or nil, now)
        if el >= P.moveMs(k) then
            if pin.step == "leap" then pin.step, pin.t = "land", now
            else
                pin.step, pin.t, pin.meter, pin.key, pin.right = "choke", now, P.PIN_START, ZombRand(3) + 1, 0
                pressed()
                local strength = Perks and Perks.Strength and me:getPerkLevel(Perks.Strength) or 5
                pin.fall, pin.push = P.struggleRates(T.cfg("MimicStruggle"), (S.kicks or 0) + 1, strength)
                P.log(string.format("pinned you, the struggle starts: difficulty %d, struggle %d, Strength %d: the ring loses %.1f a second, each key gives %.1f",
                    T.cfg("MimicStruggle"), (S.kicks or 0) + 1, strength, pin.fall, pin.push))
            end
        end
        return
    end
    if T.dist(me:getX(), me:getY(), pin.px, pin.py) > 0.05 then me:setX(pin.px) me:setY(pin.py) end      -- the two push each other
    if pin.step == "choke" then
        P.chokeVoice(me, now)
        local right, wrong = 0, 0
        for _, k in ipairs(pressed()) do
            pin.tapAt = now
            if k == pin.key then
                right, pin.right = right + 1, pin.right + 1
                if pin.right % 5 == 0 then pin.key, pin.keyAt = pin.key % 3 + 1, now end
            elseif now - (pin.keyAt or 0) > P.PIN_GRACE_MS then wrong = wrong + 1 end
        end
        pin.meter = P.immune(me) and 100 or P.struggle(pin.meter, ms, right, wrong, pin.fall, pin.push)         -- god mode switched on meanwhile: kicked off
        if pin.meter > 0 and pin.meter < 100 and el < P.PIN_MAX_MS then return setPose(mx, my, dx, dy, m.hold, m.phold, now) end
        pin.won = pin.meter >= 100
        P.log(string.format("struggle %s after %.1f s, %d right keys", pin.won and "WON" or "LOST", el / 1000, pin.right))
        if pin.won then
            kickOff(me, mx, my, now)
            P.toServer("pinover", { won = true })
            return setPose(mx, my, dx, dy, m.off, m.poff, now)
        end
        pin.step, pin.t = "lose", now
        return setPose(mx, my, dx, dy, m.lose, m.plose, now)
    end
    if pin.step == "lose" then
        setPose(mx, my, dx, dy, m.lose, m.plose, now)
        if not pin.dropped and el >= P.moveMs(m.lose) / 2 then
            pin.dropped = true               -- the grip opens: the server puts the weapon on the floor
            local item = me:getPrimaryHandItem()
            P.toServer("pinover", { won = false, item = item and item:getID() })
            me:setPrimaryHandItem(nil)
            me:setSecondaryHandItem(nil)
        end
        if el >= P.moveMs(m.lose) then pin.step, pin.t = "ending", now P.log("it opens your mouth") end
        return
    end
    -- the second part belongs to its thin body (tick changes the two; in the frame between them they look the same)
    local whole = P.moveMs("pv_ending")
    setPose(mx, my, dx, dy, el < P.moveMs("mv_ending") and "mv_ending" or P.THIN_POSE, "pv_ending", now)
    -- your own head comes back first, while you still lie there: dying takes the pose away, and the jaw of the other one would hang on
    -- your hand (test CH7)
    if el >= whole and not pin.headOff then
        pin.headOff = true
        P.toServer("headoff", {})
    end
    if el >= whole + P.HEAD_MS and not pin.taken then
        pin.taken = true
        P.log("it is inside you")
        P.toServer("taken", {})
    end
end

-- You after your kick: the rest of it, then you get up and are free. The Mimic goes on by itself meanwhile.
local function rising(now)
    local el, kick = now - pin.t, P.moveMs(pin.m.poff)
    if el < kick then return pin.m.poff end
    if el < kick + P.moveMs("pin_up") then return "pin_up" end
    P.endPin()
    return nil
end

-- Something in its way: a shut door, which the server opens or breaks in, or a fence. True: it needs another way.
-- The handle first; locked: one blow a second (owner, 2026-12-27; it was three, and one was enough). w.bash: when it last struck.
P.BLOW_MS = 1000
-- It stands in something that isn't free, a counter say (test BD1): out of it, to where it stood last, never through a wall. nil: it stands free.
function P.stepOut(x, y, z, ms)
    local sq = getCell():getGridSquare(math.floor(x), math.floor(y), z)
    if sq == nil or current == nil then return nil end
    if sq:isFree(false) then current.good, current.out = { x = x, y = y, z = z }, nil return nil end
    local o = current.out
    if o == nil or o.z ~= z or T.dist(o.x, o.y, x, y) > 3 then
        local gx, gy = P.outOf(getCell(), x, y, z, current.good)
        if gx == nil then return nil end
        o = { x = gx, y = gy, z = z }
        current.out = o
        P.log(string.format("stands in something at %.1f,%.1f: steps out to %.1f,%.1f", x, y, gx, gy))
    end
    local d = T.dist(x, y, o.x, o.y)
    if d < 0.02 then current.out, current.good = nil, nil return nil end
    local f = math.min(1, 3 * ms / 1000 / d)
    return x + (o.x - x) * f, y + (o.y - y) * f
end
-- Its true form's own blows (owner, 2026-12-28): the head for doors, both arms for boards, one arm for a fight later on. When each lands (ms).
-- Without the clips (the game wasn't closed since) the old knock.
P.STRIKE_HIT = { mv_strikehead = 500, mv_swipeboth = 567, mv_swipeleft = 400, mv_swiperight = 400 }
-- What isn't a door: right arm, left arm, both, and round again (owner, 2026-12-28); boards always both.
P.CYCLE = { "mv_swiperight", "mv_swipeleft", "mv_swipeboth" }
P.BOARDS = { BACK = 0.7, SPEED = 3 }              -- both arms reach 1.2 tiles: it stands that far from the boards (tiles, tiles a second)
-- In the middle of a blow: where it stands, which way and the clip. The blow lands on the way.
local function blowing(w, x, y, now)
    if w.blow == nil then return nil end
    if w.stand then w.stand.at = now end
    if w.lands and now - w.bash >= P.STRIKE_HIT[w.blow] then
        local args = w.lands
        w.lands = nil
        P.toServer("cross", args)
    end
    if now - w.bash >= P.moveMs(w.blow) then w.blow = nil return nil end
    return x, y, w.bx, w.by, w.blow
end
-- At a boarded door: a step back, both arms until the boards are gone, then up to the door again. The same for anything else it breaks
-- (s.cycle), one arm after the other. nil: finished.
local function atBoards(w, x, y, z, now)
    local s = w.stand
    local ms = math.min(100, now - s.at)
    s.at = now
    if w.blow then
        local nx, ny, ux, uy, k = blowing(w, x, y, now)
        if nx then return nx, ny, ux, uy, k end
    end
    local kind, door = P.crossing(getCell(), s.args.x, s.args.y, s.args.x2, s.args.y2, z)
    local up = kind == "door" and door ~= nil and door:isBarricaded()
    if s.cycle then up = (kind == "smash" and not P.isDoor(door)) or (kind == "window" and not P.windowFree(door)) end
    local gx, gy = up and s.x or s.hx, up and s.y or s.hy
    local d, step = T.dist(x, y, gx, gy), P.BOARDS.SPEED * ms / 1000
    if d > 0.02 then
        local f = math.min(1, step / d)
        return x + (gx - x) * f, y + (gy - y) * f, s.ux, s.uy, "true_walk"
    end
    if not up then
        w.stand, shutAt = nil, nil                -- the handle first, then its head
        return nil
    end
    local arms = "mv_swipeboth"
    if s.cycle and not (kind == "window" and door:isBarricaded()) then
        w.turn = (w.turn or 0) % #P.CYCLE + 1
        arms = P.CYCLE[w.turn]
    end
    w.blow, w.lands, w.bx, w.by, w.bash, askedAt = arms, s.args, s.ux, s.uy, now, now
    blowN = blowN + 1
    return blowing(w, x, y, now)
end
-- Its head at a door (owner, 2026-12-28, test BD2): its hands go to the frame with the first blow and stay there, blow after blow, until the
-- door is gone or it knows another way (enough: nothing keeps it here); then it lets go. w.head = { step, t, struck, args }.
function P.sameDoor(n, a) return n ~= nil and n.cross == "door" and math.floor(n.x) == a.x2 and math.floor(n.y) == a.y2 end
P.BANG = { on = "mv_headdoor_1_on", bang = "mv_headdoor_2_bang", off = "mv_headdoor_3_off", HIT = { on = 500, bang = 867 } }
function P.heading(w, x, y, z, now, enough)
    local h = w.head
    if h == nil then return nil end
    local a = h.args
    if h.step ~= "off" and not h.struck and now - h.t >= P.BANG.HIT[h.step] then
        h.struck, w.bash = true, now
        P.toServer("cross", a)
    end
    local ms = P.moveMs(P.BANG[h.step])
    if now - h.t >= ms then
        if h.step == "off" then w.head, w.bash, shutAt = nil, nil, nil return nil end
        local kind, door = P.crossing(getCell(), a.x, a.y, a.x2, a.y2, z)
        local n = w.way and w.way[1]
        local here = n == nil or P.sameDoor(n, a) or P.sameDoor(w.way[2], a)
        local on = kind == "door" and not enough and here
        h.t, h.struck, h.step = h.t + ms, false, on and "bang" or "off"
        if not on then P.log(kind == "door" and "leaves the door: another way" or "the door is gone: it lets go") end
    end
    return x, y, h.ux, h.uy, P.BANG[h.step]
end
local function getThrough(w, x, y, z, node, now, own)          -- own: with the blows of its true form
    local bx, by = math.floor(node.x), math.floor(node.y)
    local kind, thing = P.crossing(getCell(), math.floor(x), math.floor(y), bx, by, z)
    if kind == nil then node.cross = nil return end
    if P.JUMP[kind] then
        P.log("jumps a " .. kind .. " fence")
        P.jumpFrom(w, kind, x, y, { x = math.floor(x) + 0.5, y = math.floor(y) + 0.5 }, node, now)
        return
    end
    if kind == "window" and P.windowFree(thing) then      -- its true form: over the sill as over a low fence
        P.log("jumps through a window")
        P.jumpFrom(w, "low", x, y, { x = math.floor(x) + 0.5, y = math.floor(y) + 0.5 }, node, now)
        return
    end
    if kind ~= "door" and kind ~= "smash" and kind ~= "window" then return true end           -- changed meanwhile: another way, please
    local isDoor = kind == "door" or (kind == "smash" and P.isDoor(thing))
    local door = math.floor(x) .. "," .. math.floor(y) .. "," .. bx .. "," .. by .. "," .. z
    local new = isDoor and (door ~= shutAt or now - askedAt > 3 * P.BLOW_MS)          -- the handle first
    if not new and now - askedAt < P.BLOW_MS then return end
    askedAt, shutAt = now, door
    if not new then
        if w.bash == nil or now - w.bash > 1.5 * P.BLOW_MS then P.log(isDoor and "beats on a locked door" or kind == "window" and "beats on a window" or "breaks what is in its way") end
        w.bash, turnTo = now, 3 - turnTo
    end
    local args = { x = math.floor(x), y = math.floor(y), x2 = bx, y2 = by, z = z, try = new or nil }
    if not own and not new and w == rush and S.fight and not P.immune(getSpecificPlayer(0)) then return P.startWork(args) end
    if own and not new then
        local ux, uy, hx, hy = bx - args.x, by - args.y, args.x + 0.5, args.y + 0.5
        local sx, sy = hx - ux * P.BOARDS.BACK, hy - uy * P.BOARDS.BACK
        if not isDoor and P.moveMs("mv_swipeboth") > 0 then
            local room = P.canStep(getCell(), hx, hy, sx, sy, z, true)
            w.stand = { x = room and sx or hx, y = room and sy or hy, hx = hx, hy = hy, ux = ux, uy = uy, args = args, at = now, cycle = true }
            return
        end
        if P.moveMs("mv_swipeboth") > 0 and thing and thing:isBarricaded() and P.canStep(getCell(), hx, hy, sx, sy, z, true) then
            P.log("a boarded door: a step back, both arms")
            w.stand = { x = sx, y = sy, hx = hx, hy = hy, ux = ux, uy = uy, args = args, at = now }
            return
        end
        if P.moveMs(P.BANG.on) > 0 then                -- a door, or boards with no room behind it
            w.head = { step = "on", t = now, args = args, ux = ux, uy = uy }
            return
        end
        if P.moveMs("mv_strikehead") > 0 then          -- without the new clips
            w.blow, w.lands, w.bx, w.by = "mv_strikehead", args, ux, uy
            blowN = blowN + 1
            return
        end
    end
    P.toServer("cross", args)
end

-- One step along its way, over fences as well: from a run it takes off early. Returns where it is, its direction and, during a jump, the
-- clip and how much of it was skipped; nothing when it can't move just now.
local function goOn(w, x, y, z, step, now)
    if w.jump == nil and w.way then
        local a, b = P.takeOff(getCell(), w.way, x, y, z)
        if a and P.crossing(getCell(), math.floor(a.x), math.floor(a.y), math.floor(b.x), math.floor(b.y), z) == b.cross then
            P.log("jumps a " .. b.cross .. " fence")
            P.jumpFrom(w, b.cross, x, y, a, b, now)
            while w.way[1] ~= b do table.remove(w.way, 1) end
            table.remove(w.way, 1)
        end
    end
    if w.jump then
        local nx, ny, ux, uy, k, skip = P.jumpNow(w, now)
        return nx, ny, ux, uy, k, skip
    end
    if w.stand then
        local nx, ny, ux, uy, k = atBoards(w, x, y, z, now)
        if nx then return nx, ny, ux, uy, k end
    end
    if w.blow then
        local nx, ny, ux, uy, k = blowing(w, x, y, now)
        if nx then return nx, ny, ux, uy, k end
    end
    if w.head then
        local nx, ny, ux, uy, k = P.heading(w, x, y, z, now)
        if nx then return nx, ny, ux, uy, k end
    end
    local nx, ny, ux, uy, node = P.follow(getCell(), w.way, x, y, z, step)
    if node and getThrough(w, x, y, z, node, now, true) then w.way = nil end
    if w.stand then return atBoards(w, x, y, z, now) end
    if w.blow then return blowing(w, x, y, now) end
    if w.head then return P.heading(w, x, y, z, now) end
    if nx == nil and node and node.cross and w.bash and now - w.bash < 1.2 * P.BLOW_MS then
        local dx, dy = node.x - (math.floor(x) + 0.5), node.y - (math.floor(y) + 0.5)
        local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
        return x, y, dx / len, dy / len, "mv_knockdoor"
    end
    return nx, ny, ux, uy
end

-- The copy while you don't see it: at a sprint, in the shape and with the moves of a player, over fences and through doors. Reaches you: it
-- changes and leaps. Somebody testing (P.immune) it only follows.
P.RUSH = { SPEED = 6, RUN = 4.9 }
local FOLLOW = { TILES = 3, AGAIN = 0.6, RUN = 4.6, WALK = 3.8 }
P.STAIRS = { SPEED = 3.6, SETTLE = 500 }          -- tiles a second on the steps; ms its new height is held after the landing
P.NEAR_STAIRS = 10
P.TRUE_STAIRS = 4.9                                -- its true form: 1.35 times as fast, long legs
-- On all fours behind what it crawled over (owner, 2026-12-29): you as near as a copy has to be to change: it gets up in its true form; else it gets up as
-- the copy. Without a fight (a test) it stays what it is.
local function landed(now, x, y, z, w, k)
    local me = getSpecificPlayer(0)
    local near = not S.fight or P.immune(me) or (math.floor(me:getZ()) == z and T.dist(x, y, me:getX(), me:getY()) < P.CHANGE_TILES
        and T.clearLine(getCell(), math.floor(x), math.floor(y), z, math.floor(me:getX()), math.floor(me:getY())))
    P.log(string.format("over it and down on all fours, you %.1f tiles away: %s", T.dist(x, y, me:getX(), me:getY()), near and "up in its true form" or "up as the copy"))
    scene = { step = near and "unfold" or "rise", t = now, x = x, y = y, dx = w.g.dx, dy = w.g.dy, k = k, n = w.n, s = w.skip }
end
-- On its way over the flight r.steps: stairs, a wall or a ladder.
local function onFlight(r, now, ms, class, show)
    local cell, w, speed = getCell(), r.steps, class and P.STAIRS.SPEED or P.TRUE_STAIRS
    if w.g.kind then                                              -- up or down a wall or a ladder
        local nx, ny, nz, k, skip, n = P.onAir(w, now, ms, function()          -- both feet at the window: its boards or its glass
            P.toServer("cross", { x = w.g.rx, y = w.g.ry, x2 = w.g.rx - w.g.dx, y2 = w.g.ry - w.g.dy, z = w.g.high, win = true })
        end)
        if k == nil then
            r.steps, r.flight, r.flightAt, r.plan, r.way, r.look, r.lost, r.noStairs, r.round, r.level, r.levelAt = nil, nil, nil, nil, nil, nil, nil, nil, nil, nz, now
            current.next, current.level, current.levelAt = w.g.next, nz, now
            P.log("off the " .. w.g.kind .. " on floor " .. nz)
        end
        local crawled = k == nil and w.g.crawl and r == chase and "mv_climbcrawl_down" .. (w.g.side or "") or nil
        show(nx, ny, w.g.dx, w.g.dy, k or crawled or class and "idle_" .. class or "mv_stand", nil, nz, skip, n)
        if crawled then landed(now, nx, ny, nz, w, crawled) end
        return
    end
    w.along = w.along + speed * ms / 1000
    local nx, ny, nz = P.onFlight(cell, w.g, w.along)
    local len = T.dist(w.g.ax, w.g.ay, w.g.bx, w.g.by)
    local dx, dy = (w.g.bx - w.g.ax) / len, (w.g.by - w.g.ay) / len
    if nx == nil then
        nx, ny, nz = w.g.bx, w.g.by, w.g.to
        r.steps, r.flight, r.flightAt, r.plan, r.way, r.look, r.lost, r.noStairs, r.round, r.level, r.levelAt = nil, nil, nil, nil, nil, nil, nil, nil, nil, nz, now
        current.next, current.level, current.levelAt = w.g.next, nz, now
        P.log("off the stairs on floor " .. nz)
    end
    show(nx, ny, dx, dy, class and "run_" .. class or "true_run", class and speed / P.RUSH.RUN or speed / SPEED.run, nz)
end
local function getOn(r, g, x, y)
    local what = g.kind and (g.up and "up" or "down") .. string.format(" the %s at %d,%d, %d floors%s", g.kind, g.mx, g.my, g.n, g.edge and ", " .. g.edge .. (g.crawl and ", over " .. g.crawl.n .. " behind it" or "") .. (g.jump and ", a jump past the open floor" or "") .. ((g.leaps or 0) > 0 and ", " .. g.leaps .. " leaps" or "") or "") or "takes the stairs " .. (g.to > g.z and "up" or "down") .. " after you"
    P.log(what)
    P.tellPoint((string.gsub(what, " after you", "")))
    r.steps, r.way, r.look = { g = g, along = 0, at = 0, x0 = x, y0 = y }, nil, nil
end
-- You are on another floor, or on the stairs: to the flight, and over it once you have left it. false: nothing to do with stairs.
-- r = its way (rush, chase); class: the copy's weapon class, nil = its true form, with moves of its own.
local function byStairs(r, now, ms, me, x, y, z, class, show)
    local cell = getCell()
    local idle, fast = class and "idle_" .. class or "mv_stand", class and "sprint_" .. class or "true_run"
    if r.steps then onFlight(r, now, ms, class, show) return true end
    local here = me:getCurrentSquare()
    local tz, steps = math.floor(me:getZ()), here ~= nil and here:HasStairs()
    -- the same floor of another roof: down and up again once it has found no other way
    if tz == z and not steps and z > 0 and r.lost and r.lost.told and now - (r.roundAt or 0) > 6000 then r.round, r.roundAt = true, now end
    if tz == z and not steps and not r.round then r.flight, r.flightAt, r.plan = nil, nil, nil return false end
    -- the shortest way of all, up a wall and in through a window too (owner, 2026-12-29, test BR3). The copy only while you don't see it: watched it
    -- goes on by the stairs
    local quick = tz > z and (class == nil or (S.fight and rush.unseen ~= nil and not P.immune(me)))
    if quick ~= (r.quick == true) then
        r.quick, r.plan = quick or nil, nil
        if quick then r.flightAt = r.flight and 0 or nil elseif class then r.flight, r.flightAt = nil, nil end
    end
    local dx, dy = me:getX() - x, me:getY() - y
    local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    -- above the ground: whatever leads to where you can walk, a wall if need be (owner, 2026-12-28); looked for in slices
    local walls = not steps and math.max(tz, z) > 0
    if walls then
        if r.flight and r.flight.z ~= z then r.flight, r.flightAt = nil, nil end
        if r.plan and r.plan.z ~= z then r.plan = nil end
        if r.flight == nil then                      -- known already: the next one of its way, or what gate() has found
            local g, seen = nextFlight(z, tz), current.gate
            if g == nil and seen and seen.key == z .. ">" .. tz and seen.flight and seen.flight.z == z and (class ~= nil or seen.flight.kind ~= "ladder") then g = seen.flight end
            if g then
                r.flight, r.flightAt, r.way, r.look = g, quick and (g.kind == nil or g ~= nextFlight(z, tz)) and 0 or now, nil, nil          -- 0: is there a shorter one?
                P.log(string.format("you are out of its reach on floor %d: on to the %s at %d,%d", tz, g.kind or "stairs", g.ax, g.ay))
            end
        end
        if r.plan == nil and (r.flightAt == nil or now - r.flightAt > 3000) then r.plan = P.wayUp(cell, x, y, z, me:getX(), me:getY(), tz, class ~= nil, quick and CAN or nil) r.plan.z = z end
        if r.plan and r.plan.step() then
            local g, was = r.plan.g, r.flight
            r.cut, r.tiles = r.plan.cut, r.plan.tiles
            if g == nil and r.plan.cut then          -- too large a floor to look at all of it: the nearest stairs of that building
                local far = nil
                g, far = P.stairsTo(cell, x, y, z, tz, me:getX(), me:getY(), here and here:getBuilding())
                if g and far >= 1000 then g = nil end
            end
            r.plan, r.flightAt = nil, now
            if g == nil and r.round then r.round = nil end
            if g and (was == nil or was.ax ~= g.ax or was.ay ~= g.ay) then
                r.way, r.look = nil, nil
                P.log(string.format("you are out of its reach on floor %d: to the %s at %d,%d%s", tz, g.edge == "window" and "window" or g.kind or "stairs", g.ax, g.ay, r.tiles and string.format(", %.0f tiles", r.tiles) or ""))
            elseif g == nil and not r.noStairs then r.noStairs = true P.log("no stairs, ladder or wall to you: it waits") P.tellPoint("no way up or down to it") end
            r.flight = g
        end
        if r.flight == nil and tz == z then return false end
        -- still looking for the first time: straight on as far as nothing is in its way. Never to you on its own floor: from upstairs that led out
        -- of a window and down to the ground, over and over (test LA6)
        if r.flightAt == nil then
            local nx, ny = nil, nil
            if len > P.NEAR_STAIRS then nx, ny = P.meanwhile(cell, x, y, dx / len, dy / len, z, (class and P.RUSH.SPEED or SPEED.run) * ms / 1000) end
            show(nx or x, ny or y, dx / len, dy / len, nx and fast or idle, nx and 1 or nil)
            return true
        end
    end
    if tz == z then tz = z + 1 end                                    -- you are on the steps up from its floor: it waits at their foot
    if not walls and (r.flightAt == nil or (r.flight and r.flight.z ~= z) or now - r.flightAt > 3000) then      -- 2,600 squares: not every frame
        local g, score = P.stairsTo(cell, x, y, z, tz, me:getX(), me:getY(), here and here:getBuilding())
        if g and score >= 1000 and len > P.NEAR_STAIRS then g = nil end      -- another building's: yours is still too far off to see its stairs
        if g and (r.flight == nil or r.flight.ax ~= g.ax or r.flight.ay ~= g.ay) then
            r.way, r.look = nil, nil
            P.log(string.format("you are on another floor: to the stairs at %d,%d", g.ax, g.ay))
        elseif g == nil and len <= P.NEAR_STAIRS and not r.noStairs then r.noStairs = true P.log("no stairs to you: it waits") end
        r.flight, r.flightAt = g, now
    end
    local g = r.flight
    if g == nil and len > P.NEAR_STAIRS and (z == 0 or r.cut) then return false end          -- from far off: to you first, on its own floor
    if g == nil then show(x, y, dx / len, dy / len, idle) return true end
    if T.dist(x, y, g.ax, g.ay) < (g.kind and 0.06 or 0.3) then
        if steps then show(x, y, dx / len, dy / len, idle) return true end
        if class and g.kind == "wall" then                 -- the copy: its true form for that, and the copy again up there (owner, 2026-12-28)
            if S.fight and not P.immune(me) then return P.startWork({ wall = z, flight = g }) or true end
            show(x, y, g.dx, g.dy, idle) return true
        end
        getOn(r, g, x, y)
        return byStairs(r, now, ms, me, x, y, z, class, show)
    end
    P.seek(r, cell, x, y, g.ax, g.ay, z, CAN, now)
    local step = (class and P.RUSH.SPEED or SPEED.run) * ms / 1000
    local nx, ny, wx, wy, node, jumps, skip = nil, nil, nil, nil, nil, nil, nil
    if r.way and class == nil then
        nx, ny, wx, wy, jumps, skip = goOn(r, x, y, z, step, now)
        if jumps then show(nx, ny, wx, wy, jumps, nil, nil, skip) return true end
    elseif r.way then nx, ny, wx, wy, node = P.follow(cell, r.way, x, y, z, step)
    else
        local d = math.max(0.01, T.dist(x, y, g.ax, g.ay))
        nx, ny, wx, wy = P.meanwhile(cell, x, y, (g.ax - x) / d, (g.ay - y) / d, z, math.min(step, d))
    end
    if node then
        local kind = P.over(P.crossing(cell, math.floor(x), math.floor(y), math.floor(node.x), math.floor(node.y), z))
        if kind then
            P.climbFrom(r, kind, x, y, node, now, "_" .. class)
            r.way = nil
        elseif getThrough(r, x, y, z, node, now) then r.way = nil end
    end
    if nx == nil and T.dist(x, y, g.ax, g.ay) < 0.8 then              -- the last bit, to the middle of the square
        local d = T.dist(x, y, g.ax, g.ay)
        wx, wy = (g.ax - x) / d, (g.ay - y) / d
        nx, ny = x + wx * math.min(step, d), y + wy * math.min(step, d)
    end
    if nx then show(nx, ny, wx, wy, fast, 1) else show(x, y, dx / len, dy / len, r.way and idle or fast) end
    if nx == nil and node == nil then P.noWay(r, x, y, z, me, now) end
    return true
end

-- It stands there without a way to you (test BD1): after 2 seconds the log says where and what is round it, after 10 the server takes it to
-- another side of you, if nobody sees it. Nothing more may happen in that frame: in single player it is gone by then.
P.LOST = { TOLD = 2000, MOVE = 10000 }
function P.noWay(w, x, y, z, me, now)
    if w.way == nil then return end                  -- still looking
    if w.lost == nil or T.dist(w.lost.x, w.lost.y, x, y) > 1.5 then w.lost = { at = now, x = x, y = y } return end
    local l = w.lost
    if now - l.at > P.LOST.TOLD and not l.told then
        l.told = true
        P.log(string.format("no way to you: it stands at %.1f,%.1f, you at %.1f,%.1f on floor %d, %d squares looked at. It is on %s", x, y, me:getX(), me:getY(), math.floor(me:getZ()),
            w.looked or 0, P.around(getCell(), x, y, z, CAN)))
        P.tellPoint("no way to it from here")
    end
    if not P.pointOn and now - l.at > P.LOST.MOVE and now - (l.asked or 0) > 1000 then
        l.asked = now
        P.toServer("noway", {})
    end
end

runAfter = function(now, ms, me, x, y)
    local cell, z, class = getCell(), math.floor(zed:getZ()), P.weaponClass(me:getVariableString("Weapon"))
    local function show(px, py, dx, dy, k, rate, height, skip, n)
        trueKey = k
        if height == nil and rush.level and now - rush.levelAt < P.STAIRS.SETTLE then height = rush.level end
        local bare = string.sub(k, 1, 7) == "ladder_" and "" or nil                -- both hands on the rungs
        pose = { x = px, y = py, z = height or zed:getZ(), dx = dx, dy = dy, k = k, r = rate, fz = height, s = skip, n = n, ha = bare, hb = bare }
        sendPose(now)
    end
    if rush.climb then
        local nx, ny, dx, dy, k = P.climbNow(rush, now)
        return show(nx, ny, dx, dy, k or "sprint_" .. class)
    end
    local ox, oy = nil, nil
    if rush.steps == nil then ox, oy = P.stepOut(x, y, z, ms) end
    if ox then return show(ox, oy, ox - x, oy - y, "run_" .. class) end
    if byStairs(rush, now, ms, me, x, y, z, class, show) then return end
    local dx, dy = me:getX() - x, me:getY() - y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then dx, dy, len = 1, 0, 1 end
    local ux, uy, free = dx / len, dy / len, P.freeWay(cell, x, y, me:getX(), me:getY(), z)
    if S.fight and not P.immune(me) and len < P.CHANGE_TILES and free and math.floor(me:getZ()) == z then return P.startChange() end
    local speed = P.pace(rush, me:getX(), me:getY(), ux, uy, len, P.RUSH.SPEED, ms, P.immune(me) and FOLLOW or nil)
    if not free and speed == 0 then speed = P.RUSH.RUN end           -- near, but on the other side of a wall
    if speed == 0 then return show(x, y, ux, uy, "idle_" .. class) end
    local step, nx, ny, wx, wy, node = speed * ms / 1000, nil, nil, nil, nil, nil
    if free then
        step = math.min(step, len)
        nx, ny, wx, wy, rush.way, rush.look, rush.lost = x + ux * step, y + uy * step, ux, uy, nil, nil, nil
    else
        P.seek(rush, cell, x, y, me:getX(), me:getY(), z, CAN, now)
        if rush.way then nx, ny, wx, wy, node = P.follow(cell, rush.way, x, y, z, step)
        else nx, ny, wx, wy = P.meanwhile(cell, x, y, ux, uy, z, step) end
        if node then
            local kind = P.over(P.crossing(cell, math.floor(x), math.floor(y), math.floor(node.x), math.floor(node.y), z))
            if kind then
                P.log("climbs " .. (kind == "window" and "through a window" or "a " .. kind .. " fence") .. " after you")
                P.climbFrom(rush, kind, x, y, node, now, "_" .. class)
                rush.way = nil
                return runAfter(now, ms, me, x, y)
            elseif getThrough(rush, x, y, z, node, now) then rush.way = nil end
        end
    end
    if nx == nil and node and node.cross and rush.bash and now - rush.bash < 900 then
        local bx, by = node.x - (math.floor(x) + 0.5), node.y - (math.floor(y) + 0.5)
        return show(x, y, bx, by, "attack" .. turnTo .. "_" .. ((class == "handgun" or class == "firearm" or class == "chainsaw") and "barehand" or class))
    end
    if nx == nil then
        show(x, y, ux, uy, (rush.way and "idle_" or "sprint_") .. class)
        if node == nil then P.noWay(rush, x, y, z, me, now) end
        return
    end
    if speed > (rush.fast and 4.9 or 5.3) then rush.fast = true else rush.fast = nil end
    show(nx, ny, wx, wy, (rush.fast and "sprint_" or "run_") .. class, speed / (rush.fast and P.RUSH.SPEED or P.RUSH.RUN))
end

-- One step of a copy along a way that isn't to you, with a player's moves.
function P.copyOn(w, x, y, z, step, now, class)
    if w.climb == nil then
        local nx, ny, ux, uy, node = P.follow(getCell(), w.way, x, y, z, step)
        if node == nil then return nx, ny, ux, uy end
        local kind = P.crossing(getCell(), math.floor(x), math.floor(y), math.floor(node.x), math.floor(node.y), z)
        if P.JUMP[kind or ""] == nil then
            if getThrough(w, x, y, z, node, now) then w.way = nil end
            return nil
        end
        P.climbFrom(w, kind, x, y, node, now, "_" .. class)
    end
    return P.climbNow(w, now)
end

-- Everybody this game knows of.
local function everyone()
    local list, online = {}, isClient() and getOnlinePlayers() or nil
    for i = 0, (online and online:size() or 0) - 1 do
        local p = online:get(i)
        if not p:isDead() then list[#list + 1] = { x = p:getX(), y = p:getY() } end
    end
    if list[1] == nil then local me = getSpecificPlayer(0) list[1] = { x = me:getX(), y = me:getY() } end
    return list
end

-- The third kick, and after its laugh at the door: it runs away from everybody, and is gone 30 tiles off and out of everybody's sight
-- (owner, 2026-12-27). The server has the last word (watched), it knows what the others see.
local function flee(now, ms, me, v)
    local cell, x, y, z = getCell(), scene.x, scene.y, math.floor(zed:getZ())
    local dx, dy = x - me:getX(), y - me:getY()
    local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    local ahead = (dx * me:getForwardDirectionX() + dy * me:getForwardDirectionY()) / len
    local seen = ahead > 0 and len < 40 and P.openView(me, x, y, z)
    local all = everyone()
    if seen then scene.unseen = nil else scene.unseen = scene.unseen or now end
    if scene.car and S.mode ~= "flee" and now - scene.said > 500 then scene.said = now P.toServer("runoff", {}) end
    if scene.unseen and now - scene.unseen > 200 and now - (scene.asked or 0) > 500 and (P.nearestOf(all, x, y) >= ((scene.car or S.off) and P.CAR.GONE or 30) or now - scene.t > 15500) then
        scene.asked = now
        P.log(string.format("out of your sight after %.1f s, %.0f tiles away", (now - scene.t) / 1000, len))
        P.toServer("vanish", {})
        if scene == nil then return end      -- in single player it is gone at once
    end
    if scene.dodge then              -- shot at on the run: a step aside, then on
        if now - scene.dodgeAt < P.moveMs(scene.dodge) then return setPose(scene.x, scene.y, scene.dx, scene.dy, scene.dodge, v, now) end
        scene.dodge = nil
    end
    -- cornered on an upper floor: down the stairs or the wall
    local function show(px, py, ax, ay, k, rate, height, skip, n)
        scene.x, scene.y, scene.dx, scene.dy = px, py, ax, ay
        pose = { x = px, y = py, z = height, fz = height, dx = ax, dy = ay, k = k, v = v, s = skip, r = rate, n = n }
        chase.level, chase.levelAt = height, now
        sendPose(now)
    end
    if scene.steps then return onFlight(scene, now, ms, nil, show) end
    if scene.plan and scene.plan.step() then
        scene.flight, scene.plan = scene.plan.g, nil
        if scene.flight then scene.way, scene.look, scene.off = nil, nil, nil P.log("down from here by the " .. (scene.flight.kind or "stairs")) end
    end
    local down = scene.flight
    if down and scene.jump == nil then
        if T.dist(x, y, down.ax, down.ay) < 0.3 then getOn(scene, down, x, y) return onFlight(scene, now, ms, nil, show) end
        P.seek(scene, cell, x, y, down.ax, down.ay, z, AWAY, now)
        if scene.way == nil then return setPose(x, y, scene.dx, scene.dy, "mv_stand", v, now) end
        if scene.way[1] == nil then
            local d, step = T.dist(x, y, down.ax, down.ay), SPEED.run * ms / 1000
            if d > 1.5 then scene.flight, scene.way = nil, nil                -- it can't get there after all
            else
                local f = math.min(1, step / d)
                scene.x, scene.y = x + (down.ax - x) * f, y + (down.ay - y) * f
                return setPose(scene.x, scene.y, scene.dx, scene.dy, "true_flee", v, now)
            end
        end
    end
    if scene.jump == nil and scene.climb == nil then
        local ox, oy = P.stepOut(x, y, z, ms)
        if ox then
            scene.x, scene.y, scene.way, scene.off = ox, oy, nil, nil
            return setPose(ox, oy, ox - x, oy - y, S.form == "copy" and "run_" .. P.weaponClass(me:getVariableString("Weapon")) or "true_walk", v, now)
        end
    end
    if scene.jump == nil and scene.climb == nil and scene.flight == nil and P.seekAway(scene, cell, x, y, z, all, me:getX(), me:getY(), AWAY, now) then
        if scene.cornered and z > 0 and S.form == "true" and scene.lookedOn ~= z then
            scene.lookedOn = z
            scene.plan = P.wayUp(cell, x, y, z, x + dx / len * 20, y + dy / len * 20, 0, false)
        end
        P.log("runs away, " .. #scene.way .. " tiles" .. (scene.cornered and ", cornered" or ""))
    end
    if scene.way == nil and scene.jump == nil and scene.climb == nil then          -- until it knows where to: straight away from you
        local copy, speed = S.form == "copy", S.form == "copy" and P.RUSH.SPEED or SPEED.run
        local class = copy and P.weaponClass(me:getVariableString("Weapon"))
        local nx, ny = P.meanwhile(cell, x, y, dx / len, dy / len, z, speed * ms / 1000)
        if nx then scene.x, scene.y, scene.dx, scene.dy = nx, ny, dx / len, dy / len end
        return setPose(scene.x, scene.y, scene.dx, scene.dy, copy and (nx and "sprint_" or "idle_") .. class or nx and "true_flee" or "mv_stand", v, now)
    end
    if S.form == "copy" then                 -- it looks like a player, so it runs and climbs like one
        local class = P.weaponClass(me:getVariableString("Weapon"))
        local nx, ny, ux, uy, k = P.copyOn(scene, x, y, z, P.RUSH.SPEED * ms / 1000, now, class)
        if nx then scene.x, scene.y, scene.dx, scene.dy = nx, ny, ux, uy end
        return setPose(scene.x, scene.y, scene.dx, scene.dy, k or (nx and "sprint_" or "idle_") .. class, v, now)
    end
    local nx, ny, ux, uy, k, skip = goOn(scene, x, y, z, SPEED.run * ms / 1000, now)
    if nx then scene.x, scene.y, scene.dx, scene.dy = nx, ny, ux, uy end
    if k == nil then scene.x, scene.y = P.offWalls(cell, scene.x, scene.y, z, ms) end
    setPose(scene.x, scene.y, scene.dx, scene.dy, k or nx and "true_flee" or "mv_stand", v, now, skip)
end

local function upClose(now, ms)
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() or scene == nil then scene = nil return P.endPin() end
    if pin and pin.step ~= "off" then return held(now, ms, me) end
    local v = pin and rising(now) or nil
    local x, y = spot()
    local dx, dy = me:getX() - x, me:getY() - y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then dx, dy, len = 1, 0, 1 end
    local ux, uy, el = dx / len, dy / len, now - scene.t
    local step = scene.step
    if step == "unfold" and scene.dx then ux, uy = scene.dx, scene.dy end          -- up from its crawl
    if scene.work and scene.work.x2 then ux, uy = scene.work.x2 - scene.work.x, scene.work.y2 - scene.work.y end          -- it looks at what it will break
    if step == "break" then
        setPose(x, y, ux, uy, "mv_copy_change", nil, now)
        if el >= P.moveMs("mv_copy_change") and not scene.asked then scene.asked = true P.toServer("turn", { to = "true", work = scene.work ~= nil or nil }) end
    elseif step == "unfold" then
        setPose(x, y, ux, uy, "mv_change", nil, now)
        if el >= P.moveMs("mv_change") then                 -- now it comes for you (trueForm, mode pin), or to work
            chase.job, askedAt = scene.work, now - P.BLOW_MS
            if scene.work and scene.work.flight then chase.flight, chase.flightAt, chase.quick = scene.work.flight, now, true end          -- the copy has tried the handle, if it got that far
            scene = nil
        end
    elseif step == "rise" then              -- still on all fours until the server has made it the copy
        setPose(scene.x, scene.y, scene.dx, scene.dy, scene.k, nil, now, scene.s, nil, scene.n)
        if not scene.asked then scene.asked = true P.toServer("turn", { to = "copy", crawl = true })
        elseif el > 3000 then scene.step, scene.t = "unfold", now end
    elseif step == "off" then
        local f = P.travel("off", el / P.moveMs(scene.k))
        setPose(scene.x + (scene.bx - scene.x) * f, scene.y + (scene.by - scene.y) * f, scene.dx, scene.dy, scene.k, v, now)
        if el >= P.moveMs(scene.k) then
            if S.mode == "flee" then scene = { step = "flee", t = now, x = scene.bx, y = scene.by, dx = scene.dx, dy = scene.dy }
            else scene.step, scene.t = "crouch", now end
        end
    elseif step == "crouch" then             -- back on its knees, the way it changed (owner, 2026-12-26)
        local down = P.moveMs("mv_windup")
        setPose(scene.bx, scene.by, scene.dx, scene.dy, el < down and "mv_windup" or "mv_changeback", v, now)
        if el >= down + P.moveMs("mv_changeback") and not scene.asked then scene.asked = true P.toServer("turn", { to = "copy" }) end
    elseif step == "stand" then
        setPose(x, y, pose and pose.dx or ux, pose and pose.dy or uy, "mv_copy_changeback", v, now)
        if el >= P.moveMs("mv_copy_changeback") and pin == nil then scene, pose = nil, { x = x, y = y, z = zed:getZ(), dx = ux, dy = uy, k = "idle_one" } P.log("copies you again") end
    elseif step == "flee" then flee(now, ms, me, v)
    else scene = nil end
end

-- How fast it goes after you, in tiles a second (0 = it stands). Close by it keeps your pace: flat out it caught up, stopped and started
-- again every few frames, so it slid along behind a slower player and its running sound never got past its beginning (test VD3).
-- c keeps: v = its speed, mine = yours away from it, run = which of its two gaits.
P.STAY = { TILES = 1.5, AGAIN = 0.6, RUN = 4.6, WALK = 3.8 }
function P.pace(c, px, py, ux, uy, len, top, ms, stay)
    local K = stay or P.STAY
    if c.px and ms > 0 then
        local s = math.max(0, math.min(10, ((px - c.px) * ux + (py - c.py) * uy) * 1000 / ms))
        c.mine = (c.mine or 0) + (s - (c.mine or 0)) * math.min(1, ms / 200)
    end
    c.px, c.py = px, py
    local gap = len - K.TILES
    if (c.v or 0) == 0 and gap < K.AGAIN then return 0 end
    local want = math.max(0, math.min(top, (c.mine or 0) + 6 * gap))
    c.v = want >= 0.25 and want or 0
    c.run = c.v > (c.run and K.WALK or K.RUN)
    return c.v
end

-- Behind the door of the second visit: P.lurkNow says what it does. It never stirs from the spot until it runs.
local function lurking(now)
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() then return end
    local x, y = spot()
    local dx, dy = me:getX() - x, me:getY() - y
    local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    local k, atYou = P.lurkNow(lurk, now, me, x, y, lurkFloor(), S.lurk.open or lurk.dodgeAt ~= nil, S.lurk.seen ~= nil)
    if S.lurk.seen and not lurk.told then       -- it looks at the one who saw it
        dx, dy = S.lurk.seen.x - x, S.lurk.seen.y - y
        len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    end
    if k == "flee" then
        P.log("runs off")
        scene = { step = "flee", t = now, x = x, y = y, dx = dx / len, dy = dy / len }
        return
    end
    if atYou then setPose(x, y, dx / len, dy / len, k, nil, now) else setPose(x, y, S.lurk.dx, S.lurk.dy, k, nil, now) end
end

-- Whatever comes at it then: it steps aside. Nothing hurts it at that stage.
local function dodge()
    local now = T.now()
    if zed == nil or S == nil then return end
    if S.lurk and S.lurk.zone and not S.lurk.open and not T.counts(getSpecificPlayer(0)) then return end          -- god mode and so on: it doesn't stir
    local which = ZombRand(2) == 0 and "mv_dodgeleft" or "mv_dodgeright"
    if scene then
        if scene.step == "flee" and scene.jump == nil and now - (scene.dodgeAt or 0) > 1500 then scene.dodge, scene.dodgeAt = which, now end
    elseif lurk.dodgeAt == nil then lurk.dodge, lurk.dodgeAt = which, now end
    P.log("it dodges")
end

-- You sit in a vehicle and it was near when you got in: it stands there, laughs twice, then only watches. You look away: it is gone, a shadow
-- that runs off, and the laugh it was at is heard to its end. You get out: trueForm leaps.
local function byCar(now, me, x, y, ux, uy, len)
    local immune = P.immune(me)
    if lurk.car == nil and not immune and len > P.CAR.NEAR then return P.runOff(now, x, y, -ux, -uy, len) end
    local c = lurk.car or {}
    lurk.car = c
    c.laughAt = c.laughAt or now
    setPose(x, y, ux, uy, not immune and now - c.laughAt < P.CAR.LAUGHS * P.LAUGH_MS and "mv_laugh" or "mv_stand", nil, now)
    if not immune and unseen(me, x, y, now) and now - (c.asked or 0) > 1000 then
        c.asked = now
        P.toServer("hide", { left = c.laughAt + P.CAR.LAUGHS * P.LAUGH_MS - now })                  -- in single player it is gone now
    end
end

-- In its true form only until an open way leads to you again: it breaks and climbs its way to you (trueForm goes on with that, as in "pin"), watched or
-- not. Then down on its knees and a copy again. You within reach, or in a vehicle: no copy any more. True: it is settled for this frame.
local function working(now, me, x, y, z, len)
    local immune = P.immune(me)
    if not immune and (me:getVehicle() ~= nil or (math.floor(me:getZ()) == z and len <= P.LEAP_TILES and P.freeWay(getCell(), x, y, me:getX(), me:getY(), z))) then
        P.toServer("turn", { to = "pin" })
        return true
    end
    if chase.jump or chase.blow or chase.head or chase.stand then return false end          -- that first
    local is, j = immune and "open" or gate(now, me, x, y, z), chase.job
    -- what stopped the copy counts as shut as long as it stands before it, whatever this game thinks of its lock
    if is ~= "shut" and j and j.x2 and T.dist(x, y, j.x + 0.5, j.y + 0.5) < 2 and P.crossing(getCell(), j.x, j.y, j.x2, j.y2, z) ~= nil and not immune then is = "shut" end
    if j and j.wall == z and math.floor(me:getZ()) > z and not immune then is = "wall" end          -- it changed for that wall, though there are stairs
    if is ~= "none" then chase.noneAt = nil
    else
        chase.noneAt = chase.noneAt or now
        if now - chase.noneAt > 3000 then is = "open" end          -- nothing leads to you any more: a copy that waits
    end
    if is ~= "open" then return false end
    P.log("nothing in its way any more: the copy again")
    scene = { step = "crouch", t = now, bx = x, by = y, dx = pose and pose.dx or 0, dy = pose and pose.dy or 1 }
    chase = { level = chase.level, levelAt = chase.levelAt }
    return true
end

-- Runs with nothing to do up close: stands, shows a move, comes at you, or leaps.
local function trueForm(now, ms)
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() or P.busy(zed) then return end
    me = P.aim(S.mode, me)                   -- a test: a marked square instead of you
    local x, y = spot()
    -- on the steps and just off them the mod says how high it stands
    local function show(px, py, dx, dy, k, rate, height, skip, n)
        if height == nil and chase.level and now - chase.levelAt < P.STAIRS.SETTLE then height = chase.level end
        pose = { x = px, y = py, z = height or zed:getZ(), dx = dx, dy = dy, k = k, s = skip, r = rate, n = n, fz = height }
        sendPose(now)
    end
    if chase.steps then return byStairs(chase, now, ms, me, x, y, math.floor(zed:getZ()), nil, show) end
    local dx, dy = me:getX() - x, me:getY() - y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then dx, dy, len = 1, 0, 1 end
    local ux, uy, z = dx / len, dy / len, math.floor(zed:getZ())
    if S.mode == "work" and working(now, me, x, y, z, len) then return end
    local mode = S.mode == "work" and "pin" or S.mode
    local sameFloor = math.floor(me:getZ()) == z
    local car = me:getVehicle() ~= nil and mode == "pin"
    if chase.blow then                       -- a blow is finished, though the door is gone at half of it
        local nx, ny, wx, wy, k = blowing(chase, x, y, now)
        if nx then return setPose(nx, ny, wx, wy, k, nil, now) end
    end
    if chase.head then                       -- at a door: it goes on until the door is gone or there is another way
        if sameFloor and not car then P.seek(chase, getCell(), x, y, me:getX(), me:getY(), z, CAN, now) end
        local nx, ny, wx, wy, k = P.heading(chase, x, y, z, now, car or not SPEED[mode == "pin" and "run" or mode] or (sameFloor and P.freeWay(getCell(), x, y, me:getX(), me:getY(), z)))
        if nx then return setPose(nx, ny, wx, wy, k, nil, now) end
    end
    if not car then lurk.car = nil end
    if chase.stand and (car or not SPEED[mode == "pin" and "run" or mode] or (sameFloor and P.freeWay(getCell(), x, y, me:getX(), me:getY(), z))) then chase.stand = nil end
    if chase.jump or chase.stand then        -- over the fence, or at the boards, first, whatever comes next
        local nx, ny, wx, wy, k, skip = goOn(chase, x, y, z, 0, now)
        if nx then return setPose(nx, ny, wx, wy, k or "true_run", nil, now, skip) end
    end
    if car then return byCar(now, me, x, y, ux, uy, len) end
    local ox, oy = P.stepOut(x, y, z, ms)
    if ox then return setPose(ox, oy, ox - x, oy - y, "true_walk", nil, now) end
    if mode == "pin" and not P.immune(me) and sameFloor and len <= P.LEAP_TILES and me:getVehicle() == nil and P.freeWay(getCell(), x, y, me:getX(), me:getY(), z) then
        return leap(me, now, x, y, ux, uy)
    end
    local speed = SPEED[mode == "pin" and "run" or mode]
    if speed and (mode == "pin" or mode == "run") then
        if byStairs(chase, now, ms, me, x, y, z, nil, show) then return end
        sameFloor = true                      -- you are far off on another floor: towards you first, on its own
    end
    local k, skip, rate = mode == "show" and S.show or "mv_stand", nil, nil
    local top, lost = speed, false
    speed = speed and sameFloor and P.pace(chase, me:getX(), me:getY(), ux, uy, len, speed, ms) or 0
    local free = top ~= nil and sameFloor and P.freeWay(getCell(), x, y, me:getX(), me:getY(), z)
    if speed == 0 and top and sameFloor and not free then speed = SPEED.walk end          -- near, but behind a counter: round it (test BD1)
    if speed > 0 then
        local nx, ny, wx, wy
        if free then
            local step = math.max(0, math.min(speed * ms / 1000, len - P.STAY.TILES + 0.2))
            nx, ny, wx, wy, chase.way, chase.look, chase.lost = x + ux * step, y + uy * step, ux, uy, nil, nil, nil
        else                                 -- something in between: round it
            P.seek(chase, getCell(), x, y, me:getX(), me:getY(), z, CAN, now)
            local jumps
            if chase.way then nx, ny, wx, wy, jumps, skip = goOn(chase, x, y, z, speed * ms / 1000, now)
            else nx, ny, wx, wy = P.meanwhile(getCell(), x, y, ux, uy, z, speed * ms / 1000) end
            if jumps then return setPose(nx, ny, wx, wy, jumps, nil, now, skip) end
            lost = nx == nil and (chase.way == nil or chase.way[1] == nil)
            if nx == nil and chase.way == nil then k, rate = chase.run and "true_run" or "true_walk", 1 end          -- still looking for the way
        end
        if nx then
            x, y, ux, uy, k = nx, ny, wx, wy, chase.run and "true_run" or "true_walk"
            rate = speed / SPEED[chase.run and "run" or "walk"]
        end
    end
    x, y = P.offWalls(getCell(), x, y, z, ms)
    setPose(x, y, ux, uy, k, nil, now, nil, rate)
    if lost then P.noWay(chase, x, y, z, me, now) end
end

-- For the screen (FMGThingsInTheDarkMimicProbeStruggle.lua).
function P.pinState() return mine(function() return pin end) end

-- Its body: the server says it is dead. The game's own fall would pull the long body out of shape, so its body is made at
-- once from the pose it has (the way Cry of Fear Monsters does it).
Events.OnZombieUpdate.Add(function(z)
    -- It goes where we put it, in both forms (the true one got stuck in zombie lunges over fences, test CH6), so the game's own collision has nothing to say, and it is what starts the zombie lunge over low
    -- fences. The game switches it on again every frame just before this event, so it goes off here (tests MP17, MP18).
    for _, c in pairs(mimics) do
        -- no vehicle hits it, whoever drives: the game looks at the one touching it right after this event, so clearing what a hit left behind came
        -- too early and it lay there all the same (test CA3)
        if z == c.zed and c.S ~= nil and not c.S.dying and z.setVehicle4TestCollision ~= nil then z:setVehicle4TestCollision(nil) end
        if z == c.zed and c.S ~= nil and not c.S.dying and c.key == myKey() and getSpecificPlayer(0):getVehicle() ~= nil then
            -- run over by your vehicle: it stands like a rock (owner, 2026-12-28)
            z:setVehicleCollision(false) z:setKnockedDown(false) z:setStaggerBack(false) z:setHitReaction("")
            if not z:isOnFire() then z:setHealth(P.BODY_HP) end
        end
        if z == c.zed and c.S ~= nil and c.pose ~= nil and not c.S.dying and (not isClient() or not z:isRemoteZombie()) then z:setCollidable(false) end
    end
    if not dyings[z] or not z:isDead() then return end
    dyings[z] = nil
    if z:isOnDeathDone() then return end
    z:getModData().fmgTitDMimicBody = true
    z:setRagdollFall(true)
    z:setDoDeathSound(false)
    z:die()
    P.log("became a body")
end)

-- Your attacks, to be copied after the delay.
P.THROW_MS = 1700
local throwing = 0
-- How far you throw: to the cursor, with a controller as far as it goes (IsoGameCharacter.Throw).
local function throwFar(who, weapon)
    local most, sq = weapon:getMaxRange(), who:getJoypadBind() == -1 and who:getAttackTargetSquare() or nil
    return sq and math.min(most, T.dist(who:getX(), who:getY(), sq:getX(), sq:getY())) or most
end
local function mySwing(who, weapon)
    if S ~= nil and S.lurk and zed ~= nil and who == getSpecificPlayer(0) and iAmVictim() then
        local x, y = spot()
        local gun = weapon ~= nil and weapon:isRanged() and not who:isDoShove()
        if T.dist(x, y, who:getX(), who:getY()) < (gun and P.LURK.SIGHT or 3) and P.aimsAt(who, x, y)
            and T.clearLine(getCell(), math.floor(who:getX()), math.floor(who:getY()), math.floor(zed:getZ()), math.floor(x), math.floor(y)) then dodge() end
        return
    end
    if S == nil or not S.copying or S.form ~= "copy" or zed == nil or who ~= getSpecificPlayer(0) or not iAmVictim() then return end
    local now = T.now()
    local var = who:getVariableString("Weapon")
    local ranged = weapon ~= nil and weapon:isRanged() and not who:isDoShove()
    local class = P.weaponClass(var)
    if who:isDoShove() or var == "barehand" or var == "" or var == nil then class = "barehand" elseif var == "knife" then class = "knife" end
    local sound = weapon and not who:isDoShove() and weapon:getSwingSound() or nil
    if sound == "" then sound = nil end
    local far, wait = nil, S.delay * 1000
    if not who:isDoShove() and P.thrown(weapon) then
        throwing = throwing + 1
        far, wait, ranged, class = throwFar(who, weapon), math.max(0, wait - P.THROW_LEAD), false, "one"
        P.toServer("threw", { n = throwing })         -- now, while you still have it
        P.log(string.format("you throw a %s %.0f tiles", weapon:getFullType(), far))
    end
    shots[#shots + 1] = { far = far, n = throwing, voice = P.gruntOf(class, ranged, who:isDoShove() and who:isAimAtFloor()), at = now, due = now + wait, ranged = ranged, class = class, sound = sound, range = ranged and weapon:getMaxRange(who) or 0 }
end
Events.OnWeaponSwingHitPoint.Add(function(who, weapon) if who == getSpecificPlayer(0) then mine(mySwing, who, weapon) end end)

-- Hits on it: this player's own only; the shared part has already refused the damage.
function P.onHit(wielder, target, weapon, damage)
    local me, whose = getSpecificPlayer(0), nil
    for key, c in pairs(mimics) do if c.zed == target and c.S ~= nil then whose = c end end
    if me == nil or wielder ~= me or whose == nil or whose.S.lurk then return end
    if me:isDoShove() and not me:isAimAtFloor() then return end
    if weapon and weapon.getModData and (weapon:getModData() or {}).fmgTitDThrown then return end      -- its own bomb
    local dmg, limb = P.fairDamage(weapon, damage or 0)
    P.toServer("hit", { of = whose.key, d = T.dist(me:getX(), me:getY(), target:getX(), target:getY()), dmg = dmg, limb = limb,
        floor = math.floor(me:getZ()) == math.floor(target:getZ()) })
end

-- Fire takes health without asking anyone: read what it took, give it back, and report it against its own health.
local function watchFire(now, victim)
    if isClient() and zed:isRemoteZombie() then return end
    local lost = P.BODY_HP - zed:getHealth()
    zed:setHealth(P.BODY_HP)
    if not zed:isOnFire() then fireLoss = 0 return end
    if lost > 0 and lost < P.BODY_HP then fireLoss = fireLoss + lost * P.FIRE_FACTOR end
    if now - lastFireMs < 1000 or victim == nil then return end
    lastFireMs = now
    P.toServer("hit", { of = current.key, w = "fire", d = T.dist(victim:getX(), victim:getY(), zed:getX(), zed:getY()), dmg = fireLoss,
        floor = math.floor(victim:getZ()) == math.floor(zed:getZ()) })
    fireLoss = 0
end

local function tick()
    if S == nil then return end
    local now = T.now()
    local ms = math.min(200, now - lastTickMs)
    lastTickMs = now
    if findZed() == nil then
        -- told about a Mimic that never came (test MP14): ask for another one
        lostSince = lostSince or now
        if isClient() and iAmVictim() and not S.dying and now - lostSince > 3000 then
            lostSince = now
            P.log("the Mimic (id " .. tostring(P.ids[current.key]) .. ") never arrived here, asking again")
            P.toServer("noshow", { id = P.ids[current.key] })
        end
        return
    end
    lostSince = nil
    P.hold(zed)
    local victim = victimPlayer()
    if S.form == "true" then
        local in3D = T.View3D.on()
        current.diedAt = S.dying and (current.diedAt or now) or nil
        local want = S.dying and P.DEAD or pose and pose.k == P.THIN_POSE and P.THIN or P.BODY
        -- On a wall it has no pool. The game's own view fades it in the shader, Viewpoint doesn't use that one: there it gets the body without
        -- (that one's flames are missing too, which Viewpoint never shows anyway)
        -- With our add-on for Viewpoint it gets the skin that one reads, and there the pool can go by itself (owner, 2027-01-02)
        -- In Viewpoint its shine and its flames go out slowly (owner, test VF13): it keeps that skin until they are out. All of it in your mouth: nothing to see
        if want == P.DEAD and look == P.LIVE and in3D and now - current.diedAt < P.VOID.SHINE then want = P.LIVE end
        if want == P.THIN and current.thinAt == 0 and in3D then want = P.NONE end
        if want ~= P.DEAD and want ~= P.NONE and P.liveLook and P.liveLook() then want = want == P.THIN and P.LIVE_THIN or P.LIVE end
        -- The blaze behind it can be switched off (sandbox). In Viewpoint the add-on leaves it out (P.shownBodies)
        if T.cfg("MimicFlames") == false and (want == P.BODY or want == P.LIVE and not T.View3D.on()) then want = T.View3D.on() and P.BODY or P.CALM end
        if want == P.BODY and pose and string.sub(tostring(pose.k), 1, 8) == "mv_climb" and T.View3D.on() then want = P.DEAD end
        if look ~= want or not P.isTrue(zed, want) then
            if look == want then P.log("lost its body, putting it back")
            elseif want == P.THIN or want == P.LIVE_THIN then P.log("its thin body, for the way in")
            elseif want == P.NONE then P.log("nothing of it to see in Viewpoint any more")
            elseif want == P.CALM and look ~= nil then P.log("without the blaze behind it (sandbox)")
            elseif want == P.LIVE and look == P.BODY then P.log("its living skin, for the Viewpoint add-on")
            elseif want == P.DEAD then P.log(S.dying and "dying: its flames go out" or "on a wall in Viewpoint: its body without the pool")
            else
                P.log("takes its true form")
                -- loaded now, or it would be missing for a moment in the middle of the ending
                loadZomboidModel(P.THIN, "Skinned/fmg_titd_mimicprobe_thin/" .. P.THIN, "fmg_titd_mimicprobe/FMGTitDMimicProbeSkin", "FMGTitDMimicProbe", false)
                if P.liveLook then loadZomboidModel(P.THIN, "Skinned/fmg_titd_mimicprobe_thin/" .. P.THIN, "fmg_titd_mimicprobe/FMGTitDMimicProbeLive", "FMGTitDMimicProbe", false) end
                loadZomboidModel(P.NONE, "Skinned/fmg_titd_mimicprobe/" .. P.NONE, "fmg_titd_mimicprobe/FMGTitDMimicProbeSkin", "FMGTitDMimicProbe", false)
                loadZomboidModel(P.DEAD, "Skinned/fmg_titd_mimicprobe/" .. P.DEAD, "fmg_titd_mimicprobe/FMGTitDMimicProbeSkin", "FMGTitDMimicProbe", false)
            end
            look = want
            P.dressTrue(zed, want)
        end
    elseif victim and (look == nil or now - lastLookMs >= 500) then
        lastLookMs = now
        local sig = P.lookOf(victim)
        local same, what = P.wears(zed, victim)
        if sig == look and not same and redress < 5 then
            redress = redress + 1
            P.log("lost its look (" .. what .. "), dressing it again, time " .. redress)
            look = nil
        end
        if dressedMs > 0 and now - dressedMs > 1000 then dressedMs = 0 zed:resetModelNextFrame() end     -- once more, in case the picture lagged
        if sig ~= look then
            look = sig
            dressedMs = now
            holds = ""
            local copied, worn = P.dress(zed, victim)
            P.log("dressed as " .. S.victim .. ": " .. copied .. " of " .. worn .. " clothes, weapon type " .. tostring(victim:getVariableString("Weapon")))
            P.log("your look: " .. sig)
        end
    end
    local mine = not isClient() or not zed:isRemoteZombie()
    if mine ~= ownerNote then
        ownerNote = mine
        P.log("this game " .. (mine and "runs" or "does NOT run") .. " the Mimic's zombie")
    end
    if S.dying then
        if current.air then zed:setbClimbing(false) current.air = nil end
        zed:setVariable("fmgTitDMimicProbe", true)
        playAnim(zed, "true_death", now)
        P.voice("true_death", zed:getX(), zed:getY(), zed:getZ(), now, iAmVictim(), nil, current.key)
        return
    end
    watchFire(now, victim)
    -- The game moves its true form itself (a hit, a fall): whatever it was doing waits, and goes on from where it stands then. It must
    -- never end its flight (test CH6: it stood still after a hit).
    local stuck = S.form == "true" and P.busy(zed) or nil
    if stuck then
        busyAt = busyAt or now
        if now - busyAt > 600 and not busyTold then
            busyTold = true
            P.log("the game holds it: " .. stuck)
        end
        zed:setHitReaction("") zed:setStaggerBack(false) zed:setKnockedDown(false)
        if scene then scene.t = scene.t + ms end
        if pin then pin.t = pin.t + ms end
        if chase.jump then chase.jump.t = chase.jump.t + ms end
        if scene and scene.jump then scene.jump.t = scene.jump.t + ms
        elseif scene and scene.step == "flee" then scene.x, scene.y, scene.way = zed:getX(), zed:getY(), nil end
        return
    end
    busyAt, busyTold = nil, false
    if iAmVictim() and scene == nil and pin == nil and (S.mode == "flee" or S.form == "true" and S.mode == "back") then
        P.log("takes up where it left off: " .. S.mode)
        scene = S.mode == "flee" and { step = "flee", t = now, x = zed:getX(), y = zed:getY(), dx = 0, dy = 1 }
            or { step = "crouch", t = now, bx = zed:getX(), by = zed:getY(), dx = 0, dy = 1 }
    end
    if not S.lurk and not lurk.saw and not iAmVictim() then     -- anybody who sees it, copy or true form (owner, 2026-12-28)
        local x, y = spot()
        lurk.saw = P.lurkWatch(zed, x, y, math.floor(zed:getZ()), now, "sighted", current.key)
    end
    if S.lurk and not lurk.told2 and not (S.lurk.zone and not T.counts(getSpecificPlayer(0))) then              -- door shut or open, and while it runs: whoever sees it (owner, 2026-12-27)
        local x, y = spot()
        if P.lurkWatch(zed, x, y, lurkFloor(), now, "lurknoticed", current.key) then lurk.told2 = true end
        if S == nil or zed == nil then return end
    end
    if iAmVictim() and S.fight and not S.lurk and now - (current.cheatAt or 0) > 15000 then        -- why it neither changes nor leaps
        local me = getSpecificPlayer(0)
        local on = P.cheats(me)
        if on then
            current.cheatAt = now
            me:setHaloNote("The Mimic only follows you: " .. on .. " is on", 230, 90, 80, 400)
            P.log("it only follows, it can't change or leap: " .. on .. " is on")
        end
    end
    local form = S.form
    if iAmVictim() then
        if scene or pin then upClose(now, ms)
        elseif S.lurk then lurking(now)
        elseif S.dawn and S.mode ~= "flee" and S.mode ~= "lost" and not P.busy(zed) and not (climb or rush.climb or rush.steps or chase.jump or chase.steps) then
            local me, x, y = getSpecificPlayer(0), spot()          -- 04:00 (owner, 2027-01-01); first over the fence or off the stairs it is on
            local dx, dy = x - me:getX(), y - me:getY()
            local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
            P.runOff(now, x, y, dx / len, dy / len, len, "the night is over")
        elseif S.form == "true" then trueForm(now, ms)
        elseif S.copying then copyVictim(now, ms) else anchor, shots, pose, climb = nil, {}, nil, nil end
        if S == nil or S.form ~= form or zed == nil then return end       -- gone or changed just now: its new body comes first
    end
    -- just off the stairs or a wall, whatever it does now: its height is still held
    if pose and (pose.fz == nil or pose.kept) then           -- kept: the same pose may be shown for longer than that
        local keep = mine and P.keepUp(current, pose.x, pose.y, zed:getZ()) or nil          -- and beside an edge upstairs for as long as it is there
        if current.level and now - current.levelAt < P.STAIRS.SETTLE then keep = current.level end
        if keep then pose.z, pose.fz, pose.kept = keep, keep, true
        elseif pose.kept then pose.fz, pose.kept = nil, nil end
    else current.stand = nil end
    -- on a wall or a ladder: the game would let it fall (vanilla's own climbing sets the same mark), and high up the air beside the house has
    -- no squares of its own yet. On the steps too: lifted by the mod it fell down again at the top of them (test LA6)
    local air = pose ~= nil and (P.inAir(pose.k) or pose.fz ~= nil)
    if air then
        zed:setbClimbing(true)
        current.air = true
        local ax, ay, az = math.floor(pose.x), math.floor(pose.y), math.floor(pose.fz or 0)
        if az > 0 and getCell():getGridSquare(ax, ay, az) == nil then getCell():createNewGridSquare(ax, ay, az, true) end
    elseif current.air then
        zed:setbClimbing(false)
        current.air = nil
    end
    zed:setVariable("fmgTitDMimicProbe", true)
    local busy = P.busy(zed)
    if busy ~= lastBusy then
        lastBusy = busy
        P.log("the game's own move: " .. (busy or "over"))
    end
    if busy then return end
    showPinned(victim, pose and pose.v or nil, now)
    local want = pose and pose.ha and pose.ha .. "|" .. (pose.hb or "") or ""
    if S.form == "copy" and victim and want ~= holds then
        holds = want
        P.hands(zed, victim, want ~= "" and { a = pose.ha, b = pose.hb } or nil)
        zed:resetModelNextFrame()
        P.log("in its hands: " .. (want == "" and "your own items" or want))
    end
    if pose == nil then
        local k = S.form == "true" and "mv_stand" or P.lit(victim, "idle_" .. P.weaponClass(victim and victim:getVariableString("Weapon")))
        playAnim(zed, k, now)
        if S.lurk then zed:setTargetAndCurrentDirection(S.lurk.dx, S.lurk.dy) return end
        return P.voice(k, zed:getX(), zed:getY(), zed:getZ(), now, iAmVictim(), nil, current.key)
    end
    playAnim(zed, pose.k, now, pose.s, pose.r, pose.u, pose.n, S.form == "copy" and S.copying and iAmVictim() and P.beatOf(getSpecificPlayer(0), pose.k) or nil)
    -- inside you, 2 seconds before you die: what is left of its thin body is flat and lay there as black splinters (owner, 2026-12-29, test HS36)
    if pose.k ~= P.THIN_POSE then current.thinAt = nil
    else
        current.thinAt = current.thinAt or now
        if now - current.thinAt >= P.moveMs(P.THIN_POSE) then
            if current.thinAt > 0 then current.thinAt = 0 P.log("all of it is in: its body is hidden") end
            zed:setAlphaAndTarget(0, 0)
        end
    end
    if pose.k ~= smoked then
        smoked = pose.k
        -- thickest at the moment the body changes: at the end of these two
        if smoked == "mv_copy_change" or smoked == "mv_changeback" then P.smoke(pose.x, pose.y, pose.z or zed:getZ(), P.moveMs(smoked)) end
    end
    -- behind the door it makes no sound but its laugh, its steps aside and its flight
    if (not S.lurk or pose.k ~= "mv_stand") and (pose.k ~= "mv_knockdoor" or S.mode == "show") then P.voice(pose.k, pose.x, pose.y, pose.z or zed:getZ(), now, iAmVictim(), nil, current.key) end
    if pose.dx ~= 0 or pose.dy ~= 0 then zed:setTargetAndCurrentDirection(pose.dx, pose.dy) end
    if mine then
        zed:setX(pose.x) zed:setY(pose.y)
        zed:setNextX(pose.x) zed:setNextY(pose.y)
        if pose.fz then zed:setZ(pose.fz) end           -- on the stairs
    end
end

-- The Mimic in its true form as this game shows it, and where; nil while it is a copy, dying or not here.
local function trueBody()
    if S == nil or S.dying or S.form ~= "true" or zed == nil or not P.isTrueBody(zed) or P.isTrue(zed, P.NONE) then return nil end
    if pose then return zed, pose.x, pose.y, pose.z or zed:getZ(), string.sub(tostring(pose.k), 1, 8) == "mv_climb" end          -- on a wall?
    return zed, zed:getX(), zed:getY(), zed:getZ()
end

-- Where it dies, while it does (its shadow stays there a while), and round whom zombies keep out of the way.
local function dyingAt()
    if S == nil or not S.dying or zed == nil then return nil end
    if pose then return pose.x, pose.y, pose.z or zed:getZ(), zed end
    return zed:getX(), zed:getY(), zed:getZ(), zed
end
-- Not only in a fight: whenever it is within 20 tiles of its victim, in either form (owner, 2026-12-27, test ZO1).
-- Returns where the victim is, the victim, and where the Mimic is.
P.CROWD_NEAR = 20
local function fightSpot()
    local v = S and victimPlayer() or nil
    if v == nil or v:isDead() then return nil end
    if not T.cfg("MimicKeepAway") then return nil end
    local mx, my = nil, nil
    if zed ~= nil and math.floor(zed:getZ()) == math.floor(v:getZ()) then mx, my = spot() end
    if not S.fought and not S.dying then
        if zed == nil then return nil end
        local x, y = spot()
        if T.dist(x, y, v:getX(), v:getY()) > P.CROWD_NEAR then return nil end
    end
    return v:getX(), v:getY(), v:getZ(), v, mx, my
end

local function nearMimic()
    if S == nil or S.dying or zed == nil or (S.lurk and not S.lurk.open) or not (iAmVictim() or lurk.told2) then return nil end
    local me = getSpecificPlayer(0)
    local x, y = spot()
    return T.dist(x, y, me:getX(), me:getY()) + 4 * math.abs(math.floor(zed:getZ()) - math.floor(me:getZ()))
end

-- The same for all of them: { key = victim, the answers }, only those with one.
local function gather(what)
    local list = {}
    each(function()
        local a, b, c, d, e, f = what()
        if a ~= nil then list[#list + 1] = { current.key, a, b, c, d, e, f } end
    end)
    return list
end
-- For the log (FMGThingsInTheDarkMimicProbeRecorder.lua).
local function reading()
    if S == nil or zed == nil then return nil end
    local x, y = spot()
    return { form = S.form, mode = S.mode, move = tostring(pose and pose.k), x = x, y = y, z = pose and (pose.fz or pose.z) or zed:getZ(), hp = S.hp, air = current.air,
        zed = zed, rush = S.dying and "dying" or S.lurk and "behind-the-door" or rush.waits and "waits" or rush.on and "unseen" or "-" }
end
function P.readings() return gather(reading) end
function P.trueBodies() return gather(trueBody) end
function P.dyingSpots() return gather(dyingAt) end
function P.fightSpots() return gather(fightSpot) end
function P.trueBody() local one = P.trueBodies()[1] if one then return one[2], one[3], one[4], one[5] end end
function P.fightSpot() local one = P.fightSpots()[1] if one then return one[2], one[3], one[4], one[5], one[6], one[7] end end
-- How far off the nearest one is that has seen me or is after me, nil when there is none.
function P.nearMimic()
    local best = nil
    for _, one in ipairs(gather(nearMimic)) do if best == nil or one[2] < best then best = one[2] end end
    return best
end

Events.OnGameStart.Add(P.watchHands)
-- Short hangs while a Mimic is there, for the log: how long, and how much of it was this file's work (test S28).
P.HANG_MS = 100
local frameAt, ourMs, hangAt = 0, 0, 0
local function hang(now)
    local gone, list = now - frameAt, nil
    frameAt = now
    if gone < P.HANG_MS or gone > 10000 or now - hangAt < 500 then return end
    for key, c in pairs(mimics) do
        if c.S then list = (list or "") .. string.format(" %s: %s, %s, %s;", key, c.S.form, tostring(c.S.mode), c.pose and tostring(c.pose.k) or "-") end
    end
    if list == nil then return end
    hangAt = now
    P.log(string.format("a hang of %d ms, the Mimic's part %d ms.%s", gone, ourMs, list))
end

local failed = nil
Events.OnTick.Add(function()
    local begun = T.now()
    hang(begun)
    for _, key in ipairs(keys()) do
        local c = mimics[key]
        if c then
            local ok, err = pcall(inside, c, tick)
            if not ok and err ~= failed then
                failed = err
                P.log("error: " .. tostring(err))
            end
            if c.S == nil and mimics[key] == c then mimics[key] = nil end
        end
    end
    ourMs = T.now() - begun
end)

-- Right-click menu ----------------------------------------------------------------------------------
local function spawnAhead(tiles, form)
    P.pointOn = false
    local me = getSpecificPlayer(0)
    P.toServer("spawn", { form = form, x = me:getX() + me:getForwardDirectionX() * tiles, y = me:getY() + me:getForwardDirectionY() * tiles })
end

P.spawnAhead = spawnAhead
function P.chaseAnew() mine(function() if not (chase.steps or chase.jump) then chase = { level = chase.level, levelAt = chase.levelAt } end end) end

local mimicMenu
Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldObjects, test)
    -- only in debug mode, inside the game's own Debug menu, which is there already (owner, 2026-12-29)
    if test or not isDebugEnabled() or (isClient() and getAccessLevel() ~= "admin") then return end
    local debug = context:getOptionFromName(getText("ContextMenu_Debug"))
    local parent = debug and debug.subOption and context:getSubMenu(debug.subOption) or context
    local option = parent:addOption("Mimic test", nil, nil)
    local menu = ISContextMenu:getNew(parent)
    parent:addSubMenu(option, menu)
    local on = P.cheats(getSpecificPlayer(0))
    if on then menu:addOption("It only follows you: " .. on .. " is on. Switch off", getSpecificPlayer(0), P.cheatsOff) end
    menu:addOption("Copy of me, 8 tiles ahead", 8, spawnAhead)
    menu:addOption("Copy of me, 15 tiles ahead", 15, spawnAhead)
    menu:addOption("True form, 8 tiles ahead (MP6)", 8, spawnAhead, "true")
    P.menuHusk(menu)
    menu:addOption("I can eat again (no longer full)", nil, function()
        getSpecificPlayer(0):getBodyDamage():setHealthFromFoodTimer(0)
        P.toServer("eatagain", {})
    end)
    P.menu2(menu)
    local c = mimics[myKey() or ""]
    for _, key in ipairs(keys()) do c = c or mimics[key] end           -- mine, else anybody's
    P.pointMenu(menu, playerNum, c ~= nil)
    if c then inside(c, mimicMenu, menu, c) end
end)

mimicMenu = function(menu, c)
    if S == nil or S.dying or S.lurk then return end
    local fight, copying = S.fight, S.copying
    if S.form == "copy" then menu:addOption("Change into its true form (MP7)", nil, function() P.toServer("set", { form = "true" }) end)
    else
        menu:addOption("Change back into me (MP7)", nil, function() P.toServer("set", { form = "copy" }) end)
        for _, m in ipairs({ { "stand", "True form: stand still" }, { "walk", "True form: walk at me" }, { "run", "True form: run at me" } }) do
            menu:addOption(m[2] .. (S.mode == m[1] and " (now)" or ""), nil, function() P.pointOn = false P.toServer("set", { mode = m[1] }) end)
        end
    end
    menu:addOption("Change and leap at me now", nil, function()
        inside(c, function() if S and S.form == "copy" and iAmVictim() and findZed() then P.startChange() else P.toServer("set", { mode = "pin" }) end end)
    end)
    menu:addOption(S.fight and "Fight: on, it runs at me unseen and changes up close" or "Fight: off, it only copies", nil, function() P.toServer("set", { fight = not fight }) end)
    if S.form == "true" then
        local sub = ISContextMenu:getNew(menu)
        menu:addSubMenu(menu:addOption("Show a move", nil, nil), sub)
        for _, m in ipairs({ { "mv_laugh", "Laugh" }, { "mv_knockdoor", "Knock at a door" }, { "mv_headdoor_2_bang", "Head bang (doors)" }, { "mv_swipeboth", "Swipe with both arms (boards)" }, { "mv_swipeleft", "Swipe left" }, { "mv_swiperight", "Swipe right" }, { "mv_dodgeleft", "Dodge left" }, { "mv_dodgeright", "Dodge right" }, { "true_flee", "Run away (on the spot)" },
            { "true_hitleft", "Hit from the left" }, { "true_hitright", "Hit from the right" }, { "true_fall", "Fall" }, { "true_getup", "Get up" } }) do
            sub:addOption(m[2], nil, function() P.toServer("set", { show = m[1] }) end)
        end
    end
    menu:addOption("Kill it now (MP14)", nil, function() P.toServer("set", { kill = true }) end)
    menu:addOption(S.copying and "Stop copying (it stands still)" or "Copy me again", nil, function() P.toServer("set", { copying = not copying }) end)
    for _, d in ipairs({ 0, 0.5, 1.5, 3 }) do
        menu:addOption("Shot delay " .. d .. " s" .. (S.delay == d and " (now)" or ""), nil, function() P.toServer("set", { delay = d }) end)
    end
    menu:addOption("Set it on fire", nil, function() inside(c, function() if findZed() then zed:SetOnFire() end end) end)
    menu:addOption("Put the fire out", nil, function() inside(c, function() if findZed() then zed:StopBurning() end end) end)
    menu:addOption("Remove it", nil, function() P.toServer("remove", {}) end)
end
