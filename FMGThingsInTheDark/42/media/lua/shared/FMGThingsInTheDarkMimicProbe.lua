-- FMG Things in the Dark: THE MIMIC (RM-24, docs/MIMIC.md section 6, part 1: MP1-MP5).
-- "MimicProbe" in the names is from its test days and stays: saves and ThingsintheDark-Addon use it.
-- Shared part: constants, dressing a zombie as a player, the mirror maths, and refusing every hit on the Mimic.
local T = FMGThingsInTheDark
T.MimicProbe = T.MimicProbe or {}
local P = T.MimicProbe

P.MODULE = "FMGTitDMimicProbe"
P.BODY_HP = 16           -- the zombie's own health, kept full: it only exists so the game never kills it
P.KEEP_OFF = 1.3         -- it never copies itself closer than this
P.HAND_CARRIER = "Base.KitchenKnife"    -- any weapon will do, only its model is changed
P.FIRE_FACTOR = 50       -- vanilla burning takes about 0.01 health a second; this makes it about 0.5

function P.log(msg) T.log("mimic probe: " .. tostring(msg)) end

function P.num(v, lo, hi)
    return type(v) == "number" and v == v and v >= lo and v <= hi
end

-- Messages, on their own channel so nothing in the real mod has to know about this test.
function P.toServer(command, args)
    if isClient() then sendClientCommand(getSpecificPlayer(0), P.MODULE, command, args or {})
    elseif P.onServer then P.onServer(getSpecificPlayer(0), command, args or {}) end
end

function P.toClient(player, command, args)
    if isServer() then sendServerCommand(player, P.MODULE, command, args or {})
    elseif P.onClient then P.onClient(command, args or {}) end
end

-- Is this a Mimic's zombie? Every victim has a Mimic of their own (owner, 2026-12-28). P.zeds[victim]: the server's and single player's, the
-- same object on both sides. P.ids[victim]: a player's game in multiplayer, by its online id. The id is a 16-bit number: on a busy server it runs
-- past 32767 into negative ones, which are real. Only -1 means none.
P.zeds, P.ids = {}, {}
function P.isMimic(zed)
    if zed == nil then return false end
    for _, z in pairs(P.zeds) do if z == zed then return true end end
    if not instanceof(zed, "IsoZombie") then return false end
    for _, id in pairs(P.ids) do if id ~= -1 and zed:getOnlineID() == id then return true end end
    return false
end

function P.alive(zed)
    if zed == nil or zed:isDead() then return false end
    local cell = getCell()
    local list = cell and cell:getZombieList()
    return list ~= nil and list:contains(zed)
end

-- Keep the game's own zombie mind and reactions out of it. Every tick, on every side.
function P.hold(zed)
    zed:setUseless(true)
    zed:setNoTeeth(true)
    zed:setZombiesDontAttack(true)
    if zed:getTarget() ~= nil then zed:setTarget(nil) end
    if not isServer() then zed:getEmitter():stopAll() end
end

-- Every hit is refused before it does anything; its own health is counted by the mod. The game asks once per hit and
-- forgets the answer (IsoGameCharacter.Hit clears avoidDamage), so it is given here, per hit, just before it is read.
Events.OnWeaponHitCharacter.Add(function(wielder, target, weapon, damage)
    if not P.isMimic(target) then return end
    target:setAvoidDamage(true)
    -- The game has already picked its flinch by now. Taken back later, it is stuck in that state with nothing to play and
    -- slides about in its last pose (test MP3), so it has to go here, before the zombie's own update.
    target:setHitReaction("")
    target:setStaggerBack(false)
    target:setKnockedDown(false)
    if P.onHit and not isServer() then P.onHit(wielder, target, weapon, damage) end
end)

