-- FMG Things in the Dark: MIMIC RISK TEST, player side of the parts that need no Mimic (door knocks, body item,
-- double XP, going far away). TEST CODE, remove before an upload.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local backTo, knocks = nil, nil

-- The knock (MP12): three slow ones, the door shaking each time. Lua can't ask for vanilla's door shake by name, but the
-- "struggling with a locked door" call does it; its rattle sound is cut, the knock is ours.
local KNOCK_MS = 900
function P.knock(args)
    knocks = { x = args.x, y = args.y, z = args.z, left = 3, at = T.now(), window = args.window, north = args.north, whisper = args.whisper }
    local me = getSpecificPlayer(0)
    if me and args.haunt and me:isAsleep() then me:forceAwake() P.log("the knocks wake you") end
    if args.haunt then P.lurkKnock() end
    if P.VOICE_ON then P.shotSound("FMGTitDMimicProbe_KnockLaugh", args.x, args.y, args.z) end      -- a quiet laugh behind the door (owner, 2026-12-26)
end

local function knockTick(me, now)
    if now < knocks.at then return end
    if knocks.left == 0 then         -- after the last one: the vanilla whisper, in your own voice
        local name = P.voiceOf(me, ZombRand(2) == 0 and "WhisperPsst" or "WhisperHey")
        P.sayAs(name, me:getVoicePitch(), knocks.x, knocks.y, knocks.z)
        knocks = nil
        return
    end
    local sq = getCell():getGridSquare(knocks.x, knocks.y, knocks.z)
    local objects, door = sq and sq:getObjects(), nil
    for i = 0, (objects and objects:size() or 0) - 1 do
        local o = objects:get(i)
        local fits = instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())
        if knocks.window then fits = instanceof(o, "IsoWindow") end
        if fits and (knocks.north == nil or o:isNorth() == knocks.north) then door = o end
    end
    if door == nil then knocks = nil return P.log("the door is not loaded here") end
    door:forceStruggleEffects(me)
    me:getEmitter():stopSoundByName("DoorIsLocked")
    me:getEmitter():stopSoundByName("GarageDoorLocked")
    me:getEmitter():stopSoundByName("WindowIsLocked")
    P.shotSound("ZombieThumpWood", knocks.x, knocks.y, knocks.z)
    knocks.left, knocks.at = knocks.left - 1, now + KNOCK_MS
    if knocks.left == 0 then
        P.log("3 knocks done" .. (knocks.window and " at a window" or ", the door's health " .. door:getHealth()))
        if not knocks.whisper then knocks = nil end
    end
end

local failed = nil
Events.OnTick.Add(function()
    local me = getSpecificPlayer(0)
    if me == nil then return end
    local ok, err = pcall(function()
        if knocks then knockTick(me, T.now()) end
    end)
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

function P.menu2(menu)
    P.hauntMenuOptions(menu)
    P.madMenu(menu)
    menu:addOption("Put its body item in my bag (MP11)", nil, function() P.toServer("bodyitem", {}) end)
    menu:addOption("Knock at the nearest closed door (MP12)", nil, function() P.toServer("knock", {}) end)
    menu:addOption(P.xpOn and "Double XP off (MP13)" or "Double XP on (MP13)", nil, function() P.toServer("xp", { on = not P.xpOn }) end)
    menu:addOption(P.fearOn and "Fear of Reflections off (IC1)" or "Fear of Reflections on (IC1)", nil, function() P.toServer("fear", { on = not P.fearOn }) end)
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
