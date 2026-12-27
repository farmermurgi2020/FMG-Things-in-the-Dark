-- FMG Things in the Dark: MIMIC RISK TEST, zombies keep out of the fight (owner, 2026-12-27). TEST CODE, remove before an upload.
-- While a Mimic is within 20 tiles of its victim, zombies come up to 10 tiles of that player and no closer; the ones already nearer walk
-- away. Out there they wait as they do for somebody they see but can't reach: turned to the player, shuffling about. Each game holds
-- back the zombies it runs itself.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.CROWD = { RING = 10, EDGE = 12, OUT = 11.5, LOOK = 250, AGAIN = 2000, AFTER = 4000, SHUFFLE = 4000 }     -- tiles, tiles, tiles, ms, ms, ms after it, ms
local held, zone, ends, lastLook = {}, nil, 0, 0

local function ours(z) return not isClient() or not z:isRemoteZombie() end

local function release(z)
    held[z] = nil
    if z:isDead() then return end
    z:setUseless(false)
end

-- A free spot outside the ring, straight away from the player or as near to that as there is. side: a bit further round the ring.
local function outside(z, d, side)
    local cell, C = getCell(), P.CROWD
    local dx, dy = z:getX() - zone.x, z:getY() - zone.y
    local turn = (d > 0.1 and math.atan2(dy, dx) or 0) + (side or 0)
    for i = 0, 11 do
        local a = turn + math.ceil(i / 2) * (i % 2 == 0 and 1 or -1) * math.pi / 6
        local x, y = zone.x + math.cos(a) * C.OUT, zone.y + math.sin(a) * C.OUT
        local sq = cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z:getZ()))
        if sq and sq:isFree(false) then return x, y end
    end
    return nil
end

function P.crowdTick(now)
    local C = P.CROWD
    if now - lastLook < C.LOOK then return end
    lastLook = now
    local x, y, fz, who = P.fightSpot()
    if x then
        if zone == nil then P.log("zombies keep " .. C.RING .. " tiles away from the player") end
        zone, ends = { x = x, y = y, z = math.floor(fz), who = who }, now + C.AFTER
    elseif zone and now >= ends then
        zone = nil
        P.log("zombies are free again")
    end
    local still = {}
    if zone then
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            local d = T.dist(z:getX(), z:getY(), zone.x, zone.y)
            if d < C.EDGE and math.floor(z:getZ()) == zone.z and not z:isDead() and ours(z) and not P.isMimic(z) and z:getModData().fmgTitDHusk == nil
                and (held[z] or not z:isUseless()) then
                local h = held[z] or { sent = -C.AGAIN }
                still[z], held[z] = true, h
                z:setUseless(true)
                if z:getTarget() ~= nil then z:setTarget(nil) end
                -- on its way in when it was stopped, or too close: off it goes; it is told again until it is out
                if (h.told == nil or d < C.RING) and now - h.sent >= C.AGAIN and P.busy(z) == nil then
                    local tx, ty = outside(z, d)
                    h.sent, h.told = now, true
                    if tx then z:pathToLocationF(tx, ty, z:getZ()) end
                    h.shuffle = now + C.SHUFFLE + ZombRand(5000)
                elseif d >= C.RING and now - h.sent > 500 and string.lower(tostring(z:getCurrentActionContextStateName())) == "idle" then
                    if now >= (h.shuffle or 0) then
                        h.shuffle = now + C.SHUFFLE + ZombRand(5000)
                        local tx, ty = outside(z, d, (ZombRand(2) == 0 and 1 or -1) * (0.08 + ZombRand(8) / 100))
                        if tx then z:pathToLocationF(tx, ty, z:getZ()) h.sent = now end
                    elseif zone.who then z:faceThisObject(zone.who) end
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
