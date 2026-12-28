-- TEST ONLY (RM-33). Runs one test in the world. It only does things and writes down what it sees; tools/hosted/tests.js decides
-- pass or fail from the numbers. A test = list of phases: { name, seconds at most, start(), done() }.
local H = FMGTitDHosted
H.tests = {}

local me = function() return getSpecificPlayer(0) end
local mimic = function() return FMGThingsInTheDark.MimicProbe end

-- A straight, free, open-air line of n + 1 squares near the player: x, y, dx, dy.
local function line(n)
    local px, py = math.floor(me():getX()), math.floor(me():getY())
    local function free(x, y)
        local sq = getCell():getGridSquare(x, y, 0)
        return sq ~= nil and sq:isFree(false) and sq:isOutside() and not sq:HasStairs()
    end
    for r = 0, 28 do
        for ox = -r, r do for oy = -r, r do
            if math.max(math.abs(ox), math.abs(oy)) == r then
                for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
                    local ok, x, y = true, px + ox, py + oy
                    for i = 0, n do
                        if not free(x + i * d[1], y + i * d[2]) then ok = false break end
                        if i > 0 and getCell():getGridSquare(x + (i - 1) * d[1], y + (i - 1) * d[2], 0):isBlockedTo(getCell():getGridSquare(x + i * d[1], y + i * d[2], 0)) then ok = false break end
                    end
                    if ok then return x, y, d[1], d[2] end
                end
            end
        end end
    end
end

-- HMD5 = the owner's MD5: M.A.D. from 10 tiles, panic full as long as it lasts, falling after it.
-- The Mimic stands still and the player walks up to it, so the choke can't come in between.
local X, Y, DX, DY
H.tests.HMD5 = {
    { "place", 6, function()
        X, Y, DX, DY = line(16)
        if X == nil then return "no open line of 17 squares near the spawn point" end
        me():teleportTo(X + 0.5, Y + 0.5, 0)
        H.emit("placed", { x = X, y = Y, dx = DX, dy = DY })
    end },
    { "spawn", 12, function()
        me():faceLocation(X + 15 * DX, Y + 15 * DY)
        mimic().toServer("spawn", { form = "copy", x = X + 15 * DX, y = Y + 15 * DY })
        mimic().toServer("set", { copying = false, fight = false })
    end, function() return mimic().nearMimic() ~= nil end, "the Mimic never appeared for the player" },
    { "far", 6 },
    { "walk", 20, function()
        ISTimedActionQueue.add(ISWalkToTimedAction:new(me(), getCell():getGridSquare(X + 7 * DX, Y + 7 * DY, 0)))
    end, function() local d = mimic().nearMimic() return d ~= nil and d <= 8.7 end, "the player didn't get within 9 tiles" },
    { "near", 20 },
    { "after", 35, function() mimic().toServer("remove", {}) end },
}

local phases, at, began, lastSample, ready, over = nil, 0, 0, 0, nil, nil

local function finish(why)
    over = getTimestampMs()
    H.emit("done", { why = why or "all phases ran" })
end

local function enter(now)
    at, began = at + 1, now
    local p = phases[at]
    if p == nil then return finish() end
    H.emit("phase", { name = p[1] })
    local problem = p[3] and p[3]()
    if problem then finish(problem) end
end

local function tick()
    local now, p = getTimestampMs(), me()
    if over then
        if now - over > 3000 then over = now + 600000 getCore():quitToDesktop() end
        return
    end
    if p == nil or ready == nil then return end
    if now - lastSample >= 500 then
        lastSample = now
        H.emit("sample", { phase = phases and phases[at] and phases[at][1] or "ready", d = mimic().nearMimic() or -1, mad = mimic().madLevel(),
            panic = H.panic(p), counts = FMGThingsInTheDark.counts(p), dead = p:isDead(), user = p:getUsername() })
    end
    if p:isDead() then return finish("the test player died") end
    if phases == nil then
        if now - ready < 10000 then return end
        if getAccessLevel() ~= "admin" then return finish("not an admin: " .. tostring(getAccessLevel())) end
        phases = H.tests[H.RUN.test]
        if phases == nil then return finish("no such test: " .. tostring(H.RUN.test)) end
        return enter(now)
    end
    local ph = phases[at]
    if ph[4] and ph[4]() then return enter(now) end
    if now - began >= ph[2] * 1000 then
        if ph[4] then return finish(ph[5]) end
        enter(now)
    end
end

Events.OnGameStart.Add(function()
    if not isClient() or H.RUN == nil then return end
    local p = me()
    p:setGodMod(false)
    p:setInvisible(false)
    p:setGhostMode(false)
    sendPlayerExtraInfo(p)
    ready = getTimestampMs()
    H.emit("joined", { user = p:getUsername(), x = p:getX(), y = p:getY() })
end)
Events.OnTick.Add(function()
    if H.RUN == nil then return end
    local ok, err = pcall(tick)
    if not ok and not over then finish("error in the test itself: " .. tostring(err)) end
end)
