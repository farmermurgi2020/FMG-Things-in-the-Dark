-- FMG Things in the Dark: MIMIC, the haunting on the player's side (RM-25): coughing at the opened door, the stage and its icon texts, and
-- what it does behind the second door. Still in the test files, see FMGThingsInTheDarkMimicProbe.lua.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.LURK = { WAIT = 4000, LOCK = 900, LAUGH = 4300, SIGHT = 25, NOTICE = 250, AIM = 20 }       -- ms, tiles, degrees; LAUGH = its laugh once through (test HA3)
P.hauntStage = -1
local coughs = nil

function P.onHaunt(command, args)
    local me = getSpecificPlayer(0)
    if command == "haunt" then
        if args.stage ~= P.hauntStage then P.log("my stage: " .. (args.stage >= 0 and args.stage or "none")) end
        P.hauntStage = args.stage
    elseif command == "hauntsay" then
        if me then me:Say(args.t) end
    elseif command == "mirrored" then P.mirrored(args)
    elseif command == "boo" then     -- the first door is opened: smoke, its sound, you cough
        P.smoke(args.x, args.y, args.z, 0, P.GHOST.BURST, P.GHOST.DIM)
        P.ghostRun(args.way, args.z, args.fx, args.fy)
        if P.VOICE_ON then P.shotSound("FMGTitDMimicProbe_Change", args.x, args.y, args.z) end
        if me and T.playerKey(me) == args.victim then coughs = { left = 2, at = T.now() + 500 } end
    end
end

-- Nothing but fences, windows and air between me and that spot? The game's own sight, what is lit up on the screen; it was only a line that no
-- wall may cross, and to that a tall fence and some windows are walls (test RU2).
function P.openView(me, x, y, z)
    local sq = getCell():getGridSquare(math.floor(x), math.floor(y), z)
    if sq == nil then return false end
    if sq.isCouldSee ~= nil and sq:isCouldSee(0) == true then return true end
    return math.floor(me:getZ()) == z and T.clearLine(getCell(), math.floor(me:getX()), math.floor(me:getY()), z, math.floor(x), math.floor(y))
end

-- Do I see it at (x, y)? For everybody's game.
local function seen(me, x, y, z)
    local dx, dy = x - me:getX(), y - me:getY()
    if math.floor(me:getZ()) ~= z or dx * dx + dy * dy > P.LURK.SIGHT * P.LURK.SIGHT then return false end
    return dx * me:getForwardDirectionX() + dy * me:getForwardDirectionY() > 0 and P.openView(me, x, y, z)
end

-- Does this game's player see it on the second visit, whoever that is, door shut or not? Not in a glance of a few frames, nor when it is hidden
-- in the dark. True once it is told to the server.
local noticing = nil
function P.lurkWatch(zed, x, y, z, now)
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() or (zed:getAlpha(0) or 1) < 0.4 or not seen(me, x, y, z) then noticing = nil return false end
    noticing = noticing or now
    if now - noticing < P.LURK.NOTICE then return false end
    noticing = nil
    P.log("I see it at the door")
    P.toServer("lurknoticed", {})
    return true
end

-- What it does now, in the victim's game. L keeps where it is in it: { t, step, knockAt, dodgeAt }; open = the door is.
-- Returns the clip and whether it looks at you; "flee" when it is time to run.
-- noticed: somebody saw it before the door was opened.
function P.lurkNow(L, now, me, x, y, z, open, noticed)
    if not open then
        if L.knockAt and now - L.knockAt < P.moveMs("mv_knockdoor") then return "mv_knockdoor", false, now - L.knockAt end
        return "mv_stand", false
    end
    L.openAt = L.openAt or now
    local eyes = not L.told and seen(me, x, y, z)
    if eyes then L.told = true P.toServer("lurkseen", {}) end
    if L.step == nil then
        if not eyes and not noticed and now - L.openAt < P.LURK.WAIT then return "mv_stand", false end
        L.step, L.t = "lock", now
        P.log(eyes and "its eyes are on you" or noticed and "somebody saw it" or "you never looked: it laughs anyway")
    end
    if L.dodgeAt then                -- whatever comes at it: it steps aside, then runs
        if now - L.dodgeAt < P.moveMs(L.dodge) then return L.dodge, true end
        return "flee"
    end
    if L.step == "lock" then
        if now - L.t < P.LURK.LOCK then return "mv_stand", true end
        L.step, L.t = "laugh", now
    end
    if now - L.t < P.LURK.LAUGH then return "mv_laugh", true end
    return "flee"
end