-- The game counts a bullet in an arm or leg as a twentieth (CombatConfigKey LEG_HIT_DAMAGE_SPLIT_MODIFIER). A copy that aims at you
-- holds its arms in front of its face, so shots at its head did next to nothing (test MP14). Its arms and legs count as its body.
-- Any other hit, armour included, is well above that twentieth of the weapon's best damage.
P.LIMB = 0.05
function P.fairDamage(weapon, damage)
    if weapon == nil or not weapon:isRanged() or damage <= 0 or damage > weapon:getMaxDamage() * P.LIMB * 1.2 then return damage, false end
    return damage / P.LIMB, true
end

-- An explosive that is thrown (molotov, pipe bomb, smoke bomb ...), not a ball.
function P.thrown(weapon)
    if weapon == nil or not instanceof(weapon, "HandWeapon") or weapon.getPhysicsObject == nil then return false end
    local flies = weapon:getPhysicsObject()
    return flies ~= nil and string.sub(string.lower(tostring(flies)), -4) ~= "ball"
end

-- The mirror ---------------------------------------------------------------------------------------
-- The mirror stands halfway between the two, square to the line between them: walk towards it and it walks towards you.
-- (nx, ny) = the line's direction, length 1.
function P.reflect(vx, vy, nx, ny)
    local d = 2 * (vx * nx + vy * ny)
    return vx - d * nx, vy - d * ny
end

-- Which way it walks compared with where it looks: fwd, back, left or right (y grows to the south).
function P.strafe(mx, my, fx, fy)
    local ahead, right = mx * fx + my * fy, -mx * fy + my * fx
    if math.abs(ahead) >= math.abs(right) then return ahead >= 0 and "fwd" or "back" end
    return right > 0 and "right" or "left"
end
-- The same in eight directions, as you step while you aim (owner, 2026-12-29, test HMP17: slantwise it went to and fro between two of the four). was =
-- the last answer: that one is kept a little past its share, or it still would.
local EIGHT = { "fwd", "fwdright", "right", "backright", "back", "backleft", "left", "fwdleft" }
function P.strafe8(mx, my, fx, fy, was)
    local deg = math.deg(math.atan2(-mx * fy + my * fx, mx * fx + my * fy))
    for i, name in ipairs(EIGHT) do
        local off = math.abs((deg - (i - 1) * 45 + 540) % 360 - 180)
        if name == was and off <= 30 then return was end
    end
    return EIGHT[math.floor((deg + 382.5) / 45) % 8 + 1]
end

-- The nearest of the four, steady too: what you do with your hands on the move exists for four ways only.
function P.fourOf(way) return way and (string.match(way, "^fwd") or string.match(way, "^back")) or way end

local CLASS = { ["2handed"] = "two", heavy = "heavy", spear = "spear", handgun = "handgun", firearm = "firearm", chainsaw = "chainsaw" }
function P.weaponClass(weaponVar) return CLASS[weaponVar or ""] or "one" end

-- The arm that holds a flashlight (owner, 2026-12-29, batches 38 and 40): the game lays it over whatever you do, by the kind of light; for the copy it is part
-- of the animation (tools/make-mimic-probe-anims.js). "" = no light, or a weapon that needs both hands.
local TORCH = { holdingtorchleft = "_ltorch", holdingheavytorchleft = "_lheavy", holdingangletorchleft = "_langle",
    holdingtorchright = "_rtorch", holdingheavytorchright = "_rtorch", holdingangletorchright = "_rangle" }
function P.torchArm(me, class)
    if class ~= "one" and class ~= "handgun" then return "" end
    local right, left = me:getVariableString("RightHandMask"), me:getVariableString("LeftHandMask")
    local arm = class == "one" and TORCH[string.lower(right or "")] or TORCH[string.lower(left or "")] or ""
    if arm == "_lheavy" and (class == "one" or not me:isAiming()) then return "_ltorch" end          -- the same picture without a gun that aims
    return arm
end
-- The same for standing and going without aiming (test MP23: a flashlight in the left hand lay across it at rest): "idle_one" becomes "idle_one_ltorch".
local LOOSE = { idle = true, walk = true, run = true, sprint = true, sneak = true, sneakwalk = true, sneakrun = true }
function P.lit(me, key)
    local how, class = string.match(key or "", "^(%a+)_(%a+)$")
    if me == nil or not LOOSE[how or ""] then return key end
    local arm = P.torchArm(me, class)
    return key .. (arm == "_lheavy" and "_ltorch" or arm)
