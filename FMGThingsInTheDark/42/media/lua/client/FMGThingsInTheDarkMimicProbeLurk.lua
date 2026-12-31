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
        P.hauntStage, P.mirrorsWail = args.stage, args.wail == true
    elseif command == "hauntsay" then
        if me then me:Say(args.t) end
    elseif command == "mirrored" then P.mirrored(args)
    elseif command == "boo" then     -- the first door is opened: smoke, its sound, you cough; thick: it was there itself, and is gone behind that
        if args.thick then P.smoke(args.x, args.y, args.z, 0) end
        P.smoke(args.x, args.y, args.z, 0, P.GHOST.BURST, P.GHOST.DIM)
        P.ghostRun(args.way, args.z, args.fx, args.fy)
        if P.VOICE_ON then P.shotSound("FMGTitDMimicProbe_Change", args.x, args.y, args.z) end
        if me and T.playerKey(me) == args.victim then coughs = { left = 2, at = T.now() + 500 } end
    end
end

-- Nothing but fences, windows and air between me and that spot? The game's own sight, what is lit up on the screen; it was only a line that no
-- wall may cross, and to that a tall fence and some windows are walls (test RU2).
-- On another floor that sight says no though you look right at it from a roof (owner, 2026-12-29, tests HWA1, HWA2, HDF1): there the line from your eyes
-- to its chest counts (P.viewAcross).
function P.openView(me, x, y, z)
    local sq = getCell():getGridSquare(math.floor(x), math.floor(y), z)
    if sq == nil then return false end
    if sq.isCouldSee ~= nil and sq:isCouldSee(0) == true then return true end
    if math.floor(me:getZ()) ~= z then return P.viewAcross(getCell(), me:getX(), me:getY(), me:getZ(), x, y, z) end
    return T.clearLine(getCell(), math.floor(me:getX()), math.floor(me:getY()), z, math.floor(x), math.floor(y))
end

-- Do I see it at (x, y)? For everybody's game.
local function seen(me, x, y, z)
    local dx, dy = x - me:getX(), y - me:getY()
    if math.floor(me:getZ()) ~= z or dx * dx + dy * dy > P.LURK.SIGHT * P.LURK.SIGHT then return false end
    return dx * me:getForwardDirectionX() + dy * me:getForwardDirectionY() > 0 and P.openView(me, x, y, z)
end

-- Does this game's player see it on the second visit, whoever that is, door shut or not? Not in a glance of a few frames, nor when it is hidden
-- in the dark. True once it is told to the server.
local noticing = {}              -- [its zombie] = since when
-- Why it isn't noticed, for the log (test HZS3): one line at each change, at most one a second, within 12 tiles.
local function unseen(me, zed, x, y, z)
    if (zed:getAlpha(0) or 1) < 0.4 then return "too faint" end
    if math.floor(me:getZ()) ~= z then return "on another floor" end
    if (x - me:getX()) * me:getForwardDirectionX() + (y - me:getY()) * me:getForwardDirectionY() <= 0 then return "behind me" end
    return "something is in the way"
end
local blind = { at = 0 }
local function tellBlind(me, zed, x, y, z, now)
    if T.dist(x, y, me:getX(), me:getY()) > 12 or now - blind.at < 1000 then return end
    local why = unseen(me, zed, x, y, z)
    if why == blind.why and zed == blind.zed then return end
    blind = { at = now, why = why, zed = zed }
    P.log(string.format("it isn't noticed: %s (%.1f tiles, visible %.2f, my height %.3f, its height %.3f, its floor %d)", why, T.dist(x, y, me:getX(), me:getY()),
        zed:getAlpha(0) or -1, me:getZ(), zed:getZ(), z))
