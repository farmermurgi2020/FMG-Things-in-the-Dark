-- FMG Things in the Dark: MIMIC RISK TEST, the takeover, player side. TEST CODE, remove before an upload.
-- The game that runs the body (always the one of a player close to it) decides what it does; every game shows it.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local bodies = {}                -- key -> what the server said, plus: zed, play, pose, way, act ...
P.huskZeds = P.huskZeds or {}

local RUN = 4.9                  -- a player's run, tiles a second
local REACH = 1.2                -- how close it comes
local SWING = { melee = { 900, 350, 1500 }, shot = { 450, 100, 1600 }, shove = { 700, 300, 2500 }, stomp = { 900, 450, 1300 } }   -- shown, lands, next one (ms)

function P.onHusk(command, args)
    if command == "husk" then
        local b = bodies[args.key] or { play = P.animator(), next = 0, turn = 1 }
        for _, k in ipairs({ "id", "type", "cls", "ammo", "gun", "range", "both", "wx", "wy" }) do b[k] = args[k] end
        bodies[args.key] = b
    elseif command == "huskgone" then bodies[args.key] = nil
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
    local sig = string.format("%.2f %.2f %.2f %.2f %s", p.x, p.y, p.dx, p.dy, p.k)
    if snd or (sig ~= b.sig and now - (b.sent or 0) >= 100) then
        b.sig, b.sent = sig, now
        P.toServer("huskpose", { key = key, x = p.x, y = p.y, z = p.z, dx = p.dx, dy = p.dy, k = p.k, snd = snd })
    end
end

local function act(b, what, target, now)
    b.turn = 3 - b.turn
    local name = what == "stomp" and "stomp" .. b.turn or "attack" .. b.turn .. "_" .. (what == "shove" and "barehand" or b.cls)
    b.act = { what = what, k = name, t = now, who = T.playerKey(target), target = target }
    b.next = now + SWING[what][3]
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
    local k, snd = "idle_" .. cls, nil
    if b.act then
        local a, times = b.act, SWING[b.act.what]
        if a.target and not a.target:isDead() then
            local len = math.max(0.01, T.dist(a.target:getX(), a.target:getY(), x, y))
            ux, uy = (a.target:getX() - x) / len, (a.target:getY() - y) / len
            if not a.landed and now - a.t >= times[2] then
                a.landed = true
                local hits, why = len < REACH + 0.6 and T.clearLine(cell, math.floor(x), math.floor(y), fz, math.floor(a.target:getX()), math.floor(a.target:getY())), ""
                if a.what == "shot" then
                    hits, why = P.shotHits(cell, x, y, fz, ux, uy, a.target:getX(), a.target:getY(), a.target:getZ(), b.range)
                    hits = hits and ZombRand(100) < 60
                    snd = b.sound
                    if snd then P.shotSound(snd, x, y, fz) end
                end
                if hits or a.what == "shot" then P.toServer("huskhit", { key = key, what = a.what, who = a.who, hit = hits == true }) end
            end
        end
        k = a.k
        if now - a.t >= times[1] then b.act = nil end
    elseif gx then
        local d = T.dist(x, y, gx, gy)
        local free = P.freeWay(cell, x, y, gx, gy, fz)
        local gun = b.gun and (b.ammo or 0) > 0
        if d > 0.01 and free then ux, uy = (gx - x) / d, (gy - y) / d end
        if b.wx and (d <= near or b.stuck and now - b.stuck > 4000) then
            if now - (b.asked or 0) > 1000 then b.asked, b.stuck = now, nil P.toServer("huskpick", { key = key }) end
        elseif not b.wx and gun and d <= math.min(b.range * 0.7, 9) and T.clearLine(cell, math.floor(x), math.floor(y), fz, math.floor(gx), math.floor(gy)) then
            ux, uy = (gx - x) / math.max(d, 0.01), (gy - y) / math.max(d, 0.01)
            k = "aim_" .. cls
            if now >= b.next then act(b, "shot", target, now) end
        elseif not b.wx and d <= REACH and free then
            local armed = b.type ~= nil and not b.gun
            if now >= b.next then act(b, armed and "melee" or target:isOnFloor() and "stomp" or "shove", target, now) end
        else
            local step, nx, ny, wx, wy = RUN * ms / 1000, nil, nil, nil, nil
            if free then
                local go = math.min(step, math.max(0, d - near + 0.05))
                nx, ny, wx, wy, b.way = x + ux * go, y + uy * go, ux, uy, nil
            else
                if b.way == nil or now - b.planned > 700 then b.way, b.planned = P.route(cell, x, y, gx, gy, fz), now end
                nx, ny, wx, wy = P.follow(cell, b.way, x, y, fz, step)
            end
            if nx then x, y, ux, uy, k = nx, ny, wx, wy, "run_" .. cls b.stuck = nil else b.stuck = b.stuck or now end
        end
    end
    b.pose = { x = x, y = y, z = z:getZ(), dx = ux, dy = uy, k = k }
    send(key, b, now, snd)
end

local function show(b, z, now)
    if b.held ~= (b.type or "") then
        b.held = b.type or ""
        local item = b.type and instanceItem(b.type) or nil
        z:setPrimaryHandItem(item)
        z:setSecondaryHandItem(b.both and item or nil)
        z:resetModelNextFrame()
        b.sound = item and b.gun and item:getSwingSound() or nil
    end
    z:setVariable("fmgTitDMimicProbe", true)
    b.play(z, b.pose and b.pose.k or "idle_one", now)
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
            local busy = P.busy(z)
            if busy ~= b.busy then P.log("the taken body: " .. (busy or "on its feet")) b.busy = busy end
            if busy then b.pose, b.act, b.way = nil, nil, nil              -- getting up, hit or falling: the game's own moves
            else
                local mine = not isClient() or not z:isRemoteZombie()
                if mine then drive(key, b, z, now, ms) end
                show(b, z, now)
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
