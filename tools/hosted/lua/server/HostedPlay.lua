-- TEST ONLY (RM-33). The server's side of the scenes in client/HostedPlay.lua: Angels put where a test needs them, the taken body, items.
if not isServer() then return end
local H = FMGHosted
local T = FMGThingsInTheDark
local S, A, P = T.Server, T.Server.Angel, T.MimicProbe
local function answer(p, command, args) sendServerCommand(p, "FMGHosted", command, args) end

-- Angels --------------------------------------------------------------------------------------------
-- Only those whose home is on the test site: the map's own gravestones are left alone.
local function ours()
    local list = {}
    for _, a in pairs(S.getData().angels) do if H.siteHas(a.hx, a.hy) then table.insert(list, a) end end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end
-- A gravestone put there by the kit gets its Angel the way one placed by a player does; otherwise only when the area loads again (run of 2026-12-29).
function H.onGrave(sq, f) A.ensure(sq:getX(), sq:getY(), sq:getZ(), f, "hosted test") end
local hold = {}                          -- Angel id -> until when it counts as looked at
-- One that is out already, as a statue on that square, as the mod's own checks do it (tools/sim/sim.lua). hold = ms it is kept still.
function H.commands.angel(p, a)
    local x, y = H.world(a.x, a.y)
    local one = A.ensure(x, y, 0, a.f, "hosted test")
    one.state, one.px, one.py, one.pz, one.look, one.sf = "out", x, y, 0, a.look or "calm", a.f
    A.run[one.id] = { seen = {}, form = "pending", moved = 0, chordArmed = true, lastSeenMs = T.now() }
    hold[one.id] = T.now() + (a.hold or 0)
end
function H.commands.holdall(p, a) for _, one in ipairs(ours()) do hold[one.id] = T.now() + a.ms end end
local function noAngels()
    hold = {}
    for _, a in ipairs(ours()) do
        if a.state ~= "dormant" then A.goHome(a, "hosted test over") end
        A.forget(a, "hosted test over")
    end
end
-- Pieces and gravestones that stand on the site: a second statue or a lost gravestone would show here.
function H.commands.count(p, a)
    local statues, graves, looks = 0, 0, ""
    local x0, y0 = H.world(0, 0)
    for x = x0, x0 + H.SITE - 1 do for y = y0, y0 + H.SITE - 1 do
        local sq = getCell():getGridSquare(x, y, 0)
        local list = sq and sq:getObjects()
        for i = 0, (list and list:size() or 0) - 1 do
            local o = list:get(i)
            if T.isPiece(o) then
                if not T.isPedestal(o) then statues, looks = statues + 1, looks .. T.spriteName(o) .. "@" .. (x - x0) .. "," .. (y - y0) .. ";" end
            elseif T.isGrave(o) then graves = graves + 1 end
        end
    end end
    H.emit("count", { label = a.label, statues = statues, graves = graves, looks = looks == "" and "-" or looks })
end

-- How often a random spot of the map is one an Angel can send somebody to: the mod draws 300 (Grab.lua, pickSpot; none found in the run of 2026-12-29).
function H.commands.grid(p)
    local grid, hits = getWorld():getMetaGrid(), 0
    local x1, x2, y1, y2 = grid:getMinX(), grid:getMaxX(), grid:getMinY(), grid:getMaxY()
    for _ = 1, 30000 do if grid:getCellData(ZombRand(x1, x2 + 1), ZombRand(y1, y2 + 1)) ~= nil then hits = hits + 1 end end
    H.emit("grid", { x1 = x1, x2 = x2, y1 = y1, y2 = y2, tries = 30000, hits = hits })
end

-- The taken body ------------------------------------------------------------------------------------
local function husk()
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if not z:isDead() and z:getModData().fmgTitDHusk ~= nil then return z end
    end
end
function H.commands.nohusk()
    for _ = 1, 5 do
        local z = husk()
        if z == nil then return end
        z:removeFromWorld()
        z:removeFromSquare()
    end
end
function H.beforeWipe()
    noAngels()
    H.commands.nohusk()
    if P.mimicOut() then P.mimicRemove("hosted test") end
    if T.forgetMirrors then T.forgetMirrors() end
