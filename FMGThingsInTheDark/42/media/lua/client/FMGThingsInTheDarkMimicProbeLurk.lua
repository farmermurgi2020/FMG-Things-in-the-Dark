-- FMG Things in the Dark: MIMIC, the haunting on the player's side (RM-25): coughing at the opened door, the stage and its icon texts, and
-- what it does behind the second door. Still in the test files, see FMGThingsInTheDarkMimicProbe.lua.
if isServer() then return end

local T = FMGThingsInTheDark
local P = T.MimicProbe
P.LURK = { WAIT = 4000, LOCK = 900, LAUGH = 2200, SIGHT = 25, SHOWN = 1500, OFF = 10, AIM = 20 }       -- ms, tiles, degrees; OFF = runs at least this far
P.MAD_CURSE = 0.35                   -- how strong the M.A.D. of shooting at it is
P.hauntStage, P.cursed = -1, false
local coughs = nil

function P.onHaunt(command, args)
    local me = getSpecificPlayer(0)
    if command == "haunt" then
        if args.stage ~= P.hauntStage then P.log("my stage: " .. (args.stage >= 0 and args.stage or "none")) end
        P.hauntStage, P.cursed = args.stage, args.mad == true
    elseif command == "hauntsay" then
        if me then me:Say(args.t) end
    elseif command == "boo" then     -- the first door is opened: smoke, its sound, you cough
        P.smoke(args.x, args.y, args.z, 0)
        if P.VOICE_ON then P.shotSound("FMGTitDMimicProbe_Change", args.x, args.y, args.z) end
        if me and T.playerKey(me) == args.victim then coughs = { left = 2, at = T.now() + 500 } end
    end
end

-- Does the victim see it at (x, y)? The same rule as for its flight.
local function seen(me, x, y, z)
    local dx, dy = x - me:getX(), y - me:getY()
    if math.floor(me:getZ()) ~= z or dx * dx + dy * dy > P.LURK.SIGHT * P.LURK.SIGHT then return false end
    return dx * me:getForwardDirectionX() + dy * me:getForwardDirectionY() > 0 and T.clearLine(getCell(), math.floor(me:getX()), math.floor(me:getY()), z, math.floor(x), math.floor(y))
end

-- What it does now, in the victim's game. L keeps where it is in it: { t, step, knockAt, dodgeAt }; open = the door is.
-- Returns the clip and whether it looks at you; "flee" when it is time to run.
function P.lurkNow(L, now, me, x, y, z, open)
    if not open then
        if L.knockAt and now - L.knockAt < P.moveMs("mv_knockdoor") then return "mv_knockdoor", false, now - L.knockAt end
        return "mv_stand", false
    end
    L.openAt = L.openAt or now
    if L.step == nil then
        local eyes = seen(me, x, y, z)
        if not eyes and now - L.openAt < P.LURK.WAIT then return "mv_stand", false end
        L.step, L.t = "lock", now
        P.log(eyes and "its eyes are on you" or "you never looked: it laughs anyway")
        if eyes then P.toServer("lurkseen", {}) end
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

-- Its icon, for FMGThingsInTheDarkMimicProbeIcons.lua. Vanilla's pictures until it has its own.
P.STAGE_ICONS = {
    [0] = { name = "I feel like I am being watched", pic = "Mood_Scared", lines = { "Something knocked, and you opened.", "It comes back at night. Leave the door shut for 2 days and it gives up." } },
    [1] = { name = "What was that!?", pic = "Mood_Panicked", lines = { "You have seen it, and it has seen you.", "Left alone for 2 days it loses your trail." } },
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
