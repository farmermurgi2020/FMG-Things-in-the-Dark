-- FMG Things in the Dark: MIMIC RISK TEST, zombies keep out of the fight (owner, 2026-12-27). TEST CODE, remove before an upload.
-- While a Mimic is within 20 tiles of its victim, zombies come up to 10 tiles of that player and of the Mimic and no closer; the ones already
-- nearer walk away (sandbox: MimicKeepAway). Out there they wait as they do for somebody they see but can't reach: turned to the player, shuffling about. Each game holds
-- back the zombies it runs itself.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.CROWD = { RING = 10, EDGE = 12, OUT = 11.5, LOOK = 250, AGAIN = 2000, AFTER = 4000, SHUFFLE = 4000 }     -- tiles, tiles, tiles, ms, ms, ms after it, ms
local held, zones, lastLook = {}, {}, 0           -- zones: one for each victim: { key, x, y, z, who, mx, my, ends }

local function ours(z) return not isClient() or not z:isRemoteZombie() end

local function release(z)
    held[z] = nil
    if z:isDead() then return end
    z:setUseless(false)
end

-- How far from the nearest of them all, players and Mimics on floor z, where that one is, and which player it is about.
local function away(x, y, z)
    local d, cx, cy, who = 1e9, x, y, nil
    for _, o in ipairs(zones) do
        if o.z == z then
            local a, b = T.dist(x, y, o.x, o.y), o.mx and T.dist(x, y, o.mx, o.my)
            if a < d then d, cx, cy, who = a, o.x, o.y, o.who end
            if b and b < d then d, cx, cy, who = b, o.mx, o.my, o.who end
        end
    end
    return d, cx, cy, who
end

-- Test ZO1: they stood still. The game sends a zombie straight ahead where nothing is in the way, and refuses that to one that is switched
-- off ("useless", so that it leaves you alone). Following a path is allowed, so that is what they get (the way Project A-Life does it).
local function send(z, x, y)
    z:getPathFindBehavior2():pathToLocationF(x, y, z:getZ())
    z:setVariable("bMoving", false)
    z:setVariable("bPathfind", true)
    z:changeState(PathFindState.instance())
end

-- A free spot outside both rings, straight away from the nearer one or as near to that as there is. side: a bit further round the ring.
local function outside(z, side)
    local cell, C = getCell(), P.CROWD
    local floor = math.floor(z:getZ())
    local d, cx, cy = away(z:getX(), z:getY(), floor)
    local dx, dy = z:getX() - cx, z:getY() - cy
    local turn = (d > 0.1 and math.atan2(dy, dx) or 0) + (side or 0)
    for i = 0, 11 do
        local a = turn + math.ceil(i / 2) * (i % 2 == 0 and 1 or -1) * math.pi / 6
        local x, y = cx + math.cos(a) * C.OUT, cy + math.sin(a) * C.OUT
        local sq = cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z:getZ()))
        if sq and sq:isFree(false) and away(x, y, floor) > C.RING + 0.5 then return x, y end
    end
    return nil
end

function P.crowdTick(now)
    local C = P.CROWD
    if now - lastLook < C.LOOK then return end
    lastLook = now
    local new, seen, had = {}, {}, #zones > 0
    for _, f in ipairs(P.fightSpots()) do
        seen[f[1]] = true
        new[#new + 1] = { key = f[1], x = f[2], y = f[3], z = math.floor(f[4]), who = f[5], mx = f[6], my = f[7], ends = now + C.AFTER }
    end
    for _, o in ipairs(zones) do if not seen[o.key] and now < o.ends and T.cfg("MimicKeepAway") then new[#new + 1] = o end end
    zones = new
    if #zones > 0 and not had then P.log("zombies keep " .. C.RING .. " tiles away from you and the Mimic")
    elseif had and #zones == 0 then P.log("zombies are free again") end
    local still = {}
    if #zones > 0 then
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            local floor = math.floor(z:getZ())
            local d, _, _, who = away(z:getX(), z:getY(), floor)
            if d < C.EDGE and not z:isDead() and ours(z) and not P.isMimic(z) and z:getModData().fmgTitDHusk == nil
                and (held[z] or not z:isUseless()) then
                local h = held[z] or { sent = -C.AGAIN }
                still[z], held[z] = true, h
                z:setUseless(true)
                if z:getTarget() ~= nil then z:setTarget(nil) end
                local doing = string.lower(tostring(z:getCurrentActionContextStateName()))
                -- on its way in when it was stopped, or too close: off it goes; told again when it stands there, or its way has become a wrong one
                local wrong = h.tx == nil or doing ~= "pathfind" or away(h.tx, h.ty, floor) < C.RING
                if (h.told == nil or d < C.RING and wrong) and now - h.sent >= C.AGAIN and P.busy(z) == nil then
                    local tx, ty = outside(z)
                    h.sent, h.told, h.tx, h.ty = now, true, tx, ty
                    if tx then send(z, tx, ty) end
                    h.shuffle = now + C.SHUFFLE + ZombRand(5000)
                elseif d >= C.RING and now - h.sent > 500 and doing == "idle" then
                    if now >= (h.shuffle or 0) then
                        h.shuffle = now + C.SHUFFLE + ZombRand(5000)
                        local tx, ty = outside(z, (ZombRand(2) == 0 and 1 or -1) * (0.08 + ZombRand(8) / 100))
                        if tx then send(z, tx, ty) h.sent, h.tx, h.ty = now, tx, ty end
                    elseif who then z:faceThisObject(who) end
                end
            end
        end
    end
    local over = {}
    for z in pairs(held) do if not still[z] then over[#over + 1] = z end end
    for _, z in ipairs(over) do release(z) end
end

function P.crowdHeld() local n = 0 for _ in pairs(held) do n = n + 1 end return n end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(P.crowdTick, T.now())
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)
