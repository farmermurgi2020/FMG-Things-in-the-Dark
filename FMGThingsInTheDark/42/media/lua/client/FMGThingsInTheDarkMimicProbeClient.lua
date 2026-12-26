-- FMG Things in the Dark: MIMIC RISK TEST, player side. TEST CODE, see the shared file.
-- The victim's game works out the copying (it knows the victim's moves first) and sends it on; every game dresses the
-- zombie and plays its moves; the game that runs the zombie also puts it in its place.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local S = nil                    -- last state from the server
local zed, look = nil, nil       -- this game's zombie, and the look it wears
local anchor = nil               -- the mirror: { px, py, mx, my, nx, ny }
local shots, attackUntil, attackKey, attackTurn, attackFrom, attackMoves = {}, 0, nil, 1, 0, false
local pose, lastPoseMs, lastPoseSig = nil, 0, ""
local climb, lastBusy, dressedMs, redress = nil, nil, 0, 0
local lastLookMs, fireLoss, lastFireMs, ownerNote = 0, 0, 0, nil
local holds, lastTickMs, trueKey = "", 0, nil    -- holds: what the player's action put in its hands
local lostSince = nil            -- since when this game can't find the zombie it was told about
local pin = nil                  -- my own struggle: { step, t, meter, key, right }
local pinned = nil               -- the player this game shows lying down
local dying = nil                -- its zombie while the server lets it die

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
    zed, look, anchor, pose, shots, attackUntil, fireLoss, ownerNote = nil, nil, nil, nil, {}, 0, 0, nil
    climb, lastBusy, dressedMs, redress = nil, nil, 0, 0
    holds, trueKey = "", nil
    P.endPin()
end

-- Lying down and getting up: a variable on the player, set by every game that shows them.
local function showPinned(player, anim)
    if pinned and (pinned ~= player or anim == nil) then
        pinned:clearVariable("fmgTitDPinned")
        pinned:clearVariable("fmgTitDPinAnim")
        pinned = nil
    end
    if player and anim then
        pinned = player
        player:setVariable("fmgTitDPinned", true)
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
    if P.alive(zed) and P.isMimic(zed) then return zed end
    forget()
    if not isClient() then zed = P.alive(P.zed) and P.zed or nil return zed end
    if P.id == nil or P.id < 0 then return nil end
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        if list:get(i):getOnlineID() == P.id then zed = list:get(i) return zed end
    end
    return nil
end

function P.onClient(command, args)
    if command == "state" then
        if S == nil or P.id ~= args.id then
            forget()
            lostSince = nil      -- or the wait for the last, dead one counts against the new one (test MP14)
        end
        if S and S.form ~= args.form then pose, anchor, climb, shots, look, redress = nil, nil, nil, {}, nil, 0 end
        if S and S.mode == "pin" and args.mode ~= "pin" and pin and pin.step ~= "up" then P.endPin() end
        S = args
        P.id = args.id
        if S.dying then
            dying = findZed()
            P.endPin()
        end
    elseif command == "gone" then
        S = nil
        P.id = nil
        lostSince = nil
        forget()
    elseif command == "knock" then
        P.knock(args)
    elseif command == "xp" then
        P.xpOn = args.on == true
        if args.t then getSpecificPlayer(0):Say(args.t) end
    elseif command == "note" then
        P.log(args.t)
        local z = findZed()
        if z then z:addLineChatElement(args.t, 1, args.bad and 0.3 or 0.9, args.bad and 0.3 or 0.5) end
    elseif command == "pose" then
        pose = args
        if args.snd and type(args.snd) == "string" then P.shotSound(args.snd, args.x, args.y, args.z) end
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

