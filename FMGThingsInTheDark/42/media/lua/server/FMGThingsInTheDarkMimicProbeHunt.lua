-- FMG Things in the Dark: MIMIC, stage 2 (RM-26, docs/MIMIC.md section 2 "Stage 2"). Server, also single player. Still in the test files,
-- see FMGThingsInTheDarkMimicProbe.lua.
-- Stage 1: coming into a mirror's view gives stage 2, whichever way you look: it is the mirror that sees you. Each player for themselves.
-- Stage 2: full panic and stress until it is over. The Mimic starts 100 tiles away and comes at a sprint, on paper as long as it is far off;
-- 36 tiles away it gets its body (the copy, FMGThingsInTheDarkMimicProbeServer.lua). Left behind, it is on paper again and comes after you.
-- Over when it is killed, driven off for good, or has killed you: no new one for some days. 2 in-game days without its hands on you: stage 1.
-- One Mimic at a time is in the world: with two players at stage 2 the second one's waits 36 tiles away.
-- Saved with the haunting's record: hunt = { x, y, hp, kicks }.
if isClient() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.HUNT = { FROM = 100, BODY = 36, SPEED = 6, LOOK = 250, AGAIN = 1000, STUCK = 20000, CLOSE = 12, START = 5000 }      -- tiles, tiles a second, ms
local H = P.HUNT
local lastMs, lastLook, startedAt, tryAt, tries = nil, 0, T.now(), {}, {}

-- Called by the fight ---------------------------------------------------------------------------------
function P.huntKeep(key, x, y, hp, kicks)
    local r = P.hauntOf(key)
    if r.stage == 2 then r.hunt = { x = x, y = y, hp = hp, kicks = kicks } end
end

-- It got its hands on you: the 2 days begin again.
function P.huntStep(key) P.hauntOf(key).quiet = 0 end

-- Its victim died of something else: the stage stays, and it sets out for the next character from far away.
function P.huntAgain(key) P.hauntOf(key).hunt = nil end

function P.huntEnd(key, why)
    local r = P.hauntOf(key)
    if r.stage ~= 2 then return end
    P.setStage(key, nil, why)
    r.due, r.rest = nil, P.hauntHours() + 24 * T.cfg("MimicRestDays")
end

-- The stage is not 2 (any more): nothing comes, and one that is out goes. One that dies finishes that first.
function P.huntOff(key, why)
    P.hauntOf(key).hunt = nil
    tryAt[key], tries[key] = nil, nil
    local m = P.mimicOut()
    if m and m.hunt and m.victim == key and m.dying == nil then P.mimicRemove(why) end
end

-- On its way ------------------------------------------------------------------------------------------
-- Where it gets its body: on the side it comes from, else the nearest side that has room outdoors where nobody looks. easy: anywhere free.
local function place(p, h, easy)
    local px, py = p:getX(), p:getY()
    local dx, dy = h.x - px, h.y - py
    local from = math.atan2(dy, dx)
    for i = 0, 11 do
        local a = from + math.pi / 6 * math.floor((i + 1) / 2) * (i % 2 == 0 and 1 or -1)
        local x, y = math.floor(px + math.cos(a) * H.BODY), math.floor(py + math.sin(a) * H.BODY)
        local sq = getCell():getGridSquare(x, y, 0)
        if sq and sq:isFree(false) and not sq:HasStairs() and not sq:getProperties():has(IsoFlagType.water)
            and (easy or (sq:isOutside() and not P.inSight(x + 0.5, y + 0.5, 0))) then return x, y end
    end
    return nil
end

-- Out, but it hasn't come nearer for a while and nobody sees it: it has no way from there, so it comes from another side.
local function stuck(p, r, m, now)
    if m.dying or m.form ~= "copy" or p:getVehicle() ~= nil then m.nearAt = now return end
    local x, y = m.zed:getX(), m.zed:getY()
    local d = T.dist(x, y, p:getX(), p:getY())
    if m.near == nil or d < H.CLOSE or math.abs(d - m.near) > 2 or P.inSight(x, y, math.floor(m.zed:getZ())) then m.near, m.nearAt = d, now return end
    if now - (m.nearAt or now) < H.STUCK then return end
    local dx, dy = x - p:getX(), y - p:getY()
    -- left or right of where it was, whichever nobody looks at: from a side in view it would end up near the old spot again
    local side = P.inSight(p:getX() - dy / d * H.BODY, p:getY() + dx / d * H.BODY, 0) and -1 or 1
    P.huntKeep(m.victim, p:getX() - side * dy / d * H.BODY, p:getY() + side * dx / d * H.BODY, m.hp, m.kicks)
    P.mimicRemove("no way from there, it comes from another side")
end

local function come(p, key, r, ms, now, looks)
    local m = P.mimicOut()
    if m and m.hunt and m.victim == key then if looks then stuck(p, r, m, now) end return end
    local px, py = p:getX(), p:getY()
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
    if d > H.BODY + 1 or p:getVehicle() ~= nil or m ~= nil or now < (tryAt[key] or 0) then return end
    tryAt[key] = now + H.AGAIN
    local x, y = place(p, h, (tries[key] or 0) >= 5)
    if x == nil then
        tries[key] = (tries[key] or 0) + 1
        if tries[key] == 1 then P.log("no room for it round " .. key .. " yet") end
        return
    end
    tries[key] = 0
    P.savedProbe().rec = nil             -- a test Mimic that waited somewhere
    P.spawnFor(p, { x = x, y = y, z = 0, hp = h.hp, kicks = h.kicks, hunt = true })
end

-- For the test menu.
function P.huntPlan(p, r)
    local m = P.mimicOut()
    if m and m.hunt and m.victim == T.playerKey(p) then return string.format("Your Mimic is out, %.0f tiles away.", T.dist(m.zed:getX(), m.zed:getY(), p:getX(), p:getY())) end
    if r.hunt == nil then return "Your Mimic sets out now." end
    local d = T.dist(r.hunt.x, r.hunt.y, p:getX(), p:getY())
    if d > H.BODY + 1 then return string.format("Your Mimic is on its way, %.0f tiles away.", d) end
    return "Your Mimic waits near you: " .. (p:getVehicle() ~= nil and "you are in a vehicle." or m ~= nil and "another one is out." or "no room for it yet.")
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
        if r and P.mirrorsAwake(r) and looks and T.counts(p) and p:getVehicle() == nil then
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
