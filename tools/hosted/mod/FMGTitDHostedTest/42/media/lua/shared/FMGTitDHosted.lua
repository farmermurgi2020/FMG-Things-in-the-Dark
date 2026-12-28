-- FMG Things in the Dark, automated hosted tests (RM-33). TEST ONLY: lives in tools/hosted, never part of an upload.
-- Shared: log lines that tools/hosted/run.js reads. One line = "[FMGTitDHosted] side event key=value key=value".
FMGTitDHosted = FMGTitDHosted or {}
local H = FMGTitDHosted

function H.emit(event, values)
    local side = isServer() and "server" or "client"
    local line = "[FMGTitDHosted] " .. side .. " " .. event .. " t=" .. string.format("%.0f", getTimestampMs())
    for k, v in pairs(values or {}) do
        if type(v) == "number" then v = string.format("%.3f", v) end
        line = line .. " " .. k .. "=" .. string.gsub(tostring(v), "%s", "_")
    end
    print(line)
end

-- Panic as a share of its maximum, 0 to 1.
function H.panic(player)
    local stat = CharacterStat.PANIC
    local max = stat.getMaximumValue and stat:getMaximumValue() or 1
    return player:getStats():get(stat) / max
end

-- The XP multiplier of one skill, as "Fought off Death" changes it for all of them.
function H.multiplier(player) return player:getXp():getMultiplier(Perks.Woodwork) end
