-- FMG Things in the Dark: THE MIMIC (RM-24), shared part of part 2 (MP6-MP15).
-- The true form's body, the copied weapon, what the player's hands are doing, and where the pin puts the two.
local T = FMGThingsInTheDark
local P = T.MimicProbe

P.BODY = "FMGTitDMimicProbeBody"      -- the hidden item that carries the body (common/media/scripts)
P.THIN = "FMGTitDMimicProbeThin"      -- the same body able to get thin, for the end of a lost struggle
P.LIVE, P.LIVE_THIN = "FMGTitDMimicProbeLive", "FMGTitDMimicProbeLiveThin"          -- both once more in the skin our Viewpoint add-on reads
P.CALM = "FMGTitDMimicProbeCalm"      -- its body without the blaze behind it (sandbox: MimicFlames off)
P.NONE = "FMGTitDMimicProbeNone"      -- nothing to see: Viewpoint draws a hidden body all the same (owner, test VF14)
P.THIN_POSE = "mv_ending_in"          -- the one animation made for it
P.DYING_MS = 1100                     -- the death clip, before it becomes a corpse
P.RESUME_TILES, P.LEAVE_TILES = 38, 44   -- taken out beyond 44 tiles from its victim, put back within 38

-- The true form: nothing on but the one item whose model is the whole body (it masks every part of the human one).
function P.dressTrue(zed, body)
    body = body or P.BODY
    local visual = zed:getHumanVisual()
    visual:setHairModel("")
    visual:setBeardModel("")
    visual:getBodyVisuals():clear()                          -- my bandages: one stuck out of its forearm (test of 2026-12-27)
    zed:setPrimaryHandItem(nil)
    zed:setSecondaryHandItem(nil)
    local old, places = zed:getAttachedItems(), {}
    for i = 0, old:size() - 1 do places[#places + 1] = old:get(i):getLocation() end
    for _, place in ipairs(places) do zed:setAttachedItem(place, nil) end
    local visuals = zed:getItemVisuals()
    visuals:clear()
    zed:clearWornItems()
    local v = ItemVisual.new()
    v:setItemType("Base." .. body)
    v:setClothingItemName(body)
    visuals:add(v)
    zed:getWornItems():setFromItemVisuals(visuals)      -- the item is tagged noragdoll, which counts only when worn
    zed:onWornItemsChanged()
    zed:resetModelNextFrame()
end

function P.isTrue(zed, body)
    local visuals = zed:getItemVisuals()
    return visuals:size() == 1 and visuals:get(0):getClothingItemName() == (body or P.BODY)
end

function P.isTrueBody(zed) return P.isTrue(zed) or P.isTrue(zed, P.LIVE) or P.isTrue(zed, P.CALM) or P.isTrue(zed, P.THIN) or P.isTrue(zed, P.LIVE_THIN) or P.isTrue(zed, P.DEAD) or P.isTrue(zed, P.NONE) end

-- An exact copy of a weapon, other mods' data (FMG-RNGesus gems) included. The game's own createCloneItem only works in
-- debug mode.
local SAME = { "Condition", "HaveBeenRepaired", "Sharpness", "HeadCondition", "CurrentAmmoCount", "BloodLevel", "RoundChambered",
    "SpentRoundChambered", "SpentRoundCount", "Jammed", "ContainsClip", "FireMode" }
local GET = { RoundChambered = "isRoundChambered", SpentRoundChambered = "isSpentRoundChambered", Jammed = "isJammed", ContainsClip = "isContainsClip" }
function P.exactCopy(item)
    if item == nil then return nil end
    local copy = instanceItem(item:getFullType())
    if copy == nil then return nil end
    if instanceof(item, "HandWeapon") then
        local parts = item:getAllWeaponParts()
        for i = 0, parts:size() - 1 do
            local part = P.exactCopy(parts:get(i))
            if part then copy:attachWeaponPart(part) end
        end
    end
    copy:copyModData(item:getModData())
    for _, what in ipairs(SAME) do
        local get, set = GET[what] or ("get" .. what), "set" .. what
        local has = item["has" .. what]           -- hasSharpness, hasHeadCondition: not every weapon has them
        if item[get] and copy[set] and (has == nil or has(item)) then
            local v = item[get](item)
            if v ~= nil then copy[set](copy, v) end
        end
    end
    if item:isCustomName() then copy:setName(item:getName()) copy:setCustomName(true) end
    return copy
end

-- For the log: how much of the item's extra data arrived.
function P.countData(t, depth)
    local n = 0
    for _, v in pairs(t or {}) do
        n = n + 1
        if type(v) == "table" and (depth or 0) < 6 then n = n + P.countData(v, (depth or 0) + 1) end
    end
    return n
end

-- What the player's hands are doing: the vanilla action whose conditions all fit, the most exact one first.
local function fitting(player, rules)
    local best, most = nil, 0
    for _, rule in ipairs(rules or {}) do
        if #rule > most then
            local fits = true
            for i = 1, #rule do
                local name, want = rule[i][1], rule[i][2]
                if type(want) == "boolean" then fits = player:getVariableBoolean(name) == want
                else fits = string.lower(tostring(player:getVariableString(name) or "")) == want end
                if not fits then break end
            end
            if fits then best, most = rule, #rule end
        end
    end
    return best
end

local gunMod = nil                    -- is Guns of Marz on?
-- moving: that mod's own reloads exist standing only, on the move it is vanilla's nearest.
function P.actionOf(player, moving)
    local doing = player:getVariableString("PerformingAction")
    if doing == nil or doing == "" then return nil end
    if gunMod == nil then
        local on, id = getActivatedMods and getActivatedMods(), T.MimicProbeGunMod
        gunMod = on ~= nil and id ~= nil and (on:contains(id) or on:contains("\\" .. id))
    end
    local best = gunMod and not moving and string.lower(doing) == "reload" and fitting(player, T.MimicProbeGunActions) or fitting(player, T.MimicProbeActions)
    -- weapon mods bring their own reload animations under their own names (test MP8): show the nearest one of vanilla's
    if best == nil and string.lower(doing) == "reload" then
        local kind = string.lower(tostring(player:getVariableString("WeaponReloadType") or ""))
        local gun = string.find(kind, "revolver") and "revolver" or player:getVariableString("Weapon") == "handgun" and "handgun" or "rifle"
        best = { k = "act_" .. (player:getVariableBoolean("isRacking") and "rack" or "load") .. gun, paced = true }
    end
    if best == nil and P.unknown ~= doing then
        P.unknown = doing
        P.log("no animation for the action " .. doing)
    end
    return best
end

-- Which legs go under an action on the move (tests MP8, MP17: it slid when it went sideways, and at the slower pace of an aimed walk).
function P.wayOf(aiming, running, strafe)
    if aiming then return strafe == "fwd" and "aimfwd" or strafe end
    return strafe == "back" and "back" or running and "run" or "fwd"
end

-- The same while you crouch, standing or going (owner, 2026-12-30, test MP26). nil = upright: not crouching, or stepping while you aim (the game stands you
-- up for that).
function P.crouchOf(k, me, moving)
    -- your legs stop at once, the copy still glides on its last hundredths of a tile: it went on stepping for up to 20 frames (test MP32)
    if moving and me.dbgGetAnimTrackName and (me:dbgGetAnimTrackName(0, 0) or "") ~= "" and not me:getVariableBoolean("isMoving") then moving = false end
    if not me:isSneaking() or moving and (me:isAiming() or me:isSprinting()) then return nil end
    local key = k .. (moving and "_sneakwalk" or "_sneak")
    return P.walks(key) and key or nil
end

-- Is there an animation of this action on walking or crouched legs?
function P.walks(key) return (T.MimicProbeWalks or {})[key] == true end

-- Where the player is in their crouched step and in what they do with their hands, 0 to 1 each, read from the game's own animations (owner, 2026-12-31,
-- test MP32: out of step its knee went up while both your feet stood, and it looked crouched deeper). Of two tracks with one name the last is the new one.
P.CROUCH_STRIDE = 3200 / 4800         -- seconds, every crouched walk of the game
function P.beatOf(me, key)
    local c = (T.MimicProbeClips or {})[key]
    if c == nil or me == nil or me.dbgGetAnimTrackName == nil or not (string.find(key, "^sneakwalk_") or string.find(key, "^act_.*_sneak")) then return nil end
    local you = {}
    if c.kind == "walk" or c.steps then
        for i = 0, 15 do
            local name = string.lower(me:dbgGetAnimTrackName(0, i) or "")
            if name == "" then break end
            if string.find(name, "^bob_walksneak") and not string.find(name, "^bob_walksneakto") and not string.find(name, "slow") then you.legs = me:dbgGetAnimTrackTime(0, i) / P.CROUCH_STRIDE % 1 end
        end
    end
    local act = c.kind == "act" and T.MimicProbeClips[c.of] or nil
    if act and act.clip then
        for layer = 1, 3 do for i = 0, 7 do
            local name = string.lower(me:dbgGetAnimTrackName(layer, i) or "")
            if name == "" then break end
            if name == act.clip then you.hands = math.max(0, math.min(1, me:dbgGetAnimTrackTime(layer, i) / act.secs)) end
        end end
    end
    return you