end
function P.lurkWatch(zed, x, y, z, now, command, of)
    local me = getSpecificPlayer(0)
    if me == nil or me:isDead() or (zed:getAlpha(0) or 1) < 0.4 or not seen(me, x, y, z) then
        noticing[zed] = nil
        if me and command == "lurknoticed" then tellBlind(me, zed, x, y, z, now) end
        return false
    end
    noticing[zed] = noticing[zed] or now
    if now - noticing[zed] < P.LURK.NOTICE then return false end
    noticing[zed] = nil
    P.log(command == "sighted" and "I see somebody's Mimic" or "I see it at the door")
    P.toServer(command, { of = of })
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
    [1] = { name = "What was that!?", pic = "stage1", lines = { "You have seen it, and it has seen you.", "From the next night on the mirrors wail, 22:00 to 04:00: come into the view of one and it finds you. Kept away from them for 2 days it loses your trail." } },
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

-- Stage 1: wailing from every mirror near you on your floor (owner, 2026-12-28; the nearest MOST of them), louder the closer you are (docs/MIMIC.md, stage 2). Only you hear it. It carries twice as
-- far as the mirror's own view, walls or not: that is the warning. The squares round you are looked through one row a frame.
-- From 10 tiles on, in full at 1 tile (owner, 2026-12-28).
P.WAIL = { REACH = 10, FULL = 1, RISE = 1500, LEAST = 0.1, MOST = 4 }
local wail = { row = 0, last = 0, near = {}, found = {}, on = {} }       -- on = the mirrors that sound: { x, y, z, vol, from, e, ref, pitch }
local function wailFrom(x, y, z)
    for _, v in ipairs(wail.on) do if v.x == x and v.y == y and v.z == z then return v end end
    local v = { x = x, y = y, z = z, vol = 0, pitch = 1 - 0.04 * (#wail.on % P.WAIL.MOST) }      -- not all in one voice
    wail.on[#wail.on + 1] = v
    return v
end
function P.wailAt(d)
    local W = P.WAIL
    if d > W.REACH then return 0 end
    return W.LEAST + (1 - W.LEAST) * math.min(1, (W.REACH - d) / (W.REACH - W.FULL))
end

-- The mirror has seen you (owner, 2026-12-28, version "Lost Soul B"): the Weeping Angel's Lost Soul, once, and at the same moment the Mimic's
-- laugh, once, about as loud; then its idle sound, quieter, for 60 seconds, fading out slowly after that. All mirrors go on wailing until then and
-- are silent 15 seconds later. LAUGH: once through.
P.MIRROR = { IMPACT = "FMGTitD_AngelLostSoul", FADE = 15000, LAUGH = 4300, OUT = 250, IDLE = 0.35, IDLE_IN = 1000, IDLE_FOR = 60000, IDLE_OUT = 10000 }
local scene = nil                    -- { t, x, y, z, laugh, idle }
function P.mirrored(args)
    local me = getSpecificPlayer(0)
    if me == nil then return end
    local x, y = args.x + 0.5, args.y + 0.5
    P.mirrorQuiet()
    scene = { t = T.now(), x = x, y = y, z = args.z }
    local it = wailFrom(x, y, args.z)
    it.vol = math.max(it.vol, P.wailAt(T.dist(x, y, me:getX(), me:getY())))
    for _, v in ipairs(wail.on) do v.from = v.vol end
    T.Client.playCue({ s = P.MIRROR.IMPACT, x = args.x, y = args.y, z = args.z })
    P.log("the mirror has you")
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
    local idle = el - C.LAUGH
    if me == nil or me:isDead() or idle >= C.IDLE_FOR + C.IDLE_OUT then P.mirrorQuiet() return end
    scene.laugh = keep(scene.laugh, "MirrorLaugh", el < C.LAUGH and math.min(1, (C.LAUGH - el) / C.OUT) or 0)
    scene.idle = keep(scene.idle, "Idle", idle > 0 and C.IDLE * math.min(1, idle / C.IDLE_IN, (C.IDLE_FOR + C.IDLE_OUT - idle) / C.IDLE_OUT) or 0)
end

-- One mirror's wailing at its loudness v.vol. False once it is over.
local function wailOn(v, now)
    if v.vol <= 0 then
        if v.ref then v.e:stopSoundLocal(v.ref) P.log(string.format("the mirror at %.0f,%.0f is silent", v.x, v.y)) end
        return false
    end
    if v.ref == nil or not v.e:isPlaying(v.ref) then
        if not P.VOICE_ON or now < (v.failed or 0) then return true end
        local first = v.ref == nil
        v.e = getWorld():getFreeEmitter(v.x, v.y, v.z)
        v.ref = v.e:playSoundImpl("FMGTitDMimicProbe_Wail", false, nil)
        if v.ref == nil or v.ref == 0 then
            v.ref, v.failed = nil, now + 5000
            P.log("sound Wail doesn't play")
            return true
        end
        v.e:setPitch(v.ref, v.pitch)
        if first then P.log(string.format("a mirror wails at %.0f,%.0f", v.x, v.y)) end
    end
    v.e:setPos(v.x, v.y, v.z)
    v.e:setVolume(v.ref, v.vol)
    return true
end

function P.wailTick(now)
    local me, W = getSpecificPlayer(0), P.WAIL
    local ms = math.max(0, math.min(200, now - wail.last))
    wail.last = now
    local on = me ~= nil and not me:isDead() and P.hauntStage == 1 and P.mirrorsWail and T.cfg("Mimics") ~= false
    if not on then wail.near, wail.found, wail.row = {}, {}, 0
    else
        local px, py, pz = math.floor(me:getX()), math.floor(me:getY()), math.floor(me:getZ())
        local x = px - W.REACH + wail.row
        for y = py - W.REACH, py + W.REACH do
            local d = T.dist(x + 0.5, y + 0.5, me:getX(), me:getY())
            if d <= W.REACH and T.squareMirrors(getCell():getGridSquare(x, y, pz)) then wail.found[#wail.found + 1] = { x = x + 0.5, y = y + 0.5, z = pz, d = d } end
        end
        wail.row = wail.row + 1
        if wail.row > 2 * W.REACH then
            table.sort(wail.found, function(a, b) return a.d < b.d end)
            wail.near, wail.found, wail.row = wail.found, {}, 0
            for i = 1, math.min(W.MOST, #wail.near) do wailFrom(wail.near[i].x, wail.near[i].y, wail.near[i].z) end
        end
    end
    local fading, left = scene ~= nil and now - scene.t < P.MIRROR.FADE, {}
    for _, v in ipairs(wail.on) do
        local want = 0
        for i = 1, math.min(W.MOST, #wail.near) do
            local n = wail.near[i]
            if n.x == v.x and n.y == v.y and n.z == v.z and math.floor(me:getZ()) == v.z then want = P.wailAt(T.dist(v.x, v.y, me:getX(), me:getY())) end
        end
        if fading then v.vol = math.max(0, (v.from or 0) * (1 - (now - scene.t) / P.MIRROR.FADE))         -- one has you: all fade, wherever you go
        elseif v.vol < want then v.vol = math.min(want, v.vol + ms / W.RISE) else v.vol = math.max(want, v.vol - ms / W.RISE) end
        if wailOn(v, now) or want > 0 then left[#left + 1] = v end
    end
    wail.on = left
end
-- The loudest one, and how many wail.
function P.wailing()
    local most = 0
    for _, v in ipairs(wail.on) do most = math.max(most, v.vol) end
    return most, #wail.on
end

function P.hauntMenuOptions(menu)
    local sub = ISContextMenu:getNew(menu)
    menu:addSubMenu(menu:addOption("Haunting", nil, nil), sub)
    for _, o in ipairs({ { "How does it stand?", {} }, { "First visit now (gives stage 0)", { visit = 1 } }, { "Second visit now (gives stage 1)", { visit = 2 } },
        { "Set: no stage (takes Fought off Death away too)", { stage = -1 } }, { "Set: stage 0", { stage = 0 } }, { "Set: stage 1 (the mirrors are awake from now on, 22:00 to 04:00)", { stage = 1 } }, { "Set: stage 2 (it comes from 100 tiles away)", { stage = 2 } }, { "24 hours without a step", { skip = true } },
        { "After the vehicle: the wait is over", { away = true } } }) do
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
