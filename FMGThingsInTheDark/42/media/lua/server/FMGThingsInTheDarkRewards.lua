-- FMG Things in the Dark: item XP rewards (server side; also runs in single player). Owner, 2026-12-26 (RM-30): beating an
-- Entity gives everything the player has in hand or wears a share of the XP its current level needs, as FMG-RNGesus does for
-- Dynamic Challenges (its Hooks_Mods.lua, R.DCS.reward; the "challenge" track is made for rewards). Nothing without FMG-RNGesus.
if isClient() then return end

local T = FMGThingsInTheDark
T.Server = T.Server or {}
local S = T.Server

-- Gives pct % to every levelling item; returns how many got it.
function S.itemXp(player, pct, why)
    local R = FMG_RNGesus
    if player == nil or pct == nil or pct <= 0 then return 0 end
    if R == nil or R.Core == nil or R.Skills == nil or R.Skills.equipped == nil or R.Registry == nil then return 0 end
    local n = 0
    S.rewarding = true           -- the double XP of a killed Mimic must not multiply a reward
    local ok, err = pcall(function()
        for _, item in ipairs(R.Skills.equipped(player)) do
            local mult = R.Core.isEligible(item) and R.Registry.xpMult(item, "challenge")
            local d = mult and mult > 0 and R.Core.getData(item, true)
            if d then
                n = n + 1
                R.Core.addXP(item, "challenge", pct / 100 * R.Core.xpForNextLevel(d.lvl), player)
                if isServer() and R.Net then R.Net.push(player, item) end
            end
        end
    end)
    S.rewarding = nil
    if not ok then T.log("item XP error: " .. tostring(err)) end
    T.log(why .. ": +" .. pct .. "% XP on " .. n .. " item(s) of " .. T.playerKey(player))
    T.toClient(player, "itemXp", { n = n, pct = pct, why = why })
    return n
end

-- Trapping an Angel, paid to the player it was hunting. Once per Angel and player per in-game day, or taking the mirror away
-- and putting it back would pay every time.
S.TRAP_XP_HOURS = 24
function S.trapXp(player, angels)
    local pct = T.cfg("AngelTrapXp")
    if player == nil or pct <= 0 then return end
    local hours, key = getGameTime():getWorldAgeHours(), T.playerKey(player)
    local due = false
    for _, a in ipairs(angels) do
        a.paid = a.paid or {}
        if a.paid[key] == nil or hours - a.paid[key] >= S.TRAP_XP_HOURS then due = true end
    end
    if not due then return end
    for _, a in ipairs(angels) do a.paid[key] = hours end
    S.itemXp(player, pct, "Angel trapped")
end