-- Copying (victim's game only) ----------------------------------------------------------------------
local function setAnchor(me)
    local x, y = spot()
    local dx, dy = x - me:getX(), y - me:getY()
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.1 then dx, dy, len = 1, 0, 1 end
    anchor = { px = me:getX(), py = me:getY(), mx = x, my = y, nx = dx / len, ny = dy / len }
end

local function moveName(me, moving, mx, my, fx, fy)
    if me:isAiming() then return moving and "aim" .. P.strafe(mx, my, fx, fy) or "aim" end
    if not moving then return me:isSneaking() and "sneak" or "idle" end
    if me:isSprinting() then return "sprint" end
    if me:isRunning() then return "run" end
    return me:isSneaking() and "sneakwalk" or "walk"
end

-- On the move its legs keep walking under the swing or shot (test MP17: it slid along on still legs).
local function fireShot(s, me, fx, fy, moving, sx, sy)
    attackTurn = 3 - attackTurn
    attackMoves = moving and s.class ~= "barehand" and s.class ~= "knife"
    attackKey = "attack" .. (attackMoves and P.strafe(sx, sy, fx, fy) or "") .. attackTurn .. "_" .. s.class
    attackFrom = T.now()
    attackUntil = T.now() + (s.ranged and 450 or 900)
    local x, y = spot()
    if s.sound then P.shotSound(s.sound, x, y, zed:getZ()) end
    if not s.ranged then return end
    local hit, why = P.shotHits(getCell(), x, y, zed:getZ(), fx, fy, me:getX(), me:getY(), me:getZ(), s.range)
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

-- Which animation it plays this frame, and how far along it is (tests MP17, MP8). The steps run on one clock through walking, shots
-- and swings; an action keeps its place when the player stops or starts walking. Every game does this for the zombie it sees.
local legs, stride, clockAt, showing, strike, strikeShows, hands = 0, nil, 0, nil, nil, nil, nil
local function part(v) return v - math.floor(v) end
function P.animate(key, now)
    local c, slots = (T.MimicProbeClips or {})[key], T.MimicProbeSlots or 6
    local ms, before = math.max(0, math.min(500, now - clockAt)), legs
    clockAt = now
    if stride then legs = part(legs + ms / stride) end
    if c == nil or c.kind ~= "attack" then strike = nil end
    if c == nil then
        stride, showing = nil, key
    elseif c.kind == "walk" then
        stride, showing = c.ms, key
    elseif c.kind == "attack" then
        if strike ~= key then
            -- begins at the next of the places in the stride it was made for (at most a ninth of a second on), so no foot jumps
            local slot = math.floor(legs * slots)
            if stride == nil or slot ~= math.floor(before * slots) then
                strike, strikeShows, showing, legs = key, key .. "_" .. slot, key .. "_" .. slot, slot / slots
                stride = c.ms
            end
        else showing = strikeShows end
    else
        if hands == nil or hands.of ~= c.of or now - hands.seen > 400 then
            hands = { of = c.of, f = 0 }
            -- begun while walking: skip as far as its own steps need to be where the feet are now, unless that is much of it
            local skip = c.steps and stride and legs / c.steps or 0
            if c.loop or skip <= 0.25 then hands.f = part(skip) end
        else
            hands.f = hands.f + ms / c.ms
            if c.loop then hands.f = part(hands.f) else hands.f = math.min(1, hands.f) end
        end
        hands.seen, showing = now, key
        zed:setVariable("fmgTitDMimicHands", hands.f)
        if c.steps then legs, stride = part(hands.f * c.steps), c.ms / c.steps else stride = nil end
    end
    zed:setVariable("fmgTitDMimicLegs", legs)
    zed:setVariable("fmgTitDMimicAnim", showing or key)
end

local function sendPose(now, snd)
    if not isClient() then return end
    local sig = string.format("%.2f %.2f %.2f %.2f %s %s", pose.x, pose.y, pose.dx, pose.dy, pose.k, tostring(pose.v) .. tostring(pose.ha) .. tostring(pose.hb))
    if snd or (sig ~= lastPoseSig and now - lastPoseMs >= 100) then
        lastPoseSig, lastPoseMs = sig, now
        P.toServer("pose", { x = pose.x, y = pose.y, z = pose.z, dx = pose.dx, dy = pose.dy, k = pose.k, ha = pose.ha, hb = pose.hb, v = pose.v, snd = snd })
    end
end

local function copyVictim(now)
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() then return end
    local cell = getCell()
    if math.floor(me:getZ()) ~= math.floor(zed:getZ()) or me:getVehicle() ~= nil then anchor = nil return end
    if climb ~= nil then
        anchor = nil
        pose = climbing(now)
        if pose then return sendPose(now) end
    end
    if P.busy(zed) then anchor, pose = nil, nil return end
    if anchor == nil then setAnchor(me) end
    -- where it should be: your steps since the mirror was set, turned round
    local rx, ry = P.reflect(me:getX() - anchor.px, me:getY() - anchor.py, anchor.nx, anchor.ny)
    local tx, ty = anchor.mx + rx, anchor.my + ry
    local x, y = spot()
    local sx, sy = tx - x, ty - y
    local step = math.sqrt(sx * sx + sy * sy)
    local moving = me:isPlayerMoving() or step > 0.003      -- you also move while you climb
    if step > 0.0005 then
        local tooClose = T.dist(tx, ty, me:getX(), me:getY()) < P.KEEP_OFF and T.dist(tx, ty, me:getX(), me:getY()) < T.dist(x, y, me:getX(), me:getY())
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
    local snd = nil
    while shots[1] and now >= shots[1].due do
        local s = table.remove(shots, 1)
        fireShot(s, me, fx, fy, moving, sx, sy)
        snd = s.sound
    end
    -- a swing begun standing still ends when you start to walk, one begun walking when you stop
    if now < attackUntil and moving ~= attackMoves and now - attackFrom > 150 then attackUntil = 0 end
    local class = P.weaponClass(me:getVariableString("Weapon"))
    local key = now < attackUntil and attackKey or moveName(me, moving, sx, sy, fx, fy) .. "_" .. class
    local act = now >= attackUntil and P.actionOf(me) or nil
    local actKey = act and act.k
    if act and moving then       -- on walking legs, where there is such an animation (test MP8)
        actKey = act.k .. "_" .. (P.strafe(sx, sy, fx, fy) == "back" and "back" or "fwd")
        if not P.walks(actKey) then actKey = act.k .. "_fwd" end
        if not P.walks(actKey) then actKey = nil end
    end
    if actKey then key = actKey end
    if key ~= trueKey and (actKey or string.sub(trueKey or "", 1, 4) == "act_") then P.log("copies: " .. key) end
    trueKey = key
    local held = P.heldNow(me)       -- also while walking: a burger stays in hand
    pose = { x = tx, y = ty, z = zed:getZ(), dx = fx, dy = fy, k = key, ha = held and held.a, hb = held and held.b }
    sendPose(now, snd)
end

-- The true form (victim's game only) ---------------------------------------------------------------
-- Stands, or comes at you walking or running, straight and no farther than a wall. Tiles a second.
local SPEED = { walk = 0.8, run = 3.5 }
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

local LEAP_MS, UP_MS, PUSH_MS = 450, 2100, 700
local function struggling(now, ms, me)
    local fx, fy = pin.fx, pin.fy
    local mx, my, dx, dy = P.pinSpot(pin.px, pin.py, fx, fy)
    if pin.step == "leap" then
        local f = math.min(1, (now - pin.t) / LEAP_MS)
        if f >= 1 then
            pin.step, pin.t, pin.meter, pin.key, pin.right = "choke", now, P.PIN_START, ZombRand(3) + 1, 0
            pressed()
            P.log("pinned you, the struggle starts")
        end
        return { x = pin.x + (mx - pin.x) * f, y = pin.y + (my - pin.y) * f, z = zed:getZ(), dx = dx, dy = dy, k = "true_lunge", v = f > 0.6 and "pin_down" or nil }
    end
    if T.dist(me:getX(), me:getY(), pin.px, pin.py) > 0.05 then me:setX(pin.px) me:setY(pin.py) end      -- the two push each other
    if pin.step == "choke" then
        local right, wrong = 0, 0
        for _, k in ipairs(pressed()) do
            pin.tapAt = now
            if k == pin.key then
                right, pin.right = right + 1, pin.right + 1
                if pin.right % 5 == 0 then pin.key, pin.keyAt = pin.key % 3 + 1, now end
            elseif now - (pin.keyAt or 0) > P.PIN_GRACE_MS then wrong = wrong + 1 end
        end
        pin.meter = P.struggle(pin.meter, ms, right, wrong)
        if pin.meter > 0 and pin.meter < 100 and now - pin.t < P.PIN_MAX_MS then
            return { x = mx, y = my, z = zed:getZ(), dx = dx, dy = dy, k = "true_choke", v = "pin_down" }
        end
        pin.won = pin.meter >= 100
        P.log(string.format("struggle %s after %.1f s, %d right keys", pin.won and "WON" or "LOST", (now - pin.t) / 1000, pin.right))
        me:Say(pin.won and "Won: you push it off." or "Lost: here you would die.")
        pin.step, pin.t = "up", now
        -- pushed back two tiles, as far as there is room
        pin.bx, pin.by, pin.sx, pin.sy = mx, my, mx, my
        for i = 1, 8 do
            local nx, ny = pin.bx + fx * 0.25, pin.by + fy * 0.25
            if not P.canStep(getCell(), pin.bx, pin.by, nx, ny, math.floor(zed:getZ())) then break end
            pin.bx, pin.by = nx, ny
        end
        P.toServer("pinover", {})
    end
    if now - pin.t >= UP_MS then
        local p = { x = pin.bx, y = pin.by, z = zed:getZ(), dx = dx, dy = dy, k = "true_idle" }
        P.endPin()
        return p
    end
    -- thrown back, fast first and then slowing down, not there at once (test MP9)
    local left = 1 - math.min(1, (now - pin.t) / PUSH_MS)
    local f = 1 - left * left
    return { x = pin.sx + (pin.bx - pin.sx) * f, y = pin.sy + (pin.by - pin.sy) * f, z = zed:getZ(), dx = dx, dy = dy, k = "true_idle", v = "pin_up" }
end

local function trueForm(now, ms)
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() or P.busy(zed) then return P.endPin() end
    if pin then
        pose = struggling(now, ms, me)
        return sendPose(now)
    end
    local x, y = spot()
    local dx, dy = me:getX() - x, me:getY() - y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then dx, dy, len = 1, 0, 1 end
    local ux, uy = dx / len, dy / len
    local sameFloor = math.floor(me:getZ()) == math.floor(zed:getZ())
    if S.mode == "pin" and sameFloor and len <= 2.2 and me:getVehicle() == nil
        and T.clearLine(getCell(), math.floor(x), math.floor(y), math.floor(zed:getZ()), math.floor(me:getX()), math.floor(me:getY())) then
        -- it takes you from the front: you end up facing where it came from
        pin = { step = "leap", t = now, x = x, y = y, px = me:getX(), py = me:getY(), fx = -ux, fy = -uy,
            menuWas = ISWorldObjectContextMenu.disableWorldMenu }
        ISWorldObjectContextMenu.disableWorldMenu = true      -- a right click is a key now, not the menu
        me:setBlockMovement(true)
        me:setBannedAttacking(true)
        me:setTargetAndCurrentDirection(-ux, -uy)
        P.log("leaps at you")
        return
    end
    local speed = SPEED[S.mode == "pin" and "run" or S.mode]
    local k = "true_idle"
    if speed and sameFloor and len > 1.6 then
        local step = math.min(speed * ms / 1000, len - 1.5)
        if P.canStep(getCell(), x, y, x + ux * step, y + uy * step, math.floor(zed:getZ())) then
            x, y = x + ux * step, y + uy * step
            k = speed > 2 and "true_run" or "true_walk"
        end
    end
    pose = { x = x, y = y, z = zed:getZ(), dx = ux, dy = uy, k = k }
    sendPose(now)
end

-- For the screen (FMGThingsInTheDarkMimicProbeStruggle.lua).
function P.pinState() return pin end

-- Its body: the server says it is dead. The game's own fall would pull the long body out of shape, so its body is made at
-- once from the pose it has (the way Cry of Fear Monsters does it).
Events.OnZombieUpdate.Add(function(z)
    -- A copy goes where we put it, so the game's own collision has nothing to say, and it is what starts the zombie lunge over low
    -- fences. The game switches it on again every frame just before this event, so it goes off here (tests MP17, MP18).
    if z == zed and S ~= nil and S.form == "copy" and pose ~= nil and not S.dying and (not isClient() or not z:isRemoteZombie()) then
        z:setCollidable(false)
    end
    if dying == nil or z ~= dying then return end
    if not z:isDead() then return end
    dying = nil
    if z:isOnDeathDone() then return end
    z:setRagdollFall(true)
    z:setDoDeathSound(false)
    z:die()
    P.log("became a body")
end)

-- Your attacks, to be copied after the delay.
Events.OnWeaponSwingHitPoint.Add(function(who, weapon)
    if S == nil or not S.copying or S.form ~= "copy" or zed == nil or who ~= getSpecificPlayer(0) or not iAmVictim() then return end
    local now = T.now()
    local var = who:getVariableString("Weapon")
    local ranged = weapon ~= nil and weapon:isRanged() and not who:isDoShove()
    local class = P.weaponClass(var)
    if who:isDoShove() or var == "barehand" or var == "" or var == nil then class = "barehand" elseif var == "knife" then class = "knife" end
    local sound = weapon and not who:isDoShove() and weapon:getSwingSound() or nil
    if sound == "" then sound = nil end
    shots[#shots + 1] = { at = now, due = now + S.delay * 1000, ranged = ranged, class = class, sound = sound, range = ranged and weapon:getMaxRange(who) or 0 }
end)

-- Hits on it: this player's own only; the shared part has already refused the damage.
function P.onHit(wielder, target, weapon, damage)
    local me = getSpecificPlayer(0)
    if me == nil or wielder ~= me then return end
    if me:isDoShove() and not me:isAimAtFloor() then return end
    local dmg, limb = P.fairDamage(weapon, damage or 0)
    P.toServer("hit", { d = T.dist(me:getX(), me:getY(), target:getX(), target:getY()), dmg = dmg, limb = limb,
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
    P.toServer("hit", { w = "fire", d = T.dist(victim:getX(), victim:getY(), zed:getX(), zed:getY()), dmg = fireLoss,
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
            P.log("the Mimic (id " .. tostring(P.id) .. ") never arrived here, asking again")
            P.toServer("noshow", { id = P.id })
        end
        return
    end
    lostSince = nil
    P.hold(zed)
    local victim = victimPlayer()
    if S.form == "true" then
        if look ~= "true" or not P.isTrue(zed) then
            if look == "true" then P.log("lost its body, putting it back") else P.log("takes its true form") end
            look = "true"
            P.dressTrue(zed)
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
        zed:setVariable("fmgTitDMimicProbe", true)
        zed:setVariable("fmgTitDMimicAnim", "true_death")
        return
    end
    watchFire(now, victim)
    if iAmVictim() then
        if S.form == "true" then trueForm(now, ms)
        elseif S.copying then copyVictim(now) else anchor, shots, pose, climb = nil, {}, nil, nil end
    end
    zed:setVariable("fmgTitDMimicProbe", true)
    local busy = P.busy(zed)
    if busy ~= lastBusy then
        lastBusy = busy
        P.log("the game's own move: " .. (busy or "over"))
    end
    if busy then return end
    showPinned(victim, pose and pose.v or nil)
    local want = pose and pose.ha and pose.ha .. "|" .. (pose.hb or "") or ""
    if S.form == "copy" and victim and want ~= holds then
        holds = want
        P.hands(zed, victim, want ~= "" and { a = pose.ha, b = pose.hb } or nil)
        zed:resetModelNextFrame()
        P.log("in its hands: " .. (want == "" and "your own items" or want))
    end
    if pose == nil then
        P.animate(S.form == "true" and "true_idle" or "idle_" .. P.weaponClass(victim and victim:getVariableString("Weapon")), now)
        return
    end
    P.animate(pose.k, now)
    if pose.dx ~= 0 or pose.dy ~= 0 then zed:setTargetAndCurrentDirection(pose.dx, pose.dy) end
    if mine then
        zed:setX(pose.x) zed:setY(pose.y)
        zed:setNextX(pose.x) zed:setNextY(pose.y)
    end
end

Events.OnGameStart.Add(P.watchHands)
local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(tick)
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

-- Right-click menu ----------------------------------------------------------------------------------
local function spawnAhead(tiles, form)
    local me = getSpecificPlayer(0)
    P.toServer("spawn", { form = form, x = me:getX() + me:getForwardDirectionX() * tiles, y = me:getY() + me:getForwardDirectionY() * tiles })
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldObjects, test)
    if test or (isClient() and getAccessLevel() ~= "admin") then return end
    local option = context:addOption("Mimic test", nil, nil)
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(option, menu)
    menu:addOption("Copy of me, 8 tiles ahead", 8, spawnAhead)
    menu:addOption("Copy of me, 15 tiles ahead", 15, spawnAhead)
    menu:addOption("True form, 8 tiles ahead (MP6)", 8, spawnAhead, "true")
    P.menu2(menu)
    if S == nil or S.dying then return end
    if S.form == "copy" then menu:addOption("Change into its true form (MP7)", nil, function() P.toServer("set", { form = "true" }) end)
    else
        menu:addOption("Change back into me (MP7)", nil, function() P.toServer("set", { form = "copy" }) end)
        for _, m in ipairs({ { "stand", "True form: stand still" }, { "walk", "True form: walk at me" }, { "run", "True form: run at me" } }) do
            menu:addOption(m[2] .. (S.mode == m[1] and " (now)" or ""), nil, function() P.toServer("set", { mode = m[1] }) end)
        end
    end
    menu:addOption("Leap at me and choke me (MP9)", nil, function() P.toServer("set", { mode = "pin" }) end)
    menu:addOption("Kill it now (MP14)", nil, function() P.toServer("set", { kill = true }) end)
    menu:addOption(S.copying and "Stop copying (it stands still)" or "Copy me again", nil, function() P.toServer("set", { copying = not S.copying }) end)
    for _, d in ipairs({ 0, 0.5, 1.5, 3 }) do
        menu:addOption("Shot delay " .. d .. " s" .. (S.delay == d and " (now)" or ""), nil, function() P.toServer("set", { delay = d }) end)
    end
    menu:addOption("Set it on fire", nil, function() if findZed() then zed:SetOnFire() end end)
    menu:addOption("Put the fire out", nil, function() if findZed() then zed:StopBurning() end end)
    menu:addOption("Remove it", nil, function() P.toServer("remove", {}) end)
end)
