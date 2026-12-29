-- FMG Things in the Dark: MIMIC RISK TEST, player side of the parts that need no Mimic (door knocks, body item,
-- double XP, going far away). TEST CODE, remove before an upload.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
local backTo, knocks = nil, {}

-- The knock (MP12): three slow ones, the door shaking each time. Lua can't ask for vanilla's door shake by name, but the
-- "struggling with a locked door" call does it; its rattle sound is cut, the knock is ours.
local KNOCK_MS = 900
-- The first visit's laugh: deeper and quieter than later on (owner, 2026-12-27, test HA1).
P.LOW = { PITCH = 0.8, VOL = 0.5 }
function P.lowLaugh(x, y, z)
    local e = getWorld():getFreeEmitter(x, y, z or 0)
    local ref = e:playSoundImpl("FMGTitDMimicProbe_KnockLaugh", false, nil)
    if ref == nil or ref == 0 then return P.log("sound KnockLaugh doesn't play") end
    e:setVolume(ref, P.LOW.VOL)
    e:setPitch(ref, P.LOW.PITCH)
end

function P.knock(args)
    knocks[#knocks + 1] = { x = args.x, y = args.y, z = args.z, left = 3, at = T.now(), north = args.north }
    local me = getSpecificPlayer(0)
    if me and args.haunt and me:isAsleep() then me:forceAwake() P.log("the knocks wake you") end
    if args.haunt then P.lurkKnock() end
    if P.VOICE_ON and args.low then P.lowLaugh(args.x, args.y, args.z) elseif P.VOICE_ON then P.shotSound("FMGTitDMimicProbe_KnockLaugh", args.x, args.y, args.z) end      -- a quiet laugh behind the door (owner, 2026-12-26)
end

local function knockTick(me, now, knocks)       -- true once it is over
    if now < knocks.at then return end
    local sq = getCell():getGridSquare(knocks.x, knocks.y, knocks.z)
    local objects, door = sq and sq:getObjects(), nil
    for i = 0, (objects and objects:size() or 0) - 1 do
        local o = objects:get(i)
        local fits = instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())
        if fits and (knocks.north == nil or o:isNorth() == knocks.north) then door = o end
    end
    if door == nil then P.log("the door is not loaded here") return true end
    door:forceStruggleEffects(me)
    me:getEmitter():stopSoundByName("DoorIsLocked")
    me:getEmitter():stopSoundByName("GarageDoorLocked")
    P.shotSound("ZombieThumpWood", knocks.x, knocks.y, knocks.z)
    knocks.left, knocks.at = knocks.left - 1, now + KNOCK_MS
    if knocks.left == 0 then
        P.log("3 knocks done, the door's health " .. door:getHealth())
        return true
    end
end

local failed = nil
Events.OnTick.Add(function()
    local me = getSpecificPlayer(0)
    if me == nil then return end
    local ok, err = pcall(function()
        for i = #knocks, 1, -1 do if knockTick(me, T.now(), knocks[i]) then table.remove(knocks, i) end end
    end)
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)

-- The screen went black for the owner on 2026-12-27 without an error. This writes down everything that can darken it, says it in short, and
-- takes the game's own black curtain (the one for sleeping) away.
function P.whyDark()
    local me, list = getSpecificPlayer(0), {}
    local function add(name, f)
        local ok, v = pcall(f)
        list[#list + 1] = name .. " " .. (ok and (type(v) == "number" and string.format("%.2f", v) or tostring(v)) or "?")
    end
    local sq = me:getCurrentSquare()
    add("time", function() return getGameTime():getTimeOfDay() end)
    add("curtain", function() return UIManager.getFadeAlpha(0) end)
    add("asleep", function() return me:isAsleep() end)
    add("Always Day", function() return me:isAlwaysDayCheat() end)
    add("daylight", function() return getClimateManager():getDayLightStrength() end)
    add("night", function() return getClimateManager():getNightStrength() end)
    add("ambient", function() return getClimateManager():getAmbient() end)
    add("light where I stand", function() return sq:getLightLevel(0) end)
    add("in a room", function() return sq:isInARoom() end)
    add("power", function() return sq:haveElectricity() end)
    add("M.A.D.", function() return (P.madLevel()) end)
    add("search view", function() return getSearchMode():isEnabled(0) end)
    add("NoClip", function() return me:isNoClip() end)
    add("spot", function() return string.format("%.1f,%.1f,%.1f", me:getX(), me:getY(), me:getZ()) end)
    local text = table.concat(list, ", ")
    P.log("why is it dark: " .. text)
    me:Say(text)
    pcall(function() UIManager.setFadeBeforeUI(0, false) UIManager.FadeIn(0, 1) end)
    return text
end

-- Your own voice while it chokes you (owner, 2026-12-29, test HSN2): the game's voices, played by name in the voice your character has. Off until the owner
-- has picked one (Workbench, Sounds: struggle-A to -G).
local VOICES = { { "A, dragging", "CorpseDragging" }, { "B, high effort", "CorpseHighEffort" }, { "C, heavy swing", "MeleeAttackHeavy" }, { "D, pain from a blow", "PainFromHitBlunt" }, { "E, climbing in", "ClimbWindow" },
    { "F, a zombie's scratch", "PainFromScratch" }, { "G, a zombie's tear", "PainFromLacerate" } }
local voice, nextVoice = nil, 0
function P.chokeVoice(me, now)
    if voice == nil or now < nextVoice then return end
    nextVoice = now + 1100 + ZombRand(700)
    me:transmitPlayerVoiceSound(voice)
end
local function voiceMenu(menu)
    local sub = ISContextMenu:getNew(menu)
    menu:addSubMenu(menu:addOption("My voice while it chokes me", nil, nil), sub)
    for _, v in ipairs(VOICES) do
        sub:addOption(v[1] .. (voice == v[2] and " (now)" or ""), nil, function() voice = v[2] P.log("struggle voice " .. v[1]) getSpecificPlayer(0):transmitPlayerVoiceSound(voice) end)
    end
    sub:addOption("None" .. (voice == nil and " (now)" or ""), nil, function() voice = nil end)
end

function P.menu2(menu)
    voiceMenu(menu)
    menu:addOption("The screen is black: note why", nil, P.whyDark)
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
