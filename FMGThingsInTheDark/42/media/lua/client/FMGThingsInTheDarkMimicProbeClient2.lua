-- FMG Things in the Dark: MIMIC RISK TEST, player side of the parts that need no Mimic (M.A.D., door knocks, body item,
-- double XP, going far away). TEST CODE, remove before an upload.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local mad, backTo, knocks = false, nil, nil

-- M.A.D. (MP10) -------------------------------------------------------------------------------------
-- Vision: vanilla's search mode overlay, a clear circle with a blurred, dark rest. Aim: the aiming delay is kept high, as if
-- you had just raised the gun.
P.MAD_RADIUS, P.MAD_DELAY = 5, 40
local function setMad(on)
    mad = on
    local sm = getSearchMode()
    if not on then
        sm:setOverrideSearchManager(0, false)
        sm:setEnabled(0, false)
        local me = getSpecificPlayer(0)
        if me then me:setAimingDelay(0) end
    end
    P.log("M.A.D. " .. (on and "on" or "off"))
end

local function madTick(me)
    local sm = getSearchMode()
    if not sm:isOverrideSearchManager(0) then sm:setOverrideSearchManager(0, true) end
    sm:getRadius(0):setTargets(P.MAD_RADIUS, P.MAD_RADIUS)
    sm:getGradientWidth(0):setTargets(3, 3)
    sm:getBlur(0):setTargets(0.8, 0)
    sm:getDesat(0):setTargets(0.7, 0.2)
    sm:getDarkness(0):setTargets(0.85, 0)
    if not sm:isEnabled(0) then sm:setEnabled(0, true) end
    if me:isAiming() and me:getAimingDelay() < P.MAD_DELAY then me:setAimingDelay(P.MAD_DELAY) end
end

-- The knock (MP12): three slow ones, the door shaking each time. Lua can't ask for vanilla's door shake by name, but the
-- "struggling with a locked door" call does it; its rattle sound is cut, the knock is ours.
local KNOCK_MS = 900
function P.knock(args)
    knocks = { x = args.x, y = args.y, z = args.z, left = 3, at = T.now() }
    if P.VOICE_ON then P.shotSound("FMGTitDMimicProbe_KnockLaugh", args.x, args.y, args.z) end      -- a quiet laugh behind the door (owner, 2026-12-26)
end

local function knockTick(me, now)
    if now < knocks.at then return end
    local sq = getCell():getGridSquare(knocks.x, knocks.y, knocks.z)
    local objects, door = sq and sq:getObjects(), nil
    for i = 0, (objects and objects:size() or 0) - 1 do
        local o = objects:get(i)
        if instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) then door = o end
    end
    if door == nil then knocks = nil return P.log("the door is not loaded here") end
    door:forceStruggleEffects(me)
    me:getEmitter():stopSoundByName("DoorIsLocked")
    me:getEmitter():stopSoundByName("GarageDoorLocked")
    P.shotSound("ZombieThumpWood", knocks.x, knocks.y, knocks.z)
    knocks.left, knocks.at = knocks.left - 1, now + KNOCK_MS
    if knocks.left == 0 then
        P.log("3 knocks done, the door's health " .. door:getHealth())
        knocks = nil
    end
end

local failed = nil
Events.OnTick.Add(function()
    local me = getSpecificPlayer(0)
    if me == nil then return end
    local ok, err = pcall(function()
        if mad then madTick(me) end
        if knocks then knockTick(me, T.now()) end
    end)
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

function P.menu2(menu)
    menu:addOption(mad and "M.A.D. off (MP10)" or "M.A.D. on (MP10)", nil, function() setMad(not mad) end)
    menu:addOption("Put its body item in my bag (MP11)", nil, function() P.toServer("bodyitem", {}) end)
    menu:addOption("Knock at the nearest closed door (MP12)", nil, function() P.toServer("knock", {}) end)
    menu:addOption(P.xpOn and "Double XP off (MP13)" or "Double XP on (MP13)", nil, function() P.toServer("xp", { on = not P.xpOn }) end)
    local me = getSpecificPlayer(0)
    if backTo then
        menu:addOption("Take me back (MP15)", nil, function()
            me:teleportTo(backTo.x, backTo.y, backTo.z)
            backTo = nil
        end)
    else
        menu:addOption("Take me 200 tiles away (MP15)", nil, function()
            backTo = { x = me:getX(), y = me:getY(), z = me:getZ() }
            me:teleportTo(me:getX() + 200, me:getY(), 0)
        end)
    end
end

-- The Mimic's skin: the game shrinks body and clothing pictures to the player's Maximum Texture Size (256 unless changed),
-- which wipes out the drawn lines. The first one to load a picture decides its size, so this loads it first, in full
-- (4 = compressed, 64 = smaller copies for when it's drawn small, so the lines don't shimmer).
local skin
local function loadSkin()
    skin = Texture and Texture.getSharedTexture and Texture.getSharedTexture("media/textures/fmg_titd_mimicprobe/FMGTitDMimicProbeSkin.png", 68)
end
Events.OnInitWorld.Add(loadSkin)
Events.OnGameStart.Add(loadSkin)
local function skinSize()
    Events.EveryOneMinute.Remove(skinSize)
    P.log(skin and ("Mimic skin " .. skin:getWidth() .. " x " .. skin:getHeight()) or "Mimic skin not found")
end
Events.EveryOneMinute.Add(skinSize)