end

-- What a vanilla action puts in the player's hands can't be read back from the game, so it is noted when the action asks for it.
function P.watchHands()
    local A = ISBaseTimedAction
    if A == nil or A.fmgMimicHands then return end
    A.fmgMimicHands = true
    for _, name in ipairs({ "setOverrideHandModels", "setOverrideHandModelsString" }) do
        local original = A[name]
        A[name] = function(self, a, b, reset)
            self.fmgHeld = { a = a, b = b }
            return original(self, a, b, reset)
        end
    end
end

local function modelOf(player, what)
    if what == nil then return "" end
    if type(what) == "string" then return what end
    if what == player:getPrimaryHandItem() then return "=" end
    return what.getStaticModel and what:getStaticModel() or ""
end

-- { a = , b = } for P.hands, or nil when the action leaves the player's own items in hand.
function P.heldNow(player)
    local q = ISTimedActionQueue and ISTimedActionQueue.getTimedActionQueue(player)
    local action = q and q.queue and q.queue[1]
    if action == nil or action.fmgHeld == nil then return nil end
    local a, b, second = modelOf(player, action.fmgHeld.a), modelOf(player, action.fmgHeld.b), player:getSecondaryHandItem()
    -- the weapon that is in hand anyway: nothing to change, and building its body again made it stop and slide (test MP8)
    if a == "=" and (b == "" or b == "=") and (second == nil or second == player:getPrimaryHandItem()) then return nil end
    return { a = a, b = b }
