-- FMG Things in the Dark: THE MIMIC, server part (also single player).
-- Owns the Mimics, one for each victim (owner, 2026-12-28): spawns and removes them, keeps their health, decides which damage counts, hurts
-- the victim. M is the one it is busy with just now: everything below is about that one, and with() says which it is.
if isClient() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local M = nil            -- { zed, victim, hp, delay, copying, form, mode }
local all = {}           -- every one that is out
local lastSweep, loadedAt = 0, T.now()

local function of(victim)
    for _, m in ipairs(all) do if m.victim == victim then return m end end
    return nil
end
-- Does something for that one; nil = for none yet.
local function with(m, what, ...)
    local was = M
    M = m
    local ok, result = pcall(what, ...)
    M = was and not was.gone and was or nil          -- it may have been removed meanwhile
    if not ok then error(result, 0) end
    return result
end
local killing = nil      -- while the game kills the zombie: the weapon its body gets

-- What survives a restart or its area unloading (MP15): { recs = { [victim] = { victim, x, y, z, hp, delay, form } }, left = { [look number] = { x, y } } }
local keepDouble, setDouble, foughtOff
local function saved() return ModData.getOrCreate("FMGTitDMimicProbe") end
local function waiting()
    local d = saved()
    d.recs = d.recs or {}
    if d.rec then d.recs[d.rec.victim], d.rec = d.rec, nil end          -- up to v0.5.42 there was only one
    return d.recs
end

local function allowed(player)
    if not isServer() then return true end
    return player ~= nil and player:getAccessLevel() == "admin"
end

local function tellAll(command, args, except)
    for _, p in ipairs(T.players()) do
        if p ~= except then P.toClient(p, command, args) end
    end
end

local function note(text, bad, hurt)
    P.log(text)
    tellAll("note", { t = text, bad = bad == true, hurt = hurt == true, victim = M and M.victim or nil })
end

P.DOOR_BLOW = 125                     -- a normal door has 500, a sturdy one 800 (owner, 2026-12-27; was 1000)
P.tellAll, P.note, P.savedProbe, P.allowed = tellAll, note, saved, allowed

local function remove(why, keep)
    if M == nil then return end
    local zed, victim = M.zed, M.victim
    if not keep then
        waiting()[victim] = nil
        if saved().left then saved().left[tostring(M.pid)] = nil end
    end
    for i = #all, 1, -1 do if all[i] == M then table.remove(all, i) end end
    M.gone = true
    M = nil
    P.zeds[victim] = nil
    if zed and not zed:isDead() then
        zed:removeFromWorld()
        zed:removeFromSquare()
    end
    P.log("removed (" .. why .. ")")
    tellAll("gone", { why = why, victim = victim })
end

local function freeSquare(x, y, z)
    for r = 0, 3 do
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local sq = getCell():getGridSquare(x + dx, y + dy, z)
                    if sq and sq:isFree(false) and not sq:HasStairs() then return sq end
                end
            end
        end
    end
    return nil
end

-- turned = the change up close, which shows in the other form from the first moment
local function state(now, turned)
    M.stateAt = now
    -- fought: zombies keep out of it (FMGThingsInTheDarkMimicProbeCrowd.lua); a shootout with the copy counts for half a minute
    local fought = M.form == "true" or (M.foughtAt ~= nil and now - M.foughtAt < 30000)
    tellAll("state", { turned = turned, fought = fought, fight = M.fight, show = M.show, kicks = M.kicks, id = M.zed:getOnlineID(), victim = M.victim, hp = M.hp, delay = M.delay, copying = M.copying, form = M.form, mode = M.mode, off = M.off, dawn = M.dawn ~= nil or nil, lurk = M.lurk, dying = M.dying ~= nil })
end

-- The Mutants (Workshop 3796669056) looks at every new zombie a moment later and makes a mutant of it when its look number is one of
-- those it claims (6 kinds, 0.4% each by default). A Mimic gets a number it doesn't claim; the look itself is taken off anyway.
P.LOOKS = 32768                       -- the lowest 15 bits of the look number are the variant, 1 to 500
function P.plainLook(zed)
    local C = PZTheMutants and PZTheMutants.Classification
    local pid = zed:getPersistentOutfitID()
    if C == nil or C.getTypeForVariant == nil then return pid end
    if pid == 0 then zed:getOutfitName() pid = zed:getPersistentOutfitID() end      -- single player: the number is only picked when asked for
    if pid == 0 then return pid end
    local variant = pid % P.LOOKS
    if variant < 0 then variant = variant + P.LOOKS end          -- the game's Lua keeps the minus sign (women's numbers)
    if C.getTypeForVariant(variant) == nil then return pid end
    for i = 1, 499 do
        local v = (variant - 1 + i) % 500 + 1
        if C.getTypeForVariant(v) == nil then
            P.log("The Mutants would have taken this zombie: look " .. variant .. " changed to " .. v)
            return pid - variant + v
        end
    end
    P.log("The Mutants claims every look there is: this Mimic may be turned into one of its own")
    return pid
end

