-- FMG Things in the Dark: MIMIC RISK TEST (RM-24), shared part of part 2 (MP6-MP15). TEST CODE, remove before an upload.
-- The true form's body, the copied weapon, what the player's hands are doing, and where the pin puts the two.
local T = FMGThingsInTheDark
local P = T.MimicProbe

P.BODY = "FMGTitDMimicProbeBody"      -- the hidden item that carries the body (common/media/scripts)
P.DYING_MS = 1100                     -- the death clip, before it becomes a corpse
P.RESUME_TILES, P.LEAVE_TILES = 38, 44   -- taken out beyond 44 tiles from its victim, put back within 38

-- The true form: nothing on but the one item whose model is the whole body (it masks every part of the human one).
function P.dressTrue(zed)
    local visual = zed:getHumanVisual()
    visual:setHairModel("")
    visual:setBeardModel("")
    zed:setPrimaryHandItem(nil)
    zed:setSecondaryHandItem(nil)
    local old, places = zed:getAttachedItems(), {}
    for i = 0, old:size() - 1 do places[#places + 1] = old:get(i):getLocation() end
    for _, place in ipairs(places) do zed:setAttachedItem(place, nil) end
    local visuals = zed:getItemVisuals()
    visuals:clear()
    zed:clearWornItems()
    local v = ItemVisual.new()
    v:setItemType("Base." .. P.BODY)
    v:setClothingItemName(P.BODY)
    visuals:add(v)
    zed:getWornItems():setFromItemVisuals(visuals)      -- the item is tagged noragdoll, which counts only when worn
    zed:onWornItemsChanged()
    zed:resetModelNextFrame()
end

function P.isTrue(zed)
    local visuals = zed:getItemVisuals()
    return visuals:size() == 1 and visuals:get(0):getClothingItemName() == P.BODY
end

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
function P.actionOf(player)
    local doing = player:getVariableString("PerformingAction")
    if doing == nil or doing == "" then return nil end
    local best, most = nil, 0
    for _, rule in ipairs(T.MimicProbeActions or {}) do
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

-- The pin: you lie on your back with your head behind you (away from where you look); it kneels over you, hands at your
-- neck. The clips put your neck 0.43 behind your middle and its hands 0.24 ahead of its own, times 1.5 for body size.
P.PIN_BACK = 0.29
function P.pinSpot(px, py, fx, fy)
    return px - fx * P.PIN_BACK, py - fy * P.PIN_BACK, -fx, -fy
end

-- The struggle: 0 lost, 100 won. Runs down by itself, up with each right key, down a bit with a wrong one.
P.PIN_START, P.PIN_FALL, P.PIN_RIGHT, P.PIN_WRONG, P.PIN_MAX_MS = 45, 14, 6, 4, 20000
function P.struggle(meter, ms, right, wrong)
    return math.max(0, math.min(100, meter - P.PIN_FALL * ms / 1000 + P.PIN_RIGHT * right - P.PIN_WRONG * wrong))
end