end
function H.commands.mirrors() if T.forgetMirrors then T.forgetMirrors() end end

-- Items ---------------------------------------------------------------------------------------------
local gear = {}
function H.commands.give(p, a)
    local it = p:getInventory():AddItem(a.kind)
    if a.rounds then
        if it.setContainsClip and a.clip then it:setContainsClip(true) end
        it:setCurrentAmmoCount(a.rounds)
        it:setRoundChambered(true)
    end
    sendAddItemToContainer(p:getInventory(), it)
    if instanceof(it, "HandWeapon") then          -- in the hand on the server too: a body gets a copy of what the server sees there
        p:setPrimaryHandItem(it)
        sendEquip(p)
    end
    gear[a.key] = it:getID()
    answer(p, "gave", { key = a.key, id = it:getID() })
end
-- FMG-RNGesus: level 20 and nothing on it, as its own hosted tests set an item up.
function H.commands.level(p, a)
    local R = FMG_RNGesus
    for key, id in pairs(gear) do
        local it = p:getInventory():getItemById(id)
        if it and R then
            it:getModData().RNGesus = { v = R.SCHEMA_VERSION, lvl = 20, xp = 0, pts = 0, slots = 0, spawnSlots = 0, spent = 0, xpBy = {}, quirks = {}, curses = {}, skills = {} }
            R.Core.applyAll(it)
            R.Net.push(p, it)
        end
    end
end
function H.commands.itemxp(p, a)
    local R = FMG_RNGesus
    for key, id in pairs(gear) do
        local it = p:getInventory():getItemById(id)
        local d = it and R and R.Core.peekData(it)
        H.emit("itemxp", { label = a.label, item = key, there = d ~= nil, lvl = d and d.lvl or -1, xp = d and d.xp or -1, need = d and R.Core.xpForNextLevel(d.lvl) or -1 })
    end
end

-- Readings ------------------------------------------------------------------------------------------
local function angelsNow()
    local list, x0, y0 = {}, H.world(0, 0)
    for _, a in ipairs(ours()) do
        local x, y = A.position(a)
        local r = A.run[a.id]
        list[#list + 1] = { id = a.id, state = a.state, awake = a.state == "out" or r ~= nil and r.countdownMs ~= nil, form = r and r.form or "-", x = x - x0, y = y - y0, look = a.look or "-", f = a.sf or a.facing or "-", trap = a.trap and (a.trap.angel and "angel" or "mirror") or "no" }
    end
    return list
end
local before = H.onServerSample
local site = false
local was = H.commands.site
function H.commands.site(p, a) was(p, a) local x = pcall(H.world, 0, 0) site = x end
function H.onServerSample(p)
    local s = before(p)
    if not site then return s end
    s.angels = ""
    for _, a in ipairs(angelsNow()) do
        s.angels = s.angels .. string.format("%d:%s:%s:%.1f:%.1f:%s:%s:%s;", a.id, a.state == "dormant" and a.awake and "waking" or a.state, a.form, a.x, a.y, a.look, a.f, a.trap)
    end
    if s.angels == "" then s.angels = "-" end
    local z = husk()
    local x0, y0 = H.world(0, 0)
    if z then s.hx, s.hy, s.hz = z:getX() - x0, z:getY() - y0, z:getZ() end
    return s
end
local at, seenHusk = 0, nil
Events.OnTick.Add(function()
    if not site then return end
    local now = getTimestampMs()
    local list = getOnlinePlayers()
    local p = list and list:size() > 0 and list:get(0) or nil
    if p == nil then return end
    for id, till in pairs(hold) do
        if now < till and S.getData().angels[id] then A.markSeen(id, T.playerKey(p)) else hold[id] = nil break end
    end
    if now - at < 100 then return end
    at = now
    local z = husk()
    local x0, y0 = H.world(0, 0)
    if z and z ~= seenHusk then
        seenHusk = z
        local items, names = z:getInventory():getItems(), ""
        for i = 0, items:size() - 1 do names = names .. items:get(i):getFullType() .. "," end
        H.emit("husk", { items = names == "" and "-" or names })
    end
    answer(p, "now", { angels = angelsNow(), hx = z and z:getX() - x0, hy = z and z:getY() - y0 })
end)
