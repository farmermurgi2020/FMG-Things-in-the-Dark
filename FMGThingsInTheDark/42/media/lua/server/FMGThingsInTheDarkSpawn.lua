-- FMG Things in the Dark: Angel Spawn Zones (server side; also runs in single player). RM-34.
-- Owner, 2026-12-31: at every restart, never during play, a zone with fewer gravestones than its maximum gets one more. A
-- basement room with the zone's chance, else ground level; below ground only inside rooms players can get to. A map reset
-- takes the zone's Angels with it. The gravestones the vanilla map has are never touched and don't count.
-- Nothing is loaded at startup, so a place is only picked then ("plan", saved in data.plans) and the gravestone is put
-- down when somebody comes near and the area loads. The spot is checked there; a bad one is swapped for one close by.
if isClient() then return end

local T = FMGThingsInTheDark
T.Server = T.Server or {}
local S = T.Server
local W = {}
S.Spawn = W

W.PURPOSE = "angelSpawn"
W.CHUNK = 8                 -- tiles per piece of saved map
W.LOOK_MS = 1000            -- how often the plans are looked at
W.AWAY_TILES = 10           -- never put down this close to a player who counts, on the same floor
W.NEAR_TRIES = 40           -- other tiles close to the picked one, before another place in the zone is picked
W.NEAR_TILES = 12
W.MAX_MOVES = 5             -- a basement place moved this often without success: ground level instead
W.WAIT_MS = 5000            -- part of the way there isn't loaded yet: look again after this
W.SEARCH_MS = 4             -- the check for a way out: per tick,
W.SEARCH_MAX = 3000         -- and at most this many tiles
W.rooms = {}                -- zone id -> basement rectangles, read at startup (not saved)
W.search = nil
local lastLook = 0

local SIDES = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
local RING = { { 0, -1 }, { 1, -1 }, { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 } }

local function square(x, y, z)
    local cell = getCell()
    return cell and cell:getGridSquare(x, y, z) or nil
end

local function setting(z, id)
    return T.zoneSetting(z, id)
end

local function plans()
    local data = S.getData()
    data.plans = data.plans or {}
    return data.plans, data
end

