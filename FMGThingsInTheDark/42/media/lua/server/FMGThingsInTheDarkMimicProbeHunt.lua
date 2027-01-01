-- FMG Things in the Dark: MIMIC, stage 2 (RM-26, docs/MIMIC.md section 2 "Stage 2"). Server, also single player. Still in the test files,
-- see FMGThingsInTheDarkMimicProbe.lua.
-- Stage 1: coming into a mirror's view gives stage 2, whichever way you look: it is the mirror that sees you. Each player for themselves.
-- Stage 2: full panic and stress until it is over. The Mimic starts 100 tiles away and comes at a sprint, on paper as long as it is far off;
-- 36 tiles away it gets its body (the copy, FMGThingsInTheDarkMimicProbeServer.lua). Left behind, it is on paper again and comes after you.
-- Over when it is killed, driven off for good, or has killed you. 2 in-game days without its hands on you: stage 1.
-- Everybody at stage 2 has a Mimic of their own, all of them at the same time; each only goes for its own victim (owner, 2026-12-28).
-- In a vehicle for a minute: it goes up in smoke. Out of the vehicle for 1 to 3 minutes on end (random, sandbox), a new copy sets out, but only between 22:00 and
-- 04:00. At 04:00 one that is out runs off, in the middle of a fight too, and by day none is on its way: the next one comes at 22:00 (owner, 2027-01-01).
-- Its victim looked away from it out of the vehicle: it is hidden (hid) and waits. Out within the minute: a copy 40 tiles behind them at once.
-- Saved with the haunting's record: hunt = { x, y, hp, kicks }, away = ms until the next one sets out, hid.
if isClient() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.HUNT = { FROM = 100, BODY = 36, SPEED = 6, LOOK = 250, AGAIN = 1000, STUCK = 20000, CLOSE = 12, START = 5000,      -- tiles, tiles a second, ms
    CAR = 60000, RUN = 8, BEHIND = 40 }                   -- ms in a vehicle until it leaves; the smoke's first tiles
local H = P.HUNT
local lastMs, lastLook, startedAt, tryAt, tries, carAt = nil, 0, T.now(), {}, {}, {}

-- How long that player has been sitting in a vehicle.
function P.carFor(key, now) return carAt[key] and now - carAt[key] or 0 end

-- It bursts into the smoke and shadow of the first visit, which race off, away from its victim. For every game.
function P.burst(zed, p)
    local x, y, z = zed:getX(), zed:getY(), math.floor(zed:getZ())
    local px, py = p:getX(), p:getY()
    P.log(string.format("it goes up in smoke at %.0f,%.0f", x, y))
    P.tellAll("boo", { x = x, y = y, z = z, thick = true, fx = px, fy = py, way = P.awayWay(getCell(), x, y, z, px, py, H.RUN) })
end

-- Its victim stays in the vehicle, or the night is over: gone for now, wounds and kicks kept. off: it ran away and nobody saw the end of it, so no smoke.
function P.huntLeave(key, off)
    local r, m, p = P.hauntOf(key), P.mimicOf(key), T.findPlayer(key)
    r.away, r.again, r.hid = P.huntWait(), true, nil
    if m and m.hunt then
        P.huntKeep(key, m.zed:getX(), m.zed:getY(), m.hp, m.kicks)
        if p and not off then P.burst(m.zed, p) end
        P.mimicRemove(off or not P.isNight() and "the night is over" or "its victim stays in the vehicle", key)
    end
    P.log(string.format("%s: the next one sets out after %.1f minutes out of a vehicle, at night", key, r.away / 60000))
end

-- Its victim looked away from it: it has run off as a shadow and waits.
function P.huntHide(key)
    local m = P.mimicOf(key)
    P.huntKeep(key, m.zed:getX(), m.zed:getY(), m.hp, m.kicks)
    P.hauntOf(key).hid = true
    P.mimicRemove("its victim looked away", key)
end

-- Called by the fight ---------------------------------------------------------------------------------
function P.huntKeep(key, x, y, hp, kicks)
    local r = P.hauntOf(key)
    if r.stage == 2 then r.hunt = { x = x, y = y, hp = hp, kicks = kicks } end
end

-- It got its hands on you: the 2 days begin again.
function P.huntStep(key) P.hauntOf(key).quiet = 0 end

-- Its victim died of something else: the stage stays, and it sets out for the next character from far away.
function P.huntAgain(key) local r = P.hauntOf(key) r.hunt, r.away, r.again, r.hid = nil, nil, nil, nil end
-- Ms until the next one, another time each time (owner, 2026-12-28, test CA9): between the two sandbox boxes, whichever way round they are.
function P.huntWait()
    local a, b = T.cfg("MimicWaitMin") * 60000, T.cfg("MimicWaitMax") * 60000
    if a > b then a, b = b, a end
    return math.floor(a) + ZombRand(math.floor(b - a) + 1)
