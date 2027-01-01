-- FMG Things in the Dark: MIMIC Spawn Zones (RM-31, owner 2026-12-31). Server, also single player. Still in the test files.
-- At every restart, never during play, a zone below its maximum gets one more with the zone's chance: upstairs, inside a building.
-- One that waits is only a line in the saved data: { zone, x, y, z, ok = the tile was checked }. It gets a body when somebody comes near.
--   copies off: it stands there in its true form. Whoever sees it gets stage 1, it laughs and runs (the second visit without a door).
--   copies on: within 40 tiles, whatever the floor, it is a copy of the nearest player, who is at stage 2 from that moment.
-- Only from 22:00 to 04:00: by day it stays a line, and one that stands there is gone at 04:00 (owner, 2027-01-01).
-- Met once it is no longer the zone's. Players at stage 2, with "Fought off Death", in a vehicle or that don't count are passed over.
if isClient() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local S = T.Server
P.ZONES = { LOOK = 1000, COPY = 40, BODY = 34, NEAR = 12, TRIES = 40, AT_ONCE = 10 }      -- ms, tiles; tiles tried round the picked one, and per look
local C = P.ZONES
local lastLook, rooms = 0, {}

local function list() local d = P.savedProbe() d.zoneMimics = d.zoneMimics or {} return d.zoneMimics end
local function zones() return S.getData().zones end
local function setting(z, id) return T.zoneSetting(z, id) end

-- The rooms upstairs, read once for each shape of a zone.
local function upstairs(id, z)
    local shape = z.x1 .. "," .. z.y1 .. "," .. z.x2 .. "," .. z.y2
    if rooms[id] == nil or rooms[id].shape ~= shape then
        rooms[id] = S.Spawn.roomsIn(z, function(floor) return floor > 0 end)
        rooms[id].shape = shape
    end
    return rooms[id]
end

local function pick(rec, z)
    local r = upstairs(rec.zone, z)
    local x, y, floor = S.Spawn.roomTile(r.list, r.tiles)
    if x == nil then return false end
    rec.x, rec.y, rec.z, rec.tries, rec.ok = x, y, floor, 0, nil
    return true
end

-- The one whose game runs its body, while it has one.
local function host(rec)
    if rec.host == nil then return nil end
    local m = P.mimicOf(rec.host)
    if m and m.lurk and m.lurk.zone and m.lurk.rec == rec then return m end
    rec.host = nil
    return nil
end
local function drop(rec, why)
    if host(rec) then P.unlurk(rec.host, why) end
    for i, r in ipairs(list()) do if r == rec then table.remove(list(), i) break end end
end

local function count(id) local n = 0 for _, r in ipairs(list()) do if r.zone == id then n = n + 1 end end return n end