local function spawn(player, args)
    if not (P.num(args.x, 0, 100000) and P.num(args.y, 0, 100000)) then return end
    if T.dist(args.x, args.y, player:getX(), player:getY()) > 42 then return end
    if not T.cfg("Mimics") then return note("Mimics are switched off in the sandbox settings", true) end
    M = of(T.playerKey(player))          -- everybody else's stays
    remove("a new one was asked for")
    local sq = freeSquare(math.floor(args.x), math.floor(args.y), math.floor(args.z or player:getZ()))
    if sq == nil then return note("no free square there", true) end
    local list = addZombiesInOutfit(sq:getX(), sq:getY(), sq:getZ(), 1, nil, player:isFemale() and 100 or 0)
    local zed = list and list:size() > 0 and list:get(0) or nil
    if zed == nil then return note("the game gave no zombie", true) end
    -- The game reuses killed zombies, and one of those can still be marked as sent to a player. It would then never be sent, and
    -- the Mimic would exist on the server only (test MP14).
    if isServer() then
        if zed:getOwner() ~= nil then P.log("a reused zombie, still marked as sent: mark cleared") end
        zed:setOwner(nil)
        zed:setOwnerPlayer(nil)
    end
    P.hold(zed)
    zed:setHealth(P.BODY_HP)
    -- the server puts clothes on a zombie at its death if it never did before: do it now, then take them off
    zed:dressInPersistentOutfitID(P.plainLook(zed))
    zed:getItemVisuals():clear()
    M = { zed = zed, victim = T.playerKey(player), hp = args.hp or 2 * T.cfg("MimicHealth"), max = 2 * T.cfg("MimicHealth"), delay = args.delay or T.cfg("MimicDelay"), copying = true, hunt = args.hunt,
        form = args.form or "copy", mode = args.lurk and "lurk" or "stand", lurk = args.lurk, fight = args.fight ~= false, kicks = args.kicks or 0 }
    M.pid, M.bornAt = zed:getPersistentOutfitID(), T.now()
    all[#all + 1] = M
    P.zeds[M.victim] = zed
    P.log(string.format("spawned at %d,%d,%d for %s", sq:getX(), sq:getY(), sq:getZ(), M.victim))
    state(T.now())
end
-- For stage 2 (FMGThingsInTheDarkMimicProbeHunt.lua).
function P.spawnFor(player, args) with(nil, spawn, player, args) end
function P.mimicRemove(why, victim) with(victim and of(victim) or not victim and all[1] or nil, remove, why) end
P.mimicOf = of
function P.mimicOut() return all[1], #all end

-- Dying: it takes its true form in a puff of smoke, falls, and becomes a body with an exact copy of the victim's weapon.
local function puff()
    local sq = M.zed:getCurrentSquare() or getCell():getGridSquare(M.zed:getX(), M.zed:getY(), M.zed:getZ())
    if sq then IsoFireManager.StartSmoke(getCell(), sq, true, 40, 300) end
end

local function startDying()
    local victim = T.findPlayer(M.victim)
    M.dying = T.now()
    M.form, M.mode, M.pin = "true", "stand", nil
    if victim then
        T.Server.itemXp(victim, T.cfg("MimicKillXp"), "Mimic killed")
        foughtOff(victim)
    end
    M.loot = P.exactCopy(victim and victim:getPrimaryHandItem())        -- on the run too (owner, 2026-12-27)
    if M.loot then
        note(string.format("its body gets a copy of your %s (extra data: yours %d, the copy %d)", M.loot:getName(),
            P.countData(victim:getPrimaryHandItem():getModData()), P.countData(M.loot:getModData())))
    end
    puff()
    state(T.now())
    if M.hunt then P.huntEnd(M.victim, "killed it") end
end

-- Up close (owner, 2026-12-26). The victim's game plays it and reports; what it does to the world happens here.
local function setMode(mode) M.mode, M.modeAt = mode, T.now() end

local function turn(to, work, crawl)
    if to == "true" and M.form == "copy" then
        M.form = "true"
        setMode(work and "work" or "pin")          -- work: only to break something, then a copy again
        local victim = T.findPlayer(M.victim)
        if not work and M.hunt and not (victim and victim:getVehicle() ~= nil) then P.huntStep(M.victim) end       -- at your car it never got its hands on you
    elseif to == "pin" and M.form == "true" and M.mode == "work" then          -- its victim came within reach
        setMode("pin")
        if M.hunt then P.huntStep(M.victim) end
        M.foughtAt = T.now()
        return state(T.now())
    elseif to == "copy" and M.form == "true" and (M.mode == "back" or M.mode == "work" or crawl and M.mode == "pin" and M.fight) then          -- crawl: in through a window, its victim not near
        M.form = "copy"
        setMode("stand")
    else return end
    M.foughtAt = T.now()
    puff()
    state(T.now(), true)
end

-- The weapon you lose lies on the floor, a real one: whoever comes first can take it, your own body included.
local function dropWeapon(player, id)
    local item = type(id) == "number" and player:getInventory():getItemById(id) or nil
    local sq = player:getCurrentSquare()
    if item == nil or sq == nil then return nil end
    player:setPrimaryHandItem(nil)
    player:setSecondaryHandItem(nil)
    player:removeAttachedItem(item)
    local lies = sq:AddWorldInventoryItem(item, 0.2, 0.7, 0, false)
    if lies and lies:getWorldItem() then
        lies:getWorldItem():setIgnoreRemoveSandbox(true)
        lies:getWorldItem():transmitCompleteItemToClients()
    end
    player:getInventory():Remove(item)
    if isServer() then sendRemoveItemFromContainer(player:getInventory(), item) end
    P.log("your " .. item:getFullType() .. " falls on the floor")
    return { id = id, x = sq:getX(), y = sq:getY(), z = sq:getZ() }
end

-- The head with a mouth that opens: on for the ending, off again after it.
local HEADS, BODIES = { [P.HEAD] = true }, { [P.BODY] = true, [P.THIN] = true, [P.DEAD] = true, [P.LIVE] = true, [P.CALM] = true, [P.LIVE_THIN] = true, [P.NONE] = true }
local function strip(player, types)
    local inv, n = player:getInventory(), P.undress(player, types)
    for what in pairs(types) do
        for _ = 1, 10 do
            local item = inv:getFirstTypeRecurse(what)
            if item == nil then break end
            local from = item:getContainer() or inv
            from:Remove(item)
            if isServer() then sendRemoveItemFromContainer(from, item) end
            n = n + 1
        end
    end
    if n > 0 and isServer() then P.toClient(player, "undress", types) end        -- the player's own game has to do it too
    return n
end
local function headOff(player) strip(player, HEADS) end

local function headOn(player)
    headOff(player)
    local item = player:getInventory():AddItem("Base." .. P.HEAD)
    if item == nil then return note("no head to open", true) end
    local skin = player:getHumanVisual():getSkinTextureIndex()
    item:getVisual():setTextureChoice(math.max(0, math.min(4, skin)) + (player:isFemale() and 5 or 0))
    if isServer() then sendAddItemToContainer(player:getInventory(), item) end
    player:setWornItem(item:getBodyLocation(), item)
    if isServer() then sendClothing(player, item:getBodyLocation(), item) end
    player:resetModelNextFrame()
end

local function pinOver(player, args)
    if M.mode ~= "pin" then return end
    M.foughtAt = T.now()
    if args.won == true then
        M.kicks = M.kicks + 1
        note("kicked off, " .. M.kicks .. " of " .. P.KICKS)
        setMode(M.kicks >= P.KICKS and "flee" or "back")
    else
        setMode("lost")
        M.weapon = dropWeapon(player, args.item)
        headOn(player)
    end
    state(T.now())
end

-- It is inside: you die, and your body waits for the next player to come near (FMGThingsInTheDarkMimicProbeHuskServer.lua).
local function taken(player)
    if M.mode ~= "lost" then return end
    headOff(player)
    if player:isGodMod() then
        local hunt = M.hunt
        note("here you would die, but god mode is on")
        remove("it lost interest (god mode)")
        if hunt then P.huntEnd(T.playerKey(player), "it won, but god mode was on") end
        return
    end
    P.setFear(player, true)              -- for the next character
    P.addHusk(player, M.weapon, T.playerKey(player))
    player:setRagdollFall(true)          -- single player: the body keeps the pose it has
    player:die()
    local hunt = M.hunt
    remove("it took over " .. T.playerKey(player))
    if hunt then P.huntEnd(T.playerKey(player), "it killed them") end
end

-- Its victim got into a vehicle (owner, 2026-12-28, test CA1). Farther than 10 tiles off it runs away: gone 40 tiles from everybody, and the
-- next one comes after the wait (P.huntWait). Up close it stands and laughs; its victim looks away: it runs off as smoke and shadow, and a laugh it
-- was at is heard to its end (left ms).
P.OFF_TILES = 40
local function runOff(player)
    if M.mode == "flee" or M.mode == "back" or M.mode == "lost" or M.lurk or M.dying or (player:getVehicle() == nil and M.dawn == nil) then return end
    M.off = true
    setMode("flee")
    state(T.now())
end
local function hide(player, left)
    if M.mode ~= "pin" or M.form ~= "true" or M.lurk or M.dying or player:getVehicle() == nil then return end
    left = type(left) == "number" and left == left and math.min(left, 10000) or 0
    if left > 0 then tellAll("laughs", { victim = M.victim, x = M.zed:getX(), y = M.zed:getY(), z = M.zed:getZ(), left = left }) end
    P.burst(M.zed, player)
    if M.hunt then return P.huntHide(M.victim) end
    remove("its victim looked away")
end
-- 04:00: the one that hunts that player runs off, in the middle of a fight too (owner, 2027-01-01; replaces "one already after its victim doesn't
-- stop at dawn"). The victim's game starts the run once it has finished what it is at: a leap, a fence, the stairs. Having you in its hands
-- for good ("lost") goes on to its end. Nothing for a minute: up in smoke.
P.DAWN_MS = 60000
function P.dawn(key, now)
    local m = of(key)
    if m == nil or m.dying or m.lurk or m.mode == "flee" or m.mode == "lost" then return end
    if m.dawn == nil then
        m.dawn = now
        with(m, note, "04:00: it runs off")
        with(m, state, now)
    elseif now - m.dawn > P.DAWN_MS then P.huntLeave(key) end
end
-- It ran and nobody sees it any more.
local function away()
    local hunt, key, off = M.hunt, M.victim, M.off
    if hunt and off then return P.huntLeave(key, M.dawn and "the night is over" or "it ran off from the vehicle") end
    remove("got away")                   -- no "Fought off Death": only killing it gives that (owner, 2026-12-27)
    if hunt then P.huntEnd(key, "drove it off") end
end

-- Is anybody too near to it, or does anybody see it? It is gone only 30 tiles from every player and out of everybody's sight (owner,
-- 2026-12-27). late = it had no way to get that far: then being out of sight is enough.
P.GONE_TILES, P.SIGHT_TILES, P.LATE_MS = 30, 40, 15000
-- Does anybody see that spot?
function P.inSight(x, y, z)
    for _, p in ipairs(T.players()) do
        local d = T.dist(p:getX(), p:getY(), x, y)
        if not p:isDead() and d < P.SIGHT_TILES then
            local ahead = (x - p:getX()) * p:getForwardDirectionX() + (y - p:getY()) * p:getForwardDirectionY()
            if ahead > 0 and math.floor(p:getZ()) == z and T.clearLine(getCell(), math.floor(p:getX()), math.floor(p:getY()), z, math.floor(x), math.floor(y)) then return true end
        end
    end
    return false
end
local function watched(late)
    local x, y = M.zed:getX(), M.zed:getY()
    for _, p in ipairs(late and {} or T.players()) do
        if not p:isDead() and T.dist(p:getX(), p:getY(), x, y) < (M.off and P.OFF_TILES or P.GONE_TILES) then return true end
    end
    return P.inSight(x, y, math.floor(M.zed:getZ()))
end

local function vanish(player)
    if M.lurk and not M.lurk.open and M.lurk.zone then return P.zoneSeen(player, M) end
    if M.lurk and not M.lurk.open then return P.visitOver(M.victim, "attacked behind the door") end
    if not M.lurk and M.mode ~= "flee" then return end
    if watched(T.now() - M.modeAt > P.LATE_MS) then return end
    note(M.lurk and "it ran off into the dark" or "it got away")
    away()
end

-- Behind the door of the second visit (FMGThingsInTheDarkMimicProbeHaunt.lua): its true form on the outer square, looking at the door.
-- lurk = { dx, dy = the way to the door, open, at }. False when this player's Mimic is out already, or waits for them to come back.
function P.lurkAt(player, out, inn)
    local key = T.playerKey(player)
    if of(key) ~= nil or waiting()[key] ~= nil then return false end
    with(nil, spawn, player, { x = out:getX(), y = out:getY(), z = out:getZ(), form = "true", fight = false,
        lurk = { dx = inn:getX() - out:getX(), dy = inn:getY() - out:getY(), z = out:getZ(), open = false } })
    return of(key) ~= nil
end

-- One of a spawn zone (FMGThingsInTheDarkMimicProbeZones.lua): it stands there in its true form until somebody sees it. This player's game runs it.
function P.lurkZone(player, x, y, z, dx, dy)
    local key = T.playerKey(player)
    if of(key) ~= nil or waiting()[key] ~= nil then return nil end
    with(nil, spawn, player, { x = x, y = y, z = z, form = "true", fight = false, lurk = { dx = dx, dy = dy, z = z, open = false, zone = true } })
    return of(key)
end
function P.waitsFor(key) return waiting()[key] ~= nil end

function P.lurkOpen(victim, seen)     -- seen = where the one stands who saw it before that
    local m = of(victim)
    if m == nil or not m.lurk then return end
    m.lurk.open, m.lurk.seen, m.modeAt = true, seen, T.now()
    with(m, state, m.modeAt)
end

function P.unlurk(key, why)
    local m = of(key)
    if m and m.lurk and not m.lurk.open then with(m, remove, why or "nobody opened") end
end

local function finishDying()
    local zed, loot = M.zed, M.loot
    local sq = zed:getCurrentSquare()
    P.dressTrue(zed, P.DEAD)
    zed:getModData().fmgTitDMimicBody = true          -- goes with the body: nobody can drag it away
    killing = { zed = zed, loot = loot }
    zed:setAvoidDamage(false)
    zed:setRagdollFall(true)            -- the body keeps the pose it has: the game's own fall would bend the long arms
    zed:setDoDeathSound(false)
    zed:die()
    killing = nil
    local bodies = sq and sq:getDeadBodys()
    local body = bodies and bodies:size() > 0 and bodies:get(bodies:size() - 1) or nil
    if body and body:getContainer() then
        body:getContainer():setExplored(true)        -- or the game adds its usual zombie loot
        local items, names = body:getContainer():getItems(), {}
        for i = 0, items:size() - 1 do names[#names + 1] = items:get(i):getFullType() end
        P.log("its body holds: " .. table.concat(names, ", "))
    else
        note("no body was made", true)
    end
    remove("killed")
end

Events.OnZombieDead.Add(function(zed)
    if killing == nil or zed ~= killing.zed then return end
    local inv = zed:getInventory()
    local items = inv:getItems()
    for i = items:size() - 1, 0, -1 do
        if items:get(i):getType() ~= P.DEAD then inv:Remove(items:get(i)) end
    end
    if killing.loot then inv:AddItem(killing.loot) end
    inv:setExplored(true)
end)

-- Only the victim's own hits count, within 10 tiles, whatever floor either is on (owner, 2026-12-29, test WA1: was the same floor only). The distance is the one the victim's game
-- saw at that moment; the server's copy of both lags a little, so it only checks that the claim is believable.
local function hit(player, args)
    if M.dying then return end
    if M.lurk then return end                -- it can't be hurt then, it steps aside (design, stage 1)
    if not (P.num(args.d, 0, 1000) and P.num(args.dmg, 0, 1000)) then return end
    local who = T.playerKey(player)
    local where = string.format("%s, %.1f tiles", args.w == "fire" and "fire" or who, args.d)
    if args.w ~= "fire" and who ~= M.victim then return note(where .. ": NO damage (not its victim)") end
    local reach = T.cfg("MimicDamageTiles")
    if args.d > reach then return note(where .. ": NO damage (too far)") end
    local victim = T.findPlayer(M.victim)
    if victim == nil or T.dist(victim:getX(), victim:getY(), M.zed:getX(), M.zed:getY()) > reach + 4 then
        return note(where .. ": NO damage (the server has them farther apart)", true)
    end
    if victim:getVehicle() ~= nil then return note(where .. ": NO damage (its victim sits in a vehicle)") end      -- owner, 2026-12-28
    local dmg = math.min(args.dmg, 5)
    M.hp = M.hp - dmg
    M.foughtAt = T.now()
    note(string.format("%s: -%.2f%s%s, %.1f of %d left", where, dmg, args.limb == true and " (arm or leg)" or "", args.floor ~= true and " (another floor)" or "", math.max(0, M.hp), M.max), false, M.form == "true" and M.hp > 0)
    if M.hp <= 0 then
        note("KILLED by its victim")
        startDying()
    end
end

-- Not the head, neck or hands: a test shouldn't kill at once.
local PARTS = { 4, 5, 6, 7, 11, 12, 13, 14 }
local function shot(player, args)
    if T.playerKey(player) ~= M.victim or args.hit ~= true then return end
    if T.dist(player:getX(), player:getY(), M.zed:getX(), M.zed:getY()) > 60 then return end
    if player:isGodMod() then return note("its shot hit you, but god mode is on") end
    local weapon = player:getPrimaryHandItem()
    if not instanceof(weapon, "HandWeapon") or not weapon:isRanged() then return note("its shot hit, but you hold no gun", true) end
    local body = player:getBodyDamage()
    local before = body:getOverallBodyHealth()
    M.shotAt = T.now()
    M.foughtAt = M.shotAt
    body:DamageFromWeapon(weapon, PARTS[ZombRand(#PARTS) + 1])
    if isServer() then sendDamage(player) end
    M.wound = { who = player, before = before, at = T.now() + 1000 }     -- the game works out the new health a little later
    note("its shot hit " .. M.victim .. " (" .. tostring(args.why) .. ")")
end

-- You throw an explosive, it throws the same, a real one (owner, 2026-12-28). What you had in your hand is looked up here at that moment, so
-- a player's game can't make up others. It counts as thrown by you: it hurts you whatever the server's rules are, others only where players
-- may hurt each other.
local function threw(player, args)
    local item = player:getPrimaryHandItem()
    if T.playerKey(player) ~= M.victim or not P.num(args.n, 0, 1e9) or not P.thrown(item) then return end
    M.threw = M.threw or {}
    M.threw[#M.threw + 1] = { n = args.n, type = item:getFullType(), timer = item:getExplosionTimer(), range = item:getMaxRange() }
    if #M.threw > 10 then table.remove(M.threw, 1) end
end
local function throw(player, args)
    if T.playerKey(player) ~= M.victim or M.form ~= "copy" or M.dying then return end
    if not (P.num(args.x, 0, 100000) and P.num(args.y, 0, 100000) and P.num(args.dx, -1.01, 1.01) and P.num(args.dy, -1.01, 1.01) and P.num(args.far, 0, 50)) then return end
    if T.dist(args.x, args.y, M.zed:getX(), M.zed:getY()) > 4 then return end
    local what = nil
    for i, one in ipairs(M.threw or {}) do if one.n == args.n then what = table.remove(M.threw, i) break end end
    local item = what and instanceItem(what.type) or nil
    if item == nil then return end
    if P.num(what.timer, 1, 100000) then item:setExplosionTimer(what.timer) end
    item:getModData().fmgTitDThrown = true
    local far, z = math.min(args.far, what.range), M.zed:getZ()
    local vx, vy = args.dx * far, args.dy * far
    local sq = getCell():getGridSquare(math.floor(args.x + vx), math.floor(args.y + vy), math.floor(z))
    if sq then item:setAttackTargetSquare(sq) end
    IsoMolotovCocktail.new(getCell(), args.x, args.y, z + 0.6, vx * 0.4, vy * 0.4, item, player)      -- the game's own numbers (IsoGameCharacter.Throw)
    if isServer() then tellAll("flies", { type = what.type, x = args.x, y = args.y, z = z + 0.6, vx = vx * 0.4, vy = vy * 0.4 }) end
    M.foughtAt = T.now()
    note(string.format("it throws a %s back, %.0f tiles", what.type, far))
end

-- MP11: the body item must not stay with anyone
local function takeBodyItem(player)
    if strip(player, BODIES) == 0 then return end
    note("took the Mimic's body item away from " .. T.playerKey(player))
end

-- MP13: double XP through the game's own multiplier, the one skill books use, so the skill tab and the number over the head show
-- it as well. What a book gave is kept: twice as much while this is on, the book's own afterwards.
-- saved: doubleXp[player] = { [skill] = { base = the book's, ours = what we set } }
P.told = {}             -- whose game knows its double XP is on
local function doubles() local d = saved() d.doubleXp = d.doubleXp or {} return d.doubleXp end

local function skills(what)
    for i = 0, PerkFactory.PerkList:size() - 1 do
        local perk = PerkFactory.PerkList:get(i)
        if perk:getParent() ~= Perks.None then what(perk, perk:getId()) end
    end
end

-- A book's multiplier only holds for its two levels; the game doesn't tell which, but they follow from the player's own.
local function range(player, perk, base)
    if base <= 0 then return 1, 10 end
    local low = math.floor(player:getPerkLevel(perk) / 2) * 2 + 1
    return low, low + 1
end

-- "Fought off Death" (docs/MIMIC.md): killing your own Mimic doubles your XP for 5 in-game days, and no Mimic can pick you, see you or haunt
-- you meanwhile; nothing else keeps them away (owner, 2026-12-28; replaces the days of rest). Switched on from the menu it stays.
P.BUFF_HOURS = 120
local function ends() local d = saved() d.doubleEnds = d.doubleEnds or {} return d.doubleEnds end

-- Has this player the buff? Second answer: how many hours it lasts still, nil = until it is switched off.
function P.buffed(key)
    if doubles()[key] == nil then return false end
    local till = ends()[key]
    if till == nil then return true end
    local left = till - getGameTime():getWorldAgeHours()
    return left > 0, left
end

foughtOff = function(player)
    local key = T.playerKey(player)
    if doubles()[key] == nil or ends()[key] ~= nil then ends()[key] = getGameTime():getWorldAgeHours() + P.BUFF_HOURS end
    setDouble(player, true, "Fought off Death: " .. T.cfg("MimicSkillXp") .. "x XP for 5 days.")
end

keepDouble = function(player)
    local key = T.playerKey(player)
    local mine = doubles()[key]
    if mine == nil then return end
    if ends()[key] and getGameTime():getWorldAgeHours() >= ends()[key] then return setDouble(player, false, "Fought off Death is over.") end
    if P.told[key] == nil then P.told[key] = true P.toClient(player, "xp", { on = true }) end
    skills(function(perk, id)
        local now, s = player:getXp():getMultiplier(perk), mine[id]
        if s and math.abs(now - s.ours) < 0.01 then
            if (s.by or 2) == T.cfg("MimicSkillXp") then return end
            now = s.base         -- the setting was changed meanwhile
        end
        -- first time, or a book was read or used up since
        local low, high = range(player, perk, now)
        s = { base = now, ours = T.cfg("MimicSkillXp") * math.max(1, now), by = T.cfg("MimicSkillXp") }
        mine[id] = s
        addXpMultiplier(player, perk, s.ours, low, high)
    end)
end

setDouble = function(player, on, text)
    local key = T.playerKey(player)
    P.log("double XP " .. (on and "on" or "off") .. " for " .. key .. (text and " (" .. text .. ")" or ""))
    P.told[key] = on or nil
    if not on then ends()[key] = nil end
    P.toClient(player, "xp", { on = on, t = text })
    if on then
        doubles()[key] = doubles()[key] or {}
        return keepDouble(player)
    end
    local mine = doubles()[key]
    doubles()[key] = nil
    if mine == nil then return end
    skills(function(perk, id)
        local s = mine[id]
        if s == nil or math.abs(player:getXp():getMultiplier(perk) - s.ours) > 0.01 then return end
        local low, high = range(player, perk, s.base)
        addXpMultiplier(player, perk, s.base, low, high)
    end)
end

function P.buffOff(player, text) if doubles()[T.playerKey(player)] ~= nil then setDouble(player, false, text) end end

-- FMG-RNGesus items: their XP goes past the game's, so the item's own multiplier counts double while the XP is added.
local function hookRNGesus()
    local R = FMG_RNGesus
    if R == nil or R.Core == nil or R.Core.addXP == nil or R.Registry == nil or R.Registry.xpMult == nil or R.Core.fmgMimicDouble then return end
    R.Core.fmgMimicDouble = true
    local addXP, xpMult, twice = R.Core.addXP, R.Registry.xpMult, false
    R.Registry.xpMult = function(item, activity)
        local m = xpMult(item, activity)
        return twice and m and m * T.cfg("MimicItemXp") or m
    end
    R.Core.addXP = function(item, track, amount, player)
        local before = twice
        twice = player ~= nil and track ~= "debug" and not T.Server.rewarding and doubles()[T.playerKey(player)] ~= nil
        local ok, result = pcall(addXP, item, track, amount, player)
        if twice then P.log(T.cfg("MimicItemXp") .. "x XP: FMG-RNGesus " .. tostring(track)) end
        twice = before
        if not ok then error(result) end
        return result
    end
    P.log("FMG-RNGesus found: its XP doubles too")
end
Events.OnServerStarted.Add(hookRNGesus)
Events.OnGameStart.Add(hookRNGesus)

-- MP12: the nearest closed door on this floor
local function knock(player)
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local best, bestD = nil, 999
    for x = px - 10, px + 10 do
        for y = py - 10, py + 10 do
            local sq = getCell():getGridSquare(x, y, pz)
            local objects = sq and sq:getObjects()
            for i = 0, (objects and objects:size() or 0) - 1 do
                local o = objects:get(i)
                local door = instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())
                if door and not o:IsOpen() and T.dist(x, y, px, py) < bestD then best, bestD = o, T.dist(x, y, px, py) end
            end
        end
    end
    if best == nil then return note("no closed door within 10 tiles", true) end
    local sq = best:getSquare()
    P.log(string.format("knocks at the door at %d,%d, its health %d", sq:getX(), sq:getY(), best:getHealth()))
    tellAll("knock", { x = sq:getX(), y = sq:getY(), z = sq:getZ() })
end

-- A player's game says it can't find the Mimic it was told about: make a new one on the same spot, three times at most.
local function noShow(player, args)
    if M == nil or M.dying or T.playerKey(player) ~= M.victim or args.id ~= M.zed:getOnlineID() then return end
    local tries = (M.tries or 0) + 1
    note("your game never got the Mimic (id " .. tostring(args.id) .. "), try " .. tries, true)
    if tries > 3 then return remove("it never arrived") end
    local again = { lurk = M.lurk, hunt = M.hunt, x = M.zed:getX(), y = M.zed:getY(), z = M.zed:getZ(), hp = M.hp, delay = M.delay, form = M.mode == "work" and "copy" or M.form, fight = M.fight, kicks = M.kicks }
    spawn(player, again)
    if M then M.tries = tries end
end

function P.onServer(player, command, args)
    if player == nil then return end
    if string.sub(command, 1, 4) == "husk" then return P.huskCommand(player, command, args) end
    if command == "spawn" or command == "remove" or command == "set" or command == "knock" or command == "xp" or command == "fear" or command == "bodyitem" or command == "hauntmenu" or command == "eatagain" then
        if not allowed(player) then return P.log(command .. " refused: " .. T.playerKey(player) .. " is not an admin") end
    end
    if command == "spawn" then return P.spawnFor(player, { x = args.x, y = args.y, form = args.form == "true" and "true" or "copy" }) end
    if command == "knock" then return knock(player) end
    if command == "xp" then
        if args.on == true then ends()[T.playerKey(player)] = nil end
        return setDouble(player, args.on == true)
    end
    if command == "hauntmenu" then return P.hauntMenu(player, args) end
    if command == "eatagain" then player:getBodyDamage():setHealthFromFoodTimer(0) return P.log(T.playerKey(player) .. " can eat again") end
    if command == "fear" then return P.setFear(player, args.on == true) end
    if command == "noshow" then return with(of(T.playerKey(player)), noShow, player, args) end
    if command == "mad" then return P.setMad(player, args.on == true) end
    if command == "bodyitem" then
        local item = player:getInventory():AddItem("Base." .. P.BODY)
        if item and isServer() then sendAddItemToContainer(player:getInventory(), item) end
        return P.log("gave the body item to " .. T.playerKey(player) .. ": " .. tostring(item ~= nil))
    end
    -- which one: the one it says (hits, sightings), else the player's own; the test menu takes any there is
    local m = of(T.playerKey(player)) or all[1]
    if args.of ~= nil then m = of(args.of) end
    if m ~= nil and not m.dying then with(m, P.about, player, command, args) end
end

-- A message about the Mimic M.
function P.about(player, command, args)
    if command == "remove" then if M.hunt then P.setStage(M.victim, nil, "menu") else remove("menu") end
    elseif command == "lurkseen" and T.playerKey(player) == M.victim and M.lurk then P.lurkSeen(player)
    elseif command == "sighted" and not M.lurk then
        if T.dist(player:getX(), player:getY(), M.zed:getX(), M.zed:getY()) < P.SIGHT_TILES then P.sighted(player, M.victim) end
    elseif command == "lurknoticed" and M.lurk then
        if T.dist(player:getX(), player:getY(), M.zed:getX(), M.zed:getY()) < P.SIGHT_TILES then P.lurkNoticed(player, M.victim, T.playerKey(player), M.lurk.open) end
    elseif command == "set" and M.lurk then note("it only stands behind the door now", true)
    elseif command == "set" then
        if P.num(args.delay, 0, 3) then M.delay = args.delay end
        if type(args.copying) == "boolean" then M.copying = args.copying end
        if type(args.fight) == "boolean" then M.fight = args.fight end
        if args.form == "copy" or args.form == "true" then M.form = args.form setMode("stand") end
        if args.mode == "stand" or args.mode == "walk" or args.mode == "run" or args.mode == "pin" then M.form = "true" setMode(args.mode) end
        if type(args.show) == "string" and M.form == "true" then M.show = args.show setMode("show") end
        if args.kill == true then return startDying() end
        P.log("delay " .. M.delay .. " s, copying " .. tostring(M.copying) .. ", " .. M.form .. " form, " .. M.mode)
        state(T.now())
    elseif command == "hit" then hit(player, args)
    elseif command == "shot" then shot(player, args)
    elseif command == "threw" then threw(player, args)
    elseif command == "throw" then throw(player, args)
    elseif command == "turn" and T.playerKey(player) == M.victim then turn(args.to, args.work == true, args.crawl == true)
    elseif command == "pinover" and T.playerKey(player) == M.victim then pinOver(player, args)
    elseif command == "headoff" and T.playerKey(player) == M.victim and M.mode == "lost" then headOff(player)
    elseif command == "cross" and T.playerKey(player) == M.victim and not (M.lurk and not M.lurk.open) then        -- a copy runs after you too
        if P.breach(M.zed, args, P.DOOR_BLOW) then
            M.nearAt, M.workAt = T.now(), T.now()
            if M.mode == "work" then M.modeAt = T.now() end
        end       -- at work on a door it isn't stuck (tests S24, S25)
    elseif command == "waits" and T.playerKey(player) == M.victim then M.nearAt = T.now()          -- its victim sees it standing there
    elseif command == "taken" and T.playerKey(player) == M.victim then taken(player)
    elseif command == "vanish" and T.playerKey(player) == M.victim then vanish(player)
    elseif command == "runoff" and T.playerKey(player) == M.victim then runOff(player)
    elseif command == "hide" and T.playerKey(player) == M.victim then hide(player, args.left)
    elseif command == "noway" and T.playerKey(player) == M.victim and M.hunt and M.mode ~= "flee" and M.mode ~= "back" and M.mode ~= "lost" and player:getVehicle() == nil and T.now() - (M.workAt or 0) > 3000 then P.huntRound(player, M)
    elseif command == "pose" and T.playerKey(player) == M.victim then
        if P.num(args.x, 0, 100000) and P.num(args.y, 0, 100000) and P.num(args.dx, -1.01, 1.01) and P.num(args.dy, -1.01, 1.01) and type(args.k) == "string" then
            args.victim = M.victim
            tellAll("pose", args, player)
        end
    end
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module == P.MODULE then P.onServer(player, command, args or {}) end
end)

-- MP15: a Mimic whose area unloads would come back as a plain zombie. It is taken out before that and put back when its
-- victim is near again; a plain one that did come back is known by the look number the game keeps with every zombie.
local function keepRecord()
    local data = saved()
    data.left = data.left or {}
    -- 0 is no look number: every body that was a player has it (tests CH8 to CH10)
    if M.pid ~= nil and M.pid ~= 0 then data.left[tostring(M.pid)] = { x = M.zed:getX(), y = M.zed:getY() } end
    local recs = waiting()
    recs[M.victim] = nil
    if M.lurk then return end            -- that visit is over then
    if M.hunt then return P.huntKeep(M.victim, M.zed:getX(), M.zed:getY(), M.hp, M.kicks) end      -- stage 2: it comes after you from there
    recs[M.victim] = { victim = M.victim, x = M.zed:getX(), y = M.zed:getY(), z = M.zed:getZ(), hp = M.hp, delay = M.delay, form = M.mode == "work" and "copy" or M.form,
        fight = M.fight, kicks = M.kicks }
end

P.LEFT_TILES = 60                     -- how far from where the Mimic was last a plain one with its look can be
local function sweep(now)
    local data = saved()
    data.pids = nil                      -- up to v0.5.22: numbers without a place, which hit zombies all over the map
    if data.left then
        local list = getCell():getZombieList()
        for i = list:size() - 1, 0, -1 do
            local z = list:get(i)
            local pid = z:getPersistentOutfitID()
            local was = pid ~= 0 and data.left[tostring(pid)] or nil
            local ours, known = false, false
            if was then for _, m in ipairs(all) do ours, known = ours or m.zed == z, known or m.pid == pid end end
            if was and not ours and not z:isDead() and z:getModData().fmgTitDHusk == nil and T.dist(was.x, was.y, z:getX(), z:getY()) <= P.LEFT_TILES then
                note(string.format("a leftover plain zombie at %.0f,%.0f: removed", z:getX(), z:getY()))
                z:removeFromWorld()
                z:removeFromSquare()
                if not known then data.left[tostring(pid)] = nil end
            end
        end
    end
    if not T.cfg("Mimics") then
        data.recs = {}                   -- the ones that wait for their victim to come back are gone too
        for i = #all, 1, -1 do
            local m = all[i]
            if not m.dying then with(m, note, "Mimics were switched off") with(m, remove, "switched off") end
        end
        return
    end
    if now - loadedAt < 5000 then return end
    for _, victim in ipairs(T.players()) do
        local key = T.playerKey(victim)
        local rec = waiting()[key]
        if rec ~= nil and of(key) == nil and not victim:isDead() and T.dist(victim:getX(), victim:getY(), rec.x, rec.y) <= P.RESUME_TILES
            and getCell():getGridSquare(math.floor(rec.x), math.floor(rec.y), math.floor(rec.z)) ~= nil then
            P.log(string.format("its victim is near again: back at %.0f,%.0f with %.1f health", rec.x, rec.y, rec.hp))
            P.spawnFor(victim, rec)
        end
    end
end

local tickOne            -- below

Events.OnTick.Add(function()
    local now = T.now()
    if now - lastSweep >= 1000 then
        lastSweep = now
        for _, p in ipairs(T.players()) do
            local m = of(T.playerKey(p))
            if m == nil or m.mode ~= "lost" then headOff(p) end
            takeBodyItem(p)
            keepDouble(p)
        end
        sweep(now)
    end
    local list = {}
    for i, m in ipairs(all) do list[i] = m end
    for _, m in ipairs(list) do if not m.gone then with(m, tickOne, now) end end
end)

tickOne = function(now)
    if M.zed:isDead() then
        note("FAIL: the game itself killed it", true)
        return remove("died for real")
    end
    if not P.alive(M.zed) then return remove("its area unloaded", true) end
    P.hold(M.zed)
    if M.dying then
        if now - M.dying >= P.DYING_MS then finishDying() end
        return
    end
    local victim = T.findPlayer(M.victim)
    if (M.mode == "flee" or (M.lurk and M.lurk.open)) and (victim == nil or now - M.modeAt > 60000 or T.dist(victim:getX(), victim:getY(), M.zed:getX(), M.zed:getY()) > P.LEAVE_TILES) then
        return away()
    end
    if victim == nil or math.max(math.abs(victim:getX() - M.zed:getX()), math.abs(victim:getY() - M.zed:getY())) > P.LEAVE_TILES then
        keepRecord()
        return remove("its victim is " .. (victim and "too far away" or "gone") .. ", it waits", true)
    end
    if victim:isDead() then
        local shot, hunt, key = M.shotAt ~= nil and now - M.shotAt < 10000, M.hunt, M.victim
        if shot then P.setFear(victim, true) end          -- its shot did it (a matched headshot too)
        remove(shot and "its shot killed its victim" or "its victim died another way")
        if hunt then if shot then P.huntEnd(key, "its shot killed them") else P.huntAgain(key) end end
        return
    end
    -- in a vehicle: it has had its laugh, and goes up in smoke (owner, 2026-12-28)
    if victim:getVehicle() ~= nil and not M.lurk and M.mode ~= "flee" and M.mode ~= "back" and M.mode ~= "lost" and math.min(P.carFor(M.victim, now), now - M.bornAt) >= P.HUNT.CAR then
        if M.hunt then return P.huntLeave(M.victim) end
        P.burst(M.zed, victim)
        return remove("its victim stays in the vehicle")
    end
    -- nothing gives way for a minute: a copy again
    if M.mode == "work" and now - M.modeAt > 60000 then setMode("back") state(now) end
    -- the victim's game went quiet in the middle of a scene: end it
    if (M.mode == "back" or M.mode == "lost") and now - M.modeAt > 15000 then
        note("the scene never ended, it stands still", true)
        headOff(victim)
        setMode("stand")
        state(now)
    end
    if isServer() then M.zed:setHealth(P.BODY_HP) end    -- single player: the client part reads the fire damage first
    if M.wound and now >= M.wound.at then
        note(string.format("your health: %.0f before that shot, %.0f now", M.wound.before, M.wound.who:getBodyDamage():getOverallBodyHealth()))
        M.wound = nil
    end
    if now - M.stateAt >= 500 then
        keepRecord()
        state(now)
    end
end
