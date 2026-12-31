-- FMG Things in the Dark: MIMIC RISK TEST, the takeover, player side. TEST CODE, remove before an upload.
-- The game that runs the body (always the one of a player close to it) decides what it does; every game shows it.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local bodies = {}                -- key -> what the server said, plus: zed, play, pose, way, act ...
P.huskZeds = P.huskZeds or {}

local RUN = 4.9                  -- a player's run, tiles a second
local REACH = 1.2                -- how close it comes
-- shown, lands, next one (ms). Half a second slower than at first, and it waits half a second once it is in reach and after it was hit,
-- or you can't get a blow in (owner, 2026-12-27).
local SWING = { melee = { 900, 350, 2000 }, shot = { 450, 100, 2100 }, shove = { 700, 300, 1800 }, stomp = { 900, 450, 1800 }, bash = { 900, 350, 1100 } }
-- shove: 1.8 s, so that the stomp comes while you are still down (test HCH9)
P.HUSK_REACT = 500
-- At your side it keeps your pace in a fighting stance and swings as it goes. It used to stop and run by turns there, and slid along
-- (owner, 2026-12-27, batch 20). STAY: see P.pace. NATURAL: tiles a second its steps cover as made, measured on vanilla's clips.
-- STRIDE: the same for a swing on the move (make-mimic-probe-anims.js); somebody running gets away from that.
local STAY = { TILES = 1.0, AGAIN = 0.15, RUN = 2.9, WALK = 2.5 }
local NATURAL, STRIDE = { run = 4.57, aim = 1.35 }, 2.2
-- A stomp: how far ahead of it the foot comes down, and how far behind the spot the game gives a lying player their hips are (both measured
-- on vanilla's clips, Bob_AttackFloorStamp and Bob_StumbleBackFall). It stopped a tile short of you (owner, 2026-12-30, test HCH9).
local STAMP, HIPS = 0.39, 0.22
-- Shooting: it takes its stand at NEAR tiles at most (0.7 of the gun's range), and stays there till you are AWAY tiles farther; then it runs BACK tiles nearer
-- than its first stand. With one edge for both it ran and aimed by turns while you backed away, slid along and hardly shot (owner, 2026-12-30, test HCH9).
local GUN = { NEAR = 9, AWAY = 3, BACK = 2 }
local CAN = { door = true, window = true, low = true, tall = true }        -- it follows you into houses and over fences

function P.onHusk(command, args)
    if command == "husk" then
        local b = bodies[args.key] or { play = P.animator(), next = 0, turn = 1 }
        for _, k in ipairs({ "id", "of", "type", "cls", "ammo", "gun", "range", "both", "wx", "wy" }) do b[k] = args[k] end
        bodies[args.key] = b
    elseif command == "huskgone" then
        local b = bodies[args.key]
        if b and b.of and args.why == "killed" then P.huskKilled[b.of] = T.now() end
        bodies[args.key] = nil
    elseif command == "huskpose" then
        local b = bodies[args.key]
        if b then b.pose = args if args.snd then P.shotSound(args.snd, args.x, args.y, args.z) end end
    elseif command == "shoved" then
        -- knocked down the vanilla way (client/DebugUIs/DebugContextMenu.lua)
        local me = getSpecificPlayer(0)
        me:setBumpType("stagger")
        me:setVariable("BumpDone", false)
        me:setVariable("BumpFall", true)
        me:setVariable("BumpFallType", "pushedFront")
    end
end

local function find(key, b)
    if P.alive(b.zed) then return b.zed end
    b.zed = nil
    if not isClient() then b.zed = P.alive(P.huskZeds[key]) and P.huskZeds[key] or nil return b.zed end
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        if list:get(i):getOnlineID() == b.id then b.zed = list:get(i) return b.zed end
    end
    return nil
end

-- For ThingsintheDark-Addon: the taken bodies on their feet, whose they were, and where (no x: not near you). P.huskKilled: when each was killed.
P.huskKilled = P.huskKilled or {}
function P.takenBodies()
    local list = {}
    for key, b in pairs(bodies) do
        local z = find(key, b)
        local at = z and b.pose
        list[#list + 1] = { key = key, of = b.of, x = at and at.x or z and z:getX(), y = at and at.y or z and z:getY(), z = z and z:getZ() }
    end
    return list
end

local function nearest(z)
    local online, best, bestD = isClient() and getOnlinePlayers() or nil, nil, 60
    local function look(p)
        if p == nil or p:isDead() or p:isInvisible() or (p.isGhostMode and p:isGhostMode()) or math.floor(p:getZ()) ~= math.floor(z:getZ()) then return end
        local d = T.dist(p:getX(), p:getY(), z:getX(), z:getY())
        if d < bestD then best, bestD = p, d end
    end
    if online then for i = 0, online:size() - 1 do look(online:get(i)) end else look(getSpecificPlayer(0)) end
    return best, bestD
end

local function send(key, b, now, snd)
    if not isClient() then return end
    local p = b.pose
    local sig = string.format("%.2f %.2f %.2f %.2f %s %.1f", p.x, p.y, p.dx, p.dy, p.k, p.r or 1)
    if snd or (sig ~= b.sig and now - (b.sent or 0) >= 100) then
        b.sig, b.sent = sig, now
        P.toServer("huskpose", { key = key, x = p.x, y = p.y, z = p.z, dx = p.dx, dy = p.dy, k = p.k, r = p.r, snd = snd })
    end
end

-- A blow makes it flinch the way a player does (owner, 2026-12-27, test TB1). Single player: the health the game would take is taken here and
-- its zombie flinch left out. A shove, a blow on the ground and the last blow stay the game's own; in multiplayer all of them do.
local CLASS = { barehand = "one", spear = "two", chainsaw = "two" }
Events.OnWeaponHitCharacter.Add(function(wielder, target, weapon, damage)
    if isClient() or wielder ~= getSpecificPlayer(0) or wielder:isDoShove() or not instanceof(target, "IsoZombie") then return end
    for _, b in pairs(bodies) do
        if b.zed == target and b.pose and not target:isDead() and P.busy(target) == nil and not b.climb then
            local left = target:getHealth() - P.fairDamage(weapon, damage or 0)
            if left <= 0 then target:setHealth(0.01) return end
            target:setHealth(left)
            target:setAvoidDamage(true)
            target:setHitReaction("")
            target:setStaggerBack(false)
            target:setKnockedDown(false)
            local front = (wielder:getX() - b.pose.x) * b.pose.dx + (wielder:getY() - b.pose.y) * b.pose.dy >= 0
            b.turn = 3 - b.turn
            local k = "hurt" .. (front and "" or "back") .. b.turn .. "_" .. (CLASS[b.cls] or b.cls or "one")
            b.act, b.calm, b.reach, b.way = { what = "hurt", k = k, t = T.now(), ms = P.moveMs(k) }, 0, nil, nil
            P.log(string.format("the taken body is hit, %.2f health left", left))
            return
        end
    end
end)

-- Down after its shove. The game's isOnFloor() is true only for the second half of the fall: it is taken back before you begin to get up
-- (BumpedState.exit), so it only shoved again and again (test HCH9, 2026-12-30). Getting up from a chair or a bed doesn't count.
local function down(b, target, now)
    if target:isOnFloor() then return true end
    local s = string.lower(tostring(target:getCurrentActionContextStateName()))
    return (s == "bumped" and target:isBumpFall()) or (s == "getup" and b.shoved ~= nil and now - b.shoved < 6000)
end

-- Where the hips of somebody lying down are: behind them on their back, ahead of them on their front.
local function hips(p)
    local side = p:isFallOnFront() and HIPS or -HIPS
    return p:getX() + p:getForwardDirectionX() * side, p:getY() + p:getForwardDirectionY() * side
end

local function act(b, what, target, now)
    if what == "shove" then b.shoved = now
    elseif what == "stomp" then P.log("the taken body stomps, you are down: " .. tostring(target:getCurrentActionContextStateName())) end
    b.turn = 3 - b.turn
    local moves = (what == "melee" or what == "shove") and b.pace ~= nil and (b.pace.v or 0) >= 1        -- its legs go on under the swing
    local name = what == "stomp" and "stomp" .. b.turn or (moves and "strike" or "attack") .. b.turn .. "_" .. (what == "shove" and "barehand" or b.cls)
    b.act = { what = what, k = name, t = now, who = T.playerKey(target), target = target, moves = moves }
    b.next = now + SWING[what][3]
end

-- At a door, window or fence on its way. Returns true while it is busy with it.
local function getThrough(key, b, cell, x, y, fz, node, now, cls)
    local ax, ay, bx, by = math.floor(x), math.floor(y), math.floor(node.x), math.floor(node.y)
    local kind, thing = P.crossing(cell, ax, ay, bx, by, fz)
    if kind == nil then node.cross = nil return false end
    if kind == "wall" then b.way = nil return false end
    if kind == "low" or kind == "tall" or (kind == "window" and P.windowFree(thing)) then
        P.climbFrom(b, kind, x, y, node, now, "_" .. cls)
        P.log("the taken body climbs: " .. kind)
        return true
    end
    -- shut: the server tries the handle first, then it is broken in
    local at = ax .. "," .. ay .. "," .. bx .. "," .. by
    if b.shut ~= at then
        b.shut, b.bashAt = at, now + 500
        P.toServer("huskcross", { key = key, x = ax, y = ay, x2 = bx, y2 = by, z = fz, try = true })
    elseif now >= b.bashAt then
        b.bashAt, b.turn = now + SWING.bash[3], 3 - b.turn
        b.act = { what = "bash", k = "attack" .. b.turn .. "_" .. (b.gun and "barehand" or b.cls or "barehand"), t = now }
        P.toServer("huskcross", { key = key, x = ax, y = ay, x2 = bx, y2 = by, z = fz })
    end
    return true
end

local function drive(key, b, z, now, ms)
    local cell, x, y, fz = getCell(), z:getX(), z:getY(), math.floor(z:getZ())
    if b.pose and T.dist(b.pose.x, b.pose.y, x, y) < 3 then x, y = b.pose.x, b.pose.y end
    local cls = b.cls == "barehand" and "one" or b.cls or "one"
    local target, far = nearest(z)
    local gx, gy, near = nil, nil, REACH
    if b.wx then gx, gy, near = b.wx + 0.5, b.wy + 0.5, 0.6           -- its weapon first
    elseif target then gx, gy = target:getX(), target:getY() end
    local ux, uy = b.pose and b.pose.dx or z:getForwardDirectionX(), b.pose and b.pose.dy or z:getForwardDirectionY()
    local k, snd, rate = "idle_" .. cls, nil, nil
    if b.climb or now < (b.calm or 0) or (b.act and not b.act.moves) then b.pace = nil end
    if b.climb then
        local cx, cy, cdx, cdy, ck = P.climbNow(b, now)
        x, y, ux, uy, k = cx, cy, cdx, cdy, ck or k
    elseif now < (b.calm or 0) then b.reach = nil           -- just hit, or just on its feet
    elseif b.act then
        local a, times = b.act, SWING[b.act.what] or { b.act.ms }
        if a.target and not a.target:isDead() then
            local len = math.max(0.01, T.dist(a.target:getX(), a.target:getY(), x, y))
            if a.what == "stomp" then        -- it stands over you: it looks at where the foot goes
                local hx, hy = hips(a.target)
                local h = T.dist(hx, hy, x, y)
                if h > 0.1 then ux, uy = (hx - x) / h, (hy - y) / h end
            else ux, uy = (a.target:getX() - x) / len, (a.target:getY() - y) / len end
            if a.moves then
                local step = math.min(STRIDE * ms / 1000, math.max(0, len - 0.7))
                local nx, ny = x + ux * step, y + uy * step
                if P.canStep(cell, x, y, nx, ny, fz, true) then x, y = nx, ny end
                if b.pace then b.pace.px, b.pace.py = a.target:getX(), a.target:getY() end
            end
            if not a.landed and now - a.t >= times[2] then
                a.landed = true
                local hits, why = len < REACH + 0.6 and T.clearLine(cell, math.floor(x), math.floor(y), fz, math.floor(a.target:getX()), math.floor(a.target:getY())), ""
                if a.what == "shot" then
                    hits, why = P.shotHits(cell, x, y, fz, ux, uy, a.target:getX(), a.target:getY(), a.target:getZ(), b.range)
                    hits = hits and ZombRand(100) < 60
                    snd = b.sound
                    if snd then P.shotSound(snd, x, y, fz) end
                end
                if a.what == "stomp" then
                    local hx, hy = hips(a.target)
                    P.log(string.format("its foot comes down %.2f tiles from your hips", T.dist(x + ux * STAMP, y + uy * STAMP, hx, hy)))
                    b.over = now
                end
                if hits or a.what == "shot" then P.toServer("huskhit", { key = key, what = a.what, who = a.who, hit = hits == true }) end
            end
        end
        k = a.k
        if now - a.t >= times[1] then
            b.act = nil
            if a.what == "hurt" then b.calm = now + P.HUSK_REACT end
        end
    elseif gx then
        local d = T.dist(x, y, gx, gy)
        local free = P.freeWay(cell, x, y, gx, gy, fz)
        local gun, armed = b.gun and (b.ammo or 0) > 0, b.type ~= nil and not b.gun
        local edge = gun and math.min(b.range * 0.7, GUN.NEAR) or 0
        if b.stands then edge = math.max(edge, math.min(b.range * 0.9, edge + GUN.AWAY)) elseif b.lostYou then edge = math.max(edge * 0.6, edge - GUN.BACK) end
        local shoots = not b.wx and gun and d <= edge and T.clearLine(cell, math.floor(x), math.floor(y), fz, math.floor(gx), math.floor(gy))
        if b.stands and not shoots then b.lostYou = true elseif shoots then b.lostYou = nil end
        b.stands = shoots or nil
        local close = not b.wx and free and d <= REACH + (b.reach and 0.4 or 0)
        if shoots or close then b.reach = b.reach or now else b.reach = nil end
        local ready = b.reach and now - b.reach >= P.HUSK_REACT and now >= b.next
        if d > 0.01 and free then ux, uy = (gx - x) / d, (gy - y) / d end
        if b.wx and (d <= near or b.stuck and now - b.stuck > 4000) then
            if now - (b.asked or 0) > 1000 then b.asked, b.stuck = now, nil P.toServer("huskpick", { key = key }) end
        elseif shoots then
            ux, uy = (gx - x) / math.max(d, 0.01), (gy - y) / math.max(d, 0.01)
            k = "aim_" .. cls
            if ready then act(b, "shot", target, now) end
        elseif not b.wx and free and not armed and down(b, target, now) then
            -- over you, so that its foot comes down on you
            b.pace, b.way, b.stuck = nil, nil, nil
            local hx, hy = hips(target)
            local h = T.dist(x, y, hx, hy)
            if h > 0.1 then ux, uy = (hx - x) / h, (hy - y) / h end
            local step = math.min(RUN * ms / 1000, h - STAMP)
            local nx, ny = x + ux * step, y + uy * step
            k = "aim_" .. cls
            if step > 0.03 and P.canStep(cell, x, y, nx, ny, fz, true) then
                x, y, k = nx, ny, "run_" .. cls
            elseif now >= b.next and h < REACH then act(b, "stomp", target, now) end
        elseif not b.wx and free and b.over and d < 0.8 and now - b.over < 3500 and not armed
            and P.canStep(cell, x, y, x - ux * 0.1, y - uy * 0.1, fz, true) then
            -- you are up again: a step back from you before the next shove
            local step = math.min(STAY.WALK * ms / 1000, 0.8 - d + 0.01)
            b.pace, x, y, k = nil, x - ux * step, y - uy * step, "aim_" .. cls
        elseif not b.wx and free then
            b.over = nil
            b.pace, b.way, b.stuck = b.pace or {}, nil, nil
            local v = P.pace(b.pace, gx, gy, ux, uy, d, RUN, ms, STAY)
            if v > 0 then
                local step = math.min(v * ms / 1000, math.max(0, d - 0.7))
                local gait = b.pace.run and "run" or "aim"
                x, y, k, rate = x + ux * step, y + uy * step, (gait == "run" and "run_" or "aimfwd_") .. cls, v / NATURAL[gait]
            elseif d <= 3 then k = "aim_" .. cls end
            if close and ready then act(b, armed and "melee" or down(b, target, now) and "stomp" or "shove", target, now) end
        else
            b.pace = nil
            local step, nx, ny, wx, wy = RUN * ms / 1000, nil, nil, nil, nil
            if free then
                local go = math.min(step, math.max(0, d - near + 0.05))
                nx, ny, wx, wy, b.way = x + ux * go, y + uy * go, ux, uy, nil
            else
                -- no way at all takes the longest to find out, so that is asked less often
                P.seek(b, cell, x, y, gx, gy, fz, CAN, now)
                local node
                if b.way then nx, ny, wx, wy, node = P.follow(cell, b.way, x, y, fz, step)
                else nx, ny, wx, wy = P.meanwhile(cell, x, y, ux, uy, fz, step) end
                if node then
                    ux, uy = math.floor(node.x) - math.floor(x), math.floor(node.y) - math.floor(y)
                    if getThrough(key, b, cell, x, y, fz, node, now, cls) then b.at, b.stuck = now, nil end
                end
            end
            if nx then x, y, ux, uy, k = nx, ny, wx, wy, "run_" .. cls b.stuck = nil else b.stuck = b.stuck or now end
        end
    end
    -- it laughs when it comes for you, and again now and then
    if target and snd == nil and P.VOICE_ON and now >= (b.laughAt or 0) then
        b.laughAt, snd = now + 15000 + ZombRand(10) * 1000, "FMGTitDMimicProbe_KnockLaugh"
        P.shotSound(snd, x, y, fz)
    end
    b.pose = { x = x, y = y, z = z:getZ(), dx = ux, dy = uy, k = k, r = rate }
    send(key, b, now, snd)
end

local function show(b, z, now)
    if b.held ~= (b.type or "") then
        b.held = b.type or ""
        local item = b.type and instanceItem(b.type) or nil
        P.guardFishing()
        z:setPrimaryHandItem(item)
        z:setSecondaryHandItem(b.both and item or nil)
        z:resetModelNextFrame()
        b.sound = item and b.gun and item:getSwingSound() or nil
    end
    z:setVariable("fmgTitDMimicProbe", true)
    b.play(z, b.pose and b.pose.k or "idle_one", now, nil, b.pose and b.pose.r)
end

local lastMs, failed = 0, nil
local function tick()
    local now = T.now()
    local ms = math.min(200, now - lastMs)
    lastMs = now
    for key, b in pairs(bodies) do
        local z = find(key, b)
        if z then
            z:setUseless(true)
            if z:getTarget() ~= nil then z:setTarget(nil) end
            z:getEmitter():stopAll()                 -- no zombie voice (owner, 2026-12-27)
            z:setDoDeathSound(false)
            local busy = P.busy(z)
            if busy ~= b.busy then P.log("the taken body: " .. (busy or "on its feet")) b.busy = busy end
            if busy then P.voice("husk_busy", z:getX(), z:getY(), z:getZ(), now, false, key) end
            if busy then b.pose, b.act, b.way, b.climb, b.calm = nil, nil, nil, nil, now + P.HUSK_REACT              -- getting up, hit or falling: the game's own moves
            else
                local mine = not isClient() or not z:isRemoteZombie()
                if mine then drive(key, b, z, now, ms) end
                show(b, z, now)
                P.voice(b.pose and b.pose.k or "idle_one", z:getX(), z:getY(), z:getZ(), now, false, key)
                local p = b.pose
                if p then
                    if p.dx ~= 0 or p.dy ~= 0 then z:setTargetAndCurrentDirection(p.dx, p.dy) end
                    if mine then z:setX(p.x) z:setY(p.y) z:setNextX(p.x) z:setNextY(p.y) end
                end
            end
        end
    end
end

Events.OnTick.Add(function()
    local ok, err = pcall(tick)
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

-- as for the copy: it goes where we put it, and the game must not start a zombie lunge over a fence
Events.OnZombieUpdate.Add(function(z)
    for _, b in pairs(bodies) do
        if b.zed == z and b.pose and not z:isDead() and (not isClient() or not z:isRemoteZombie()) then z:setCollidable(false) end
    end
end)

function P.menuHusk(menu)
    local me = getSpecificPlayer(0)
    local function lay(armed)
        P.toServer("husktest", { armed = armed, x = me:getX() + me:getForwardDirectionX() * 14, y = me:getY() + me:getForwardDirectionY() * 14 })
    end
    menu:addOption("Taken body 14 tiles ahead, my weapon beside it", true, lay)
    menu:addOption("Taken body 14 tiles ahead, no weapon", false, lay)
end