-- The ones that no longer fit their zone, and those above its maximum, go. Also after an admin changed a zone.
local function tidy()
    local gone, n = {}, {}
    for _, r in ipairs(list()) do
        local z = zones()[r.zone]
        local fits = z ~= nil and z.purpose == P.SPAWN_ZONE and r.x >= z.x1 and r.x <= z.x2 and r.y >= z.y1 and r.y <= z.y2
        if fits then
            n[r.zone] = (n[r.zone] or 0) + 1
            fits = n[r.zone] <= setting(z, "max")
        end
        if not fits then gone[#gone + 1] = r end
    end
    for _, r in ipairs(gone) do
        P.log("zone " .. tostring(r.zone) .. ": the Mimic at " .. r.x .. "," .. r.y .. "," .. r.z .. " no longer fits, removed")
        drop(r, "its zone changed")
    end
end

local function spots(id)
    local out = {}
    for _, r in ipairs(list()) do if r.zone == id then out[#out + 1] = { x = r.x, y = r.y, z = r.z, w = host(r) == nil or nil } end end
    return out
end

-- Why no Mimic would come to this admin now: the window says it, or a zone seems to do nothing (owner's test ZS3, 2026-12-31).
local function note(p, haunt)
    if not T.cfg("Mimics") then return "Mimics are switched off in the sandbox settings." end
    if p == nil then return nil end
    local on, left = P.buffed(T.playerKey(p))
    if on then return "You have Fought off Death: no Mimic comes to you" .. (left and string.format(" for %.1f more days.", left / 24) or ".") end
    local day, first = math.floor(getGameTime():getWorldAgeHours() / 24) + 1, T.cfg("MimicStartDay")
    if haunt and day < first then return "First visits start on day " .. first .. " (sandbox settings); this is day " .. day .. "." end
    if not T.counts(p) then return "God mode, invisible or ghost mode is on: no Mimic comes to you." end
    if not P.isNight() then return "Mimics are out only from 22:00 to 04:00." end
    return nil
end
local function noted(text, p, haunt) local n = note(p, haunt) return text .. (n and " " .. n or "") end

S.zoneKinds = S.zoneKinds or {}
S.zoneKinds[P.SPAWN_ZONE] = { spots = spots, tidy = tidy, note = function(p) return note(p) end, saved = function(id, z, p)
    if upstairs(id, z).tiles == 0 then return " There are no rooms upstairs in it, so no Mimic can come here." end
    return noted(" At each restart one Mimic may be added.", p)
end, renamed = function(now) for _, r in ipairs(list()) do r.zone = now(r.zone) end end }
S.zoneKinds[P.HAUNT_ZONE] = { note = function(p) return note(p, true) end, saved = function(_, _, p)
    P.nightAnew()
    return noted(" It works from now on: first visits come only inside Mimic Haunt Zones, with each zone's own chance.", p, true)
end }

local function start()
    if S.data == nil or S.disabled then return end
    for _, r in ipairs(list()) do r.host = nil end         -- nothing has a body after a restart
    tidy()
    if not T.cfg("Mimics") then return end
    for id, z in pairs(zones()) do
        if z.purpose == P.SPAWN_ZONE then
            local n, max, chance = count(id), setting(z, "max"), setting(z, "chance")
            local text = "nothing added"
            if n < max then
                local rec = { zone = id }
                if ZombRand(100) >= chance then text = "not this time (chance " .. chance .. "%)"
                elseif not pick(rec, z) then text = "no rooms upstairs"
                else
                    table.insert(list(), rec)
                    text = "one more at " .. rec.x .. "," .. rec.y .. "," .. rec.z
                end
            end
            P.log("spawn zone " .. id .. " \"" .. z.name .. "\": " .. n .. " Mimics waiting, maximum " .. max .. "; " .. text)
        end
    end
end
P.zoneStart = start

-- Its tile ------------------------------------------------------------------------------------------
local function good(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    return sq ~= nil and sq:isFree(false) and not sq:HasStairs() and sq:isInARoom() and not (SafeHouse and SafeHouse.getSafeHouse(sq))
end
-- Checked once, when its place is loaded: the picked tile, others close by on that floor, then another place in the zone.
local function settle(rec, z)
    if rec.ok then
        if good(rec.x, rec.y, rec.z) then return true end
        rec.ok, rec.tries = nil, 1            -- furniture stands there now
    end
    for _ = 1, C.AT_ONCE do
        rec.tries = (rec.tries or 0) + 1
        local x, y = rec.x, rec.y
        if rec.tries > C.TRIES then
            local old = rec.x .. "," .. rec.y .. "," .. rec.z
            if pick(rec, z) then P.log("zone " .. rec.zone .. ": no room for a Mimic round " .. old .. ", now " .. rec.x .. "," .. rec.y .. "," .. rec.z) end
            return false
        elseif rec.tries > 1 then
            local close, n = {}, 0
            for _, c in ipairs(upstairs(rec.zone, z).list) do
                if c.z == rec.z and c.x1 <= rec.x + C.NEAR and c.x2 >= rec.x - C.NEAR and c.y1 <= rec.y + C.NEAR and c.y2 >= rec.y - C.NEAR then
                    close[#close + 1] = c
                    n = n + c.n
                end
            end
            x, y = S.Spawn.roomTile(close, n)
        end
        if x and good(x, y, rec.z) then
            rec.x, rec.y, rec.ok, rec.tries = x, y, true, nil
            return true
        end
    end
    return false
end

-- It looks across the room, not at a wall: the way with the most free tiles.
local function facing(rec)
    local best, bx, by = -1, 0, 1
    for _, d in ipairs({ { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } }) do
        local n, last = 0, getCell():getGridSquare(rec.x, rec.y, rec.z)
        for i = 1, 6 do
            local sq = getCell():getGridSquare(rec.x + d[1] * i, rec.y + d[2] * i, rec.z)
            if sq == nil or not sq:isFree(false) or last:isWallTo(sq) then break end
            n, last = i, sq
        end
        if n > best then best, bx, by = n, d[1], d[2] end
    end
    return bx, by
end

-- Meeting it ----------------------------------------------------------------------------------------
local function whyNot(p)
    local key = T.playerKey(p)
    if P.buffed(key) then return "Fought off Death" end
    if not T.counts(p) then return "god mode, invisible, ghost mode or dead" end
    if p:getVehicle() ~= nil then return "in a vehicle" end
    if P.hauntOf(key).stage == 2 then return "at stage 2" end
    if P.mimicOf(key) ~= nil or P.waitsFor(key) then return "another Mimic is out for them" end
    return nil
end
local told = {}          -- told[place and player] = the reason last written, so the log gets each one once
local function nearest(rec, tiles)
    local best, bestD = nil, tiles
    for _, p in ipairs(T.players()) do
        local d = T.dist(p:getX(), p:getY(), rec.x + 0.5, rec.y + 0.5)
        if d <= tiles then
            local why = whyNot(p)
            if why == nil and d <= bestD then best, bestD = p, d end
            local k = rec.zone .. " " .. rec.x .. "," .. rec.y .. "," .. rec.z .. " " .. T.playerKey(p)
            if why and told[k] ~= why then P.log("zone " .. rec.zone .. ": the Mimic at " .. rec.x .. "," .. rec.y .. "," .. rec.z .. " doesn't come for " .. T.playerKey(p) .. ": " .. why) end
            told[k] = why
        end
    end
    return best
end

local function becomeCopy(rec, p)
    local key = T.playerKey(p)
    drop(rec)
    if P.visiting(key) then P.visitOver(key, "a Mimic of a spawn zone found them") end
    local r = P.hauntOf(key)
    r.due = nil
    P.setStage(key, 2, "the Mimic of zone " .. rec.zone .. " at " .. rec.x .. "," .. rec.y .. "," .. rec.z .. " became their copy")
    r.hunt = { x = rec.x + 0.5, y = rec.y + 0.5, hp = 2 * T.cfg("MimicHealth"), kicks = 0 }      -- no room for its body: it comes from there
    P.spawnFor(p, { x = rec.x, y = rec.y, z = rec.z, hp = r.hunt.hp, kicks = 0, hunt = true })
end

-- Somebody saw it, or struck at it: stage 1 for them, and it laughs and runs. Called for everybody who sees it, while it runs too.
function P.zoneSeen(p, m)
    if not T.counts(p) then return end           -- an admin with god mode and so on: it doesn't stir
    local key = T.playerKey(p)
    if not P.buffed(key) then
        P.sighted(p, m.victim, true)
        P.lurkSeen(p)
    end
    if m.lurk.open then return end
    if m.lurk.rec then
        P.log("zone " .. m.lurk.rec.zone .. ": " .. key .. " met its Mimic")
        local rec = m.lurk.rec
        m.lurk.open = true                       -- before drop: that one takes away only a Mimic nobody saw
        drop(rec)
    end
    P.lurkOpen(m.victim, { x = p:getX(), y = p:getY() })
end

local function lookAt(rec, z)
    local m = host(rec)
    local copies = setting(z, "copies") == 1
    if not P.isNight() then
        if m and not m.lurk.open then
            local p = T.findPlayer(rec.host)
            if p and P.inSight(rec.x + 0.5, rec.y + 0.5, rec.z) then P.burst(m.zed, p) end          -- an admin with god mode looks at it: never just gone
            P.unlurk(rec.host, "the night is over")
        end
        return
    end
    if m then
        -- it is held by a player who has something else coming now, or it may copy since an admin said so
        if copies or P.hauntOf(rec.host).stage == 2 or P.buffed(rec.host) then P.unlurk(rec.host, copies and "it may copy now" or "that player is out of it") end
        return
    end
    if getCell():getGridSquare(rec.x, rec.y, 0) == nil then return end
    local p = nearest(rec, copies and C.COPY or C.BODY)
    if p == nil or not settle(rec, z) or P.inSight(rec.x + 0.5, rec.y + 0.5, rec.z) then return end      -- never out of thin air
    if T.dist(p:getX(), p:getY(), rec.x + 0.5, rec.y + 0.5) > C.COPY then return end                       -- the tile is another one now
    if copies then return becomeCopy(rec, p) end
    local dx, dy = facing(rec)
    m = P.lurkZone(p, rec.x, rec.y, rec.z, dx, dy)
    if m == nil then return end
    m.lurk.rec, rec.host = rec, m.victim
    P.log("zone " .. rec.zone .. ": its Mimic stands at " .. rec.x .. "," .. rec.y .. "," .. rec.z)
end

function P.zoneTick(now)
    if S.data == nil or S.disabled or not T.cfg("Mimics") or now - lastLook < C.LOOK then return end
    lastLook = now
    local all = {}
    for i, r in ipairs(list()) do all[i] = r end
    for _, r in ipairs(all) do
        local z = zones()[r.zone]
        if z then lookAt(r, z) end
    end
end

local failed = nil
local function safely(what, ...)
    local ok, err = pcall(what, ...)
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end
Events.OnTick.Add(function() safely(P.zoneTick, T.now()) end)
Events.OnServerStarted.Add(function() safely(start) end)
Events.OnGameStart.Add(function() if not isServer() then safely(start) end end)
