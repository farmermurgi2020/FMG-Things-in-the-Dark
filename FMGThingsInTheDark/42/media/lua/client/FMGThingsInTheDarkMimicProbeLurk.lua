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
    elseif command == "boo" then     -- the first door is opened: smoke, its sound, you cough
        P.smoke(args.x, args.y, args.z, 0, P.GHOST.BURST, P.GHOST.BURST)
        P.ghostRun(args.way, args.z)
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
    [1] = { name = "What was that!?", pic = "stage1", lines = { "You have seen it, and it has seen you.", "Left alone for 2 days it loses your trail." } },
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

function P.hauntMenuOptions(menu)
    local sub = ISContextMenu:getNew(menu)
    menu:addSubMenu(menu:addOption("Haunting", nil, nil), sub)
    for _, o in ipairs({ { "How does it stand?", {} }, { "First visit now (gives stage 0)", { visit = 1 } }, { "Second visit now (gives stage 1)", { visit = 2 } },
        { "Set: no stage", { stage = -1 } }, { "Set: stage 0", { stage = 0 } }, { "Set: stage 1", { stage = 1 } }, { "24 hours without a step", { skip = true } } }) do
        sub:addOption(o[1], nil, function() P.toServer("hauntmenu", o[2]) end)
    end
end

local failed = nil
Events.OnTick.Add(function()
    local ok, err = pcall(P.lurkTick, T.now())
    if not ok and err ~= failed then
        failed = err
        P.log("error: " .. tostring(err))
    end
end)
