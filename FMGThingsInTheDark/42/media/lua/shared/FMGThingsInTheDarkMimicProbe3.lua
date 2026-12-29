-- FMG Things in the Dark: MIMIC RISK TEST, shared part after the test of 2026-12-27. TEST CODE, remove before an upload.
-- Taking hidden items off a player for real, who the Mimic leaves alone, and its body that nobody can drag away.
local T = FMGThingsInTheDark
local P = T.MimicProbe

P.DEAD = "FMGTitDMimicProbeDead"      -- its body without flames and pool: what is left when it dies

-- The wound place can hold several things at once, and there the game's own "take it off" does nothing: the stretched face stayed on
-- (tests CH7). So the item goes straight out of the list of worn things. types = { [item type] = true }. Returns how many came off.
function P.undress(player, types)
    local worn, off = player:getWornItems(), {}
    for i = 0, worn:size() - 1 do
        local item = worn:get(i):getItem()
        if types[item:getType()] then off[#off + 1] = item end
    end
    for _, item in ipairs(off) do worn:remove(item) end
    if #off > 0 then
        player:onWornItemsChanged()
        player:resetModelNextFrame()
        if not isServer() then triggerEvent("OnClothingUpdated", player) end
        P.log("taken off for good: " .. #off)
    end
    return #off
end

-- Somebody testing: it follows and copies, but never changes up close and never leaps (owner, 2026-12-27).
function P.immune(p)
    return p:isGodMod() == true or p:isInvisible() == true or (p.isGhostMode ~= nil and p:isGhostMode() == true)
end
-- Which of them are on. In debug mode the game switches them on again at every load (tests LA2, LA3 failed only because of that).
function P.cheats(p)
    local list = {}
    if p:isGodMod() == true then list[#list + 1] = "god mode" end
    if p:isInvisible() == true then list[#list + 1] = "invisible" end
    if p.isGhostMode ~= nil and p:isGhostMode() == true then list[#list + 1] = "ghost mode" end
    return #list > 0 and table.concat(list, ", ") or nil
end
function P.cheatsOff(p)
    P.log("switched off: " .. tostring(P.cheats(p)))
    p:setGodMod(false)
    p:setInvisible(false)
    if p.setGhostMode then p:setGhostMode(false) end
    if isClient() and sendPlayerExtraInfo then sendPlayerExtraInfo(p) end
end

-- Nobody can pick its body up (owner, 2026-12-27). The mark goes from the zombie to its body; what it wears says it as well.
function P.isMimicBody(body)
    if body == nil or not instanceof(body, "IsoDeadBody") then return false end
    if body:getModData().fmgTitDMimicBody == true then return true end
    local worn = body:getWornItems()
    for i = 0, (worn and worn:size() or 0) - 1 do
        local t = worn:get(i):getItem():getType()
        if t == P.DEAD or t == P.BODY then return true end
    end
    return false
end

function P.guardBody()
    local A = ISGrabCorpseAction
    if A and not A.fmgMimicGuard then
        A.fmgMimicGuard = true
        local isValid, complete, perform = A.isValid, A.complete, A.PerformGrabCorpse
        A.isValid = function(self) if T.MimicProbe.isMimicBody(self.corpseBody) then return false end return isValid(self) end
        A.complete = function(self) if T.MimicProbe.isMimicBody(self.corpseBody) then return false end return complete(self) end
        -- by key: before it puts your weapon away
        A.PerformGrabCorpse = function(...)
            local me = getPlayer()
            if me and T.MimicProbe.isMimicBody(me:findClosestCorpseOnGroundToPickup()) then return end
            return perform(...)
        end
    end
    local W = ISWorldObjectContextMenu
    if W and W.addGrabCorpseSubmenuOption and not W.fmgMimicGuard then
        W.fmgMimicGuard = true
        local add = W.addGrabCorpseSubmenuOption
        W.addGrabCorpseSubmenuOption = function(player, things, menu, corpse)
            if not T.MimicProbe.isMimicBody(corpse) then return add(player, things, menu, corpse) end
            local option = menu:addOption(getText("IGUI_ItemCat_Corpse"), nil, nil)
            option.notAvailable = true
        end
    end
end
Events.OnGameStart.Add(P.guardBody)
Events.OnServerStarted.Add(P.guardBody)