-- Picking places at startup ------------------------------------------------------------------------
-- Every room rectangle in the zone on a floor that fits (basements; upstairs for the Mimics), cut to its edges. Asked map cell by map cell: over a larger area the game's own
-- call skips rooms (step 0, 2026-12-31: 703 of 2275 in Muldraugh). A room across a cell border comes up twice.
-- "emptyoutside" is the map's name for balconies and pieces of roof: no rooms (hosted run 2026-12-31: a Mimic was given a place on a roof).
function W.roomsIn(z, fits)
    local list, seen, tiles = {}, {}, 0
    local grid = getWorld():getMetaGrid()
    for cy = math.floor(z.y1 / T.CELL), math.floor(z.y2 / T.CELL) do
        for cx = math.floor(z.x1 / T.CELL), math.floor(z.x2 / T.CELL) do
            local ax, ay = math.max(z.x1, cx * T.CELL), math.max(z.y1, cy * T.CELL)
            local bx, by = math.min(z.x2, cx * T.CELL + T.CELL - 1), math.min(z.y2, cy * T.CELL + T.CELL - 1)
            local rooms = ArrayList.new()
            grid:getRoomsIntersecting(ax, ay, bx - ax + 1, by - ay + 1, rooms)
            for i = 0, rooms:size() - 1 do
                local room = rooms:get(i)
                local floor = room:getZ()
                if fits(floor) and room:getName() ~= "emptyoutside" then
                    local rects = room:getRects()
                    for j = 0, rects:size() - 1 do
                        local c = rects:get(j)
                        local key = c:getX() .. "," .. c:getY() .. "," .. floor .. "," .. c:getW() .. "," .. c:getH()
                        local x1, y1 = math.max(c:getX(), z.x1), math.max(c:getY(), z.y1)
                        local x2, y2 = math.min(c:getX() + c:getW() - 1, z.x2), math.min(c:getY() + c:getH() - 1, z.y2)
                        if not seen[key] and x1 <= x2 and y1 <= y2 then
                            seen[key] = true
                            local n = (x2 - x1 + 1) * (y2 - y1 + 1)
                            tiles = tiles + n
                            list[#list + 1] = { x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = floor, n = n }
                        end
                    end
                end
            end
        end
    end
    return { list = list, tiles = tiles }
end
function W.basements(z) return W.roomsIn(z, function(floor) return floor < 0 end) end

local function basementTile(rects, total)
    if total <= 0 then return nil end
    local roll = ZombRand(total)
    for _, c in ipairs(rects) do
        if roll < c.n then
            local w = c.x2 - c.x1 + 1
            return c.x1 + roll % w, c.y1 + math.floor(roll / w), c.z
        end
        roll = roll - c.n
    end
    return nil
end

W.roomTile = basementTile

local function pick(plan, z, basement)
    local x, y, floor
    if basement then
        local rooms = W.rooms[plan.zone]
        if rooms then x, y, floor = basementTile(rooms.list, rooms.tiles) end
    end
    if x == nil then
        x, y, floor = z.x1 + ZombRand(z.x2 - z.x1 + 1), z.y1 + ZombRand(z.y2 - z.y1 + 1), 0
    end
    plan.x, plan.y, plan.z, plan.tries = x, y, floor, 0
end

-- How many a zone has: on the map (awake or asleep), and picked but not put down yet.
function W.count(id)
    local placed, waiting = 0, 0
    for _, a in pairs(S.getData().angels) do if a.zone == id then placed = placed + 1 end end
    for _, p in ipairs(plans()) do if p.zone == id then waiting = waiting + 1 end end
    return placed, waiting
end

-- Plans that no longer fit their zone (deleted, redrawn, another purpose, a lower maximum) go. Gravestones already on
-- the map stay. Also called when an admin changes a zone.
function W.tidy()
    local list, data = plans()
    local keep, waiting = {}, {}
    for _, p in ipairs(list) do
        local z = data.zones[p.zone]
        local fits = z ~= nil and z.purpose == W.PURPOSE and p.x >= z.x1 and p.x <= z.x2 and p.y >= z.y1 and p.y <= z.y2
        if fits then
            waiting[p.zone] = (waiting[p.zone] or 0) + 1
            local placed = W.count(p.zone)
            fits = placed + waiting[p.zone] <= setting(z, "max")
        end
        if fits then keep[#keep + 1] = p else T.log("zone " .. tostring(p.zone) .. ": planned gravestone at " .. p.x .. "," .. p.y .. "," .. p.z .. " dropped") end
    end
    data.plans = keep
    W.search = nil
end

-- A zone gravestone whose piece of map is no longer saved went with a map reset (FMG Soft Reset Tool): it is made anew,
-- while the list of Angels in the mod's data stays. Pieces of map the reset kept keep their Angels. One that a player
-- put somewhere goes the same way (owner, 2026-12-31); the map's own gravestones are back at their places, asleep.
local function dropReset()
    local list = {}
    for _, a in pairs(S.getData().angels) do
        local file = "map/" .. math.floor(a.hx / W.CHUNK) .. "/" .. math.floor(a.hy / W.CHUNK) .. ".bin"
        if not checkSaveFileExists(file) then list[#list + 1] = a end
    end
    for _, a in ipairs(list) do
        if (a.zone or a.moved) and not S.Angel.graveAt(a.hx, a.hy, a.hz) then
            S.Angel.forget(a, (a.zone and "zone " .. a.zone or "placed by a player") .. ": its piece of the map was reset")
        else S.Angel.homeReset(a) end
    end
end

function W.start()
    if S.data == nil or S.disabled or not T.cfg("Enabled") then return end
    local t0 = T.now()
    dropReset()
    W.tidy()
    local list, data = plans()
    for id, z in pairs(data.zones) do
        if z.purpose == W.PURPOSE then
            local placed, waiting = W.count(id)
            local max, chance = setting(z, "max"), setting(z, "basement")
            local add = placed + waiting < max
            local plan = nil
            if add or waiting > 0 then W.rooms[id] = W.basements(z) end
            if add then
                plan = { zone = id, moves = 0 }
                pick(plan, z, ZombRand(100) < chance)
                list[#list + 1] = plan
            end
            T.log("spawn zone " .. id .. " \"" .. z.name .. "\": " .. placed .. " on the map, " .. waiting .. " waiting, maximum " .. max
                .. (W.rooms[id] and ("; " .. W.rooms[id].tiles .. " basement tiles") or "")
                .. (plan and ("; one more at " .. plan.x .. "," .. plan.y .. "," .. plan.z) or "; nothing added"))
        end
    end
    T.log("spawn zones checked in " .. (T.now() - t0) .. " ms")
end

-- Putting them down ----------------------------------------------------------------------------------
-- Would a gravestone here shut a way? The tiles you can step to from it must still reach each other round it: not in a
-- doorway, a one-tile corridor or at the foot of stairs.
function W.blocksWay(sq)
    local A = S.Angel
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local open, n = {}, 0
    for i = 1, 4 do
        local d = SIDES[i]
        local s = square(x + d[1], y + d[2], z)
        if s and ((s:HasStairs() and not sq:isWallTo(s)) or A.stepOpen(sq, s, d[1], d[2])) then
            open[i * 2 - 1] = true      -- its place in RING
            n = n + 1
        end
    end
    if n == 0 then return true end
    local ring = {}
    for i, d in ipairs(RING) do ring[i] = square(x + d[1], y + d[2], z) or false end
    local first
    for i = 1, 8 do if open[i] then first = i break end end
    local met = { [first] = true }
    for _, way in ipairs({ 1, -1 }) do
        local i = first
        for _ = 1, 7 do
            local j = i + way
            if j > 8 then j = 1 elseif j < 1 then j = 8 end
            local a, b = ring[i], ring[j]
            if not (a and b and A.standable(a) and A.stepOpen(a, b, RING[j][1] - RING[i][1], RING[j][2] - RING[i][2])) then break end
            met[j] = true
            i = j
        end
    end
    for i in pairs(open) do if not met[i] then return true end end
    return false
end

-- A road: the pedestal an Angel leaves behind would stand in everybody's way there (owner, 2027-01-01). By its asphalt (streets and car parks), or
-- by the map's own marking of the roads, type "Nav", which knows the dirt roads too. Pavements are fine.
function W.isRoad(sq)
    local floor = sq:getFloor()
    local sprite = floor and floor:getSprite()
    local name = sprite and sprite:getName()
    if name and string.find(name, "blends_street_", 1, true) == 1 then return true end
    local marks = getWorld():getMetaGrid():getZonesAt(sq:getX(), sq:getY(), 0)
    for i = 0, marks and marks:size() - 1 or -1 do
        if marks:get(i):getType() == "Nav" then return true end
    end
    return false
end

-- Is this tile good enough to look for a way out from it? Returns a reason when not.
local function badTile(sq, floor)
    if not S.Angel.standable(sq) then return "not free" end
    if sq.isWaterSquare and sq:isWaterSquare() then return "water" end
    if floor < 0 and not sq:isInARoom() then return "not in a room" end
    if floor == 0 and W.isRoad(sq) then return "a road" end
    if sq:isVehicleIntersecting() then return "a vehicle" end
    if SafeHouse and SafeHouse.getSafeHouse(sq) then return "a safehouse" end
    if W.blocksWay(sq) then return "would block the way" end
    return nil
end

-- Can players get here? Below ground: stairs must be reachable; on the ground: the open air. Doors count as open.
-- Spread over ticks. Result: "yes", "no", or "wait" (part of it isn't loaded).
local function newSearch(plan, sq)
    return { plan = plan, sq = sq, x = sq:getX(), y = sq:getY(), z = sq:getZ(), list = { sq }, at = 1,
        seen = { [sq:getX() .. "," .. sq:getY()] = true } }
end

local function runSearch(s, untilMs)
    local A = S.Angel
    if square(s.x, s.y, s.z) ~= s.sq then return "wait" end
    while s.at <= #s.list do
        local sq = s.list[s.at]
        s.at = s.at + 1
        if s.z >= 0 and sq:isOutside() then return "yes" end
        local x, y = sq:getX(), sq:getY()
        for _, d in ipairs(SIDES) do
            local nx, ny = x + d[1], y + d[2]
            local k = nx .. "," .. ny
            if not s.seen[k] then
                local n = square(nx, ny, s.z)
                if n == nil then
                    -- below ground there is nothing between the rooms: only a missing ground floor means "not loaded"
                    if square(nx, ny, 0) == nil then s.unknown = true end
                elseif s.z < 0 and n:HasStairs() and not sq:isWallTo(n) then
                    return "yes"
                elseif A.stepOpen(sq, n, d[1], d[2]) then
                    s.seen[k] = true
                    s.list[#s.list + 1] = n
                end
            end
        end
        if #s.list > W.SEARCH_MAX then return "no" end
        if T.now() >= untilMs then return s.at > #s.list and (s.unknown and "wait" or "no") or nil end
    end
    return s.unknown and "wait" or "no"
end

-- The next tile to try for a plan: the picked one, then others close by, then another place in the zone.
local function nextTile(plan, z)
    plan.tries = (plan.tries or 0) + 1
    if plan.tries == 1 then return plan.x, plan.y end
    if plan.tries > W.NEAR_TRIES then
        plan.moves = (plan.moves or 0) + 1
        local old = plan.x .. "," .. plan.y .. "," .. plan.z
        pick(plan, z, plan.z < 0 and plan.moves < W.MAX_MOVES)
        T.log("zone " .. plan.zone .. ": no good tile round " .. old .. " (" .. tostring(plan.why) .. "); now " .. plan.x .. "," .. plan.y .. "," .. plan.z)
        return nil
    end
    local r = W.NEAR_TILES
    if plan.z < 0 then
        local close, n = {}, 0
        for _, c in ipairs(W.rooms[plan.zone] and W.rooms[plan.zone].list or {}) do
            if c.z == plan.z and c.x1 <= plan.x + r and c.x2 >= plan.x - r and c.y1 <= plan.y + r and c.y2 >= plan.y - r then
                close[#close + 1] = c
                n = n + c.n
            end
        end
        local x, y = basementTile(close, n)
        return x, y
    end
    local x, y = plan.x - r + ZombRand(r * 2 + 1), plan.y - r + ZombRand(r * 2 + 1)
    return math.max(z.x1, math.min(z.x2, x)), math.max(z.y1, math.min(z.y2, y))
end

local function playerClose(x, y, z)
    for _, p in ipairs(T.hunters()) do
        if math.floor(p:getZ()) == z and T.dist(p:getX(), p:getY(), x, y) < W.AWAY_TILES then return true end
    end
    return false
end

-- It looks toward an open tile, not at a wall.
local function facingFor(sq)
    local open = {}
    for _, f in ipairs({ "S", "E", "N", "W" }) do
        local d = T.FACING_STEP[f]
        local n = square(sq:getX() + d[1], sq:getY() + d[2], sq:getZ())
        if n and S.Angel.stepOpen(sq, n, d[1], d[2]) then open[#open + 1] = f end
    end
    return #open > 0 and open[ZombRand(#open) + 1] or "S"
end

local function place(plan, sq)
    local a = S.Angel.placeGrave(sq, facingFor(sq), plan.zone)
    if a == nil then return end
    local list = plans()
    for i, p in ipairs(list) do if p == plan then table.remove(list, i) break end end
    T.log("zone " .. plan.zone .. ": gravestone put down at " .. a.homeKey .. ", facing " .. a.facing .. " (Angel " .. a.id .. ")")
end

function W.tick(now)
    local s = W.search
    if s then
        local result = runSearch(s, now + W.SEARCH_MS)
        if result == nil then return end
        W.search = nil
        local plan = s.plan
        -- the check took some ticks: a player may have come close, or something may stand there now
        if result == "yes" and square(s.x, s.y, s.z) == s.sq and not playerClose(s.x, s.y, s.z) and not badTile(s.sq, s.z) then
            place(plan, s.sq)
        elseif result == "no" then
            plan.why = "no way for players to get there"
        else
            plan.tries = math.max(0, plan.tries - 1)
            plan.waitMs = now + W.WAIT_MS
        end
        return
    end
    if now - lastLook < W.LOOK_MS then return end
    lastLook = now
    local list, data = plans()
    for _, plan in ipairs(list) do
        local z = data.zones[plan.zone]
        -- times are of this session: a value from before a restart can't hold it up
        local waiting = plan.waitMs and plan.waitMs > now and plan.waitMs - now <= W.WAIT_MS
        if z and not waiting and square(plan.x, plan.y, 0) and not playerClose(plan.x, plan.y, plan.z) then
            for _ = 1, 5 do
                local x, y = nextTile(plan, z)
                if x == nil then break end
                -- the zone may have been redrawn since its rooms were read
                local inside = x >= z.x1 and x <= z.x2 and y >= z.y1 and y <= z.y2
                local sq = inside and square(x, y, plan.z) or nil
                if sq and not playerClose(x, y, plan.z) then
                    plan.why = badTile(sq, plan.z)
                    if plan.why == nil then
                        W.search = newSearch(plan, sq)
                        return
                    end
                elseif sq == nil then
                    plan.why = "no floor there"
                end
            end
        end
    end
end

-- For the Zone Manager: where a zone's gravestones are. w: not put down yet.
function W.spots(id)
    local list = {}
    for _, a in pairs(S.getData().angels) do if a.zone == id then list[#list + 1] = { x = a.hx, y = a.hy, z = a.hz } end end
    for _, p in ipairs(plans()) do if p.zone == id then list[#list + 1] = { x = p.x, y = p.y, z = p.z, w = true } end end
    return list
end

local function begin()
    local ok, err = pcall(W.start)
    if not ok then T.log("spawn zone check failed: " .. tostring(err)) end
end
-- The room list is still empty at OnInitGlobalModData (step 0). Single player has no server start: each load counts.
Events.OnServerStarted.Add(begin)
Events.OnGameStart.Add(function() if not isServer() then begin() end end)
