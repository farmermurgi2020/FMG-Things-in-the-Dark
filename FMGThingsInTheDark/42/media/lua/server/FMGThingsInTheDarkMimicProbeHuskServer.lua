-- FMG Things in the Dark: MIMIC RISK TEST, the takeover, server part (also single player). TEST CODE, remove before an upload.
-- Owner, 2026-12-26: the body of a player the Mimic killed lies still until any player comes within 10 tiles. Then it gets up, takes the
-- weapon it dropped and hunts the nearest player; without a weapon it shoves them down and stomps. Anyone can kill it, and nobody
-- gets anything for it.
if isClient() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local up = {}                    -- the bodies on their feet: key -> { zed, item, floor = { x, y, z, id }, hitAt }
local lastLook, lastTell, count = 0, 0, 0

P.WAKE_TILES = 10
P.SETTLE_MS = 3000               -- a body lies at least this long first

local function waiting() local d = P.savedProbe() d.husks = d.husks or {} return d.husks end

-- Just before the player dies: the mark goes with the body, and later with what gets up from it.
-- whose: the player it was (ThingsintheDark-Addon plays that player's voice from it).
function P.addHusk(who, weapon, whose)
    who:getModData().fmgTitDHusk = weapon and weapon.id or -1
    who:getModData().fmgTitDHuskOf = whose
    local list = waiting()
    list[#list + 1] = { x = who:getX(), y = who:getY(), z = who:getZ(), at = T.now() }
    P.log(string.format("a body at %.0f,%.0f waits, %d in all", who:getX(), who:getY(), #list))
end

-- Who it goes for: the living, god mode too (they are only not hurt), never an invisible or ghost admin.
local function prey(p)
    return not p:isDead() and not instanceof(p, "IsoAnimal") and not p:isInvisible() and not (p.isGhostMode and p:isGhostMode())
end

local function bodyNear(rec)
    for dx = -3, 3 do
        for dy = -3, 3 do
            local sq = getCell():getGridSquare(math.floor(rec.x) + dx, math.floor(rec.y) + dy, math.floor(rec.z))
            local bodies = sq and sq:getDeadBodys()
            for i = 0, (bodies and bodies:size() or 0) - 1 do
                if bodies:get(i):getModData().fmgTitDHusk ~= nil then return bodies:get(i) end
            end
        end
    end
    return nil
end

local function wake(now)
    local list = waiting()
    for i = #list, 1, -1 do
        local rec = list[i]
        if now < rec.at then rec.at = now end          -- saved in another session
        if now - rec.at >= P.SETTLE_MS then
            for _, p in ipairs(T.players()) do
                if prey(p) and math.floor(p:getZ()) == math.floor(rec.z) and T.dist(p:getX(), p:getY(), rec.x, rec.y) <= P.WAKE_TILES then
                    local body = bodyNear(rec)
                    if body then
                        table.remove(list, i)
                        P.note(string.format("the body gets up, %s is %.1f tiles away", T.playerKey(p), T.dist(p:getX(), p:getY(), rec.x, rec.y)))
                        body:reanimateNow()
                    else
                        rec.tries = (rec.tries or 0) + 1
                        if rec.tries >= 10 then table.remove(list, i) P.note("the body that waited here is gone", true) end
                    end
                    break
                end
            end
        end
    end
end

-- Its own weapon on the floor, else any weapon within 5 tiles.
local function weaponNear(x, y, z, id)
    local best, bestD = nil, 1e9
    for dx = -5, 5 do
        for dy = -5, 5 do
            local sq = getCell():getGridSquare(math.floor(x) + dx, math.floor(y) + dy, math.floor(z))
            local things = sq and sq:getWorldObjects()
            for i = 0, (things and things:size() or 0) - 1 do
                local item = things:get(i):getItem()
                if item and instanceof(item, "HandWeapon") and not (item:getCondition() <= 0) then
                    local d = item:getID() == id and -1 or T.dist(sq:getX(), sq:getY(), x, y)
                    if d < bestD then best, bestD = { id = item:getID(), x = sq:getX(), y = sq:getY(), z = sq:getZ(), object = things:get(i) }, d end
                end
            end
        end
    end
    return best
end

local function class(item)
    if item == nil then return "barehand" end
    if item:isRanged() then return item:isTwoHandWeapon() and "firearm" or "handgun" end
    local swing = string.lower(tostring(item:getSwingAnim() or ""))
    if swing == "heavy" or swing == "spear" then return swing end
    return item:isTwoHandWeapon() and "two" or "one"
end

local function ammo(item)
    if item == nil or not item:isRanged() then return 0 end
    return item:getCurrentAmmoCount() + (item:isRoundChambered() and 1 or 0)
end

local function tell(now)
    lastTell = now
    for key, h in pairs(up) do
        P.huskZeds[key] = h.zed           -- single player: the same object
        P.tellAll("husk", { key = key, of = h.of, id = h.zed:getOnlineID(), type = h.item and h.item:getFullType(), cls = class(h.item), ammo = ammo(h.item),
            gun = h.item ~= nil and h.item:isRanged(), range = h.item and h.item:getMaxRange() or 1,
            both = h.item ~= nil and h.item:isTwoHandWeapon(), wx = h.floor and h.floor.x, wy = h.floor and h.floor.y })
    end
end
P.huskZeds = P.huskZeds or {}

local function forget(key, why)
    P.log("body " .. key .. ": " .. why)
    up[key], P.huskZeds[key] = nil, nil
    P.tellAll("huskgone", { key = key, why = why })
end

local function listOf(inv)
    local t, items = {}, inv:getItems()
    for i = 0, items:size() - 1 do t[#t + 1] = items:get(i) end
    return t
end

-- Furniture and what players built (owner, 2026-12-28): off its health at each blow, furniture without any has as much as a normal door. What
-- was in it falls to the ground.
local worn = {}
local function smash(thing, power, sound)
    local built, sq = instanceof(thing, "IsoThumpable"), thing:getSquare()
    local key = sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ() .. "," .. thing:getObjectIndex()
    local left = (built and thing:getHealth() or worn[key] or 500) - power
    if left > 0 then
        if built then thing:setHealth(left) else worn[key] = left end
        sound("ZombieThumpWood")
        return true
    end
    worn[key] = nil
    sound(IsoThumpable.GetBreakFurnitureSound(thing:getSprite()) or "BreakDoor")
    P.log("breaks " .. tostring(thing:getSprite() and thing:getSprite():getName()))
    if built then thing:destroy() else
        thing:dumpContentsInSquare()
        sq:transmitRemoveItemFromSquare(thing)
    end
    sq:RecalcAllWithNeighbours(true)
    return true
end

-- A shut door or window in its way (the taken body and the Mimic itself). try = only the handle. Opened when it isn't locked or the
-- body has the key, else broken: power off the door's health at each blow, barricades first. True when a blow has landed on something.
function P.breach(who, args, power)
    for _, k in ipairs({ "x", "y", "x2", "y2" }) do if not P.num(args[k], 0, 100000) then return end end
    if not P.num(args.z, -32, 32) or math.abs(args.x - args.x2) + math.abs(args.y - args.y2) ~= 1 then return end
    if T.dist(who:getX(), who:getY(), args.x + 0.5, args.y + 0.5) > 4 then return end
    local kind, thing = P.crossing(getCell(), args.x, args.y, args.x2, args.y2, args.z)
    local _
    if args.win == true then                 -- from the wall outside an upstairs window: there may be no square out there (x, y = indoors)
        kind = "window"
        _, thing = P.windowAt(getCell(), args.x, args.y, args.x2, args.y2, args.z)
    end
    if thing == nil or (kind ~= "door" and kind ~= "window" and kind ~= "smash") then return end
    local function sound(name) P.tellAll("bang", { snd = name, x = args.x, y = args.y, z = args.z }) end
    if kind == "smash" and not P.isDoor(thing) then return not args.try and smash(thing, power, sound) or nil end
    local boards = thing:isBarricaded() and (thing:getBarricadeOnSameSquare() or thing:getBarricadeOnOppositeSquare()) or nil
    if boards then
        if args.try then return end
        boards:Damage(350)
        sound("ZombieThumpWood")
        -- Damage() only counts down: broken boards stay up and keep the door shut until somebody takes them away, as the game's own
        -- zombies do (tests S24, S25: 24 blows and no way in)
        if boards:isDestroyed() then
            local sq = boards:getSquare()
            if isServer() then sq:transmitRemoveItemFromSquare(boards) else sq:RemoveTileObject(boards) end
            P.log("the boards on one side are broken")
        end
        return true
    end
    if kind == "window" then
        if args.try or thing:isInvincible() or thing:IsOpen() or thing:isSmashed() then return end
        P.log("a window is smashed in")
        return thing:smashWindow()
    end
    local id = thing:getKeyId()
    local locked = thing:isLocked() or thing:isLockedByKey() or (thing.isLockedByPadlock and thing:isLockedByPadlock())
    if not locked or (id ~= -1 and who:getInventory():haveThisKeyId(id) ~= nil) then
        if IsoDoor.getDoubleDoorIndex(thing) ~= -1 then IsoDoor.toggleDoubleDoor(thing, true)
        elseif IsoDoor.getGarageDoorIndex(thing) ~= -1 then IsoDoor.toggleGarageDoor(thing, true)
        else
            -- not ToggleDoor: that one is made for players and fails for anyone else
            thing:ToggleDoorSilent()
            if isServer() then thing:sync(1) end
            thing:getSquare():RecalcAllWithNeighbours(true)
        end
        P.log("a door is opened")
        return sound(thing:getSoundPrefix() .. "Open")
    end
    if args.try then return P.log("a locked door") end
    thing:setHealth(thing:getHealth() - power)
    sound("ZombieThumpWood")
    if thing:getHealth() > 0 then return true end
    P.log("a door is broken in")
    if not IsoDoor.destroyDoubleDoor(thing) and not IsoDoor.destroyGarageDoor(thing) then thing:destroy() end
    return true
end

-- Bodies that got up, just now or before the game was closed.
local function adopt()
    local known = {}
    for key, h in pairs(up) do
        known[h.zed] = true
        if not P.alive(h.zed) then forget(key, "gone") end
    end
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if not known[z] and not z:isDead() and z:getModData().fmgTitDHusk ~= nil then
            count = count + 1
            local id = z:getModData().fmgTitDHusk
            -- after a restart its weapon is already with it
            local has = id ~= -1 and z:getInventory():getItemById(id) or nil
            -- the mark that keeps the game from emptying its bag at death, and a list to check that with (owner, 2026-12-27)
            z:setReanimatedPlayer(true)
            z:setDoDeathSound(false)
            up[count] = { zed = z, items = listOf(z:getInventory()), of = z:getModData().fmgTitDHuskOf, item = has, floor = not has and weaponNear(z:getX(), z:getY(), z:getZ(), id) or nil }
            P.log("body " .. count .. " is up, weapon: " .. (has and "its own" or up[count].floor and "on the floor" or "none") .. ", " .. #up[count].items .. " items with it")
            tell(T.now())
        end
    end
end

local function pick(h)
    local lies = h.floor and weaponNear(h.floor.x, h.floor.y, h.floor.z, h.floor.id)
    if lies and lies.id ~= h.floor.id then h.floor = lies return tell(T.now()) end        -- someone was faster, the next one then
    h.floor = nil
    if lies == nil then P.note("someone took its weapon") return tell(T.now()) end
    if T.dist(h.zed:getX(), h.zed:getY(), lies.x + 0.5, lies.y + 0.5) > 4 then h.floor = lies return end
    local item, sq = lies.object:getItem(), lies.object:getSquare()
    sq:transmitRemoveItemFromSquare(lies.object)
    lies.object:removeFromWorld()
    lies.object:removeFromSquare()
    item:setWorldItem(nil)
    h.zed:getInventory():AddItem(item)
    h.items[#h.items + 1] = item
    h.zed:getModData().fmgTitDHusk = item:getID()
    h.item = item
    P.note("it takes the " .. item:getName())
    tell(T.now())
end

local PARTS = { 4, 5, 6, 7, 11, 12, 13, 14 }           -- not the head, neck or hands, as for the copy's shots
-- A stomp takes this much of the whole health. The game counts a part of the body for 0.2 to 0.4 of its own damage, so the 12 of before were
-- only 2 to 5 (owner, 2026-12-30, test HCH9: "no damage").
P.STOMP_HEALTH = 10
local WEIGHT = { [4] = 0.3, [5] = 0.3, [6] = 0.35, [7] = 0.4, [11] = 0.3, [12] = 0.3, [13] = 0.2, [14] = 0.2 }     -- BodyPartType.getDamageModifyer
local function strike(h, args, now)
    local target = type(args.who) == "string" and T.findPlayer(args.who)
    if not target or target:isDead() or now - (h.hitAt or 0) < 500 then return end
    local far = T.dist(target:getX(), target:getY(), h.zed:getX(), h.zed:getY())
    local shot = args.what == "shot"
    if far > (shot and h.item and h.item:getMaxRange() or 1.5) + 3 then return end
    if shot then
        if ammo(h.item) == 0 then return tell(now) end
        if h.item:getCurrentAmmoCount() > 0 then h.item:setCurrentAmmoCount(h.item:getCurrentAmmoCount() - 1) else h.item:setRoundChambered(false) end
        if ammo(h.item) == 0 then P.note("its gun is empty") end
        tell(now)
        if args.hit ~= true then return end
    end
    h.hitAt = now
    if args.what == "shove" then return P.toClient(target, "shoved", {}) end
    if target:isGodMod() then return P.note("it hits you (" .. tostring(args.what) .. "), but god mode is on") end
    local body = target:getBodyDamage()
    local part, more = PARTS[ZombRand(#PARTS) + 1], ""
    if args.what == "stomp" then
        local before = body:getOverallBodyHealth()
        body:AddDamage(part, P.STOMP_HEALTH / WEIGHT[part])
        body:calculateOverallHealth()
        more = string.format(", health %.0f to %.0f", before, body:getOverallBodyHealth())
    elseif h.item then body:DamageFromWeapon(h.item, part)
    else return end
    if isServer() then sendDamage(target) end
    P.note("it hits " .. args.who .. " (" .. tostring(args.what) .. ")" .. more)
end

-- For ThingsintheDark-Addon: the bodies on their feet, by key: { zed, of }.
function P.takenUp() return up end

local testBody = nil             -- the menu's test body, while it dies: it gets two things to carry
function P.huskCommand(player, command, args)
    if command == "husktest" then
        -- a body of you, without dying for it: lies ahead with a copy of your weapon beside it
        if not P.allowed(player) then return end
        local list = addZombiesInOutfit(math.floor(args.x), math.floor(args.y), math.floor(player:getZ()), 1, nil, player:isFemale() and 100 or 0)
        local z = list and list:size() > 0 and list:get(0)
        if not z then return P.note("the game gave no zombie", true) end
        z:setUseless(true)
        z:dressInPersistentOutfitID(z:getPersistentOutfitID())
        P.dress(z, player)
        z:setPrimaryHandItem(nil)
        z:setSecondaryHandItem(nil)
        z:getWornItems():setFromItemVisuals(z:getItemVisuals())
        local copy, sq = args.armed == true and P.exactCopy(player:getPrimaryHandItem()) or nil, z:getCurrentSquare()
        if copy and sq then
            local lies = sq:AddWorldInventoryItem(copy, 0.2, 0.7, 0, false)
            if lies and lies:getWorldItem() then lies:getWorldItem():transmitCompleteItemToClients() end
        end
        P.addHusk(z, copy and { id = copy:getID() }, T.playerKey(player))
        testBody = z
        z:die()
        testBody = nil
        return
    end
    local h = type(args.key) == "number" and up[args.key] or nil
    if h == nil then return end
    if command == "huskpick" then pick(h)
    elseif command == "huskcross" then P.breach(h.zed, args, 125)
    elseif command == "huskhit" then strike(h, args, T.now())
    elseif command == "huskpose" then
        if P.num(args.x, 0, 100000) and P.num(args.y, 0, 100000) and P.num(args.dx, -1.01, 1.01) and P.num(args.dy, -1.01, 1.01) and type(args.k) == "string" then
            P.tellAll("huskpose", args, player)
        end
    end
end

Events.OnZombieDead.Add(function(zed)
    if testBody ~= nil and zed == testBody then
        zed:getInventory():AddItem("Base.Hammer")
        zed:getInventory():AddItem("Base.TinnedSoup")
    end
    for key, h in pairs(up) do
        if h.zed == zed then
            -- everything it carried stays with it: what the game took out goes back in
            local inv, there, back = zed:getInventory(), {}, 0
            for _, item in ipairs(listOf(inv)) do there[item:getFullType()] = true end
            for _, item in ipairs(h.items) do
                if not inv:contains(item) and not (instanceof(item, "Clothing") and there[item:getFullType()]) then
                    inv:AddItem(item)
                    back = back + 1
                end
            end
            inv:setExplored(true)
            P.log(string.format("its bag: %d items at the start, %d now, %d of them put back", #h.items, inv:getItems():size(), back))
            zed:getModData().fmgTitDHusk = nil          -- or it would get up again and again
            zed:setPrimaryHandItem(nil)
            zed:setSecondaryHandItem(nil)
            P.note("the taken body is dead for good, no reward")
            return forget(key, "killed")
        end
    end
end)

Events.OnTick.Add(function()
    local now = T.now()
    if now - lastLook >= 1000 then
        lastLook = now
        wake(now)
        adopt()
    end
    for _, h in pairs(up) do
        h.zed:setUseless(true)
        if h.zed:getTarget() ~= nil then h.zed:setTarget(nil) end
    end
    if now - lastTell >= 1000 then tell(now) end
end)