end

function P.huntEnd(key, why)
    local r = P.hauntOf(key)
    if r.stage ~= 2 then return end
    P.setStage(key, nil, why)
    r.due = nil
end

-- The stage is not 2 (any more): nothing comes, and one that is out goes. One that dies finishes that first.
function P.huntOff(key, why)
    P.huntAgain(key)
    tryAt[key], tries[key] = nil, nil
    local m, p = P.mimicOf(key), T.findPlayer(key)
    if m and m.hunt and m.dying == nil then
        if p then P.burst(m.zed, p) end              -- never just gone (owner, 2026-12-28, test S31)
        P.mimicRemove(why, key)
    end
end

-- On its way ------------------------------------------------------------------------------------------
-- Where it gets its body: on the side it comes from, else the nearest side that has room outdoors where nobody looks. easy: anywhere free.
local function place(p, h, easy, far)
    far = far or H.BODY
    local px, py = p:getX(), p:getY()
    local dx, dy = h.x - px, h.y - py
    local from = math.atan2(dy, dx)
    for i = 0, 11 do
        local a = from + math.pi / 6 * math.floor((i + 1) / 2) * (i % 2 == 0 and 1 or -1)
        local x, y = math.floor(px + math.cos(a) * far), math.floor(py + math.sin(a) * far)
        local sq = getCell():getGridSquare(x, y, 0)
        if sq and sq:isFree(false) and not sq:HasStairs() and not sq:getProperties():has(IsoFlagType.water)
            and (easy or (sq:isOutside() and not P.inSight(x + 0.5, y + 0.5, 0))) then return x, y end
    end
    return nil
end

-- Out, but it hasn't come nearer for a while and nobody sees it: it has no way from there, so it comes from another side.
-- It has no way to its victim from where it is: from another side, unless somebody sees it.
function P.huntRound(p, m)
    local x, y = m.zed:getX(), m.zed:getY()
    if P.inSight(x, y, math.floor(m.zed:getZ())) then return end
    local dx, dy = x - p:getX(), y - p:getY()
    local d = math.max(0.1, math.sqrt(dx * dx + dy * dy))
    -- left or right of where it was, whichever nobody looks at: from a side in view it would end up near the old spot again
    local side = P.inSight(p:getX() - dy / d * H.BODY, p:getY() + dx / d * H.BODY, 0) and -1 or 1
    P.huntKeep(m.victim, p:getX() - side * dy / d * H.BODY, p:getY() + side * dx / d * H.BODY, m.hp, m.kicks)
    P.mimicRemove("no way from there, it comes from another side", m.victim)
end
local function stuck(p, r, m, now)
    if m.dying or m.mode == "flee" or m.form ~= "copy" or p:getVehicle() ~= nil then m.nearAt = now return end
    local x, y = m.zed:getX(), m.zed:getY()
    local d = T.dist(x, y, p:getX(), p:getY())
    if m.near == nil or d < H.CLOSE or math.abs(d - m.near) > 2 or P.inSight(x, y, math.floor(m.zed:getZ())) then m.near, m.nearAt = d, now return end
    if now - (m.nearAt or now) >= H.STUCK then P.huntRound(p, m) end
end

-- It hid from its victim's eyes: out of the vehicle, and it comes running from behind. The minute over: as if it had left.
local function hidden(p, key, r, now)
    if p:getVehicle() ~= nil then
        if P.carFor(key, now) >= H.CAR then P.huntLeave(key) end
        return
    end
    if P.mimicOf(key) ~= nil or now < (tryAt[key] or 0) then return end
    tryAt[key] = now + H.AGAIN
    local h = r.hunt
    if h == nil then r.hid = nil return end
    h.x, h.y = p:getX() - p:getForwardDirectionX() * H.BEHIND, p:getY() - p:getForwardDirectionY() * H.BEHIND
    local n = (tries[key] or 0) + 1
    local x, y = place(p, h, n > 5, H.BEHIND)
    tries[key] = n
    if x == nil and n < 10 then return end
    r.hid, tries[key] = nil, 0                       -- no room at all: the usual way, from that side
    if x == nil then return end
    P.log("out of the vehicle: it comes from behind " .. key)
    P.spawnFor(p, { x = x, y = y, z = 0, hp = h.hp, kicks = h.kicks, hunt = true })
end

