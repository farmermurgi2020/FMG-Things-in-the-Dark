-- TEST ONLY (RM-33). Puts up the buildings of HostedPlans.lua on a cleared patch of forest of the test world, and takes them away again.
-- The scene asks for "site" (a place) and "build" (a plan); everything is done a little each tick, then the player's game is told how many objects stand there.
if not isServer() then return end
local H = FMGHosted
local TOP = 8                            -- floors looked at
local site, job, things, forward = nil, nil, {}, nil

local function answer(p, command, args) sendServerCommand(p, "FMGHosted", command, args) end
local function square(x, y, z) return getCell():getGridSquare(site.x + x, site.y + y, z) end
function H.world(x, y) return site.x + x, site.y + y end
function H.siteHas(x, y) return site ~= nil and x >= site.x and y >= site.y and x < site.x + H.SITE and y < site.y + H.SITE end

function H.commands.site(p, a)
    local x0, y0 = math.floor(a.x) - H.SITE / 2, math.floor(a.y) - H.SITE / 2
    local why = nil
    for x = x0 - 2, x0 + H.SITE + 1 do for y = y0 - 2, y0 + H.SITE + 1 do
        local sq = getCell():getGridSquare(x, y, 0)
        if sq == nil then why = why or "not loaded"
        elseif sq:getBuilding() ~= nil or sq:getRoom() ~= nil then why = why or "a building"
        elseif sq:getProperties():has(IsoFlagType.water) then why = why or "water"
        elseif sq:getFloor() == nil then why = why or "no ground" end
    end end
    if why == nil then site = { x = x0, y = y0 } end
    H.emit("site", { x = x0, y = y0, ok = why == nil, why = why or "-" })
    answer(p, "site", { ok = why == nil, x = x0, y = y0 })
end

-- Everything but the ground goes: last object first, so both sides count the same way.
local function wipe(sq, z)
    local list = sq:getObjects()
    for i = list:size() - 1, 0, -1 do
        local o = list:get(i)
        if z > 0 or not o:isFloor() then sq:transmitRemoveItemFromSquare(o) end
    end
    local bodies = sq:getDeadBodys()
    for i = bodies:size() - 1, 0, -1 do sq:removeCorpse(bodies:get(i), false) end
end
local function wiping()
    local n = 0
    while job.z <= TOP and n < 200 do
        local sq = square(job.x, job.y, job.z)
        if sq then wipe(sq, job.z) end
        n, job.x = n + 1, job.x + 1
        if job.x >= H.SITE then job.x, job.y = 0, job.y + 1 end
        if job.y >= H.SITE then job.y, job.z = 0, job.z + 1 end
    end
    return job.z > TOP
end

local MAKE = {}
local function plain(sq, name)
    local o = IsoObject.new(getCell(), sq, name)
    sq:AddTileObject(o)
    return o
end
function MAKE.door(sq, m)
    plain(sq, H.TILE.doorway[m.edge]):transmitCompleteItemToClients()
    local d = IsoDoor.new(getCell(), sq, H.TILE.door[m.edge], m.edge == "N")
    d:setHealth(m.health or 500)
    d:setIsLocked(m.locked == true)
    sq:AddSpecialObject(d)
    return d
end
function MAKE.window(sq, m)
    plain(sq, H.TILE.frame[m.edge]):transmitCompleteItemToClients()
    local w = IsoWindow.new(getCell(), sq, getSprite(H.TILE.window[m.edge]), m.edge == "N")
    sq:AddSpecialObject(w)
    w:transmitCompleteItemToClients()
    if m.boards then
        local b = IsoBarricade.AddBarricadeToObject(w, true)
        if b == nil then error("no boards on the window") end
        for _ = 1, m.boards do b:addPlank(nil, nil) end
        b:transmitCompleteItemToClients()
    end
    return w, true
end
function MAKE.built(sq, m)
    local o = IsoThumpable.new(getCell(), sq, H.TILE.built[m.edge], m.edge == "N", {})
    o:setMaxHealth(m.health)
    o:setHealth(m.health)
    o:setIsThumpable(true)
    sq:AddSpecialObject(o)
    return o
end
function MAKE.fence(sq, m) return plain(sq, H.TILE[m.sprite][m.edge]) end
function MAKE.stairs(sq, m) return plain(sq, m.sprite) end
function MAKE.grave(sq, m)
    if H.onGrave then H.onGrave(sq, m.sprite) end
    return plain(sq, H.TILE.grave[m.sprite])
end
function MAKE.tree(sq)
    local ok, o = pcall(function() return IsoTree.new(sq, H.TILE.tree) end)
    if not ok or o == nil then return plain(sq, H.TILE.tree) end
    sq:AddTileObject(o)
    return o
end
local function put(kind, x, y, z, m)
    local wx, wy = H.world(x, y)
    local sq = getCell():getGridSquare(wx, wy, z) or getCell():createNewGridSquare(wx, wy, z, true)
    if sq == nil then error("no square for " .. kind) end
    local o, sent
    if MAKE[kind] then o, sent = MAKE[kind](sq, m)
    else
        local t = H.TILE[kind]
        o = plain(sq, type(t) == "table" and t[m.edge] or t)
    end
    if (kind == "crate" or kind == "counter" or kind == "fridge") and o:getContainer() == nil then o:createContainersFromSpriteProperties() end
    if m.item and o:getContainer() then o:getContainer():AddItem(m.item) end
    if not sent then o:transmitCompleteItemToClients() end
    if m.tag then things[m.tag] = { o = o, sq = sq, x = x, y = y, z = z } end
    job.squares[sq] = true