end

-- Climbing: the clips a player would use, how long each lasts at vanilla's speed, and how far over it is by then (a list of
-- { share of the clip, share of the way }).
P.CLIMB = {
    walk = { { "vaultstart", 449, { { 1, 0 } } }, { "vaultend", 1030, { { 0.37, 1 }, { 1, 1 } } } },
    run = { { "vaultrun", 417, { { 1, 1 } } } },
    sprint = { { "vaultsprint", 312, { { 1, 1 } } } },
    tall = { { "climbstart", 639, { { 0.43, 0 }, { 1, 0.25 } } }, { "climbover", 1833, { { 0.32, 0.3 }, { 0.5, 0.95 }, { 1, 1 } } } },
}
-- Returns the clip and how far over (0 to 1) after ms, or nil when it is done.
function P.climbAt(gait, ms)
    local from = 0
    for _, part in ipairs(P.CLIMB[gait]) do
        if ms < part[2] then
            local at, t0 = ms / part[2], 0
            for _, p in ipairs(part[3]) do
                if at <= p[1] then return part[1], from + (p[2] - from) * (at - t0) / (p[1] - t0) end
                t0, from = p[1], p[2]
            end
        end
        from = part[3][#part[3]][2]
        ms = ms - part[2]
    end
    return nil
end

-- The pin: you lie on your back with your head behind you (away from where you look); it kneels over you, hands at your
-- neck. The clips put your neck 0.43 behind your middle and its hands 0.24 ahead of its own, times 1.5 for body size.
P.PIN_BACK = 0.29
function P.pinSpot(px, py, fx, fy)
    return px - fx * P.PIN_BACK, py - fy * P.PIN_BACK, -fx, -fy
end

-- The struggle: 0 lost, 100 won. Runs down by itself, up with each right key, down a bit with a wrong one.
-- Test MP9: three right keys a second still lost. Now they win in about 5 seconds.
P.PIN_START, P.PIN_FALL, P.PIN_RIGHT, P.PIN_WRONG, P.PIN_MAX_MS = 45, 14, 8, 4, 20000
P.PIN_GRACE_MS = 400                  -- after the key changes, tapping the old one costs nothing for this long
function P.struggle(meter, ms, right, wrong, fall, push)
    return math.max(0, math.min(100, meter - (fall or P.PIN_FALL) * ms / 1000 + (push or P.PIN_RIGHT) * right - P.PIN_WRONG * wrong))
end

-- How hard it is (owner, 2026-12-27). The numbers above are the middle: Normal, Strength 5, the 2nd struggle of the three.
-- The setting and which struggle it is change both how fast the ring runs down and how much a right key gives, your Strength the second one.
-- Wider apart since test ST2 (v0.5.36): the ring's speed alone made no difference to feel at 3 to 4 keys a second.
P.HARD = { SETTING = { 0.6, 1, 1.6 }, TRY = { 0.7, 1, 1.35 }, SETTING_KEY = { 1.2, 1, 0.9 }, TRY_KEY = { 1.25, 1, 0.87 }, STRENGTH = 0.06,
    WEAK = { 0.06, 0.08, 0.14 }, WEAK_SETTING = { 0.5, 1, 1.25 } }
-- WEAK: per level below 5, by struggle, times WEAK_SETTING. At Strength 0 Easy can be won all three times, Normal twice (owner, 2026-12-27: the
-- third can't), Hard once.
function P.struggleRates(setting, try, strength)
    local s, n = math.max(1, math.min(3, setting)), math.max(1, math.min(3, try))
    local off = math.max(0, math.min(10, strength)) - 5
    local push = P.PIN_RIGHT * P.HARD.SETTING_KEY[s] * P.HARD.TRY_KEY[n] * (1 + off * (off < 0 and P.HARD.WEAK[n] * P.HARD.WEAK_SETTING[s] or P.HARD.STRENGTH))
    return P.PIN_FALL * P.HARD.SETTING[s] * P.HARD.TRY[n], push
end
