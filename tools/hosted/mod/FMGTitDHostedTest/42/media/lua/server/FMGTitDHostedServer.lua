-- TEST ONLY (RM-33). The server's own view of the test player, twice a second, and of one door, at every change.
if not isServer() then return end
local H = FMGTitDHosted
local keep = false                      -- true while a test wants ordinary zombies
local last, watched = 0, nil            -- watched = { o = the door, sq = its square, was = what was last written down }

local function doorState()
    local o = watched.o
    if o:getObjectIndex() == -1 then return "gone" end
    return o:getHealth() .. "|" .. tostring(o:IsOpen()) .. "|" .. tostring(o:isLocked() or o:isLockedByKey())
end

local function watchDoor()
    if watched == nil then return end
    -- its area was unloaded (the player went elsewhere): that isn't a broken door
    local sq = watched.sq
    if getCell():getGridSquare(sq.x, sq.y, sq.z) ~= sq.is then watched = nil return end
    local is = doorState()
    if is == watched.was then return end
    watched.was = is
    if is == "gone" then return H.emit("door", { gone = true, hp = 0 }) end
    local o = watched.o
    H.emit("door", { hp = o:getHealth(), open = o:IsOpen(), locked = o:isLocked() or o:isLockedByKey(), gone = false })
end

-- A house door a visit can come to, with room for the test: free squares in a line behind it (deep) and in front of it (far).
local function house(p)
    local P = FMGThingsInTheDark.MimicProbe
    local sq = p:getCurrentSquare()
    if sq == nil or sq:getBuilding() == nil then return { ok = false, why = "not in a building" } end
    local d = P.knockSpot(p)
    if d == nil then return { ok = false, why = "no door for a visit" } end
    if not instanceof(d.o, "IsoDoor") or IsoDoor.getDoubleDoorIndex(d.o) ~= -1 or IsoDoor.getGarageDoorIndex(d.o) ~= -1 then return { ok = false, why = "not a single house door" } end
    local dx, dy, z = d.inn:getX() - d.out:getX(), d.inn:getY() - d.out:getY(), d.z
    local function room(from, sx, sy)
        local n, at = 0, from
        while n < 3 do
            local to = getCell():getGridSquare(at:getX() + sx, at:getY() + sy, z)
            if to == nil or not to:isFree(false) or at:isBlockedTo(to) or at:isWallTo(to) or at:isDoorTo(to) or at:isWindowTo(to) then break end
            n, at = n + 1, to
        end
        return n
    end
    local deep, far = d.inn:isFree(false) and room(d.inn, dx, dy) or 0, room(d.out, -dx, -dy)
    if deep < 2 or far < 2 then return { ok = false, why = "no room, inside " .. deep .. ", outside " .. far } end
    local at = d.o:getSquare()
    watched = { o = d.o, sq = { is = at, x = at:getX(), y = at:getY(), z = at:getZ() } }
    return { ok = true, x = d.x, y = d.y, z = z, north = d.north, ix = d.inn:getX(), iy = d.inn:getY(), ox = d.out:getX(), oy = d.out:getY(), deep = deep, far = far }
end

-- Eight ordinary zombies in a ring round the player, all outdoors: one shut in a house can't walk away (third run of ZO1, 2026-12-28).
local function crowd(p)
    keep = true
    local n = 0
    for i = 0, 31 do
        if n >= 8 then break end
        local a, r = i * 2.4 + 0.4, 6 + i % 4
        local x, y = math.floor(p:getX() + math.cos(a) * r), math.floor(p:getY() + math.sin(a) * r)
        local sq = getCell():getGridSquare(x, y, 0)
        if sq and sq:isFree(false) and sq:isOutside() and sq:getBuilding() == nil then
            local list = addZombiesInOutfit(x, y, 0, 1, nil, 0)
            local z = list and list:size() > 0 and list:get(0)
            if z then
                z:setOwner(nil)            -- a reused one can still be marked as sent, and would never reach the player's game
                z:setOwnerPlayer(nil)
                n = n + 1
            end
        end
    end
    H.emit("crowd", { made = n })
end

-- A blow with a bat through the game's own damage code.
local function strike(p)
    local M = FMGThingsInTheDark.MimicProbe.mimicOut()
    if M == nil then return H.emit("strike", { there = false }) end
    local before, hp = M.zed:getHealth(), M.hp
    M.zed:Hit(instanceItem("Base.BaseballBat"), p, 2, false, 1)
    H.emit("strike", { there = true, lost = before - M.zed:getHealth(), hplost = hp - M.hp, dead = M.zed:isDead() })
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= "FMGTitDHosted" then return end
    if command ~= "house" then
        local run = { crowd = crowd, strike = strike, clear = function() keep = false end }
        local ok, err = pcall(run[command], player)
        if not ok then H.emit("error", { text = command .. ": " .. tostring(err) }) end
        return
    end
    local ok, r = pcall(house, player)
    if not ok then r = { ok = false, why = "error: " .. tostring(r) } end
    H.emit("house", r)
    sendServerCommand(player, "FMGTitDHosted", "house", r)
end)

-- Ordinary zombies go: one bit the test player to death at the open door (fourth run, 2026-12-28), and they bring panic of their own.
local function sweep()
    if keep then return end
    local P, found = FMGThingsInTheDark.MimicProbe, {}
    local list = getCell() and getCell():getZombieList()
    for i = 0, (list and list:size() or 0) - 1 do
        local z = list:get(i)
        if not z:isDead() and not P.isMimic(z) and not z:getModData().fmgTitDMimicBody then table.insert(found, z) end
    end
    for _, z in ipairs(found) do
        H.emit("zombie", { x = z:getX(), y = z:getY(), z = z:getZ() })
        z:removeFromWorld()
        z:removeFromSquare()
    end
end

local function sample()
    local T = FMGThingsInTheDark
    if T == nil then return end
    for _, p in ipairs(T.players()) do
        local key = T.playerKey(p)
        local M, out = T.MimicProbe.mimicOut()
        local r, c = T.MimicProbe.hauntOf(key), H.crowd(p)
        H.care(p)
        sendServerCommand(p, "FMGTitDHosted", "clock", { h = getGameTime():getTimeOfDay() })
        H.emit("sample", { who = key, x = p:getX(), y = p:getY(), hp = p:getBodyDamage():getOverallBodyHealth(), panic = H.panic(p), counts = T.counts(p), buff = T.MimicProbe.buffed(key) == true, mult = H.multiplier(p), out = out,
            md = M and T.dist(M.zed:getX(), M.zed:getY(), p:getX(), p:getY()) or -1, hours = getGameTime():getWorldAgeHours(), stage = r.stage or -1, quiet = r.quiet or 0,
            stress = H.stat(p, CharacterStat.STRESS), zn = c.n, zd = c.d, zdm = c.dm, zclose = c.close, mimics = T.cfg("Mimics"), away = T.cfg("MimicKeepAway") })
    end
end

local failed = nil
Events.OnServerStarted.Add(function() H.emit("started", {}) end)
Events.OnTick.Add(function()
    local now = getTimestampMs()
    local ok, err = pcall(watchDoor)
    if ok and now - last >= 500 then
        last = now
        ok, err = pcall(sweep)
        if ok then ok, err = pcall(sample) end
    end
    if not ok and err ~= failed then failed = err H.emit("error", { text = err }) end
end)