-- Is it aimed at? For shots that miss, or never could hit.
function P.aimsAt(me, x, y)
    local dx, dy = x - me:getX(), y - me:getY()
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then return true end
    return (dx * me:getForwardDirectionX() + dy * me:getForwardDirectionY()) / len > math.cos(math.rad(P.LURK.AIM))
end

-- Its icon, for FMGThingsInTheDarkMimicProbeIcons.lua. Pictures: picked on the Workbench 2026-12-27.
P.STAGE_ICONS = {
    [0] = { name = "I feel like I am being watched", pic = "stage0", lines = { "Something knocked, and you opened.", "It comes back at night. Leave the door shut for 2 days and it gives up." } },
    [1] = { name = "What was that!?", pic = "stage1", lines = { "You have seen it, and it has seen you.", "Mirrors wail: come into the view of one and it finds you. Kept away from them for 2 days it loses your trail." } },
    [2] = { name = "Am I going MAD?!?, is that me?", pic = "stage2", lines = { "A mirror has seen you. It is coming, and it looks like you.", "Look at it and it copies you, look away and it runs at you. Kill it or drive it off." } },
}

function P.lurkTick(now)
    local me = getSpecificPlayer(0)
    if coughs == nil or me == nil then return end
    if me:isDead() then coughs = nil return end
    if now < coughs.at then return end
    me:transmitPlayerVoiceSound("Cough")
    coughs.left, coughs.at = coughs.left - 1, now + 1600
    if coughs.left == 0 then coughs = nil end
end

-- Stage 1: wailing from the nearest mirror on your floor, louder the closer you are (docs/MIMIC.md, stage 2). Only you hear it. It carries twice as
-- far as the mirror's own view, walls or not: that is the warning. The squares round you are looked through one row a frame.
-- From 10 tiles on, in full at 1 tile (owner, 2026-12-28).
P.WAIL = { REACH = 10, FULL = 1, RISE = 1500, LEAST = 0.1 }
local wail = { row = 0, vol = 0, last = 0 }
function P.wailAt(d)
    local W = P.WAIL
    if d > W.REACH then return 0 end
    return W.LEAST + (1 - W.LEAST) * math.min(1, (W.REACH - d) / (W.REACH - W.FULL))
end

