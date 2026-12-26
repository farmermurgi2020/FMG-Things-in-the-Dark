-- FMG Things in the Dark: MIMIC RISK TEST, player side. TEST CODE, see the shared file.
-- The victim's game works out the copying (it knows the victim's moves first) and sends it on; every game dresses the
-- zombie and plays its moves; the game that runs the zombie also puts it in its place.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local S = nil                    -- last state from the server
local zed, look = nil, nil       -- this game's zombie, and the look it wears
local anchor = nil               -- the mirror: { px, py, mx, my, nx, ny }
local shots, attackUntil, attackKey, attackTurn = {}, 0, nil, 1
local pose, lastPoseMs, lastPoseSig = nil, 0, ""
local lastLookMs, fireLoss, lastFireMs, ownerNote = 0, 0, 0, nil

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
        if S == nil or P.id ~= args.id then forget() end
        S = args
        P.id = args.id
    elseif command == "gone" then
        S = nil
        P.id = nil
        forget()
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

local function fireShot(s, me, fx, fy)
    attackTurn = 3 - attackTurn
    attackKey = "attack" .. attackTurn .. "_" .. s.class
    attackUntil = T.now() + (s.ranged and 450 or 900)
    local x, y = spot()
    if s.sound then P.shotSound(s.sound, x, y, zed:getZ()) end
    if not s.ranged then return end
    local hit, why = P.shotHits(getCell(), x, y, zed:getZ(), fx, fy, me:getX(), me:getY(), me:getZ(), s.range)
    P.log(string.format("its shot, %d ms after yours: %s, %s", T.now() - s.at, hit and "HIT" or "missed", why))
    if hit then P.toServer("shot", { hit = true, why = why })
    else zed:addLineChatElement("missed: " .. why, 0.7, 0.7, 0.7) end
end

local function copyVictim(now)
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() then return end
    local cell = getCell()
    if math.floor(me:getZ()) ~= math.floor(zed:getZ()) or me:getVehicle() ~= nil then anchor = nil return end
    if anchor == nil then setAnchor(me) end
    -- where it should be: your steps since the mirror was set, turned round
    local rx, ry = P.reflect(me:getX() - anchor.px, me:getY() - anchor.py, anchor.nx, anchor.ny)
    local tx, ty = anchor.mx + rx, anchor.my + ry
    local x, y = spot()
    local sx, sy = tx - x, ty - y
    local step = math.sqrt(sx * sx + sy * sy)
    local moving = me:isPlayerMoving()
    if step > 0.0005 then
        local tooClose = T.dist(tx, ty, me:getX(), me:getY()) < P.KEEP_OFF and T.dist(tx, ty, me:getX(), me:getY()) < T.dist(x, y, me:getX(), me:getY())
        if step > 0.9 or tooClose or not P.canStep(cell, x, y, tx, ty, math.floor(zed:getZ())) then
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
        fireShot(s, me, fx, fy)
        snd = s.sound
    end
    local class = P.weaponClass(me:getVariableString("Weapon"))
    local key = now < attackUntil and attackKey or moveName(me, moving, sx, sy, fx, fy) .. "_" .. class
    pose = { x = tx, y = ty, z = zed:getZ(), dx = fx, dy = fy, k = key }
    if isClient() then
        local sig = string.format("%.2f %.2f %.2f %.2f %s", tx, ty, fx, fy, key)
        if snd or (sig ~= lastPoseSig and now - lastPoseMs >= 100) then
            lastPoseSig, lastPoseMs = sig, now
            P.toServer("pose", { x = tx, y = ty, z = zed:getZ(), dx = fx, dy = fy, k = key, snd = snd })
        end
    end
end

-- Your attacks, to be copied after the delay.
Events.OnWeaponSwingHitPoint.Add(function(who, weapon)
    if S == nil or not S.copying or zed == nil or who ~= getSpecificPlayer(0) or not iAmVictim() then return end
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
    P.toServer("hit", { d = T.dist(me:getX(), me:getY(), target:getX(), target:getY()), dmg = damage or 0,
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
    if findZed() == nil then return end
    P.hold(zed)
    zed:setHitReaction("")
    local victim = victimPlayer()
    if victim and now - lastLookMs >= 500 then
        lastLookMs = now
        local sig = P.lookOf(victim)
        if sig ~= look then
            look = sig
            local copied, worn = P.dress(zed, victim)
            P.log("dressed as " .. S.victim .. ": " .. copied .. " of " .. worn .. " clothes, weapon type " .. tostring(victim:getVariableString("Weapon")))
        end
    end
    local mine = not isClient() or not zed:isRemoteZombie()
    if mine ~= ownerNote then
        ownerNote = mine
        P.log("this game " .. (mine and "runs" or "does NOT run") .. " the Mimic's zombie")
    end
    watchFire(now, victim)
    if iAmVictim() then
        if S.copying then copyVictim(now) else anchor, shots, pose = nil, {}, nil end
    end
    zed:setVariable("fmgTitDMimicProbe", true)
    if pose == nil then
        zed:setVariable("fmgTitDMimicAnim", "idle_" .. P.weaponClass(victim and victim:getVariableString("Weapon")))
        return
    end
    zed:setVariable("fmgTitDMimicAnim", pose.k)
    if pose.dx ~= 0 or pose.dy ~= 0 then zed:setTargetAndCurrentDirection(pose.dx, pose.dy) end
    if mine then
        zed:setX(pose.x) zed:setY(pose.y)
        zed:setNextX(pose.x) zed:setNextY(pose.y)
    end
end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(tick)
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

-- Right-click menu ----------------------------------------------------------------------------------
local function spawnAhead(tiles)
    local me = getSpecificPlayer(0)
    P.toServer("spawn", { x = me:getX() + me:getForwardDirectionX() * tiles, y = me:getY() + me:getForwardDirectionY() * tiles })
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldObjects, test)
    if test or (isClient() and getAccessLevel() ~= "admin") then return end
    local option = context:addOption("Mimic test", nil, nil)
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(option, menu)
    menu:addOption("Copy of me, 8 tiles ahead", 8, spawnAhead)
    menu:addOption("Copy of me, 15 tiles ahead", 15, spawnAhead)
    if S == nil then return end
    menu:addOption(S.copying and "Stop copying (it stands still)" or "Copy me again", nil, function() P.toServer("set", { copying = not S.copying }) end)
    for _, d in ipairs({ 0, 0.5, 1.5, 3 }) do
        menu:addOption("Shot delay " .. d .. " s" .. (S.delay == d and " (now)" or ""), nil, function() P.toServer("set", { delay = d }) end)
    end
    menu:addOption("Set it on fire", nil, function() if findZed() then zed:SetOnFire() end end)
    menu:addOption("Put the fire out", nil, function() if findZed() then zed:StopBurning() end end)
    menu:addOption("Remove it", nil, function() P.toServer("remove", {}) end)
end)