end

local function count()
    local n = 0
    for z = 0, TOP do for x = 0, H.SITE - 1 do for y = 0, H.SITE - 1 do
        local sq = square(x, y, z)
        if sq then n = n + sq:getObjects():size() end
    end end end
    return n
end

function H.commands.build(p, a)
    if site == nil then error("no site yet") end
    things = {}
    if H.beforeWipe then H.beforeWipe() end
    job = { p = p, a = a, x = 0, y = 0, z = 0, step = "wipe", squares = {} }
end
local function work()
    local now = getTimestampMs()
    if job.step == "wipe" then
        if not wiping() then return end
        answer(job.p, "wiped", site)
        job.step, job.at, job.list, job.i = "pause", now, {}, 1
        if H.PLANS[job.a.plan] == nil then error("no such plan") end
        H.PLANS[job.a.plan]({ put = function(kind, x, y, z, m) table.insert(job.list, { kind, x, y, z, m or {} }) end }, job.a)
    elseif job.step == "pause" then
        if now - job.at > 1500 then job.step = "put" end
    elseif job.step == "put" then
        for _ = 1, 60 do
            local l = job.list[job.i]
            if l == nil then
                for sq in pairs(job.squares) do sq:RecalcAllWithNeighbours(true) end
                job.step, job.at = "count", now
                return
            end
            put(l[1], l[2], l[3], l[4], l[5])
            job.i = job.i + 1
        end
    elseif now - job.at > 500 then
        local n = count()
        H.emit("built", { plan = job.a.plan, objects = n, put = #job.list })
        answer(job.p, "built", { plan = job.a.plan, n = n })
        job = nil
    end
end

-- What was given a name: every change of it.
local function look(tag, t)
    if getCell():getGridSquare(t.sq:getX(), t.sq:getY(), t.z) ~= t.sq then return end          -- unloaded: not broken
    local o = t.o
    local s = { tag = tag, gone = o:getObjectIndex() == -1 }
    if not s.gone then
        if o.getHealth and not instanceof(o, "IsoWindow") and (instanceof(o, "IsoDoor") or instanceof(o, "IsoThumpable")) then s.hp = o:getHealth() end
        if instanceof(o, "IsoDoor") then s.open, s.locked = o:IsOpen(), o:isLocked() or o:isLockedByKey() end
        if instanceof(o, "IsoWindow") then s.smashed, s.boards = o:isSmashed(), o:isBarricaded() end
    end
    local is = tostring(s.gone) .. tostring(s.hp) .. tostring(s.open) .. tostring(s.locked) .. tostring(s.smashed) .. tostring(s.boards)
    if is == t.was then return end
    t.was = is
    H.emit("thing", s)
    if job == nil and forward then answer(forward, "thing", s) end
end
function H.commands.toggle(p, a)
    local o = things[a.tag].o
    o:setIsLocked(false)
    o:ToggleDoorSilent()
    o:sync(1)
    o:getSquare():RecalcAllWithNeighbours(true)
end
function H.commands.take(p, a)          -- a thing away
    local t = things[a.tag]
    if t and t.o:getObjectIndex() ~= -1 then t.sq:transmitRemoveItemFromSquare(t.o) end
end
function H.commands.mirror(p)
    job = job or { squares = {} }
    put("mirror", 16, 12, 0, { tag = "mirror" })
    job = nil
end
-- What lies on that square.
function H.commands.lies(p, a)
    local list, names = square(a.x, a.y, 0):getWorldObjects(), ""
    for i = 0, list:size() - 1 do names = names .. (i > 0 and "," or "") .. list:get(i):getItem():getFullType() end
    H.emit("lies", { n = list:size(), names = names == "" and "-" or names })
end

-- The mod's own log lines, for the judges and for the scene, which waits for some of them.
local T = FMGThingsInTheDark
local log = T.log
function T.log(msg)
    log(msg)
    H.emit("log", { text = msg })
    if forward then answer(forward, "log", { t = tostring(msg) }) end
end

local healing, healAt = false, 0
function H.commands.heal(p, a) healing = a.on == true end
Events.OnClientCommand.Add(function(module, command, player) if module == "FMGHosted" then forward = player end end)

local failed = nil
Events.OnTick.Add(function()
    local ok, err = true, nil
    if job then
        ok, err = pcall(work)
        if not ok then
            H.emit("error", { text = "build " .. tostring(job.a and job.a.plan) .. ", " .. tostring(job.step) .. ", " .. tostring(job.i) .. ": " .. tostring(err) })
            job = nil
        end
    end
    for tag, t in pairs(things) do
        ok, err = pcall(look, tag, t)
        if not ok and failed ~= err then failed = err H.emit("error", { text = "thing " .. tag .. ": " .. tostring(err) }) end
    end
    if healing and forward and getTimestampMs() - healAt > 300 and not forward:isDead() then
        healAt = getTimestampMs()
        local parts = forward:getBodyDamage():getBodyParts()
        for i = 0, parts:size() - 1 do parts:get(i):RestoreToFullHealth() end
    end
end)