end

-- States in which the game itself moves the zombie (climbing, falling, getting up): hands off until it is done.
local BUSY = { "climb", "fall", "onground", "getup", "hitreaction", "stagger", "knocked", "bumped", "vehicle" }
function P.busy(zed)
    local s = string.lower(tostring(zed:getCurrentActionContextStateName()))
    for _, b in ipairs(BUSY) do if string.sub(s, 1, #b) == b then return s end end
    return nil
end

-- Is there more on that edge than a fence? A house wall can have a low brick panel in front of it, on the same edge, and to the game the panel
-- alone is a fence (test CA5: it jumped through the wall).
local WALLS = { [true] = { "WallN", "WallNTrans", "WallNW", "WindowN", "DoorWallN" }, [false] = { "WallW", "WallWTrans", "WallNW", "WindowW", "DoorWallW" } }
local function wallToo(sq, north)
    local list, hop = sq:getObjects(), north and IsoFlagType.HoppableN or IsoFlagType.HoppableW
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        local is = o.getProperties and o:getProperties() or nil
        if is ~= nil and not is:has(hop) then
            for _, n in ipairs(WALLS[north]) do if is:has(IsoFlagType[n]) then return true end end
        end
    end
    return false
end

-- A fence between the squares of (x, y) and (x2, y2)? "low" (a zombie can climb it), "tall" or nil, and the direction.
function P.fence(cell, x, y, x2, y2, z)
    local ax, ay, bx, by = math.floor(x), math.floor(y), math.floor(x2), math.floor(y2)
    if math.abs(ax - bx) + math.abs(ay - by) ~= 1 then return nil end
    local s, e = cell:getGridSquare(ax, ay, z), cell:getGridSquare(bx, by, z)
    if s == nil or e == nil or not e:isFree(false) then return nil end
    local dir = bx > ax and "E" or bx < ax and "W" or by > ay and "S" or "N"
    local north = dir == "N" or dir == "S"
    local w = (dir == "N" or dir == "W") and s or e          -- a wall belongs to the square south or east of it
    local fence = s:getHoppableTo(e)
    if fence ~= nil and fence:isHoppable() and not fence:isTallHoppable() then
        if wallToo(w, north) then return nil end
        return "low", dir
    end
    -- A tall fence carries no mark of its own: to the game it is any outdoor wall with nothing built above it, whatever a
    -- player may climb (IsoPlayer.canClimbOverWall).
    if s:getBuilding() ~= nil or e:getBuilding() ~= nil then return nil end
    local collide, hop = north and IsoFlagType.collideN or IsoFlagType.collideW, north and IsoFlagType.HoppableN or IsoFlagType.HoppableW
    if not w:has(IsoObjectType.wall) or not w:has(collide) or w:has(hop) or w:has(IsoFlagType.CantClimb) then return nil end
    local above = cell:getGridSquare(w:getX(), w:getY(), z + 1)
    if above ~= nil and above:has(collide) then return nil end
    return "tall", dir
end

-- A fence just ahead of (x, y) when it goes along (ux, uy)? Looked for a little early, before the zombie touches it: the game
-- would start its own zombie lunge then (tests MP17, MP18).
P.FENCE_AHEAD = 0.45
function P.fenceAhead(cell, x, y, ux, uy, z)
    -- a sprint covers up to a third of a tile in one frame, so its next step counts too
    local far = math.min(0.95, P.FENCE_AHEAD + math.sqrt(ux * ux + uy * uy))
    local ax, ay = math.abs(ux), math.abs(uy)
    local kind, dir = nil, nil
    -- walking slantwise it can meet a fence on either side
    if ax >= ay or ax > 0.3 * ay then kind, dir = P.fence(cell, x, y, x + (ux > 0 and 1 or -1) * far, y, z) end
    if kind == nil and (ay > ax or ay > 0.3 * ax) then kind, dir = P.fence(cell, x, y, x, y + (uy > 0 and 1 or -1) * far, z) end
    return kind, dir
end

-- Can it step from (x, y) to (x2, y2) on floor z? fences = a low fence stops it too (it climbs those another way). Slantwise only with both
-- squares beside the way free: with one of them it cut the corner of a house and stood in a counter behind the wall (test BD1).
-- Not onto stairs: to the game they are free floor, and it carried whoever stepped on them to another floor (test CA5). P.onFlight takes those.
function P.canStep(cell, x, y, x2, y2, z, fences)
    local ax, ay, bx, by = math.floor(x), math.floor(y), math.floor(x2), math.floor(y2)
    if ax == bx and ay == by then return true end
    if math.abs(ax - bx) > 1 or math.abs(ay - by) > 1 then return false end
    local function straight(sx, sy, ex, ey)
        local s, e = cell:getGridSquare(sx, sy, z), cell:getGridSquare(ex, ey, z)
        if s == nil or e == nil or not e:isFree(false) or (e:HasStairs() and not s:HasStairs()) then return false end
        if fences and (P.fence(cell, sx, sy, ex, ey, z) == "low" or e:isVehicleIntersecting()) then return false end
        return not (s:isWallTo(e) or s:isWindowTo(e) or s:isDoorBlockedTo(e))
    end
    if ax == bx or ay == by then return straight(ax, ay, bx, by) end
    return straight(ax, ay, bx, ay) and straight(bx, ay, bx, by) and straight(ax, ay, ax, by) and straight(ax, by, bx, by)
end

-- The copied shot: fired from (mx, my) along (fx, fy) at the victim. Returns true or false and why. sees: may it hit on another floor (owner, 2026-12-29,
-- test WA1)? true or false = is there a clear view between them; it then reaches as far as the victim's own hits on it. nil: never.
function P.shotHits(cell, mx, my, mz, fx, fy, vx, vy, vz, range, sees)
    local other = math.floor(mz) ~= math.floor(vz)
    if other and sees == nil then return false, "another floor" end
    if other then range = math.min(range, T.cfg("MimicDamageTiles")) end
    local dx, dy = vx - mx, vy - my
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist > range then return false, string.format("out of range (%.1f of %.1f tiles)", dist, range) end
    if dist > 0.1 then
        local off = math.deg(math.acos(math.max(-1, math.min(1, (dx * fx + dy * fy) / dist))))
        if off > 12 then return false, string.format("aimed %.0f degrees past", off) end
    end
    if other then
        if not sees then return false, "another floor, no clear view" end
    elseif not T.clearLine(cell, math.floor(mx), math.floor(my), math.floor(mz), math.floor(vx), math.floor(vy)) then
        return false, "stopped by a wall or closed door"
    end
    return true, string.format("%.1f tiles", dist)
end

-- The look -----------------------------------------------------------------------------------------
local function cloneItem(item)
    if item == nil then return nil end
    local copy = instanceItem(item:getFullType())
    if copy == nil then return nil end
    if instanceof(item, "HandWeapon") and instanceof(copy, "HandWeapon") then
        local parts = item:getAllWeaponParts()
        for i = 0, parts:size() - 1 do
            local part = instanceItem(parts:get(i):getFullType())
            if part then copy:attachWeaponPart(part) end
        end
        copy:setContainsClip(item:isContainsClip())
    end
    return copy
end

-- Changes whenever the player looks different (clothes, hair, hands).
function P.lookOf(player)
    local v = player:getHumanVisual()
    local t = { tostring(player:isFemale()), tostring(v:getSkinTexture()), tostring(v:getHairModel()), tostring(v:getBeardModel()) }
    local worn = player:getWornItems()
    for i = 0, worn:size() - 1 do t[#t + 1] = worn:get(i):getItem():getFullType() end
    local a, b = player:getPrimaryHandItem(), player:getSecondaryHandItem()
    t[#t + 1] = "R:" .. (a and a:getFullType() .. a:getID() or "")
    t[#t + 1] = "L:" .. (b and b:getFullType() .. b:getID() or "")
    local att = player:getAttachedItems()
    for i = 0, att:size() - 1 do t[#t + 1] = att:get(i):getLocation() .. ":" .. att:get(i):getItem():getFullType() end
    return table.concat(t, "|")
end

-- Does the zombie still wear what it was given? The game dresses a new zombie itself, sometimes after us (test MP1).
function P.wears(zed, player)
    local a, b = zed:getHumanVisual(), player:getHumanVisual()
    if tostring(a:getSkinTexture()) ~= tostring(b:getSkinTexture()) then return false, "skin" end
    if tostring(a:getHairModel()) ~= tostring(b:getHairModel()) then return false, "hair" end
    local n, worn = 0, player:getWornItems()
    for i = 0, worn:size() - 1 do if worn:get(i):getItem():getVisual() then n = n + 1 end end
    if zed:getItemVisuals():size() ~= n then return false, "clothes" end
    return true
end

-- Vanilla's fishing code takes everyone who equips something for a player and errors on a zombie.
local function guardFishing()
    local H = Fishing and Fishing.Handler
    if H == nil or H.fmgMimicProbeGuard or H.handleFishing == nil then return end
    H.fmgMimicProbeGuard = true
    local original = H.handleFishing
    H.handleFishing = function(who, item)
        if instanceof(who, "IsoZombie") then return end
        return original(who, item)
    end
end

P.guardFishing = guardFishing

-- Something in its hand that only has to look right: the game draws whatever model a weapon names, so a stand-in weapon with
-- the burger's, saw's or book's model shows just that.
local function showing(model)
    if model == nil or model == "" then return nil end
    local item = instanceItem(P.HAND_CARRIER)
    if item then item:setWeaponSpritesByIndex(nil) item:setWeaponSprite(model) end
    return item
end

-- What it holds: the player's items, or what the player's action puts in their hands (MP8). held = { a = , b = }: the model
-- in the right and left hand, "" for nothing, "=" for the player's own weapon.
function P.hands(zed, player, held)
    guardFishing()
    if held then
        zed:setPrimaryHandItem(held.a == "=" and cloneItem(player:getPrimaryHandItem()) or showing(held.a))
        zed:setSecondaryHandItem(held.b == "=" and cloneItem(player:getPrimaryHandItem()) or showing(held.b))
        return
    end
    local a, b = player:getPrimaryHandItem(), player:getSecondaryHandItem()
    local copy = cloneItem(a)
    zed:setPrimaryHandItem(copy)
    if b ~= nil and b == a then zed:setSecondaryHandItem(copy) else zed:setSecondaryHandItem(cloneItem(b)) end
end

-- Dress the zombie as the player. Returns how many clothes were copied and how many the player wears.
function P.dress(zed, player)
    guardFishing()
    zed:setFemaleEtc(player:isFemale())
    local from, to = player:getHumanVisual(), zed:getHumanVisual()
    to:copyFrom(from)
    to:setSkinTextureName(from:getSkinTexture())     -- without a name a zombie gets a rotten skin
    local visuals = zed:getItemVisuals()
    visuals:clear()
    zed:clearWornItems()
    local worn, copied = player:getWornItems(), 0
    for i = 0, worn:size() - 1 do
        local v = worn:get(i):getItem():getVisual()
        if v then visuals:add(ItemVisual.new(v)) copied = copied + 1 end
    end
    local old = zed:getAttachedItems()
    local places = {}
    for i = 0, old:size() - 1 do places[#places + 1] = old:get(i):getLocation() end
    for _, place in ipairs(places) do zed:setAttachedItem(place, nil) end
    local att = player:getAttachedItems()
    for i = 0, att:size() - 1 do zed:setAttachedItem(att:get(i):getLocation(), cloneItem(att:get(i):getItem())) end
    P.hands(zed, player, nil)
    zed:onWornItemsChanged()
    zed:resetModelNextFrame()
    return copied, worn:size()
end