local function come(p, key, r, ms, now, looks)
    local m = P.mimicOf(key)
    if not P.isNight() and (r.away == nil or m and m.hunt) then
        if m and m.hunt then return P.dawn(key, now) end
        if r.hunt and r.hunt.kicks >= P.KICKS then return P.huntEnd(key, "drove it off") end
        return P.huntLeave(key)
    end
    if m and m.hunt then if looks then stuck(p, r, m, now) end return end
    if r.hid then return hidden(p, key, r, now) end
    local px, py, car = p:getX(), p:getY(), p:getVehicle() ~= nil
    if r.away then
        if not car then r.away, r.again = r.away - ms, nil
        elseif not r.again then r.away, r.again = P.huntWait(), true end          -- back in: it begins again, with a new time
        if r.away > 0 or not P.isNight() then return end
        r.away, r.again = nil, nil
        local a, h = math.rad(ZombRand(360)), r.hunt
        if h then h.x, h.y = px + math.cos(a) * H.FROM, py + math.sin(a) * H.FROM end
        P.log("the next one sets out for " .. key)
    elseif P.carFor(key, now) >= H.CAR then return P.huntLeave(key) end          -- it never caught up with the car
    if r.hunt == nil then
        local a = math.rad(ZombRand(360))
        r.hunt = { x = px + math.cos(a) * H.FROM, y = py + math.sin(a) * H.FROM, hp = 2 * T.cfg("MimicHealth"), kicks = 0 }
        P.log(string.format("stage 2: its Mimic sets out for %s, %d tiles away", key, H.FROM))
    end
    local h = r.hunt
    if h.kicks >= P.KICKS then return P.huntEnd(key, "drove it off") end          -- it was running away when its area unloaded
    local d = T.dist(h.x, h.y, px, py)
    if d > H.BODY then
        local step = math.min(H.SPEED * ms / 1000, d - H.BODY)
        h.x, h.y = h.x + (px - h.x) / d * step, h.y + (py - h.y) / d * step
        d = d - step
    end
    if d > H.BODY + 1 or car or m ~= nil or now < (tryAt[key] or 0) then return end
    tryAt[key] = now + H.AGAIN
    local x, y = place(p, h, (tries[key] or 0) >= 5)
    if x == nil then
        tries[key] = (tries[key] or 0) + 1
        if tries[key] == 1 then P.log("no room for it round " .. key .. " yet") end
        return
    end
    tries[key] = 0
    if P.savedProbe().recs then P.savedProbe().recs[key] = nil end      -- a test Mimic that waited somewhere
    P.spawnFor(p, { x = x, y = y, z = 0, hp = h.hp, kicks = h.kicks, hunt = true })
end

-- For the test menu.
function P.huntPlan(p, r)
    local m = P.mimicOf(T.playerKey(p))
    if m and m.hunt then return string.format("Your Mimic is out, %.0f tiles away.", T.dist(m.zed:getX(), m.zed:getY(), p:getX(), p:getY())) end
    if r.hid then return "Your Mimic is out of your sight and waits for you to get out." end
    if r.away then
        return (r.away > 0 and string.format("Your Mimic is gone. The next one sets out after %.1f more minutes out of a vehicle", r.away / 60000) or "Your Mimic is gone. The next one sets out")
            .. (P.isNight() and "." or ", from 22:00 on.")
    end
    if r.hunt == nil then return "Your Mimic sets out now." end
    local d = T.dist(r.hunt.x, r.hunt.y, p:getX(), p:getY())
    if d > H.BODY + 1 then return string.format("Your Mimic is on its way, %.0f tiles away.", d) end
    return "Your Mimic waits near you: " .. (p:getVehicle() ~= nil and "you are in a vehicle." or m ~= nil and "your test Mimic is out." or "no room for it yet.")
end

function P.huntTick(now)
    local ms = math.max(0, math.min(1000, now - (lastMs or now)))
    lastMs = now
    if not T.cfg("Mimics") or now - startedAt < H.START then return end
    local looks = now - lastLook >= H.LOOK
    if looks then lastLook = now end
    for _, p in ipairs(T.players()) do
        local key = T.playerKey(p)
        local r = not p:isDead() and P.hauntOf(key) or nil
        carAt[key] = p:getVehicle() ~= nil and (carAt[key] or now) or nil
        if r and P.mirrorsAwake(r) and looks and T.counts(p) and p:getVehicle() == nil and not P.buffed(key) then
            local sees, x, y = T.isTrapped(math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()), nil, nil)
            if sees then
                P.setStage(key, 2, string.format("the mirror at %d,%d has seen them", x, y))
                P.toClient(p, "mirrored", { x = x, y = y, z = math.floor(p:getZ()) })
            end
        end
        if r and r.stage == 2 then
            if looks and T.counts(p) then              -- full until it is over (design)
                P.madPanic(p)
                T.raiseStat(p, CharacterStat.STRESS, 1)
            end
            come(p, key, r, ms, now, looks)
        end
    end
end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(P.huntTick, T.now())
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)
