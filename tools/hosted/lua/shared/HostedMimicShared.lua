-- TEST ONLY (RM-33). Which zombies are this mod's own: the skill's part leaves them alone. A taken body is an ordinary zombie to the count.
local H = FMGHosted
function H.mine(zed) return FMGThingsInTheDark.MimicProbe.isMimic(zed) end
function H.spared(zed) return zed:getModData().fmgTitDMimicBody ~= nil or zed:getModData().fmgTitDHusk ~= nil end          -- lying, and up again

-- The XP multiplier of one skill, as "Fought off Death" changes it for all of them.
function H.multiplier(player) return player:getXp():getMultiplier(Perks.Woodwork) end