-- The mirror has seen you (owner, 2026-12-28): the sound of a moving Weeping Angel, once; as it dies down the Mimic's laugh, once; then its
-- idle sound, quieter. The wailing goes on meanwhile and is gone 15 seconds after the first sound, the idle sound right after it. All from the mirror.
-- LAUGH_AT: ms until that sound is low enough (3.5 and 5.5 s in, measured); LAUGH: once through.
P.MIRROR = { FADE = 15000, LAUGH_AT = { FMGTitD_AngelLostSoul = 3500, FMGTitD_AngelDuel = 5500 }, LAUGH = 4300, OUT = 250, IDLE = 0.35, IDLE_IN = 1000, IDLE_OUT = 2000 }
local scene = nil                    -- { t, x, y, z, from = how loud the wailing was, laughAt, laugh, idle }
function P.mirrored(args)
    local me = getSpecificPlayer(0)
    if me == nil then return end
    local x, y = args.x + 0.5, args.y + 0.5
    local step = T.Angel.cues.step
    local impact = step[ZombRand(#step) + 1]
    P.mirrorQuiet()
    scene = { t = T.now(), x = x, y = y, z = args.z, from = math.max(wail.vol, P.wailAt(T.dist(x, y, me:getX(), me:getY()))), laughAt = P.MIRROR.LAUGH_AT[impact] or 4000 }
    T.Client.playCue({ s = impact, x = args.x, y = args.y, z = args.z })
    P.log("the mirror has you: " .. impact)
end
-- One sound of the scene, kept at that loudness; vol nil or 0: it ends. Returns what to keep of it.
local function keep(s, name, vol)
    if vol == nil or vol <= 0 then if s then s.e:stopSoundLocal(s.ref) end return nil end
    if s == nil or not s.e:isPlaying(s.ref) then
        if not P.VOICE_ON then return nil end
        local e = getWorld():getFreeEmitter(scene.x, scene.y, scene.z)
        local ref = e:playSoundImpl("FMGTitDMimicProbe_" .. name, false, nil)
        if ref == nil or ref == 0 then return nil end
        s = { e = e, ref = ref }
    end
    s.e:setPos(scene.x, scene.y, scene.z)
    s.e:setVolume(s.ref, vol)
    return s
end
function P.mirrorQuiet()
    if scene then keep(scene.laugh, nil, 0) keep(scene.idle, nil, 0) end
    scene = nil
end
function P.mirrorTick(now)
    if scene == nil then return end
    local me, C, el = getSpecificPlayer(0), P.MIRROR, now - scene.t
    if me == nil or me:isDead() or el >= C.FADE + C.IDLE_OUT then P.mirrorQuiet() return end
    local laugh = el - scene.laughAt
    scene.laugh = keep(scene.laugh, "Laugh", laugh >= 0 and laugh < C.LAUGH and math.min(1, (C.LAUGH - laugh) / C.OUT) or 0)
    local idle = laugh - C.LAUGH
    scene.idle = keep(scene.idle, "Idle", idle > 0 and C.IDLE * math.min(1, idle / C.IDLE_IN, (C.FADE + C.IDLE_OUT - el) / C.IDLE_OUT) or 0)
end

function P.wailTick(now)
    local me, W = getSpecificPlayer(0), P.WAIL
    local ms = math.max(0, math.min(200, now - wail.last))
    wail.last = now
    local on = me ~= nil and not me:isDead() and P.hauntStage == 1 and T.cfg("Mimics") ~= false
    if not on then wail.at, wail.best, wail.row = nil, nil, 0
    else
        local px, py, pz = math.floor(me:getX()), math.floor(me:getY()), math.floor(me:getZ())
        local x = px - W.REACH + wail.row
        for y = py - W.REACH, py + W.REACH do
            local d = T.dist(x + 0.5, y + 0.5, me:getX(), me:getY())
            if d <= W.REACH and (wail.best == nil or d < wail.best.d) and T.squareMirrors(getCell():getGridSquare(x, y, pz)) then
                wail.best = { x = x + 0.5, y = y + 0.5, z = pz, d = d }
            end
        end
        wail.row = wail.row + 1
        if wail.row > 2 * W.REACH then wail.at, wail.best, wail.row = wail.best, nil, 0 end
    end
    local want = 0
    if wail.at and math.floor(me:getZ()) == wail.at.z then
        local d = T.dist(wail.at.x, wail.at.y, me:getX(), me:getY())
        want = P.wailAt(d)
    end
    if scene then                    -- it has you: fading, wherever you go
        wail.x, wail.y, wail.z = scene.x, scene.y, scene.z
        wail.vol = math.max(0, scene.from * (1 - (now - scene.t) / P.MIRROR.FADE))
    elseif wail.vol < want then wail.vol = math.min(want, wail.vol + ms / W.RISE) else wail.vol = math.max(want, wail.vol - ms / W.RISE) end
    if wail.vol <= 0 then
        if wail.ref then wail.e:stopSoundLocal(wail.ref) P.log("the mirrors are silent") end
        wail.e, wail.ref = nil, nil
        return
    end
    if wail.at then wail.x, wail.y, wail.z = wail.at.x, wail.at.y, wail.at.z end
    if wail.ref == nil or not wail.e:isPlaying(wail.ref) then
        if not P.VOICE_ON or now < (wail.failed or 0) then return end
        local first = wail.ref == nil
        wail.e = getWorld():getFreeEmitter(wail.x, wail.y, wail.z)
        wail.ref = wail.e:playSoundImpl("FMGTitDMimicProbe_Wail", false, nil)
        if wail.ref == nil or wail.ref == 0 then wail.ref, wail.failed = nil, now + 5000 return P.log("sound Wail doesn't play") end
        if first then P.log(string.format("a mirror wails at %.0f,%.0f", wail.x, wail.y)) end
    end
    wail.e:setPos(wail.x, wail.y, wail.z)
    wail.e:setVolume(wail.ref, wail.vol)
end
function P.wailing() return wail.vol, wail.at end

function P.hauntMenuOptions(menu)
    local sub = ISContextMenu:getNew(menu)
    menu:addSubMenu(menu:addOption("Haunting", nil, nil), sub)
    for _, o in ipairs({ { "How does it stand?", {} }, { "First visit now (gives stage 0)", { visit = 1 } }, { "Second visit now (gives stage 1)", { visit = 2 } },
        { "Set: no stage", { stage = -1 } }, { "Set: stage 0", { stage = 0 } }, { "Set: stage 1", { stage = 1 } }, { "Set: stage 2 (it comes from 100 tiles away)", { stage = 2 } }, { "24 hours without a step", { skip = true } } }) do
        sub:addOption(o[1], nil, function() P.toServer("hauntmenu", o[2]) end)
    end
end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(function() P.lurkTick(T.now()) P.mirrorTick(T.now()) P.wailTick(T.now()) end)
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)
